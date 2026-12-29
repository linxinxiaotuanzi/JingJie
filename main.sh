#!/usr/bin/env bash
# ==============================================================================
# 靖界 · 边界入侵检测与防御系统 全能部署与在线更新管理工具 (release/main.sh)
# 北京潜月科技有限公司
# 功能：
#   - 无参数交互运行：展示中文运维菜单（1 启动/部署、2 检查状态、3 在线更新、4 重启、5 日志、6 自动更新守护、7 卸载）
#   - 命令行直达模式：
#       sudo ./main.sh start [offline.tar.gz]   # 一键部署/启动（优先离线包，无离线包自动拉取官方 TCR 镜像）
#       sudo ./main.sh status                   # 检查运行状态、版本与健康体检
#       sudo ./main.sh upgrade [vX.Y.Z]         # 在线更新到最新版本（腾讯云 TCR + 失败自动回滚）
#       sudo ./main.sh restart                  # 重启服务
#       sudo ./main.sh logs                     # 查看实时日志
#       sudo ./main.sh install-updater          # 安装/修复控制台一键更新守护 (jingjie-updater)
#       sudo ./main.sh uninstall                # 卸载服务（可选择保留或清理数据）
#       sudo ./main.sh jingjie-offline-*.tar.gz # 兼容旧用法：直接部署指定离线包
# ==============================================================================
set -euo pipefail

if [[ "$(uname -s)" == "Linux" && "$(id -u)" -eq 0 ]]; then
  PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
  if [[ -d /snap/bin && ! -L /snap/bin ]]; then
    PATH="${PATH}:/snap/bin"
  fi
  export PATH
fi

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${DIR}"

HTTP_PORT="${JINGJIE_PORT:-${OPENIPS_PORT:-9080}}"
HTTPS_PORT="${JINGJIE_HTTPS_PORT:-${OPENIPS_HTTPS_PORT:-9443}}"
DECOY_PORT="${JINGJIE_DECOY_PORT:-${OPENIPS_DECOY_PORT:-9088}}"
TLS_IN_PORT="${JINGJIE_TLS_INBOUND_PORT:-${OPENIPS_TLS_INBOUND_PORT:-9445}}"
TLS_OUT_PORT="${JINGJIE_TLS_OUTBOUND_PORT:-${OPENIPS_TLS_OUTBOUND_PORT:-9446}}"
CLOUD_URL="${JINGJIE_CLOUD_URL:-${OPENIPS_CLOUD_URL:-https://openips.fondness.com.cn}}"
BIND_ADDR="${JINGJIE_BIND_ADDR:-${OPENIPS_BIND_ADDR:-}}"
TCR_NS="ccr.ccs.tencentyun.com/jingjie"

validate_port() {
  local name="$1" val="$2"
  if [[ ! "${val}" =~ ^[1-9][0-9]{0,4}$ ]] || (( 10#${val} < 1 || 10#${val} > 65535 )); then
    printf '\033[31m✗ 非法端口号 %s=%s（必须为 1-65535 整数）\033[0m\n' "${name}" "${val}" >&2
    exit 1
  fi
}
validate_port "JINGJIE_PORT" "${HTTP_PORT}"
validate_port "JINGJIE_HTTPS_PORT" "${HTTPS_PORT}"
validate_port "JINGJIE_DECOY_PORT" "${DECOY_PORT}"
validate_port "JINGJIE_TLS_INBOUND_PORT" "${TLS_IN_PORT}"
validate_port "JINGJIE_TLS_OUTBOUND_PORT" "${TLS_OUT_PORT}"
if [[ -n "${BIND_ADDR}" && ! "${BIND_ADDR}" =~ ^[0-9A-Fa-f.:]{3,45}$ ]]; then
  printf '\033[31m✗ 非法绑定地址 JINGJIE_BIND_ADDR=%s（仅允许 IPv4/IPv6 地址）\033[0m\n' "${BIND_ADDR}" >&2
  exit 1
fi
if [[ ! "${CLOUD_URL}" =~ ^https?://[A-Za-z0-9][A-Za-z0-9._:-]+(/[A-Za-z0-9._/-]*)?$ ]] || [[ "${CLOUD_URL}" == *".."* ]]; then
  printf '\033[31m✗ 非法云端地址 JINGJIE_CLOUD_URL=%s\033[0m\n' "${CLOUD_URL}" >&2
  exit 1
fi
if [[ "${CLOUD_URL}" =~ ^http:// ]] && [[ ! "${CLOUD_URL}" =~ ^http://(127\.0\.0\.1|localhost)(:[0-9]{1,5})?(/.*)?$ ]]; then
  if [[ "${JINGJIE_ALLOW_INSECURE_CLOUD_URL:-${OPENIPS_ALLOW_INSECURE_CLOUD_URL:-0}}" != "1" ]]; then
    printf '\033[31m✗ 安全拦截：云端地址禁止使用非加密明文 http://（防止中间人劫持）；请改用 https://，或内网离线环境显式设置 JINGJIE_ALLOW_INSECURE_CLOUD_URL=1\033[0m\n' >&2
    exit 1
  fi
  printf '\033[33m⚠ 安全告警：已显式允许明文 HTTP 云端地址 (%s)，仅建议在隔离内网环境使用！\033[0m\n' "${CLOUD_URL}" >&2
fi

red()   { printf '\033[31m%s\033[0m\n' "$*"; }
green() { printf '\033[32m%s\033[0m\n' "$*"; }
amber() { printf '\033[33m%s\033[0m\n' "$*"; }
cyan()  { printf '\033[36m%s\033[0m\n' "$*"; }

OS_NAME="$(uname -s)"
RAW_ARCH="$(uname -m)"
case "${RAW_ARCH}" in
  x86_64|amd64)  ARCH="amd64" ;;
  aarch64|arm64) ARCH="arm64" ;;
  *)
    red "✗ 不支持的 CPU 架构: ${RAW_ARCH}（仅支持 x86_64/amd64 与 aarch64/arm64）"
    exit 1
    ;;
esac

COMPOSE_CMD=(docker compose)
PROJECT_NAME=""
_ACTIVE_OFFLINE_STAGE_DIR=""
_ACTIVE_UNPACK_ROOT=""
_ACTIVE_UPG_PREV_ENV=""
_ACTIVE_UPG_TMP_ENV=""
_ACTIVE_TMP_FILE=""
STAGED_DOCKER_OFFLINE_PKGS=()
_cleanup_offline_stage_dir() {
  if [[ -n "${_ACTIVE_OFFLINE_STAGE_DIR:-}" && -d "${_ACTIVE_OFFLINE_STAGE_DIR}" ]]; then
    chmod 700 "${_ACTIVE_OFFLINE_STAGE_DIR}" "${_ACTIVE_OFFLINE_STAGE_DIR}/pkgs" "${_ACTIVE_OFFLINE_STAGE_DIR}/.meta" 2>/dev/null || true
    rm -rf "${_ACTIVE_OFFLINE_STAGE_DIR}"
  fi
}
_cleanup_unpack_root() {
  if [[ -n "${_ACTIVE_UNPACK_ROOT:-}" && -d "${_ACTIVE_UNPACK_ROOT}" ]]; then
    rm -rf "${_ACTIVE_UNPACK_ROOT}"
  fi
}
_cleanup_upgrade_temps() {
  if [[ -n "${_ACTIVE_UPG_TMP_ENV:-}" && -f "${_ACTIVE_UPG_TMP_ENV}" ]]; then
    rm -f "${_ACTIVE_UPG_TMP_ENV}"
  fi
  if [[ -n "${_ACTIVE_UPG_PREV_ENV:-}" && -f "${_ACTIVE_UPG_PREV_ENV}" ]]; then
    rm -f "${_ACTIVE_UPG_PREV_ENV}"
  fi
}
_cleanup_all_temps() {
  if [[ -n "${_ACTIVE_TMP_FILE:-}" && -f "${_ACTIVE_TMP_FILE}" ]]; then
    rm -f "${_ACTIVE_TMP_FILE}" 2>/dev/null || true
  fi
  _cleanup_upgrade_temps
  _cleanup_unpack_root
  _cleanup_offline_stage_dir
}
trap '_cleanup_all_temps' EXIT
trap '_cleanup_all_temps; exit 130' INT
trap '_cleanup_all_temps; exit 143' TERM

detect_project_name() {
  PROJECT_NAME="${JINGJIE_PROJECT_NAME:-${OPENIPS_PROJECT_NAME:-}}"
  if [[ -z "${PROJECT_NAME}" ]]; then
    for cname in jingjie-server jingjie-engine openips-server openips-suricata; do
      local existing
      existing="$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' "${cname}" 2>/dev/null || true)"
      if [[ -n "${existing}" && "${existing}" != "<no value>" ]]; then
        PROJECT_NAME="${existing}"
        break
      fi
    done
  fi
  [[ -z "${PROJECT_NAME}" ]] && PROJECT_NAME="jingjie"
  if [[ ! "${PROJECT_NAME}" =~ ^[a-z0-9][a-z0-9_-]{0,62}$ ]]; then
    red "✗ 非法 Compose 项目名：${PROJECT_NAME}（仅允许小写字母/数字开头，含字母、数字、下划线或短横线，最长 63 字符）"
    exit 1
  fi
}

build_compose_args() {
  detect_project_name
  if [[ -L "${DIR}/docker-compose.yml" || ! -f "${DIR}/docker-compose.yml" ]]; then
    red "✗ 安全拦截：检测到 ${DIR}/docker-compose.yml 不存在、为符号链接或非普通文件，拒绝加载！"
    exit 1
  fi
  if [[ -L "${DIR}/.env" || ( -e "${DIR}/.env" && ! -f "${DIR}/.env" ) ]]; then
    red "✗ 安全拦截：检测到 ${DIR}/.env 为符号链接或非普通文件，拒绝加载！"
    exit 1
  fi
  if [[ -f "${DIR}/.env" ]]; then
    chmod 600 "${DIR}/.env" 2>/dev/null || true
  fi
  COMPOSE_ARGS=(-p "${PROJECT_NAME}" -f "${DIR}/docker-compose.yml")
  if [[ "${OS_NAME}" == "Linux" && ! -r /sys/class/dmi/id/product_uuid && ! -r /sys/class/dmi/id/board_serial && ! -r /sys/firmware/devicetree/base/serial-number && -f /etc/machine-id && ! -L /etc/machine-id ]]; then
    local ov="${DIR}/.docker-compose.host-mounts.yml"
    if [[ -L "${ov}" || ( -e "${ov}" && ! -f "${ov}" ) ]]; then
      red "✗ 安全拦截：检测到 ${ov} 为符号链接或非普通文件，拒绝写入！"
      exit 1
    fi
    local stage
    stage="$(mktemp "${DIR}/.docker-compose.host-mounts.XXXXXX")"
    _ACTIVE_TMP_FILE="${stage}"
    chmod 600 "${stage}"
    if ! cat > "${stage}" <<'EOF'
services:
  suricata:
    volumes:
      - /etc/machine-id:/host/machine-id:ro
EOF
    then
      rm -f "${stage}"
      _ACTIVE_TMP_FILE=""
      exit 1
    fi
    mv -f "${stage}" "${ov}"
    _ACTIVE_TMP_FILE=""
    COMPOSE_ARGS+=(-f "${ov}")
  else
    rm -f "${DIR}/.docker-compose.host-mounts.yml"
  fi
}

# 校验并平滑重建失配的临时 tmpfs 卷（openips_rules_mem / engine_ipc），绝不触碰持久化业务卷 openips_data
reconcile_tmpfs_vol() {
  local vol_name="$1"
  if [[ -z "${vol_name}" || "${vol_name}" == *"openips_data"* || "${vol_name}" == *"updater_run"* ]]; then
    return 0
  fi
  if ! docker volume inspect "${vol_name}" >/dev/null 2>&1; then
    return 0
  fi
  local vol_type vol_opts
  vol_type="$(docker volume inspect -f '{{if .Options}}{{index .Options "type"}}{{end}}' "${vol_name}" 2>/dev/null || true)"
  vol_opts="$(docker volume inspect -f '{{if .Options}}{{index .Options "o"}}{{end}}' "${vol_name}" 2>/dev/null || true)"
  if [[ "${vol_type}" != "tmpfs" || ",${vol_opts}," == *",uid=10001,"* || ",${vol_opts}," != *",uid=0,"* || ",${vol_opts}," != *",gid=10001,"* || ",${vol_opts}," != *",mode=0750,"* || ",${vol_opts}," != *",noexec,"* || ",${vol_opts}," != *",nosuid,"* || ",${vol_opts}," != *",nodev,"* ]]; then
    docker rm -f openips-server openips-suricata >/dev/null 2>&1 || true
    "${COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" rm -sf server suricata >/dev/null 2>&1 < /dev/null || true
    docker volume rm "${vol_name}" >/dev/null 2>&1 || true
  fi
}

reconcile_runtime_tmpfs_vols() {
  reconcile_tmpfs_vol "${PROJECT_NAME}_openips_rules_mem"
  reconcile_tmpfs_vol "${PROJECT_NAME}_engine_ipc"
}

ensure_docker_running() {
  if docker info >/dev/null 2>&1; then
    return 0
  fi
  if [[ "${OS_NAME}" == "Linux" ]] && command -v systemctl >/dev/null 2>&1; then
    amber "  -> Docker 服务未运行，正在启动 dockerd..."
    systemctl enable --now docker >/dev/null 2>&1 || systemctl start docker
  elif [[ "${OS_NAME}" == "Linux" ]] && command -v service >/dev/null 2>&1; then
    service docker start || true
  fi
  for _ in $(seq 1 15); do
    if docker info >/dev/null 2>&1; then
      return 0
    fi
    sleep 1
  done
  red "✗ Docker 服务未能正常启动，请检查 systemctl status docker"
  exit 1
}

verify_sha256sums_sig() {
  local sums_file="$1"
  local sig_file="$2"
  if [[ -L "${sums_file}" || ! -f "${sums_file}" ]]; then
    red "✗ 拒绝校验：SHA256SUMS 不存在或为符号链接" >&2
    return 1
  fi
  if [[ -L "${sig_file}" || ! -f "${sig_file}" ]]; then
    red "✗ 拒绝校验：SHA256SUMS.sig 不存在或为符号链接" >&2
    return 1
  fi
  if command -v python3 >/dev/null 2>&1; then
    python3 - "${sums_file}" "${sig_file}" <<'PYEOF'
import base64, hashlib, os, stat, sys

PUBS = [
    bytes.fromhex("4373cd99ea02409abb1a61e87ded99f8bb8b889b0f5bb5db960a083551d49b5c"),
    bytes.fromhex("a12634b492c620a26687c67fda4729fc213d2436cb6b806e22cd776cc49d2e0a"),
]
_Q = 2**255 - 19
_L = 2**252 + 27742317777372353535851937790883648493
_D = (-121665 * pow(121666, _Q - 2, _Q)) % _Q
_I = pow(2, (_Q - 1) // 4, _Q)

def _ed_add(P, Q):
    X1, Y1, Z1, T1 = P
    X2, Y2, Z2, T2 = Q
    A = ((Y1 - X1) * (Y2 - X2)) % _Q
    B = ((Y1 + X1) * (Y2 + X2)) % _Q
    C = (2 * T1 * T2 * _D) % _Q
    D = (2 * Z1 * Z2) % _Q
    E, F, G, H = (B - A) % _Q, (D - C) % _Q, (D + C) % _Q, (B + A) % _Q
    return ((E * F) % _Q, (G * H) % _Q, (F * G) % _Q, (E * H) % _Q)

def _ed_mul(P, e):
    R = (0, 1, 1, 0)
    while e > 0:
        if e & 1:
            R = _ed_add(R, P)
        P = _ed_add(P, P)
        e >>= 1
    return R

def _ed_decode_point(b):
    if len(b) != 32:
        return None
    y = int.from_bytes(b, "little")
    sign = y >> 255
    y &= (1 << 255) - 1
    if y >= _Q:
        return None
    u = (y * y - 1) % _Q
    v = (_D * y * y + 1) % _Q
    v3 = pow(v, 3, _Q)
    v7 = (v3 * v3 * v) % _Q
    x = (u * v3 * pow(u * v7, (_Q - 5) // 8, _Q)) % _Q
    vx2 = (v * x * x) % _Q
    if vx2 == (-u) % _Q:
        x = (x * _I) % _Q
    elif vx2 != u:
        return None
    if x == 0 and sign:
        return None
    if (x & 1) != sign:
        x = _Q - x
    return (x, y, 1, (x * y) % _Q)

def _ed_encode_point(P):
    X, Y, Z, _ = P
    zi = pow(Z, _Q - 2, _Q)
    return (((Y * zi) % _Q) | ((((X * zi) % _Q) & 1) << 255)).to_bytes(32, "little")

_B = _ed_decode_point(((4 * pow(5, _Q - 2, _Q)) % _Q).to_bytes(32, "little"))

def _verify_vendor_sig(pub, msg, sig):
    if len(pub) != 32 or len(sig) != 64:
        return False
    A = _ed_decode_point(pub)
    R = _ed_decode_point(sig[:32])
    S = int.from_bytes(sig[32:], "little")
    if A is None or R is None or S >= _L:
        return False
    h = int.from_bytes(hashlib.sha512(sig[:32] + pub + msg).digest(), "little") % _L
    return _ed_encode_point(_ed_mul(_B, S)) == _ed_encode_point(_ed_add(R, _ed_mul(A, h)))

def _read_regular_bounded(path, limit):
    rflags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_CLOEXEC", 0)
    fd = os.open(path, rflags)
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            return None
        with os.fdopen(fd, "rb") as f:
            fd = -1
            data = f.read(limit + 1)
        if len(data) > limit:
            return None
        return data
    finally:
        if fd >= 0:
            os.close(fd)

sums_raw = _read_regular_bounded(sys.argv[1], 1048576)
sig_bytes = _read_regular_bounded(sys.argv[2], 4096)
if sums_raw is None or sig_bytes is None:
    sys.exit(2)
try:
    sig_b64 = sig_bytes.decode("utf-8").strip()
    sig_raw = base64.b64decode(sig_b64, validate=True)
except Exception:
    sys.exit(2)
msg = b"JINGJIE-SHA256SUMS-SIG-V1|" + sums_raw
sys.exit(0 if any(_verify_vendor_sig(pub, msg, sig_raw) for pub in PUBS) else 3)
PYEOF
    return $?
  elif command -v openssl >/dev/null 2>&1; then
    (
      umask 077
      sig_tmpd="$(mktemp -d "${TMPDIR:-/tmp}/.jingjie-sig.XXXXXX")"
      chmod 700 "${sig_tmpd}"
      trap 'rm -rf "${sig_tmpd}"' EXIT
      trap 'rm -rf "${sig_tmpd}"; exit 130' INT
      trap 'rm -rf "${sig_tmpd}"; exit 143' TERM
      rc=1
      sums_sz="$(wc -c < "${sums_file}" | tr -d '[:space:]')"
      sig_sz="$(wc -c < "${sig_file}" | tr -d '[:space:]')"
      if [[ "${sums_sz}" =~ ^[0-9]+$ && "${sig_sz}" =~ ^[0-9]+$ ]] && (( 10#${sums_sz} <= 1048576 && 10#${sig_sz} <= 4096 )); then
        printf 'JINGJIE-SHA256SUMS-SIG-V1|' > "${sig_tmpd}/msg.bin"
        cat -- "${sums_file}" >> "${sig_tmpd}/msg.bin"
        if tr -d ' \t\r\n' < "${sig_file}" | openssl base64 -d -A > "${sig_tmpd}/sig.bin" 2>/dev/null; then
          for spki in \
            "MCowBQYDK2VwAyEAQ3PNmeoCQJq7GmHofe2Z+LuLiJsPW7XblgoINVHUm1w=" \
            "MCowBQYDK2VwAyEAoSY0tJLGIKJmh8Z/2kcp/CE9JDbLa4BuIs13bMSdLgo="; do
            printf -- '-----BEGIN PUBLIC KEY-----\n%s\n-----END PUBLIC KEY-----\n' "${spki}" > "${sig_tmpd}/pub.pem"
            if openssl pkeyutl -verify -pubin -inkey "${sig_tmpd}/pub.pem" -rawin -in "${sig_tmpd}/msg.bin" -sigfile "${sig_tmpd}/sig.bin" >/dev/null 2>&1; then
              rc=0
              break
            fi
          done
        fi
      fi
      exit "${rc}"
    )
    return $?
  else
    red "✗ 宿主机缺少 python3 与 openssl，无法校验官方数字签名" >&2
    return 1
  fi
}

stream_gunzip_bounded() {
  local src_gz="$1"
  local max_bytes="${2:-6442450944}"
  local expected_sha256="${3:-}"
  if [[ ! "${max_bytes}" =~ ^[1-9][0-9]*$ ]]; then
    red "✗ 内部错误：非法解压流上限参数 (${max_bytes})" >&2
    return 1
  fi
  if [[ -n "${expected_sha256}" && ! "${expected_sha256}" =~ ^[0-9a-fA-F]{64}$ ]]; then
    red "✗ 内部错误：非法 SHA-256 摘要校验参数" >&2
    return 1
  fi
  if [[ -L "${src_gz}" || ! -f "${src_gz}" ]]; then
    red "✗ 安全拦截：离线镜像归档为符号链接或非普通文件 (${src_gz})，拒绝加载！" >&2
    return 2
  fi
  if command -v python3 >/dev/null 2>&1; then
    python3 - "${src_gz}" "${max_bytes}" "${expected_sha256}" <<'PYEOF'
import gzip, hashlib, hmac, os, stat, sys

src_path = sys.argv[1]
max_bytes = int(sys.argv[2])
expected_sha = sys.argv[3].strip().lower()
rflags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_CLOEXEC", 0)
fd = -1
try:
    fd = os.open(src_path, rflags)
    st = os.fstat(fd)
    if not stat.S_ISREG(st.st_mode):
        sys.stderr.write("✗ 安全拦截：离线镜像归档不是普通文件，拒绝加载！\n")
        sys.exit(2)
    out = sys.stdout.buffer
    total = 0
    chunk_size = 1024 * 1024
    with os.fdopen(fd, "rb") as fobj:
        fd = -1
        if expected_sha:
            h = hashlib.sha256()
            while True:
                blk = fobj.read(chunk_size)
                if not blk:
                    break
                h.update(blk)
            if not hmac.compare_digest(h.hexdigest().lower(), expected_sha):
                sys.stderr.write("✗ 安全拦截：离线镜像归档在加载前校验 SHA-256 失配（疑似被替换篡改），已中止导入！\n")
                sys.exit(5)
            fobj.seek(0)
        with gzip.GzipFile(fileobj=fobj, mode="rb") as gz:
            while True:
                to_read = min(chunk_size, max_bytes - total + 1)
                buf = gz.read(to_read)
                if not buf:
                    break
                total += len(buf)
                if total > max_bytes:
                    sys.stderr.write(f"✗ 安全拦截：离线镜像解压流超出 6 GiB 安全上限（>{max_bytes} 字节），疑似压缩炸弹，已中止导入！\n")
                    sys.exit(3)
                out.write(buf)
    out.flush()
except BrokenPipeError:
    sys.exit(4)
except SystemExit:
    raise
except Exception as exc:
    sys.stderr.write(f"✗ 离线镜像解压流校验或读取失败：{exc}\n")
    sys.exit(1)
finally:
    if fd >= 0:
        os.close(fd)
PYEOF
    return $?
  elif dd if=/dev/zero bs=1 count=1 iflag=fullblock >/dev/null 2>&1; then
    if [[ -n "${expected_sha256}" ]]; then
      local actual_sha=""
      if command -v sha256sum >/dev/null 2>&1; then
        actual_sha="$(sha256sum -- "${src_gz}" | awk '{print tolower($1)}')"
      elif command -v shasum >/dev/null 2>&1; then
        actual_sha="$(shasum -a 256 -- "${src_gz}" | awk '{print tolower($1)}')"
      else
        red "✗ 宿主机缺少 sha256sum / shasum，无法复核离线镜像摘要！" >&2
        return 1
      fi
      if [[ -L "${src_gz}" || ! -f "${src_gz}" || "${actual_sha}" != "$(printf '%s' "${expected_sha256}" | tr '[:upper:]' '[:lower:]')" ]]; then
        red "✗ 安全拦截：离线镜像归档在加载前校验 SHA-256 失配（疑似被替换篡改），已中止导入！" >&2
        return 5
      fi
    fi
    local blk_size=1048576
    local full_blocks=$(( max_bytes / blk_size ))
    local rem_bytes=$(( max_bytes % blk_size ))
    gzip -dc -- "${src_gz}" | {
      if (( full_blocks > 0 )); then
        dd bs="${blk_size}" count="${full_blocks}" iflag=fullblock 2>/dev/null
      fi
      if (( rem_bytes > 0 )); then
        dd bs="${rem_bytes}" count=1 iflag=fullblock 2>/dev/null
      fi
      local extra_bytes
      extra_bytes="$(dd bs=1 count=1 2>/dev/null | wc -c | tr -d '[:space:]')"
      if [[ "${extra_bytes:-0}" != "0" ]]; then
        red "✗ 安全拦截：离线镜像解压流超出 6 GiB 安全上限（>${max_bytes} 字节），疑似压缩炸弹，已中止导入！" >&2
        exit 3
      fi
    }
    return $?
  elif printf 'ab' | head -c 1 >/dev/null 2>&1; then
    if [[ -n "${expected_sha256}" ]]; then
      local actual_sha=""
      if command -v sha256sum >/dev/null 2>&1; then
        actual_sha="$(sha256sum -- "${src_gz}" | awk '{print tolower($1)}')"
      elif command -v shasum >/dev/null 2>&1; then
        actual_sha="$(shasum -a 256 -- "${src_gz}" | awk '{print tolower($1)}')"
      else
        red "✗ 宿主机缺少 sha256sum / shasum，无法复核离线镜像摘要！" >&2
        return 1
      fi
      if [[ -L "${src_gz}" || ! -f "${src_gz}" || "${actual_sha}" != "$(printf '%s' "${expected_sha256}" | tr '[:upper:]' '[:lower:]')" ]]; then
        red "✗ 安全拦截：离线镜像归档在加载前校验 SHA-256 失配（疑似被替换篡改），已中止导入！" >&2
        return 5
      fi
    fi
    local probe_limit=$(( max_bytes + 1 ))
    local probed_bytes
    probed_bytes="$( (gzip -dc -- "${src_gz}" 2>/dev/null || true) | head -c "${probe_limit}" | wc -c | tr -d '[:space:]' )"
    if [[ ! "${probed_bytes}" =~ ^[0-9]+$ ]] || (( 10#${probed_bytes} > max_bytes )); then
      red "✗ 安全拦截：离线镜像解压流超出 6 GiB 安全上限（>${max_bytes} 字节），疑似压缩炸弹，已中止导入！" >&2
      return 3
    fi
    gzip -dc -- "${src_gz}" | head -c "${max_bytes}"
    return $?
  else
    red "✗ 宿主机缺少 python3、支持 fullblock 的 dd 及 head -c，无法安全限流解压离线镜像！" >&2
    return 1
  fi
}

_stage_verify_offline_file() {
  local src_file="$1"
  local dst_file="$2"
  local max_bytes="$3"
  local expected_sha256="${4:-}"
  if [[ -L "${src_file}" || ! -f "${src_file}" ]]; then
    return 2
  fi
  if command -v python3 >/dev/null 2>&1; then
    python3 - "${src_file}" "${dst_file}" "${max_bytes}" "${expected_sha256}" <<'PYEOF'
import hashlib, os, stat, sys

src, dst, max_bytes, expected = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4].strip().lower()
rflags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_CLOEXEC", 0)
wflags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_CLOEXEC", 0)
sfd = -1
dfd = -1
created = False
try:
    sfd = os.open(src, rflags)
    st = os.fstat(sfd)
    if not stat.S_ISREG(st.st_mode) or st.st_size < 0 or st.st_size > max_bytes:
        sys.exit(2)
    dfd = os.open(dst, wflags, 0o600)
    created = True
    hasher = hashlib.sha256() if expected else None
    total = 0
    while True:
        chunk = os.read(sfd, 1024 * 1024)
        if not chunk:
            break
        total += len(chunk)
        if total > max_bytes:
            sys.exit(2)
        if hasher is not None:
            hasher.update(chunk)
        view = memoryview(chunk)
        off = 0
        while off < len(view):
            n = os.write(dfd, view[off:])
            if n <= 0:
                sys.exit(4)
            off += n
    os.fsync(dfd)
    os.fchmod(dfd, 0o400)
    os.close(dfd)
    dfd = -1
    if hasher is not None and hasher.hexdigest().lower() != expected:
        try:
            os.unlink(dst)
        except OSError:
            pass
        sys.exit(3)
    created = False
except SystemExit:
    if dfd >= 0:
        os.close(dfd)
        dfd = -1
    if created:
        try:
            os.unlink(dst)
        except OSError:
            pass
    raise
except Exception:
    if dfd >= 0:
        os.close(dfd)
        dfd = -1
    if created:
        try:
            os.unlink(dst)
        except OSError:
            pass
    sys.exit(2)
finally:
    if sfd >= 0:
        os.close(sfd)
    if dfd >= 0:
        os.close(dfd)
PYEOF
    return $?
  fi

  if ! cp -P -- "${src_file}" "${dst_file}" 2>/dev/null; then
    rm -f "${dst_file}" 2>/dev/null || true
    return 2
  fi
  if [[ -L "${dst_file}" || ! -f "${dst_file}" ]]; then
    rm -f "${dst_file}" 2>/dev/null || true
    return 2
  fi
  chmod 400 "${dst_file}"
  local actual_sz
  actual_sz="$(wc -c < "${dst_file}" | tr -d '[:space:]')"
  if [[ ! "${actual_sz}" =~ ^[0-9]+$ ]] || (( 10#${actual_sz} > max_bytes )); then
    rm -f "${dst_file}" 2>/dev/null || true
    return 2
  fi
  if [[ -n "${expected_sha256}" ]]; then
    local actual_hash=""
    if command -v sha256sum >/dev/null 2>&1; then
      actual_hash="$(sha256sum "${dst_file}" | awk '{print tolower($1)}')"
    elif command -v shasum >/dev/null 2>&1; then
      actual_hash="$(shasum -a 256 "${dst_file}" | awk '{print tolower($1)}')"
    else
      rm -f "${dst_file}" 2>/dev/null || true
      return 4
    fi
    if [[ -z "${actual_hash}" || "${actual_hash}" != "${expected_sha256}" ]]; then
      rm -f "${dst_file}" 2>/dev/null || true
      return 3
    fi
  fi
  return 0
}

verify_docker_offline_sha256sums() {
  local offline_dir="$1"
  local stage_dir="$2"
  shift 2
  STAGED_DOCKER_OFFLINE_PKGS=()
  if [[ "$#" -eq 0 ]]; then
    return 0
  fi
  if [[ -z "${stage_dir}" || -L "${stage_dir}" || ! -d "${stage_dir}" ]]; then
    red "✗ 安全拦截：离线 Docker 私有暂存目录无效或为符号链接，拒绝安装！"
    exit 1
  fi
  chmod 700 "${stage_dir}"
  mkdir -p "${stage_dir}/.meta" "${stage_dir}/pkgs"
  chmod 700 "${stage_dir}/.meta" "${stage_dir}/pkgs"

  local sums_file="${offline_dir}/SHA256SUMS"
  local sig_file="${offline_dir}/SHA256SUMS.sig"
  local require_pkg_sig="${JINGJIE_REQUIRE_PKG_SIG:-1}"
  local require_docker_sig="${JINGJIE_REQUIRE_DOCKER_OFFLINE_SIG:-0}"

  if [[ -L "${sums_file}" || -d "${sums_file}" ]]; then
    red "✗ 安全拦截：${sums_file} 为符号链接或目录，拒绝安装离线 Docker 安装包！"
    exit 1
  fi
  if [[ -L "${sig_file}" || -d "${sig_file}" ]]; then
    red "✗ 安全拦截：${sig_file} 为符号链接或目录，拒绝安装离线 Docker 安装包！"
    exit 1
  fi
  if [[ ! -e "${sums_file}" ]]; then
    if [[ "${require_docker_sig}" == "1" ]]; then
      red "✗ 安全拦截：已启用 JINGJIE_REQUIRE_DOCKER_OFFLINE_SIG=1，但缺少 ${sums_file} 与官方数字签名 ${sig_file}，拒绝安装离线 Docker 安装包！"
      exit 1
    fi
    if [[ "${JINGJIE_ALLOW_UNSIGNED_DOCKER_OFFLINE:-0}" == "1" ]]; then
      amber "  ⚠ 安全告警：未检测到 ${sums_file}，已按 JINGJIE_ALLOW_UNSIGNED_DOCKER_OFFLINE=1 显式放行未校验离线 Docker 安装包（请确认包来源完全可信！）"
      local pkg_f pkg_base staged_pkg seen_pkgs=() k
      for pkg_f in "$@"; do
        pkg_base="$(basename -- "${pkg_f}")"
        if [[ ! "${pkg_base}" =~ ^[A-Za-z0-9][A-Za-z0-9._+~:-]*$ || "${pkg_base}" == *".."* ]]; then
          red "✗ 安全拦截：离线 Docker 包文件名包含非法字符 (${pkg_base})，拒绝安装！"
          exit 1
        fi
        for k in "${seen_pkgs[@]:-}"; do
          if [[ -n "${k}" && "${k}" == "${pkg_base}" ]]; then
            red "✗ 安全拦截：检测到重复的离线包文件名 (${pkg_base})，拒绝安装！"
            exit 1
          fi
        done
        seen_pkgs+=("${pkg_base}")
        staged_pkg="${stage_dir}/pkgs/${pkg_base}"
        if ! _stage_verify_offline_file "${pkg_f}" "${staged_pkg}" 1073741824 ""; then
          red "✗ 安全拦截：暂存离线 Docker 安装包失败 (${pkg_base}，疑似符号链接或体积超限)，拒绝安装！"
          exit 1
        fi
        STAGED_DOCKER_OFFLINE_PKGS+=("${staged_pkg}")
      done
      rm -rf "${stage_dir}/.meta"
      chmod 500 "${stage_dir}/pkgs" "${stage_dir}"
      return 0
    fi
    red "✗ 安全拦截：检测到 ${offline_dir} 包含离线 Docker 安装包，但缺少 SHA-256 校验清单 ${sums_file}，已默认拒绝安装！"
    amber "  -> 修复方式一（推荐）：在可信环境核验离线包来源后生成校验清单："
    amber "       (cd \"${offline_dir}\" && sha256sum *.rpm *.deb 2>/dev/null > SHA256SUMS)"
    amber "  -> 修复方式二（仅限已人工核验来源的隔离专网旧包）：显式放行后重试："
    amber "       JINGJIE_ALLOW_UNSIGNED_DOCKER_OFFLINE=1 sudo -E ./main.sh"
    exit 1
  fi
  if [[ ! -f "${sums_file}" ]]; then
    red "✗ 安全拦截：${sums_file} 不是普通文件，拒绝安装离线 Docker 安装包！"
    exit 1
  fi

  local staged_sums="${stage_dir}/.meta/SHA256SUMS"
  if ! _stage_verify_offline_file "${sums_file}" "${staged_sums}" 1048576 ""; then
    red "✗ 安全拦截：无法安全读取或隔离暂存 ${sums_file}（疑似符号链接或超过 1 MiB 上限），拒绝安装！"
    exit 1
  fi

  if [[ -e "${sig_file}" ]]; then
    if [[ ! -f "${sig_file}" ]]; then
      red "✗ 安全拦截：${sig_file} 不是普通文件，拒绝安装离线 Docker 安装包！"
      exit 1
    fi
    local staged_sig="${stage_dir}/.meta/SHA256SUMS.sig"
    if ! _stage_verify_offline_file "${sig_file}" "${staged_sig}" 4096 ""; then
      red "✗ 安全拦截：无法安全读取或隔离暂存 ${sig_file}（疑似符号链接或超过 4 KiB 上限），拒绝安装！"
      exit 1
    fi
    if [[ "${require_pkg_sig}" != "0" || "${require_docker_sig}" == "1" ]]; then
      if ! verify_sha256sums_sig "${staged_sums}" "${staged_sig}"; then
        red "✗ 安全拦截：离线 Docker 校验清单官方数字签名校验失败 (docker-offline/SHA256SUMS.sig)，疑似被篡改，中止安装！"
        exit 1
      fi
      green "  ✓ 离线 Docker 校验清单官方数字签名校验通过 (docker-offline/SHA256SUMS.sig)"
    else
      if ! verify_sha256sums_sig "${staged_sums}" "${staged_sig}"; then
        red "✗ 安全拦截：检测到 docker-offline/SHA256SUMS.sig 但官方数字签名校验失败，疑似被篡改，中止安装！"
        exit 1
      fi
      green "  ✓ 离线 Docker 校验清单官方数字签名校验通过 (docker-offline/SHA256SUMS.sig)"
    fi
  else
    if [[ "${require_docker_sig}" == "1" ]]; then
      red "✗ 安全拦截：已启用 JINGJIE_REQUIRE_DOCKER_OFFLINE_SIG=1，但缺少官方数字签名 ${sig_file}，拒绝安装离线 Docker 安装包！"
      exit 1
    fi
    amber "  ℹ 未检测到离线 Docker 官方数字签名 (${sig_file})，按历史离线包兼容模式继续执行强制 SHA-256 校验（如需强制验签可设置 JINGJIE_REQUIRE_DOCKER_OFFLINE_SIG=1）"
  fi

  if ! command -v python3 >/dev/null 2>&1 && ! command -v sha256sum >/dev/null 2>&1 && ! command -v shasum >/dev/null 2>&1; then
    red "✗ 宿主机缺少 python3 / sha256sum / shasum，无法校验 ${sums_file}，已中止安装！"
    exit 1
  fi

  local sum_names=() sum_hashes=()
  local line_re='^[0-9a-fA-F]{64} [ *](\./)?[A-Za-z0-9][A-Za-z0-9._+~:-]*$'
  local sum_line raw_hash entry_name i
  while IFS= read -r sum_line || [[ -n "${sum_line}" ]]; do
    sum_line="${sum_line%$'\r'}"
    [[ -z "${sum_line}" ]] && continue
    if [[ ! "${sum_line}" =~ ${line_re} ]]; then
      red "✗ 安全拦截：${sums_file} 包含非法格式或路径穿越条目，中止离线 Docker 安装！"
      exit 1
    fi
    raw_hash="$(printf '%s' "${sum_line:0:64}" | tr 'A-F' 'a-f')"
    entry_name="${sum_line:66}"
    entry_name="${entry_name#./}"
    if [[ "${entry_name}" == *".."* || "${entry_name}" == *"/"* ]]; then
      red "✗ 安全拦截：${sums_file} 包含非法路径条目 (${entry_name})，中止安装！"
      exit 1
    fi
    for ((i = 0; i < ${#sum_names[@]}; i++)); do
      if [[ "${sum_names[$i]}" == "${entry_name}" && "${sum_hashes[$i]}" != "${raw_hash}" ]]; then
        red "✗ 安全拦截：${sums_file} 中存在相互冲突的重复条目 (${entry_name})，中止安装！"
        exit 1
      fi
    done
    sum_names+=("${entry_name}")
    sum_hashes+=("${raw_hash}")
  done < "${staged_sums}"

  if [[ "${#sum_names[@]}" -eq 0 ]]; then
    red "✗ 安全拦截：${sums_file} 为空，无法校验离线 Docker 安装包，已中止安装！"
    exit 1
  fi

  local pkg_f pkg_base expected_hash staged_pkg stage_rc seen_pkgs=() k
  for pkg_f in "$@"; do
    pkg_base="$(basename -- "${pkg_f}")"
    if [[ ! "${pkg_base}" =~ ^[A-Za-z0-9][A-Za-z0-9._+~:-]*$ || "${pkg_base}" == *".."* ]]; then
      red "✗ 安全拦截：离线 Docker 包文件名包含非法字符 (${pkg_base})，拒绝安装！"
      exit 1
    fi
    for k in "${seen_pkgs[@]:-}"; do
      if [[ -n "${k}" && "${k}" == "${pkg_base}" ]]; then
        red "✗ 安全拦截：检测到重复的离线包文件名 (${pkg_base})，拒绝安装！"
        exit 1
      fi
    done
    seen_pkgs+=("${pkg_base}")
    expected_hash=""
    for ((i = 0; i < ${#sum_names[@]}; i++)); do
      if [[ "${sum_names[$i]}" == "${pkg_base}" ]]; then
        expected_hash="${sum_hashes[$i]}"
        break
      fi
    done
    if [[ -z "${expected_hash}" ]]; then
      red "✗ 安全拦截：待安装的离线包 ${pkg_base} 未登记在 ${sums_file} 中，拒绝安装！"
      exit 1
    fi
    staged_pkg="${stage_dir}/pkgs/${pkg_base}"
    stage_rc=0
    _stage_verify_offline_file "${pkg_f}" "${staged_pkg}" 1073741824 "${expected_hash}" || stage_rc=$?
    if [[ "${stage_rc}" -eq 3 ]]; then
      red "✗ 安全拦截：离线包 ${pkg_base} SHA-256 校验失败（疑似被篡改或损坏），中止安装！"
      exit 1
    elif [[ "${stage_rc}" -ne 0 ]]; then
      red "✗ 安全拦截：离线包 ${pkg_base} 单遍隔离读取或暂存失败（疑似符号链接或文件异常），中止安装！"
      exit 1
    fi
    STAGED_DOCKER_OFFLINE_PKGS+=("${staged_pkg}")
  done
  rm -rf "${stage_dir}/.meta"
  chmod 500 "${stage_dir}/pkgs" "${stage_dir}"
  green "  ✓ 离线 Docker 安装包 SHA-256 完整性校验与私有只读暂存通过 ($# 个包)"
}

install_docker_linux() {
  if [[ "${OS_NAME}" != "Linux" ]]; then
    red "✗ 当前为 ${OS_NAME}，请先手动安装并启动 Docker Desktop 后重新运行 ./main.sh"
    exit 1
  fi
  if [[ "$(id -u)" -ne 0 ]]; then
    red "✗ 自动安装 Docker 需要 root 权限，请执行：sudo ./main.sh"
    exit 1
  fi
  if [[ -d "${DIR}/docker-offline" && ! -L "${DIR}/docker-offline" ]]; then
    amber "  -> 检测到本地离线 Docker 目录 (${DIR}/docker-offline)，尝试离线安装..."
    local offline_pkgs=() pkg_f
    shopt -s nullglob
    if command -v rpm >/dev/null 2>&1; then
      for pkg_f in "${DIR}"/docker-offline/*.rpm; do
        if [[ -L "${pkg_f}" || ! -f "${pkg_f}" ]]; then
          shopt -u nullglob
          red "✗ 安全拦截：${DIR}/docker-offline 中存在符号链接或非普通文件包 (${pkg_f})，拒绝安装！"
          exit 1
        fi
        offline_pkgs+=("${pkg_f}")
      done
      shopt -u nullglob
      if [[ "${#offline_pkgs[@]}" -gt 0 ]]; then
        local offline_stage_dir=""
        offline_stage_dir="$(mktemp -d "${TMPDIR:-/tmp}/.jingjie-docker-offline.XXXXXX")"
        chmod 700 "${offline_stage_dir}"
        _ACTIVE_OFFLINE_STAGE_DIR="${offline_stage_dir}"
        verify_docker_offline_sha256sums "${DIR}/docker-offline" "${offline_stage_dir}" "${offline_pkgs[@]}"
        rpm -Uvh --replacepkgs --nodeps "${STAGED_DOCKER_OFFLINE_PKGS[@]}" < /dev/null || true
        _cleanup_offline_stage_dir
        _ACTIVE_OFFLINE_STAGE_DIR=""
      fi
    elif command -v dpkg >/dev/null 2>&1; then
      for pkg_f in "${DIR}"/docker-offline/*.deb; do
        if [[ -L "${pkg_f}" || ! -f "${pkg_f}" ]]; then
          shopt -u nullglob
          red "✗ 安全拦截：${DIR}/docker-offline 中存在符号链接或非普通文件包 (${pkg_f})，拒绝安装！"
          exit 1
        fi
        offline_pkgs+=("${pkg_f}")
      done
      shopt -u nullglob
      if [[ "${#offline_pkgs[@]}" -gt 0 ]]; then
        local offline_stage_dir=""
        offline_stage_dir="$(mktemp -d "${TMPDIR:-/tmp}/.jingjie-docker-offline.XXXXXX")"
        chmod 700 "${offline_stage_dir}"
        _ACTIVE_OFFLINE_STAGE_DIR="${offline_stage_dir}"
        verify_docker_offline_sha256sums "${DIR}/docker-offline" "${offline_stage_dir}" "${offline_pkgs[@]}"
        DEBIAN_FRONTEND=noninteractive dpkg -i "${STAGED_DOCKER_OFFLINE_PKGS[@]}" < /dev/null || true
        _cleanup_offline_stage_dir
        _ACTIVE_OFFLINE_STAGE_DIR=""
      fi
    else
      shopt -u nullglob
    fi
    if command -v docker >/dev/null 2>&1; then
      ensure_docker_running
      return 0
    fi
  fi

  amber "  -> 未检测到 Docker，正在通过系统官方软件源安全安装 Docker 与 Docker Compose v2..."
  local DISTRO_ID=""
  if [[ -f /etc/os-release && ! -L /etc/os-release ]]; then
    DISTRO_ID="$(awk -F= '$1=="ID"{gsub(/["'\''[:space:]]/,"",$2); print $2; exit}' /etc/os-release 2>/dev/null || true)"
  elif [[ -f /etc/os-release ]]; then
    DISTRO_ID="$(awk -F= '$1=="ID"{gsub(/["'\''[:space:]]/,"",$2); print $2; exit}' /etc/os-release 2>/dev/null || true)"
  fi
  case "${DISTRO_ID}" in
    ubuntu|debian)
      DEBIAN_FRONTEND=noninteractive apt-get update -y < /dev/null
      DEBIAN_FRONTEND=noninteractive apt-get install -y ca-certificates curl gnupg < /dev/null
      DEBIAN_FRONTEND=noninteractive apt-get install -y docker.io docker-compose-v2 < /dev/null || DEBIAN_FRONTEND=noninteractive apt-get install -y docker.io docker-compose-plugin < /dev/null
      ;;
    centos|rhel|rocky|almalinux|ol|anolis|openEuler|kylin|uos)
      if command -v dnf >/dev/null 2>&1; then
        dnf install -y dnf-plugins-core < /dev/null || true
        dnf config-manager --add-repo https://mirrors.aliyun.com/docker-ce/linux/centos/docker-ce.repo < /dev/null || true
        dnf install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin < /dev/null || dnf install -y docker docker-compose-plugin < /dev/null
      elif command -v yum >/dev/null 2>&1; then
        yum install -y yum-utils < /dev/null || true
        yum-config-manager --add-repo https://mirrors.aliyun.com/docker-ce/linux/centos/docker-ce.repo < /dev/null || true
        yum install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin < /dev/null || yum install -y docker < /dev/null
      fi
      ;;
    *)
      red "✗ 暂不支持当前发行版 (${DISTRO_ID}) 的包管理器自动安装，请手动安装 Docker 20.10+ 与 docker-compose-plugin 后重试"
      exit 1
      ;;
  esac
  if ! command -v docker >/dev/null 2>&1; then
    red "✗ Docker 自动安装失败，请将离线 Docker RPM/DEB 包放入 ${DIR}/docker-offline/ 或手动安装后重试"
    exit 1
  fi
  ensure_docker_running
}

ensure_docker_and_compose() {
  if [[ "${OS_NAME}" == "Linux" && "$(id -u)" -ne 0 ]]; then
    if ! docker info >/dev/null 2>&1; then
      red "✗ 请使用 root 或 sudo 运行本脚本：sudo ./main.sh"
      exit 1
    fi
  fi
  if command -v docker >/dev/null 2>&1; then
    ensure_docker_running
  else
    install_docker_linux
  fi
  if ! docker compose version >/dev/null 2>&1; then
    amber "  -> 检测到 Docker 缺少 Compose v2 插件，正在尝试补装..."
    if [[ "${OS_NAME}" == "Linux" && "$(id -u)" -eq 0 ]]; then
      if command -v apt-get >/dev/null 2>&1; then
        DEBIAN_FRONTEND=noninteractive apt-get update -y < /dev/null && (DEBIAN_FRONTEND=noninteractive apt-get install -y docker-compose-plugin < /dev/null || DEBIAN_FRONTEND=noninteractive apt-get install -y docker-compose-v2 < /dev/null) || true
      elif command -v dnf >/dev/null 2>&1; then
        dnf install -y docker-compose-plugin < /dev/null || true
      elif command -v yum >/dev/null 2>&1; then
        yum install -y docker-compose-plugin < /dev/null || true
      fi
    fi
    if ! docker compose version >/dev/null 2>&1; then
      red "✗ 未检测到 Docker Compose v2 插件（docker compose），请安装 docker-compose-plugin 后重试"
      exit 1
    fi
  fi
  COMPOSE_CMD=(docker compose)
}

validate_image_ref() {
  local img="$1"
  [[ "${img}" =~ ^(ccr\.ccs\.tencentyun\.com/jingjie/)?(jingjie-engine|jingjie-server|ips-suricata|ips-server):[A-Za-z0-9._-]+$ ]]
}

write_env_file() {
  local eng_img="$1" srv_img="$2" pull_pol="${3:-missing}"
  if [[ -L "${DIR}/.env" || ( -e "${DIR}/.env" && ! -f "${DIR}/.env" ) ]]; then
    red "✗ 安全拦截：检测到 ${DIR}/.env 为符号链接或非普通文件，拒绝写入！"
    exit 1
  fi
  if ! validate_image_ref "${eng_img}" || ! validate_image_ref "${srv_img}"; then
    red "✗ 检测到非法镜像名称：ENGINE_IMAGE=${eng_img}, SERVER_IMAGE=${srv_img}"
    exit 1
  fi
  if [[ ! "${pull_pol}" =~ ^(missing|never|always)$ ]]; then
    red "✗ 检测到非法拉取策略：PULL_POLICY=${pull_pol}"
    exit 1
  fi
  local tmp_env
  tmp_env="$(mktemp "${DIR}/.env.XXXXXX")"
  _ACTIVE_TMP_FILE="${tmp_env}"
  chmod 600 "${tmp_env}"
  if ! cat > "${tmp_env}" <<EOF
# 由 main.sh 自动生成，记录当前运行的镜像版本与端口配置
ENGINE_IMAGE=${eng_img}
SURICATA_IMAGE=${eng_img}
SERVER_IMAGE=${srv_img}
PULL_POLICY=${pull_pol}
OPENIPS_BIND_ADDR=${BIND_ADDR:-0.0.0.0}
OPENIPS_PORT=${HTTP_PORT}
OPENIPS_HTTPS_PORT=${HTTPS_PORT}
OPENIPS_DECOY_PORT=${DECOY_PORT}
OPENIPS_TLS_INBOUND_PORT=${TLS_IN_PORT}
OPENIPS_TLS_OUTBOUND_PORT=${TLS_OUT_PORT}
OPENIPS_CLOUD_URL=${CLOUD_URL}
EOF
  then
    rm -f "${tmp_env}"
    _ACTIVE_TMP_FILE=""
    exit 1
  fi
  mv -f "${tmp_env}" "${DIR}/.env"
  _ACTIVE_TMP_FILE=""
}

wait_containers_healthy() {
  local max_tries="${1:-30}"
  for _ in $(seq 1 "${max_tries}"); do
    local s1 s2
    s1="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' jingjie-engine 2>/dev/null || echo "starting")"
    s2="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' jingjie-server 2>/dev/null || echo "starting")"
    if [[ "${s1}" == "healthy" && "${s2}" == "healthy" ]]; then
      return 0
    fi
    sleep 2
  done
  return 1
}

fetch_latest_cloud_release() {
  local url="${CLOUD_URL%/}/api/v1/public/releases/latest"
  local raw
  local curl_proto_args=(--proto '=https' --proto-redir '=https' --tlsv1.2 --max-redirs 0)
  if [[ "${url}" =~ ^http:// ]]; then
    curl_proto_args=(--proto '=http,https' --max-redirs 0)
  fi
  raw="$(curl -fsS "${curl_proto_args[@]}" --connect-timeout 8 --max-time 20 --max-filesize 262144 "${url}" | head -c 262145)" || return 1
  python3 - <<'PYEOF' 3<<< "${raw}"
import base64, hashlib, json, os, re, sys

VENDOR_PUB = bytes.fromhex("4373cd99ea02409abb1a61e87ded99f8bb8b889b0f5bb5db960a083551d49b5c")
_Q = 2**255 - 19
_L = 2**252 + 27742317777372353535851937790883648493
_D = (-121665 * pow(121666, _Q - 2, _Q)) % _Q
_I = pow(2, (_Q - 1) // 4, _Q)

def _ed_add(P, Q):
    X1, Y1, Z1, T1 = P
    X2, Y2, Z2, T2 = Q
    A = ((Y1 - X1) * (Y2 - X2)) % _Q
    B = ((Y1 + X1) * (Y2 + X2)) % _Q
    C = (2 * T1 * T2 * _D) % _Q
    D = (2 * Z1 * Z2) % _Q
    E, F, G, H = (B - A) % _Q, (D - C) % _Q, (D + C) % _Q, (B + A) % _Q
    return ((E * F) % _Q, (G * H) % _Q, (F * G) % _Q, (E * H) % _Q)

def _ed_mul(P, e):
    R = (0, 1, 1, 0)
    while e > 0:
        if e & 1:
            R = _ed_add(R, P)
        P = _ed_add(P, P)
        e >>= 1
    return R

def _ed_decode_point(b):
    if len(b) != 32:
        return None
    y = int.from_bytes(b, "little")
    sign = y >> 255
    y &= (1 << 255) - 1
    if y >= _Q:
        return None
    u = (y * y - 1) % _Q
    v = (_D * y * y + 1) % _Q
    v3 = pow(v, 3, _Q)
    v7 = (v3 * v3 * v) % _Q
    x = (u * v3 * pow(u * v7, (_Q - 5) // 8, _Q)) % _Q
    vx2 = (v * x * x) % _Q
    if vx2 == (-u) % _Q:
        x = (x * _I) % _Q
    elif vx2 != u:
        return None
    if x == 0 and sign:
        return None
    if (x & 1) != sign:
        x = _Q - x
    return (x, y, 1, (x * y) % _Q)

def _ed_encode_point(P):
    X, Y, Z, _ = P
    zi = pow(Z, _Q - 2, _Q)
    return (((Y * zi) % _Q) | ((((X * zi) % _Q) & 1) << 255)).to_bytes(32, "little")

_B = _ed_decode_point(((4 * pow(5, _Q - 2, _Q)) % _Q).to_bytes(32, "little"))

def _verify_vendor_sig(pub, msg, sig):
    if len(pub) != 32 or len(sig) != 64:
        return False
    A = _ed_decode_point(pub)
    R = _ed_decode_point(sig[:32])
    S = int.from_bytes(sig[32:], "little")
    if A is None or R is None or S >= _L:
        return False
    h = int.from_bytes(hashlib.sha512(sig[:32] + pub + msg).digest(), "little") % _L
    return _ed_encode_point(_ed_mul(_B, S)) == _ed_encode_point(_ed_add(R, _ed_mul(A, h)))

raw_body = os.fdopen(3, "r", encoding="utf-8").read(262145)
if len(raw_body) > 262144:
    sys.exit(5)
data = json.loads(raw_body)
if (data.get("format") or "").strip() != "JINGJIE-RELEASE-V1":
    sys.exit(6)
manifest_b64 = (data.get("manifest_b64") or "").strip()
sig_b64 = (data.get("signature") or "").strip()
try:
    manifest_raw = base64.b64decode(manifest_b64, validate=True)
    sig_raw = base64.b64decode(sig_b64, validate=True)
except Exception:
    sys.exit(7)
if not manifest_raw or not _verify_vendor_sig(VENDOR_PUB, b"JINGJIE-RELEASE-SIG-V1|" + manifest_raw, sig_raw):
    sys.exit(8)
m = json.loads(manifest_raw.decode("utf-8"))
ver = (m.get("version") or "").strip()
srv = (m.get("server_image") or "").strip()
eng = (m.get("engine_image") or "").strip()
log = re.sub(r"[\x00-\x1f\x7f]+", " ", (m.get("changelog") or "").replace("\r", " ").replace("\n", " | ")).strip()
if not re.match(r"^v[0-9]+\.[0-9]+\.[0-9]+$", ver):
    sys.exit(2)
if not re.match(r"^ccr\.ccs\.tencentyun\.com/jingjie/jingjie-server:v[0-9]+\.[0-9]+\.[0-9]+$", srv) or not srv.endswith(":" + ver):
    sys.exit(3)
if not re.match(r"^ccr\.ccs\.tencentyun\.com/jingjie/jingjie-engine:v[0-9]+\.[0-9]+\.[0-9]+$", eng) or not eng.endswith(":" + ver):
    sys.exit(4)
print(ver)
print(srv)
print(eng)
print(log)
PYEOF
}

find_latest_pkg() {
  local candidates=() f
  shopt -s nullglob
  for f in "${DIR}"/jingjie-offline-*-"${ARCH}".tar.gz "${DIR}"/openips-offline-*-"${ARCH}".tar.gz; do
    candidates+=("${f}")
  done
  shopt -u nullglob
  if [[ ${#candidates[@]} -eq 0 ]]; then
    echo ""
    return
  fi
  if command -v python3 >/dev/null 2>&1; then
    printf '%s\n' "${candidates[@]}" | python3 -c '
import os, re, sys
files = [l.strip() for l in sys.stdin if l.strip()]
def key(p):
    b = os.path.basename(p)
    m = re.match(r"^(?:jingjie|openips)-offline-(.+)-(?:amd64|arm64)\.tar\.gz$", b)
    v = m.group(1) if m else b
    return [int(x) if x.isdigit() else x.lower() for x in re.split(r"([0-9]+)", v)]
print(sorted(files, key=key)[-1])
'
  else
    printf '%s\n' "${candidates[@]}" | sort | tail -n 1
  fi
}

check_port_available() {
  local port="$1" env_hint="$2"
  if command -v ss >/dev/null 2>&1; then
    if ss -lnt | awk '{print $4}' | grep -Eq "(:|\\.)${port}$"; then
      if docker ps --format '{{.Names}}' | grep -Eq '^(jingjie-server|openips-server)$'; then
        amber "  ℹ 端口 ${port} 当前由旧版靖界控制面容器占用（平滑升级将自动接管）"
      else
        red "✗ 端口 ${port} 已被其他进程占用！可通过环境变量改端口，例如：${env_hint} sudo -E ./main.sh"
        exit 1
      fi
    fi
  fi
}

# ==============================================================================
# 操作 6：安装 / 修复宿主机控制台一键更新守护进程（jingjie-updater）
# 说明：Web 容器严禁挂载 docker.sock；本守护进程仅监听数据卷 /data/run/upgrade.req，
#       严格校验官方 TCR 镜像白名单后执行拉取、重启与 30 秒健康自检自动回滚。
# ==============================================================================
do_install_updater() {
  local quiet="${1:-0}"
  if docker ps --format '{{.Names}}' 2>/dev/null | grep -qx 'jingjie-updater'; then
    [[ "${quiet}" == "0" ]] && green "✓ 内置无网安全更新引擎 (jingjie-updater 容器) 运行中，Web 控制台可直接一键点击在线更新！"
    return 0
  fi
  if [[ "${OS_NAME}" != "Linux" ]]; then
    [[ "${quiet}" == "0" ]] && amber "⚠ 未检测到 jingjie-updater 容器；请先执行 ./main.sh upgrade 升级至最新版（内置跨平台更新引擎，无需 systemd）。"
    return 0
  fi
  if [[ "$(id -u)" -ne 0 ]] || ! command -v systemctl >/dev/null 2>&1; then
    [[ "${quiet}" == "0" ]] && amber "⚠ 需要 root 与 systemd 环境方可注册 jingjie-updater 自动更新守护。"
    return 0
  fi

  detect_project_name
  local data_vol="${PROJECT_NAME}_openips_data"
  local vol_mount
  vol_mount="$(docker volume inspect -f '{{.Mountpoint}}' "${data_vol}" 2>/dev/null || true)"
  if [[ -z "${vol_mount}" || ! -d "${vol_mount}" ]]; then
    [[ "${quiet}" == "0" ]] && amber "⚠ 尚未检测到数据卷 ${data_vol}，请先执行「1. 启动/部署」创建数据卷后再安装更新守护。"
    return 0
  fi

  if [[ "${DIR}" == *$'\n'* || "${DIR}" == *$'\r'* || "${vol_mount}" == *$'\n'* || "${vol_mount}" == *$'\r'* ]]; then
    red "✗ 检测到非法部署目录或数据卷路径，拒绝安装更新守护。"
    return 1
  fi
  if ! command -v python3 >/dev/null 2>&1; then
    [[ "${quiet}" == "0" ]] && amber "⚠ 宿主机缺少 python3，无法注册安全验签更新守护 jingjie-updater。"
    return 0
  fi

  local q_dir q_proj q_vol
  q_dir="$(printf '%q' "${DIR}")"
  q_proj="$(printf '%q' "${PROJECT_NAME}")"
  q_vol="$(printf '%q' "${vol_mount}")"

  local tmp_updater
  tmp_updater="$(mktemp /usr/local/bin/.jingjie-updater.sh.XXXXXX)"
  _ACTIVE_TMP_FILE="${tmp_updater}"
  chmod 600 "${tmp_updater}"
  if ! {
    printf '#!/usr/bin/env bash\n'
    printf 'set -euo pipefail\n'
    printf 'PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"\n'
    printf '[[ -d /snap/bin && ! -L /snap/bin ]] && PATH="${PATH}:/snap/bin"\n'
    printf 'export PATH\n\n'
    printf 'DEPLOY_DIR=%s\n' "${q_dir}"
    printf 'PROJECT_NAME=%s\n' "${q_proj}"
    printf 'VOL_MOUNT=%s\n\n' "${q_vol}"
    cat <<'UPDATER_EOF'
umask 077
_UPD_PREV_ENV=""
_UPD_TMP_ENV=""
_cleanup_upd_temps() {
  if [[ -n "${_UPD_TMP_ENV:-}" && -f "${_UPD_TMP_ENV}" ]]; then
    rm -f "${_UPD_TMP_ENV}" 2>/dev/null || true
  fi
  if [[ -n "${_UPD_PREV_ENV:-}" && -f "${_UPD_PREV_ENV}" ]]; then
    rm -f "${_UPD_PREV_ENV}" 2>/dev/null || true
  fi
}
trap '_cleanup_upd_temps' EXIT
trap '_cleanup_upd_temps; exit 130' INT
trap '_cleanup_upd_temps; exit 143' TERM

# All operations against UID-10001-writable ${VOL_MOUNT}/run MUST use dir_fd + O_NOFOLLOW + O_EXCL
# to eliminate symlink / TOCTOU container-to-host root arbitrary file overwrite attacks.
safe_run_ops() {
  python3 - "${VOL_MOUNT}" "$@" <<'PY'
import base64, errno, hashlib, json, os, re, stat, sys

VENDOR_PUB = bytes.fromhex("4373cd99ea02409abb1a61e87ded99f8bb8b889b0f5bb5db960a083551d49b5c")
_Q = 2**255 - 19
_L = 2**252 + 27742317777372353535851937790883648493
_D = (-121665 * pow(121666, _Q - 2, _Q)) % _Q
_I = pow(2, (_Q - 1) // 4, _Q)

def _ed_add(P, Q):
    X1, Y1, Z1, T1 = P
    X2, Y2, Z2, T2 = Q
    A = ((Y1 - X1) * (Y2 - X2)) % _Q
    B = ((Y1 + X1) * (Y2 + X2)) % _Q
    C = (2 * T1 * T2 * _D) % _Q
    D = (2 * Z1 * Z2) % _Q
    E, F, G, H = (B - A) % _Q, (D - C) % _Q, (D + C) % _Q, (B + A) % _Q
    return ((E * F) % _Q, (G * H) % _Q, (F * G) % _Q, (E * H) % _Q)

def _ed_mul(P, e):
    R = (0, 1, 1, 0)
    while e > 0:
        if e & 1:
            R = _ed_add(R, P)
        P = _ed_add(P, P)
        e >>= 1
    return R

def _ed_decode_point(b):
    if len(b) != 32:
        return None
    y = int.from_bytes(b, "little")
    sign = y >> 255
    y &= (1 << 255) - 1
    if y >= _Q:
        return None
    u = (y * y - 1) % _Q
    v = (_D * y * y + 1) % _Q
    v3 = pow(v, 3, _Q)
    v7 = (v3 * v3 * v) % _Q
    x = (u * v3 * pow(u * v7, (_Q - 5) // 8, _Q)) % _Q
    vx2 = (v * x * x) % _Q
    if vx2 == (-u) % _Q:
        x = (x * _I) % _Q
    elif vx2 != u:
        return None
    if x == 0 and sign:
        return None
    if (x & 1) != sign:
        x = _Q - x
    return (x, y, 1, (x * y) % _Q)

def _ed_encode_point(P):
    X, Y, Z, _ = P
    zi = pow(Z, _Q - 2, _Q)
    return (((Y * zi) % _Q) | ((((X * zi) % _Q) & 1) << 255)).to_bytes(32, "little")

_B = _ed_decode_point(((4 * pow(5, _Q - 2, _Q)) % _Q).to_bytes(32, "little"))

def _verify_vendor_sig(pub, msg, sig):
    if len(pub) != 32 or len(sig) != 64:
        return False
    A = _ed_decode_point(pub)
    R = _ed_decode_point(sig[:32])
    S = int.from_bytes(sig[32:], "little")
    if A is None or R is None or S >= _L:
        return False
    h = int.from_bytes(hashlib.sha512(sig[:32] + pub + msg).digest(), "little") % _L
    return _ed_encode_point(_ed_mul(_B, S)) == _ed_encode_point(_ed_add(R, _ed_mul(A, h)))

def open_run_dirfd(vol_mount, create=False):
    flags = os.O_RDONLY | getattr(os, "O_DIRECTORY", 0) | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_CLOEXEC", 0)
    vol_fd = os.open(vol_mount, flags)
    try:
        vst = os.fstat(vol_fd)
        if not stat.S_ISDIR(vst.st_mode):
            raise RuntimeError("volume mountpoint is not a directory")
        if create:
            try:
                os.mkdir("run", 0o755, dir_fd=vol_fd)
            except FileExistsError:
                pass
        run_fd = os.open("run", flags, dir_fd=vol_fd)
        rst = os.fstat(run_fd)
        if not stat.S_ISDIR(rst.st_mode):
            os.close(run_fd)
            raise RuntimeError("run path is not a directory")
        return run_fd
    finally:
        os.close(vol_fd)

def safe_write_file(run_fd, target_name, payload_bytes):
    tmp_name = f".{target_name}.{os.urandom(8).hex()}.tmp"
    wflags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_CLOEXEC", 0)
    fd = os.open(tmp_name, wflags, 0o644, dir_fd=run_fd)
    try:
        view = memoryview(payload_bytes)
        written = 0
        while written < len(view):
            n = os.write(fd, view[written:])
            if n <= 0:
                raise RuntimeError("short write")
            written += n
        try:
            os.fchown(fd, 10001, 10001)
        except OSError:
            pass
        os.fchmod(fd, 0o644)
        os.fsync(fd)
    except Exception:
        os.close(fd)
        try:
            os.unlink(tmp_name, dir_fd=run_fd)
        except OSError:
            pass
        raise
    os.close(fd)
    # os.replace atomically replaces target_name (even if replaced by a symlink, never following it)
    os.replace(tmp_name, target_name, src_dir_fd=run_fd, dst_dir_fd=run_fd)

def parse_semver(v):
    m = re.match(r"^v([0-9]+)\.([0-9]+)\.([0-9]+)$", (v or "").strip())
    if not m:
        return None
    return (int(m.group(1)), int(m.group(2)), int(m.group(3)))

vol_mount = sys.argv[1]
action = sys.argv[2]

if action == "init_run":
    rfd = open_run_dirfd(vol_mount, create=True)
    try:
        try:
            os.fchown(rfd, 10001, 10001)
        except OSError:
            pass
    finally:
        os.close(rfd)
elif action == "heartbeat":
    ts = sys.argv[3].strip()
    rfd = open_run_dirfd(vol_mount, create=True)
    try:
        safe_write_file(rfd, "updater.heartbeat", (ts + "\n").encode("ascii"))
    finally:
        os.close(rfd)
elif action == "write_status":
    payload = json.dumps({
        "state": sys.argv[3],
        "progress": int(sys.argv[4]),
        "target_version": sys.argv[5],
        "message": sys.argv[6],
        "updated_at": sys.argv[7],
    }, ensure_ascii=False).encode("utf-8") + b"\n"
    rfd = open_run_dirfd(vol_mount, create=True)
    try:
        safe_write_file(rfd, "upgrade.status", payload)
    finally:
        os.close(rfd)
elif action == "consume_req":
    cur_ver_raw = sys.argv[3] if len(sys.argv) > 3 else ""
    rfd = open_run_dirfd(vol_mount, create=False)
    try:
        rflags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_NONBLOCK", 0) | getattr(os, "O_CLOEXEC", 0)
        try:
            fd = os.open("upgrade.req", rflags, dir_fd=rfd)
        except FileNotFoundError:
            sys.exit(10)
        except OSError as exc:
            # Remove symlink / invalid entry without following it
            if exc.errno in (errno.ELOOP, errno.ENXIO, errno.EISDIR):
                try:
                    os.unlink("upgrade.req", dir_fd=rfd)
                except OSError:
                    pass
                sys.exit(11)
            raise
        try:
            st = os.fstat(fd)
            if not stat.S_ISREG(st.st_mode) or st.st_size <= 0 or st.st_size > 65536:
                sys.exit(12)
            chunks = []
            total = 0
            while total <= 65536:
                buf = os.read(fd, 8192)
                if not buf:
                    break
                chunks.append(buf)
                total += len(buf)
            if total > 65536:
                sys.exit(12)
            raw = b"".join(chunks)
        finally:
            os.close(fd)
            try:
                os.unlink("upgrade.req", dir_fd=rfd)
            except OSError:
                pass
    finally:
        os.close(rfd)

    try:
        d = json.loads(raw.decode("utf-8"))
    except Exception:
        sys.exit(12)
    if not isinstance(d, dict):
        sys.exit(12)
    ver = (d.get("target_version") or "").strip()
    srv = (d.get("server_image") or "").strip()
    eng = (d.get("engine_image") or "").strip()
    manifest_b64 = (d.get("manifest_b64") or "").strip()
    sig_b64 = (d.get("signature") or "").strip()

    if not manifest_b64 or not sig_b64:
        sys.exit(20)
    try:
        manifest_raw = base64.b64decode(manifest_b64, validate=True)
        sig_raw = base64.b64decode(sig_b64, validate=True)
    except Exception:
        sys.exit(21)
    if not manifest_raw or not _verify_vendor_sig(VENDOR_PUB, b"JINGJIE-RELEASE-SIG-V1|" + manifest_raw, sig_raw):
        sys.exit(22)

    m = json.loads(manifest_raw.decode("utf-8"))
    m_ver = (m.get("version") or "").strip()
    m_srv = (m.get("server_image") or "").strip()
    m_eng = (m.get("engine_image") or "").strip()
    if ver != m_ver or srv != m_srv or eng != m_eng:
        sys.exit(23)

    target_sv = parse_semver(ver)
    if target_sv is None:
        sys.exit(24)
    if not re.match(r"^ccr\.ccs\.tencentyun\.com/jingjie/jingjie-server:v[0-9]+\.[0-9]+\.[0-9]+$", srv) or not srv.endswith(":" + ver):
        sys.exit(25)
    if not re.match(r"^ccr\.ccs\.tencentyun\.com/jingjie/jingjie-engine:v[0-9]+\.[0-9]+\.[0-9]+$", eng) or not eng.endswith(":" + ver):
        sys.exit(26)

    cur_sv = parse_semver(cur_ver_raw)
    if cur_sv is not None and target_sv <= cur_sv:
        sys.exit(27)
    min_compat_raw = (m.get("min_compatible_version") or "").strip()
    if min_compat_raw:
        min_compat_sv = parse_semver(min_compat_raw)
        if min_compat_sv is None:
            sys.exit(28)
        if cur_sv is not None and cur_sv < min_compat_sv:
            sys.exit(28)

    print(ver)
    print(srv)
    print(eng)
else:
    sys.exit(99)
PY
}

detect_current_version() {
  local best="" best_maj=-1 best_min=-1 best_pat=-1
  local cname img img_id cand maj min pat
  local -a cands
  local re_semver='^v([0-9]+)\.([0-9]+)\.([0-9]+)$'
  local re_img_tag=':(v[0-9]+\.[0-9]+\.[0-9]+)(-(amd64|arm64))?(@sha256:[0-9a-f]{64})?$'

  for cname in jingjie-server jingjie-engine; do
    img="$(docker inspect -f '{{.Config.Image}}' "${cname}" 2>/dev/null || true)"
    img_id="$(docker inspect -f '{{.Image}}' "${cname}" 2>/dev/null || true)"
    cands=()
    if [[ "${img}" =~ ${re_img_tag} ]]; then
      cands+=("${BASH_REMATCH[1]}")
    fi
    cands+=(
      "$(docker inspect -f '{{index .Config.Labels "org.opencontainers.image.version"}}' "${cname}" 2>/dev/null || true)"
      "$(docker inspect -f '{{index .Config.Labels "org.jingjie.version"}}' "${cname}" 2>/dev/null || true)"
    )
    if [[ -n "${img_id}" ]]; then
      cands+=(
        "$(docker inspect -f '{{index .Config.Labels "org.opencontainers.image.version"}}' "${img_id}" 2>/dev/null || true)"
        "$(docker inspect -f '{{index .Config.Labels "org.jingjie.version"}}' "${img_id}" 2>/dev/null || true)"
      )
    fi
    for cand in "${cands[@]}"; do
      if [[ "${cand}" =~ ${re_semver} ]]; then
        maj=$((10#${BASH_REMATCH[1]}))
        min=$((10#${BASH_REMATCH[2]}))
        pat=$((10#${BASH_REMATCH[3]}))
        if (( maj > best_maj || (maj == best_maj && min > best_min) || (maj == best_maj && min == best_min && pat > best_pat) )); then
          best="${cand}"
          best_maj="${maj}"
          best_min="${min}"
          best_pat="${pat}"
        fi
      fi
    done
  done
  printf '%s' "${best}"
}

write_status() {
  local state="$1" prog="$2" ver="$3" msg="$4"
  local now
  now="$(date '+%Y-%m-%d %H:%M:%S')"
  safe_run_ops write_status "${state}" "${prog}" "${ver}" "${msg}" "${now}" || true
}

reconcile_tmpfs_vol() {
  local vol_name="$1"
  shift
  if [[ -z "${vol_name}" || "${vol_name}" == *"openips_data"* || "${vol_name}" == *"updater_run"* ]]; then
    return 0
  fi
  if ! docker volume inspect "${vol_name}" >/dev/null 2>&1; then
    return 0
  fi
  local vol_type vol_opts
  vol_type="$(docker volume inspect -f '{{if .Options}}{{index .Options "type"}}{{end}}' "${vol_name}" 2>/dev/null || true)"
  vol_opts="$(docker volume inspect -f '{{if .Options}}{{index .Options "o"}}{{end}}' "${vol_name}" 2>/dev/null || true)"
  if [[ "${vol_type}" != "tmpfs" || ",${vol_opts}," == *",uid=10001,"* || ",${vol_opts}," != *",uid=0,"* || ",${vol_opts}," != *",gid=10001,"* || ",${vol_opts}," != *",mode=0750,"* || ",${vol_opts}," != *",noexec,"* || ",${vol_opts}," != *",nosuid,"* || ",${vol_opts}," != *",nodev,"* ]]; then
    docker rm -f openips-server openips-suricata >/dev/null 2>&1 || true
    docker compose "$@" rm -sf server suricata >/dev/null 2>&1 < /dev/null || true
    docker volume rm "${vol_name}" >/dev/null 2>&1 || true
  fi
}

process_upgrade() {
  local cur_ver parsed rc=0 ver srv eng
  cur_ver="$(detect_current_version)"
  parsed="$(safe_run_ops consume_req "${cur_ver}")" || rc=$?
  if [[ "${rc}" -eq 10 ]]; then
    return 0
  fi
  if [[ "${rc}" -ne 0 ]]; then
    case "${rc}" in
      11|12) write_status "failed" 0 "" "检测到异常或非正规升级请求文件，已安全拦截并清理" ;;
      20|21|22|23) write_status "failed" 0 "" "升级请求官方数字签名校验失败，疑似篡改，已拒绝执行" ;;
      27) write_status "failed" 0 "" "安全策略拒绝降级或重复安装同版本（当前已运行 ${cur_ver}）" ;;
      28) write_status "failed" 0 "" "当前版本 ${cur_ver} 低于目标版本最低兼容要求，拒绝执行升级" ;;
      *) write_status "failed" 0 "" "升级请求未通过镜像白名单安全校验，已拒绝执行" ;;
    esac
    return 0
  fi

  ver="$(printf '%s\n' "${parsed}" | sed -n '1p')"
  srv="$(printf '%s\n' "${parsed}" | sed -n '2p')"
  eng="$(printf '%s\n' "${parsed}" | sed -n '3p')"

  write_status "pulling" 25 "${ver}" "已通过宿主机官方签名与防降级校验，正在从腾讯云 TCR 拉取 ${ver} 镜像..."
  if ! docker pull "${srv}" >/dev/null 2>&1 || ! docker pull "${eng}" >/dev/null 2>&1; then
    write_status "failed" 0 "${ver}" "镜像拉取失败，请检查宿主机公网连通性或手动执行 sudo bash main.sh upgrade"
    return
  fi

  local prev_env=""
  _UPD_PREV_ENV=""
  _UPD_TMP_ENV=""
  if [[ -L "${DEPLOY_DIR}/.env" || ( -e "${DEPLOY_DIR}/.env" && ! -f "${DEPLOY_DIR}/.env" ) ]]; then
    write_status "failed" 0 "${ver}" "检测到异常符号链接或非普通文件 .env，已拒绝执行升级"
    return
  fi
  if [[ -f "${DEPLOY_DIR}/.env" ]]; then
    prev_env="$(mktemp "${DEPLOY_DIR}/.env.bak.XXXXXX")"
    _UPD_PREV_ENV="${prev_env}"
    chmod 600 "${prev_env}"
    cat "${DEPLOY_DIR}/.env" > "${prev_env}"
  fi

  write_status "restarting" 65 "${ver}" "镜像拉取完成，正在平滑重建容器（业务数据与授权证书 100% 保留）..."
  local tmp_env
  tmp_env="$(mktemp "${DEPLOY_DIR}/.env.upg.XXXXXX")"
  _UPD_TMP_ENV="${tmp_env}"
  chmod 600 "${tmp_env}"
  if [[ -f "${DEPLOY_DIR}/.env" ]]; then
    grep -Ev '^(ENGINE_IMAGE|SURICATA_IMAGE|SERVER_IMAGE|PULL_POLICY)=' "${DEPLOY_DIR}/.env" > "${tmp_env}" || true
  fi
  {
    echo "ENGINE_IMAGE=${eng}"
    echo "SURICATA_IMAGE=${eng}"
    echo "SERVER_IMAGE=${srv}"
    echo "PULL_POLICY=missing"
  } >> "${tmp_env}"
  mv -f "${tmp_env}" "${DEPLOY_DIR}/.env"
  _UPD_TMP_ENV=""

  if [[ -L "${DEPLOY_DIR}/docker-compose.yml" || ( -e "${DEPLOY_DIR}/docker-compose.yml" && ! -f "${DEPLOY_DIR}/docker-compose.yml" ) || -L "${DEPLOY_DIR}/.docker-compose.host-mounts.yml" || ( -e "${DEPLOY_DIR}/.docker-compose.host-mounts.yml" && ! -f "${DEPLOY_DIR}/.docker-compose.host-mounts.yml" ) ]]; then
    if [[ -n "${prev_env}" && -f "${prev_env}" && ! -d "${DEPLOY_DIR}/.env" ]]; then
      mv -f "${prev_env}" "${DEPLOY_DIR}/.env"
      _UPD_PREV_ENV=""
    else
      _cleanup_upd_temps
      _UPD_PREV_ENV=""
    fi
    write_status "failed" 0 "${ver}" "检测到异常符号链接或非普通文件编排文件，已拒绝执行升级"
    return
  fi
  local compose_args=(-p "${PROJECT_NAME}" -f "${DEPLOY_DIR}/docker-compose.yml")
  if [[ -f "${DEPLOY_DIR}/.docker-compose.host-mounts.yml" ]]; then
    compose_args+=(-f "${DEPLOY_DIR}/.docker-compose.host-mounts.yml")
  fi

  # 兼容从旧容器名 (openips-server / openips-suricata) 平滑迁移至 jingjie-server / jingjie-engine
  docker rm -f openips-server openips-suricata >/dev/null 2>&1 || true

  # 若临时运行卷（openips_rules_mem / engine_ipc）与新版 compose 权限配置不一致，仅平滑重建对应临时卷（绝不触碰持久化业务卷 openips_data）
  reconcile_tmpfs_vol "${PROJECT_NAME}_openips_rules_mem" "${compose_args[@]}"
  reconcile_tmpfs_vol "${PROJECT_NAME}_engine_ipc" "${compose_args[@]}"

  if ! docker compose "${compose_args[@]}" up -d --no-build >/dev/null 2>&1 < /dev/null; then
    if [[ -n "${prev_env}" && -f "${prev_env}" && ! -d "${DEPLOY_DIR}/.env" ]]; then
      mv -f "${prev_env}" "${DEPLOY_DIR}/.env"
      _UPD_PREV_ENV=""
      docker compose "${compose_args[@]}" up -d --no-build >/dev/null 2>&1 < /dev/null || true
    else
      _cleanup_upd_temps
      _UPD_PREV_ENV=""
    fi
    write_status "rolled_back" 0 "${ver}" "容器启动失败，已自动回滚至上一稳定版本"
    return
  fi

  write_status "verifying" 85 "${ver}" "正在执行 36 秒新版容器健康自检..."
  local ok=0
  for _ in $(seq 1 18); do
    local s1 s2
    s1="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' jingjie-engine 2>/dev/null || echo starting)"
    s2="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' jingjie-server 2>/dev/null || echo starting)"
    if [[ "${s1}" == "healthy" && "${s2}" == "healthy" ]]; then
      ok=1
      break
    fi
    sleep 2
  done

  if [[ "${ok}" == "1" ]]; then
    [[ -n "${prev_env}" ]] && rm -f "${prev_env}" 2>/dev/null || true
    _UPD_PREV_ENV=""
    write_status "succeeded" 100 "${ver}" "已成功平滑升级至 ${ver}，全部容器健康在线"
  else
    if [[ -n "${prev_env}" && -f "${prev_env}" && ! -d "${DEPLOY_DIR}/.env" ]]; then
      mv -f "${prev_env}" "${DEPLOY_DIR}/.env"
      _UPD_PREV_ENV=""
      docker compose "${compose_args[@]}" up -d --no-build >/dev/null 2>&1 < /dev/null || true
    else
      _cleanup_upd_temps
      _UPD_PREV_ENV=""
    fi
    write_status "rolled_back" 0 "${ver}" "新版健康自检超时，已自动回滚至上一稳定版本"
  fi
}

safe_run_ops init_run || true

while true; do
  safe_run_ops heartbeat "$(date +%s)" || true
  process_upgrade || true
  sleep 5
done
UPDATER_EOF
  } > "${tmp_updater}"
  then
    rm -f "${tmp_updater}"
    _ACTIVE_TMP_FILE=""
    red "✗ 写入 /usr/local/bin/jingjie-updater.sh 临时文件失败"
    return 1
  fi
  if [[ -L /usr/local/bin/jingjie-updater.sh || ( -e /usr/local/bin/jingjie-updater.sh && ! -f /usr/local/bin/jingjie-updater.sh ) ]]; then
    rm -f "${tmp_updater}"
    _ACTIVE_TMP_FILE=""
    red "✗ 安全拦截：/usr/local/bin/jingjie-updater.sh 为符号链接或非普通文件，拒绝写入！"
    return 1
  fi
  chmod 700 "${tmp_updater}"
  mv -f "${tmp_updater}" /usr/local/bin/jingjie-updater.sh
  _ACTIVE_TMP_FILE=""

  local protect_home_line="ProtectHome=true"
  case "${DIR}" in
    /root|/root/*|/home|/home/*)
      protect_home_line="# ProtectHome disabled because DEPLOY_DIR resides under /root or /home"
      ;;
  esac
  local tmp_unit
  tmp_unit="$(mktemp /etc/systemd/system/.jingjie-updater.service.XXXXXX)"
  _ACTIVE_TMP_FILE="${tmp_unit}"
  chmod 644 "${tmp_unit}"
  if ! cat > "${tmp_unit}" <<EOF
[Unit]
Description=JingJie Perimeter IDS/IPS Host Safe Auto-Updater
After=docker.service
Requires=docker.service

[Service]
Type=simple
ExecStart=/usr/local/bin/jingjie-updater.sh
Restart=always
RestartSec=5
UMask=0077
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=full
${protect_home_line}
ProtectKernelTunables=true
ProtectKernelModules=true
ProtectControlGroups=true
RestrictSUIDSGID=true
LockPersonality=true

[Install]
WantedBy=multi-user.target
EOF
  then
    rm -f "${tmp_unit}"
    _ACTIVE_TMP_FILE=""
    red "✗ 写入 /etc/systemd/system/jingjie-updater.service 临时文件失败"
    return 1
  fi
  if [[ -L /etc/systemd/system/jingjie-updater.service || ( -e /etc/systemd/system/jingjie-updater.service && ! -f /etc/systemd/system/jingjie-updater.service ) ]]; then
    rm -f "${tmp_unit}"
    _ACTIVE_TMP_FILE=""
    red "✗ 安全拦截：/etc/systemd/system/jingjie-updater.service 为符号链接或非普通文件，拒绝写入！"
    return 1
  fi
  mv -f "${tmp_unit}" /etc/systemd/system/jingjie-updater.service
  _ACTIVE_TMP_FILE=""

  systemctl daemon-reload
  systemctl enable --now jingjie-updater.service >/dev/null 2>&1 || systemctl restart jingjie-updater.service
  green "✓ 宿主机自动更新守护 (jingjie-updater.service) 已启用，控制台可一键点击在线更新！"
}

# ==============================================================================
# 操作 1：启动 / 一键部署
# ==============================================================================
do_deploy() {
  local SPECIFIED_TAR="${1:-}"
  echo "============================================================"
  cyan "  靖界 · 边界入侵检测与防御系统 一键部署与启动"
  cyan "  北京潜月科技有限公司"
  echo "============================================================"
  echo "  系统环境: ${OS_NAME} / ${RAW_ARCH} (目标架构: ${ARCH})"

  echo "[1/6] 检查 Docker 与 Docker Compose 环境..."
  ensure_docker_and_compose
  green "✓ Docker 与 Compose v2 就绪"

  local TARGET_TAR=""
  if [[ -n "${SPECIFIED_TAR}" ]]; then
    if [[ -f "${SPECIFIED_TAR}" ]]; then
      TARGET_TAR="${SPECIFIED_TAR}"
    elif [[ -f "${DIR}/${SPECIFIED_TAR}" ]]; then
      TARGET_TAR="${DIR}/${SPECIFIED_TAR}"
    else
      red "✗ 指定的离线包不存在: ${SPECIFIED_TAR}"
      exit 1
    fi
  else
    TARGET_TAR="$(find_latest_pkg)"
  fi

  local ENGINE_IMG="" SERVER_IMG="" PULL_POL="missing"
  echo "[2/6] 定位部署镜像源 (架构: ${ARCH})..."
  if [[ -n "${TARGET_TAR}" ]]; then
    if [[ -L "${TARGET_TAR}" || ! -f "${TARGET_TAR}" ]]; then
      red "✗ 安全拦截：离线交付包路径为符号链接或非普通文件 (${TARGET_TAR})，拒绝解压！"
      exit 1
    fi
    if [[ "${TARGET_TAR}" != /* && "${TARGET_TAR}" != ./* ]]; then
      TARGET_TAR="./${TARGET_TAR}"
    fi
    local PKG_BASE UNPACK_ROOT UNPACK_DIR
    PKG_BASE="$(basename -- "${TARGET_TAR}" .tar.gz)"
    UNPACK_ROOT="$(mktemp -d "${DIR}/.unpack.XXXXXX")"
    chmod 700 "${UNPACK_ROOT}"
    _ACTIVE_UNPACK_ROOT="${UNPACK_ROOT}"
    echo "  -> 发现离线包: $(basename -- "${TARGET_TAR}")，正在执行防篡改预检与安全解压..."
    if command -v python3 >/dev/null 2>&1; then
      # 单一 O_NOFOLLOW 文件描述符内单趟流式完成成员预检与安全解压（彻底消除 TOCTOU、getmembers() 解压放大 Gzip/PAX 炸弹与稀疏文件炸弹）
      if ! python3 - "${TARGET_TAR}" "${UNPACK_ROOT}" <<'PYEOF'
import gzip, os, posixpath, stat, sys, tarfile

tar_path, unpack_root = sys.argv[1], sys.argv[2]
MAX_MEMBERS = 64
MAX_TOTAL_BYTES = 6 * 1024 * 1024 * 1024  # 6 GiB uncompressed cap against tar/gzip bombs
MAX_STREAM_BYTES = MAX_TOTAL_BYTES + 64 * 1024 * 1024  # 64 MiB header/padding headroom
ALLOWED_TYPES = (tarfile.REGTYPE, tarfile.AREGTYPE, tarfile.DIRTYPE)

class _BoundedStream:
    def __init__(self, stream, limit):
        self._s = stream
        self._limit = limit
        self._total = 0
    def read(self, size=-1):
        rem = self._limit - self._total
        if rem < 0:
            raise ValueError("decompressed stream exceeds safety cap")
        req = min(1048576, rem + 1) if (size is None or size < 0) else min(size, rem + 1)
        chunk = self._s.read(req)
        if chunk:
            self._total += len(chunk)
            if self._total > self._limit:
                raise ValueError("decompressed stream exceeds safety cap")
        return chunk

def ensure_safe_dir(root_fd, rel_parts):
    cur_fd = os.dup(root_fd)
    dflags = os.O_RDONLY | getattr(os, "O_DIRECTORY", 0) | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_CLOEXEC", 0)
    try:
        for part in rel_parts:
            try:
                os.mkdir(part, 0o755, dir_fd=cur_fd)
            except FileExistsError:
                pass
            nxt_fd = os.open(part, dflags, dir_fd=cur_fd)
            os.close(cur_fd)
            cur_fd = nxt_fd
        return cur_fd
    except Exception:
        os.close(cur_fd)
        raise

rflags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_CLOEXEC", 0)
dflags = os.O_RDONLY | getattr(os, "O_DIRECTORY", 0) | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_CLOEXEC", 0)
wflags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_CLOEXEC", 0)
tfd = -1
root_fd = -1
try:
    tfd = os.open(tar_path, rflags)
    root_fd = os.open(unpack_root, dflags)
    st = os.fstat(tfd)
    if not stat.S_ISREG(st.st_mode):
        sys.exit(1)
    with os.fdopen(tfd, "rb") as fobj:
        tfd = -1
        with gzip.GzipFile(fileobj=fobj, mode="rb") as gz:
            bounded_gz = _BoundedStream(gz, MAX_STREAM_BYTES)
            with tarfile.open(fileobj=bounded_gz, mode="r|") as tf:
                member_count = 0
                seen_files = set()
                declared_bytes = 0
                extracted_bytes = 0
                for m in tf:
                    member_count += 1
                    if member_count > MAX_MEMBERS:
                        sys.exit(1)
                    name = m.name
                    if not name or name.startswith("-") or any(ord(c) < 32 or ord(c) == 127 for c in name):
                        sys.exit(1)
                    if name.startswith("/") or name.startswith("\\") or "\\" in name:
                        sys.exit(1)
                    if m.type == tarfile.DIRTYPE and name in (".", "./"):
                        continue
                    raw_parts = [p for p in name.split("/") if p and p != "."]
                    if not raw_parts or any(p == ".." or p.startswith("-") for p in raw_parts):
                        sys.exit(1)
                    norm = posixpath.normpath("/".join(raw_parts))
                    if norm in ("", ".", "..") or norm.startswith("/") or norm.startswith(".."):
                        sys.exit(1)
                    if m.type not in ALLOWED_TYPES or m.islnk() or m.issym():
                        sys.exit(1)
                    if getattr(m, "sparse", None) or any(k.startswith("GNU.sparse") for k in (m.pax_headers or {})):
                        sys.exit(1)
                    if (m.mode & 0o7000) != 0 or m.size < 0:
                        sys.exit(1)
                    declared_bytes += m.size
                    if declared_bytes > MAX_TOTAL_BYTES:
                        sys.exit(1)
                    if m.type == tarfile.DIRTYPE:
                        dfd = ensure_safe_dir(root_fd, raw_parts)
                        os.close(dfd)
                        continue
                    if norm in seen_files:
                        sys.exit(1)
                    seen_files.add(norm)
                    parent_fd = ensure_safe_dir(root_fd, raw_parts[:-1])
                    try:
                        src = tf.extractfile(m)
                        if src is None:
                            sys.exit(1)
                        mode = 0o755 if (m.mode & 0o100) else 0o644
                        ofd = os.open(raw_parts[-1], wflags, mode, dir_fd=parent_fd)
                        try:
                            with src:
                                while True:
                                    chunk = src.read(1024 * 1024)
                                    if not chunk:
                                        break
                                    extracted_bytes += len(chunk)
                                    if extracted_bytes > MAX_TOTAL_BYTES:
                                        sys.exit(1)
                                    view = memoryview(chunk)
                                    off = 0
                                    while off < len(view):
                                        n = os.write(ofd, view[off:])
                                        if n <= 0:
                                            sys.exit(1)
                                        off += n
                            os.fchmod(ofd, mode)
                        finally:
                            os.close(ofd)
                    finally:
                        os.close(parent_fd)
                if member_count == 0:
                    sys.exit(1)
except SystemExit:
    raise
except Exception:
    sys.exit(1)
finally:
    if tfd >= 0:
        os.close(tfd)
    if root_fd >= 0:
        os.close(root_fd)
PYEOF
      then
        red "✗ 拒绝解压：离线包未通过安全完整性、防路径穿越或大小限制预检"
        exit 1
      fi
    else
      # 无 python3 时的纯 Shell Fail-Closed 隔离副本预检与解压（消除共享目录 TOCTOU，兼容 GNU tar 与 BSD tar）
      local max_stream_bytes=6509559808
      local raw_archive_sz
      raw_archive_sz="$(wc -c < "${TARGET_TAR}" | tr -d '[:space:]')"
      if [[ ! "${raw_archive_sz}" =~ ^[0-9]+$ ]] || (( 10#${raw_archive_sz} > max_stream_bytes )); then
        red "✗ 安全拦截：离线交付包体积异常或超出 6 GiB 安全上限，拒绝复制与解压！"
        exit 1
      fi
      local staged_tar="${UNPACK_ROOT}/.archive.tar.gz"
      cp -P -- "${TARGET_TAR}" "${staged_tar}"
      if [[ -L "${staged_tar}" || ! -f "${staged_tar}" ]]; then
        red "✗ 安全拦截：离线交付包在隔离复制阶段被替换为符号链接或非普通文件，拒绝解压！"
        exit 1
      fi
      chmod 600 "${staged_tar}"
      local tar_list tar_paths tar_line entry_type entry_path
      tar_list="$(stream_gunzip_bounded "${staged_tar}" "${max_stream_bytes}" | LC_ALL=C tar --numeric-owner -tvf - 2>/dev/null)" || {
        red "✗ 拒绝解压：离线包无法读取、已损坏或解压流超出安全上限"
        exit 1
      }
      tar_paths="$(stream_gunzip_bounded "${staged_tar}" "${max_stream_bytes}" | LC_ALL=C tar -tf - 2>/dev/null)" || {
        red "✗ 拒绝解压：离线包路径列表无法读取、已损坏或解压流超出安全上限"
        exit 1
      }
      if [[ -z "${tar_list}" || -z "${tar_paths}" ]]; then
        red "✗ 拒绝解压：离线包为空"
        exit 1
      fi
      local list_lines path_lines
      list_lines="$(printf '%s\n' "${tar_list}" | wc -l | tr -d '[:space:]')"
      path_lines="$(printf '%s\n' "${tar_paths}" | wc -l | tr -d '[:space:]')"
      if [[ "${list_lines}" != "${path_lines}" ]]; then
        red "✗ 拒绝解压：离线包包含非法换行文件名条目"
        exit 1
      fi
      if [[ "${list_lines}" -gt 64 ]]; then
        red "✗ 拒绝解压：离线包文件条目数超出安全上限 (${list_lines} > 64)"
        exit 1
      fi
      local max_total_bytes=6442450944
      local total_unpacked_bytes=0
      local entry_size parsed_path list_parsed_paths=""
      local gnu_line_re='^([-d])[rwx-]{9}[.+@]?[[:space:]]+[0-9]+/[0-9]+[[:space:]]+([0-9]+)[[:space:]]+[0-9]{4}-[0-9]{2}-[0-9]{2}[[:space:]]+[0-9]{2}:[0-9]{2}(:[0-9]{2})?[[:space:]]+(.+)$'
      local bsd_line_re='^([-d])[rwx-]{9}[.+@]?[[:space:]]+[0-9]+[[:space:]]+[0-9]+[[:space:]]+[0-9]+[[:space:]]+([0-9]+)[[:space:]]+[A-Z][a-z]{2}[[:space:]]+[0-9]{1,2}[[:space:]]+([0-9]{2}:[0-9]{2}|[0-9]{4})[[:space:]]+(.+)$'
      while IFS= read -r tar_line; do
        [[ -z "${tar_line}" ]] && continue
        entry_type="${tar_line:0:1}"
        if [[ "${entry_type}" == "S" ]]; then
          red "✗ 拒绝解压：离线包包含稀疏文件条目，存在解压膨胀风险"
          exit 1
        fi
        if [[ "${entry_type}" != "-" && "${entry_type}" != "d" ]]; then
          red "✗ 拒绝解压：离线包包含非普通文件/目录条目（疑似符号链接或设备节点）"
          exit 1
        fi
        if [[ "${tar_line:1:9}" == *[sStT]* ]]; then
          red "✗ 拒绝解压：离线包包含异常 SUID/SGID/Sticky 特殊权限位条目"
          exit 1
        fi
        if [[ "${tar_line}" == *" -> "* || "${tar_line}" == *" link to "* ]]; then
          red "✗ 拒绝解压：离线包包含符号链接或硬链接条目"
          exit 1
        fi
        if [[ "${tar_line}" =~ ${gnu_line_re} ]]; then
          entry_size="${BASH_REMATCH[2]}"
          parsed_path="${BASH_REMATCH[4]}"
        elif [[ "${tar_line}" =~ ${bsd_line_re} ]]; then
          entry_size="${BASH_REMATCH[2]}"
          parsed_path="${BASH_REMATCH[4]}"
        else
          red "✗ 拒绝解压：离线包成员列表格式异常或包含非法换行/元数据字段"
          exit 1
        fi
        if [[ ! "${entry_size}" =~ ^[0-9]+$ || ${#entry_size} -gt 15 ]]; then
          red "✗ 拒绝解压：离线包成员体积字段异常 (${entry_size})"
          exit 1
        fi
        if (( 10#${entry_size} > max_total_bytes )); then
          red "✗ 拒绝解压：离线包单文件体积超出 6 GiB 安全上限"
          exit 1
        fi
        total_unpacked_bytes=$((total_unpacked_bytes + 10#${entry_size}))
        if (( total_unpacked_bytes > max_total_bytes )); then
          red "✗ 拒绝解压：离线包累计解压体积超出 6 GiB 安全上限"
          exit 1
        fi
        list_parsed_paths="${list_parsed_paths}${parsed_path}"$'\n'
      done <<< "${tar_list}"
      if [[ "${list_parsed_paths%$'\n'}" != "${tar_paths}" ]]; then
        red "✗ 拒绝解压：离线包成员清单与路径列表不一致（疑似换行或元数据注入）"
        exit 1
      fi
      local seen_tar_files=() seen_p norm_path raw_part
      while IFS= read -r entry_path; do
        if [[ -z "${entry_path}" ]]; then
          red "✗ 拒绝解压：离线包包含空路径条目"
          exit 1
        fi
        if [[ "${entry_path}" == /* || "${entry_path}" == -* || "${entry_path}" == \\* || "${entry_path}" == *"\\"* || "${entry_path}" == ".." || "${entry_path}" == "../"* || "${entry_path}" == *"/.." || "${entry_path}" == *"/../"* || "${entry_path}" == *"/-"* || "${entry_path}" =~ [[:cntrl:]] ]]; then
          red "✗ 拒绝解压：离线包包含非法绝对路径、选项注入或路径穿越条目: ${entry_path}"
          exit 1
        fi
        IFS='/' read -r -a _path_parts <<< "${entry_path}"
        norm_path=""
        for raw_part in "${_path_parts[@]}"; do
          [[ -z "${raw_part}" || "${raw_part}" == "." ]] && continue
          if [[ "${raw_part}" == ".." || "${raw_part}" == -* ]]; then
            red "✗ 拒绝解压：离线包包含非法路径段条目: ${entry_path}"
            exit 1
          fi
          norm_path="${norm_path:+${norm_path}/}${raw_part}"
        done
        if [[ -z "${norm_path}" ]]; then
          continue
        fi
        if [[ "${entry_path}" != */ ]]; then
          for seen_p in "${seen_tar_files[@]:-}"; do
            if [[ -n "${seen_p}" && "${seen_p}" == "${norm_path}" ]]; then
              red "✗ 拒绝解压：离线包包含重复文件路径条目: ${entry_path}"
              exit 1
            fi
          done
          seen_tar_files+=("${norm_path}")
        fi
      done <<< "${tar_paths}"
      ( umask 077; stream_gunzip_bounded "${staged_tar}" "${max_stream_bytes}" | tar --no-same-owner --no-same-permissions -xf - -C "${UNPACK_ROOT}" )
      rm -f "${staged_tar}"
      local bad_extracted
      bad_extracted="$(find "${UNPACK_ROOT}" \( -type l -o -type b -o -type c -o -type p -o -type s -o -perm -4000 -o -perm -2000 -o -perm -1000 -o \( -type f -links +1 \) \) 2>/dev/null || true)"
      if [[ -n "${bad_extracted}" ]]; then
        red "✗ 拒绝解压：解压后检测到非法符号链接、特殊设备节点或特权位文件，已中止部署！"
        exit 1
      fi
    fi
    if [[ -n "${PKG_BASE}" && "${PKG_BASE}" != "." && "${PKG_BASE}" != ".." && "${PKG_BASE}" != *"/"* && -d "${UNPACK_ROOT}/${PKG_BASE}" && ! -L "${UNPACK_ROOT}/${PKG_BASE}" ]]; then
      UNPACK_DIR="${UNPACK_ROOT}/${PKG_BASE}"
    else
      UNPACK_DIR="$(find "${UNPACK_ROOT}" -mindepth 1 -maxdepth 1 -type d | head -n 1 || true)"
      [[ -z "${UNPACK_DIR}" ]] && UNPACK_DIR="${UNPACK_ROOT}"
    fi

    if [[ "${JINGJIE_REQUIRE_PKG_SIG:-1}" != "0" ]]; then
      if [[ -L "${UNPACK_DIR}/SHA256SUMS" || ! -f "${UNPACK_DIR}/SHA256SUMS" || -L "${UNPACK_DIR}/SHA256SUMS.sig" || ! -f "${UNPACK_DIR}/SHA256SUMS.sig" ]]; then
        red "✗ 安全拦截：默认强制校验官方数字签名，但离线包缺少 SHA256SUMS 或 SHA256SUMS.sig（或存在符号链接），已中止部署！（极少数历史无签旧包可显式设置 JINGJIE_REQUIRE_PKG_SIG=0 兼容部署）"
        exit 1
      fi
    fi

    if [[ -L "${UNPACK_DIR}/SHA256SUMS" || ( -e "${UNPACK_DIR}/SHA256SUMS" && ! -f "${UNPACK_DIR}/SHA256SUMS" ) || -L "${UNPACK_DIR}/SHA256SUMS.sig" || ( -e "${UNPACK_DIR}/SHA256SUMS.sig" && ! -f "${UNPACK_DIR}/SHA256SUMS.sig" ) ]]; then
      red "✗ 安全拦截：检测到 SHA256SUMS 或 SHA256SUMS.sig 为符号链接或非普通文件，拒绝部署！"
      exit 1
    fi

    if [[ -f "${UNPACK_DIR}/SHA256SUMS" ]]; then
      echo "[3/6] 校验离线包 SHA-256 完整性..."
      if [[ -L "${UNPACK_DIR}/SHA256SUMS" ]]; then
        red "✗ 拒绝校验：SHA256SUMS 为符号链接"
        exit 1
      fi
      if [[ -f "${UNPACK_DIR}/SHA256SUMS.sig" || -L "${UNPACK_DIR}/SHA256SUMS.sig" ]]; then
        if ! verify_sha256sums_sig "${UNPACK_DIR}/SHA256SUMS" "${UNPACK_DIR}/SHA256SUMS.sig"; then
          red "✗ 离线交付包官方数字签名校验失败 (SHA256SUMS.sig)，疑似被篡改，立即中止部署！"
          exit 1
        fi
        green "✓ 离线交付包官方数字签名校验通过 (SHA256SUMS.sig)"
      else
        amber "⚠ 未检测到 SHA256SUMS.sig（已通过 JINGJIE_REQUIRE_PKG_SIG=0 显式启用历史无签旧包兼容模式，请确认交付包来源可信）"
      fi
      local sums_count=0 sums_has_tgz=0 sums_has_tar=0 sum_line sum_hash sum_fname i
      local images_tgz_expected_sha="" images_tar_expected_sha=""
      local sums_names=() sums_hashes=()
      local sums_line_re='^[0-9a-fA-F]{64} [ *][A-Za-z0-9][A-Za-z0-9._-]*$'
      while IFS= read -r sum_line || [[ -n "${sum_line}" ]]; do
        sum_line="${sum_line%$'\r'}"
        [[ -z "${sum_line}" ]] && continue
        if [[ ! "${sum_line}" =~ ${sums_line_re} ]]; then
          red "✗ 拒绝校验：SHA256SUMS 包含非法格式、绝对路径或路径穿越条目"
          exit 1
        fi
        sum_hash="$(printf '%s' "${sum_line:0:64}" | tr 'A-F' 'a-f')"
        sum_fname="${sum_line:66}"
        if [[ "${sum_fname}" == *".."* ]]; then
          red "✗ 拒绝校验：SHA256SUMS 包含非法路径条目: ${sum_fname}"
          exit 1
        fi
        for ((i = 0; i < ${#sums_names[@]}; i++)); do
          if [[ "${sums_names[$i]}" == "${sum_fname}" ]]; then
            red "✗ 拒绝校验：SHA256SUMS 包含重复文件条目: ${sum_fname}"
            exit 1
          fi
        done
        sums_names+=("${sum_fname}")
        sums_hashes+=("${sum_hash}")
        if [[ -L "${UNPACK_DIR}/${sum_fname}" || ! -f "${UNPACK_DIR}/${sum_fname}" ]]; then
          red "✗ 拒绝校验：解压目标文件不存在、为符号链接或非普通文件: ${sum_fname}"
          exit 1
        fi
        if [[ "${sum_fname}" == "images.tar.gz" ]]; then
          sums_has_tgz=1
          images_tgz_expected_sha="${sum_hash}"
        elif [[ "${sum_fname}" == "images.tar" ]]; then
          sums_has_tar=1
          images_tar_expected_sha="${sum_hash}"
        fi
        sums_count=$((sums_count + 1))
      done < "${UNPACK_DIR}/SHA256SUMS"
      if [[ "${sums_count}" -eq 0 ]]; then
        red "✗ 拒绝校验：SHA256SUMS 为空"
        exit 1
      fi
      if [[ -f "${UNPACK_DIR}/images.tar.gz" && "${sums_has_tgz}" -eq 0 ]]; then
        red "✗ 拒绝校验：SHA256SUMS 未覆盖待加载的离线镜像归档 images.tar.gz（疑似被篡改或替换）"
        exit 1
      elif [[ ! -f "${UNPACK_DIR}/images.tar.gz" && -f "${UNPACK_DIR}/images.tar" && "${sums_has_tar}" -eq 0 ]]; then
        red "✗ 拒绝校验：SHA256SUMS 未覆盖待加载的离线镜像归档 images.tar（疑似被篡改或替换）"
        exit 1
      fi
      if command -v sha256sum >/dev/null 2>&1; then
        (cd "${UNPACK_DIR}" && sha256sum -c SHA256SUMS)
      elif command -v shasum >/dev/null 2>&1; then
        (cd "${UNPACK_DIR}" && shasum -a 256 -c SHA256SUMS)
      else
        red "✗ 宿主机缺少 sha256sum / shasum，无法校验离线包完整性"
        exit 1
      fi
      green "✓ SHA-256 完整性校验通过"
    else
      echo "[3/6] 跳过 SHA-256 校验"
    fi

    echo "[4/6] 导入离线容器镜像..."
    if [[ -L "${UNPACK_DIR}/images.tar.gz" || -L "${UNPACK_DIR}/images.tar" ]]; then
      red "✗ 安全拦截：检测到解压目录中存在符号链接镜像归档，拒绝加载！"
      exit 1
    fi
    local LOAD_OUT=""
    if [[ -f "${UNPACK_DIR}/images.tar.gz" ]]; then
      LOAD_OUT="$(stream_gunzip_bounded "${UNPACK_DIR}/images.tar.gz" 6442450944 "${images_tgz_expected_sha:-}" | docker load | tee /dev/stderr)"
    elif [[ -f "${UNPACK_DIR}/images.tar" ]]; then
      if command -v python3 >/dev/null 2>&1; then
        LOAD_OUT="$(python3 - "${UNPACK_DIR}/images.tar" 6442450944 "${images_tar_expected_sha:-}" <<'PYEOF' | docker load | tee /dev/stderr
import hashlib, hmac, os, stat, sys

src_path = sys.argv[1]
max_bytes = int(sys.argv[2])
expected_sha = sys.argv[3].strip().lower()
rflags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_CLOEXEC", 0)
fd = -1
try:
    fd = os.open(src_path, rflags)
    st = os.fstat(fd)
    if not stat.S_ISREG(st.st_mode):
        sys.stderr.write("✗ 安全拦截：离线镜像归档不是普通文件，拒绝加载！\n")
        sys.exit(2)
    if st.st_size > max_bytes:
        sys.stderr.write(f"✗ 安全拦截：离线镜像归档 images.tar 超出 6 GiB 安全上限（>{max_bytes} 字节），已中止导入！\n")
        sys.exit(3)
    out = sys.stdout.buffer
    total = 0
    chunk_size = 1024 * 1024
    with os.fdopen(fd, "rb") as fobj:
        fd = -1
        if expected_sha:
            h = hashlib.sha256()
            while True:
                blk = fobj.read(chunk_size)
                if not blk:
                    break
                h.update(blk)
            if not hmac.compare_digest(h.hexdigest().lower(), expected_sha):
                sys.stderr.write("✗ 安全拦截：离线镜像归档 images.tar 在加载前校验 SHA-256 失配（疑似被替换篡改），已中止导入！\n")
                sys.exit(5)
            fobj.seek(0)
        while True:
            to_read = min(chunk_size, max_bytes - total + 1)
            buf = fobj.read(to_read)
            if not buf:
                break
            total += len(buf)
            if total > max_bytes:
                sys.stderr.write(f"✗ 安全拦截：离线镜像归档 images.tar 超出 6 GiB 安全上限（>{max_bytes} 字节），已中止导入！\n")
                sys.exit(3)
            out.write(buf)
    out.flush()
except BrokenPipeError:
    sys.exit(4)
except SystemExit:
    raise
except Exception as exc:
    sys.stderr.write(f"✗ 离线镜像归档读取失败：{exc}\n")
    sys.exit(1)
finally:
    if fd >= 0:
        os.close(fd)
PYEOF
)"
      else
        if [[ -n "${images_tar_expected_sha:-}" ]]; then
          local actual_tar_sha=""
          if command -v sha256sum >/dev/null 2>&1; then
            actual_tar_sha="$(sha256sum -- "${UNPACK_DIR}/images.tar" | awk '{print tolower($1)}')"
          elif command -v shasum >/dev/null 2>&1; then
            actual_tar_sha="$(shasum -a 256 -- "${UNPACK_DIR}/images.tar" | awk '{print tolower($1)}')"
          else
            red "✗ 宿主机缺少 sha256sum / shasum，无法复核离线镜像归档 images.tar 摘要！"
            exit 1
          fi
          if [[ -L "${UNPACK_DIR}/images.tar" || ! -f "${UNPACK_DIR}/images.tar" || "${actual_tar_sha}" != "$(printf '%s' "${images_tar_expected_sha}" | tr '[:upper:]' '[:lower:]')" ]]; then
            red "✗ 安全拦截：离线镜像归档 images.tar 在加载前校验 SHA-256 失配（疑似被替换篡改），已中止导入！"
            exit 1
          fi
        fi
        local raw_tar_sz
        raw_tar_sz="$(wc -c < "${UNPACK_DIR}/images.tar" | tr -d '[:space:]')"
        if [[ ! "${raw_tar_sz}" =~ ^[0-9]+$ ]] || (( 10#${raw_tar_sz} > 6442450944 )); then
          red "✗ 安全拦截：离线镜像归档 images.tar 超出 6 GiB 安全上限，已中止导入！"
          exit 1
        fi
        LOAD_OUT="$(docker load -i "${UNPACK_DIR}/images.tar" | tee /dev/stderr)"
      fi
    else
      red "✗ 解压目录中未找到 images.tar.gz 或 images.tar"
      exit 1
    fi
    ENGINE_IMG="$(printf '%s\n' "${LOAD_OUT}" | awk '/Loaded image:.*(jingjie-engine|ips-suricata):/ {print $NF; exit}' || true)"
    SERVER_IMG="$(printf '%s\n' "${LOAD_OUT}" | awk '/Loaded image:.*(jingjie-server|ips-server):/ {print $NF; exit}' || true)"
    if [[ -z "${ENGINE_IMG}" || -z "${SERVER_IMG}" ]] || ! validate_image_ref "${ENGINE_IMG}" || ! validate_image_ref "${SERVER_IMG}"; then
      red "✗ 离线镜像归档未包含合法的靖界引擎与控制台镜像（ENGINE=${ENGINE_IMG:-空}, SERVER=${SERVER_IMG:-空}），已中止部署！"
      exit 1
    fi
    PULL_POL="never"
    _cleanup_unpack_root
    _ACTIVE_UNPACK_ROOT=""
    green "✓ 离线镜像导入完成：${ENGINE_IMG} & ${SERVER_IMG}"
  else
    echo "[3/6] 未检测到本地离线包，优先尝试拉取官方云端最新镜像 (腾讯云 TCR)..."
    local cloud_meta=""
    if command -v curl >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1; then
      cloud_meta="$(fetch_latest_cloud_release 2>/dev/null || true)"
    fi
    if [[ -n "${cloud_meta}" ]]; then
      local c_ver
      c_ver="$(printf '%s\n' "${cloud_meta}" | sed -n '1p')"
      SERVER_IMG="$(printf '%s\n' "${cloud_meta}" | sed -n '2p')"
      ENGINE_IMG="$(printf '%s\n' "${cloud_meta}" | sed -n '3p')"
      echo "[4/6] 正在从腾讯云 TCR 拉取官方镜像 ${c_ver}..."
      docker pull "${SERVER_IMG}"
      docker pull "${ENGINE_IMG}"
      green "✓ 官方镜像拉取完成：${ENGINE_IMG} & ${SERVER_IMG}"
    else
      amber "  -> 无法联网拉取最新清单，尝试检索本地已存在的靖界镜像..."
      ENGINE_IMG="$(docker images --format '{{.Repository}}:{{.Tag}}' | grep -E "^(${TCR_NS}/)?(jingjie-engine|ips-suricata):" | grep -Ev ':<none>$' | head -n 1 || true)"
      SERVER_IMG="$(docker images --format '{{.Repository}}:{{.Tag}}' | grep -E "^(${TCR_NS}/)?(jingjie-server|ips-server):" | grep -Ev ':<none>$' | head -n 1 || true)"
      if [[ -z "${ENGINE_IMG}" || -z "${SERVER_IMG}" ]]; then
        red "✗ 未找到离线包、无法联网拉取 TCR 镜像且本地无现成镜像，请检查网络或放入离线包后重试。"
        exit 1
      fi
      PULL_POL="never"
      green "✓ 使用本地现有镜像：${ENGINE_IMG} & ${SERVER_IMG}"
    fi
  fi

  check_port_available "${HTTP_PORT}" "JINGJIE_PORT=9081"
  check_port_available "${HTTPS_PORT}" "JINGJIE_HTTPS_PORT=9444"
  check_port_available "${DECOY_PORT}" "JINGJIE_DECOY_PORT=9089"
  check_port_available "${TLS_IN_PORT}" "JINGJIE_TLS_INBOUND_PORT=9455"
  check_port_available "${TLS_OUT_PORT}" "JINGJIE_TLS_OUTBOUND_PORT=9456"

  write_env_file "${ENGINE_IMG}" "${SERVER_IMG}" "${PULL_POL}"

  echo "[5/6] 启动靖界检测引擎与安全控制台..."
  build_compose_args
  # 若存在旧版容器名，先平滑移除（绝不触碰数据卷 openips_data），避免端口占用或临时卷挂载冲突
  docker rm -f openips-server openips-suricata >/dev/null 2>&1 || true
  reconcile_runtime_tmpfs_vols
  "${COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" up -d --no-build < /dev/null

  echo "[6/6] 等待容器健康自检就绪 (healthy)..."
  wait_containers_healthy 30 || amber "⚠ 部分容器仍在初始化中，可稍后运行 ./main.sh status 复查"

  # 自动注册宿主机安全更新守护（Linux systemd）
  do_install_updater 1 || true

  local HOST_IP
  HOST_IP="$(hostname -I 2>/dev/null | awk '{print $1}' || true)"
  [[ -z "${HOST_IP}" ]] && HOST_IP="127.0.0.1"
  echo ""
  echo "============================================================"
  green "  ✓ 靖界 · 边界入侵检测与防御系统部署启动完成！"
  echo "============================================================"
  docker ps --filter "name=jingjie-" --format "table {{.Names}}\t{{.Image}}\t{{.Status}}"
  echo ""
  echo "  HTTPS 管理控制台： https://${HOST_IP}:${HTTPS_PORT}"
  echo "  HTTP  备用地址：   http://${HOST_IP}:${HTTP_PORT}"
  echo "  运维菜单命令：     sudo ./main.sh"
  echo "============================================================"
}

# ==============================================================================
# 操作 2：检查状态与健康体检
# ==============================================================================
do_status() {
  ensure_docker_and_compose
  detect_project_name
  echo "============================================================"
  cyan "  靖界 · 系统运行状态与健康体检"
  echo "============================================================"
  echo "  Compose 项目名： ${PROJECT_NAME}"
  echo "  部署目录：       ${DIR}"
  echo "  本机架构：       ${OS_NAME}/${ARCH}"
  echo ""
  echo "【1】容器运行与健康状态："
  docker ps -a --filter "name=jingjie-" --format "table {{.Names}}\t{{.Image}}\t{{.Status}}"
  echo ""
  echo "【2】资源实时占用："
  docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.NetIO}}" jingjie-server jingjie-engine 2>/dev/null || true
  echo ""
  echo "【3】控制台一键更新引擎（jingjie-updater）："
  if docker ps --format '{{.Names}}' 2>/dev/null | grep -qx 'jingjie-updater'; then
    green "  ✓ jingjie-updater 安全侧车运行中（支持控制台直接点击一键更新，跨平台零依赖）"
  elif [[ "${OS_NAME}" == "Linux" ]] && command -v systemctl >/dev/null 2>&1; then
    if systemctl is-active --quiet jingjie-updater.service; then
      green "  ✓ jingjie-updater.service 运行中（支持控制台直接点击一键更新）"
    else
      amber "  ⚠ jingjie-updater 未运行（可执行 ./main.sh upgrade 或主菜单选 6 启用）"
    fi
  else
    amber "  ⚠ jingjie-updater 未运行（执行 ./main.sh upgrade 升级后将自动启用内置更新引擎）"
  fi
  echo ""
  echo "【4】云端最新版本检查："
  if command -v curl >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1; then
    local meta cur_img
    cur_img="$(docker inspect -f '{{.Config.Image}}' jingjie-server 2>/dev/null || echo '未知')"
    echo "  当前运行镜像： ${cur_img}"
    if meta="$(fetch_latest_cloud_release 2>/dev/null)"; then
      local lver lsrv llog
      lver="$(printf '%s\n' "${meta}" | sed -n '1p')"
      lsrv="$(printf '%s\n' "${meta}" | sed -n '2p')"
      llog="$(printf '%s\n' "${meta}" | sed -n '4p')"
      green "  云端最新版本： ${lver} (${lsrv})"
      echo "  更新说明：     ${llog}"
    else
      amber "  ⚠ 暂无法连接云端版本中心（纯内网离线环境属正常现象）"
    fi
  fi
  echo "============================================================"
}

# ==============================================================================
# 操作 3：在线一键更新（支持指定版本或自动最新 + 失败自动回滚）
# ==============================================================================
do_upgrade() {
  local want_ver="${1:-}"
  ensure_docker_and_compose
  echo "============================================================"
  cyan "  靖界 · 在线一键更新到最新版本 (腾讯云 TCR)"
  echo "============================================================"

  local target_ver="" srv_img="" eng_img="" changelog=""
  if [[ -n "${want_ver}" ]]; then
    if [[ ! "${want_ver}" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
      red "✗ 版本号格式无效：${want_ver}（示例：v1.2.0）"
      exit 1
    fi
    target_ver="${want_ver}"
    srv_img="${TCR_NS}/jingjie-server:${target_ver}"
    eng_img="${TCR_NS}/jingjie-engine:${target_ver}"
  else
    echo "[1/4] 正在查询云端官方最新版本清单 (${CLOUD_URL})..."
    local meta
    if ! meta="$(fetch_latest_cloud_release)"; then
      red "✗ 无法获取云端最新版本清单，请检查网络连接或手动指定版本号：sudo ./main.sh upgrade v1.2.0"
      exit 1
    fi
    target_ver="$(printf '%s\n' "${meta}" | sed -n '1p')"
    srv_img="$(printf '%s\n' "${meta}" | sed -n '2p')"
    eng_img="$(printf '%s\n' "${meta}" | sed -n '3p')"
    changelog="$(printf '%s\n' "${meta}" | sed -n '4p')"
  fi

  green "✓ 目标版本：${target_ver}"
  [[ -n "${changelog}" ]] && echo "  更新日志：${changelog}"
  echo "  控制台镜像：${srv_img}"
  echo "  引擎镜像：  ${eng_img}"

  echo "[2/4] 正在从腾讯云 TCR 拉取官方镜像（分层增量下载）..."
  docker pull "${srv_img}"
  docker pull "${eng_img}"
  green "✓ 镜像拉取完成"

  local prev_env=""
  if [[ -L "${DIR}/.env" || ( -e "${DIR}/.env" && ! -f "${DIR}/.env" ) ]]; then
    red "✗ 安全拦截：检测到 ${DIR}/.env 为符号链接或非普通文件，拒绝读取或覆盖"
    exit 1
  fi
  _ACTIVE_UPG_PREV_ENV=""
  _ACTIVE_UPG_TMP_ENV=""
  if [[ -f "${DIR}/.env" ]]; then
    prev_env="$(mktemp "${DIR}/.env.bak.XXXXXX")"
    _ACTIVE_UPG_PREV_ENV="${prev_env}"
    chmod 600 "${prev_env}"
    cat "${DIR}/.env" > "${prev_env}"
  fi

  echo "[3/4] 平滑切换至 ${target_ver}（业务数据卷、自定义端口配置与授权证书 100% 保留）..."
  if [[ -f "${DIR}/.env" ]]; then
    if ! validate_image_ref "${eng_img}" || ! validate_image_ref "${srv_img}"; then
      red "✗ 检测到非法镜像名称：ENGINE_IMAGE=${eng_img}, SERVER_IMAGE=${srv_img}"
      exit 1
    fi
    local tmp_upg_env
    tmp_upg_env="$(mktemp "${DIR}/.env.upg.XXXXXX")"
    _ACTIVE_UPG_TMP_ENV="${tmp_upg_env}"
    chmod 600 "${tmp_upg_env}"
    grep -Ev '^(ENGINE_IMAGE|SURICATA_IMAGE|SERVER_IMAGE|PULL_POLICY)=' "${DIR}/.env" > "${tmp_upg_env}" || true
    {
      echo "ENGINE_IMAGE=${eng_img}"
      echo "SURICATA_IMAGE=${eng_img}"
      echo "SERVER_IMAGE=${srv_img}"
      echo "PULL_POLICY=missing"
    } >> "${tmp_upg_env}"
    mv -f "${tmp_upg_env}" "${DIR}/.env"
    _ACTIVE_UPG_TMP_ENV=""
  else
    write_env_file "${eng_img}" "${srv_img}" "missing"
  fi
  build_compose_args
  docker rm -f openips-server openips-suricata >/dev/null 2>&1 || true
  reconcile_runtime_tmpfs_vols
  if ! "${COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" up -d --no-build < /dev/null; then
    red "✗ 新版容器启动失败，正在自动回滚..."
    if [[ -n "${prev_env}" && -f "${prev_env}" && ! -d "${DIR}/.env" ]]; then
      mv -f "${prev_env}" "${DIR}/.env"
      _ACTIVE_UPG_PREV_ENV=""
      "${COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" up -d --no-build < /dev/null || true
    fi
    _cleanup_upgrade_temps
    exit 1
  fi

  echo "[4/4] 等待新版容器健康自检（最多 36 秒，失败自动回滚）..."
  if wait_containers_healthy 18; then
    [[ -n "${prev_env}" ]] && rm -f "${prev_env}" 2>/dev/null || true
    _ACTIVE_UPG_PREV_ENV=""
    do_install_updater 1 || true
    green "✓ 靖界已成功平滑升级至 ${target_ver}！"
    docker ps --filter "name=jingjie-" --format "table {{.Names}}\t{{.Image}}\t{{.Status}}"
  else
    red "✗ 新版健康自检未通过，正在自动回滚到升级前版本..."
    if [[ -n "${prev_env}" && -f "${prev_env}" && ! -d "${DIR}/.env" ]]; then
      mv -f "${prev_env}" "${DIR}/.env"
      _ACTIVE_UPG_PREV_ENV=""
      "${COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" up -d --no-build < /dev/null || true
    fi
    _cleanup_upgrade_temps
    exit 1
  fi
}

# ==============================================================================
# 操作 4 / 5 / 7：重启、查看日志、卸载
# ==============================================================================
do_restart() {
  ensure_docker_and_compose
  build_compose_args
  cyan "-> 正在重启靖界服务..."
  "${COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" restart < /dev/null
  wait_containers_healthy 20 || true
  green "✓ 重启完成"
  docker ps --filter "name=jingjie-" --format "table {{.Names}}\t{{.Image}}\t{{.Status}}"
}

do_logs() {
  ensure_docker_and_compose
  build_compose_args
  cyan "-> 正在输出实时日志（按 Ctrl+C 退出）..."
  "${COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" logs -f --tail=120
}

do_uninstall() {
  ensure_docker_and_compose
  build_compose_args
  amber "============================================================"
  amber "  ⚠ 即将卸载 靖界 · 边界入侵检测与防御系统"
  amber "============================================================"
  local confirm="n"
  if [[ -t 0 ]]; then
    read -r -p "确认停止并移除靖界容器？[y/N]: " confirm
  else
    confirm="${CONFIRM_UNINSTALL:-n}"
  fi
  if [[ ! "${confirm}" =~ ^[Yy]$ ]]; then
    echo "已取消卸载。"
    return 0
  fi

  if [[ "${OS_NAME}" == "Linux" ]] && command -v systemctl >/dev/null 2>&1; then
    systemctl disable --now jingjie-updater.service >/dev/null 2>&1 || true
    rm -f /etc/systemd/system/jingjie-updater.service /usr/local/bin/jingjie-updater.sh
    systemctl daemon-reload >/dev/null 2>&1 || true
  fi

  local purge_data="n"
  if [[ -t 0 ]]; then
    read -r -p "是否同时删除全部业务数据、告警库与授权证书数据卷 (${PROJECT_NAME}_openips_data)？[y/N]: " purge_data
  fi
  if [[ "${purge_data}" =~ ^[Yy]$ ]]; then
    "${COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" down -v < /dev/null
    green "✓ 已彻底卸载容器及业务数据卷。"
  else
    "${COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" down < /dev/null
    green "✓ 已停止并移除容器（业务数据卷与授权证书已安全保留，后续重新部署可直接继承）。"
  fi
}

# ==============================================================================
# 交互式中文运维主菜单
# ==============================================================================
show_menu() {
  while true; do
    echo ""
    echo "============================================================"
    cyan "  靖界 · 边界入侵检测与防御系统 管理终端 (main.sh)"
    cyan "  北京潜月科技有限公司 · ${OS_NAME}/${ARCH}"
    echo "============================================================"
    echo "  1) 启动 / 一键部署（离线包或腾讯云 TCR 官方镜像）"
    echo "  2) 检查运行状态与健康体检"
    echo "  3) 在线更新到最新版本（失败自动回滚）"
    echo "  4) 重启服务"
    echo "  5) 查看实时运行日志"
    echo "  6) 安装 / 修复控制台一键更新守护（jingjie-updater）"
    echo "  7) 卸载靖界系统"
    echo "  0) 退出"
    echo "============================================================"
    read -r -p "请输入操作编号 [0-7]: " choice
    case "${choice}" in
      1) do_deploy "" ;;
      2) do_status ;;
      3) do_upgrade "" ;;
      4) do_restart ;;
      5) do_logs ;;
      6) ensure_docker_and_compose && do_install_updater 0 ;;
      7) do_uninstall ;;
      0|q|Q) echo "已退出。"; exit 0 ;;
      *) red "无效选项：${choice}，请输入 0-7" ;;
    esac
  done
}

# 命令行入口分发
CMD="${1:-}"
if [[ -z "${CMD}" ]]; then
  if [[ -t 0 ]]; then
    show_menu
  else
    do_deploy ""
  fi
else
  case "${CMD}" in
    1|start|deploy|install)  do_deploy "${2:-}" ;;
    2|status|check)          do_status ;;
    3|upgrade|update)        do_upgrade "${2:-}" ;;
    4|restart)               do_restart ;;
    5|logs)                  do_logs ;;
    6|install-updater)       ensure_docker_and_compose && do_install_updater 0 ;;
    7|uninstall|remove)      do_uninstall ;;
    *.tar.gz)                do_deploy "${CMD}" ;;
    -h|--help|help)
      echo "用法: sudo ./main.sh [start|status|upgrade [vX.Y.Z]|restart|logs|install-updater|uninstall|<offline.tar.gz>]"
      echo "无参数直接运行将进入中文交互运维菜单。"
      ;;
    *)
      red "未知子命令: ${CMD}"
      echo "用法: sudo ./main.sh [start|status|upgrade|restart|logs|install-updater|uninstall]"
      exit 1
      ;;
  esac
fi
