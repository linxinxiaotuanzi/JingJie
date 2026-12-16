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

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${DIR}"

HTTP_PORT="${OPENIPS_PORT:-9080}"
HTTPS_PORT="${OPENIPS_HTTPS_PORT:-9443}"
DECOY_PORT="${OPENIPS_DECOY_PORT:-9088}"
TLS_IN_PORT="${OPENIPS_TLS_INBOUND_PORT:-9445}"
TLS_OUT_PORT="${OPENIPS_TLS_OUTBOUND_PORT:-9446}"
CLOUD_URL="${OPENIPS_CLOUD_URL:-https://openips.fondness.com.cn}"
BIND_ADDR="${OPENIPS_BIND_ADDR:-}"
TCR_NS="ccr.ccs.tencentyun.com/jingjie"

validate_port() {
  local name="$1" val="$2"
  if [[ ! "${val}" =~ ^[0-9]{1,5}$ ]] || (( val < 1 || val > 65535 )); then
    printf '\033[31m✗ 非法端口号 %s=%s（必须为 1-65535 整数）\033[0m\n' "${name}" "${val}" >&2
    exit 1
  fi
}
validate_port "OPENIPS_PORT" "${HTTP_PORT}"
validate_port "OPENIPS_HTTPS_PORT" "${HTTPS_PORT}"
validate_port "OPENIPS_DECOY_PORT" "${DECOY_PORT}"
validate_port "OPENIPS_TLS_INBOUND_PORT" "${TLS_IN_PORT}"
validate_port "OPENIPS_TLS_OUTBOUND_PORT" "${TLS_OUT_PORT}"
if [[ -n "${BIND_ADDR}" && ! "${BIND_ADDR}" =~ ^[0-9A-Fa-f.:]{3,45}$ ]]; then
  printf '\033[31m✗ 非法绑定地址 OPENIPS_BIND_ADDR=%s（仅允许 IPv4/IPv6 地址）\033[0m\n' "${BIND_ADDR}" >&2
  exit 1
fi
if [[ ! "${CLOUD_URL}" =~ ^https?://[A-Za-z0-9][A-Za-z0-9._:-]+(/[A-Za-z0-9._/-]*)?$ ]] || [[ "${CLOUD_URL}" == *".."* ]]; then
  printf '\033[31m✗ 非法云端地址 OPENIPS_CLOUD_URL=%s\033[0m\n' "${CLOUD_URL}" >&2
  exit 1
fi
if [[ "${CLOUD_URL}" =~ ^http:// ]] && [[ ! "${CLOUD_URL}" =~ ^http://(127\.0\.0\.1|localhost)(:[0-9]{1,5})?(/.*)?$ ]]; then
  if [[ "${OPENIPS_ALLOW_INSECURE_CLOUD_URL:-0}" != "1" ]]; then
    printf '\033[31m✗ 安全拦截：OPENIPS_CLOUD_URL 禁止使用非加密明文 http://（防止中间人劫持）；请改用 https://，或内网离线环境显式设置 OPENIPS_ALLOW_INSECURE_CLOUD_URL=1\033[0m\n' >&2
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
_ACTIVE_UNPACK_ROOT=""
_cleanup_unpack_root() {
  if [[ -n "${_ACTIVE_UNPACK_ROOT:-}" && -d "${_ACTIVE_UNPACK_ROOT}" ]]; then
    rm -rf "${_ACTIVE_UNPACK_ROOT}"
  fi
}

detect_project_name() {
  PROJECT_NAME="${OPENIPS_PROJECT_NAME:-}"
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
    red "✗ 非法 Compose 项目名 OPENIPS_PROJECT_NAME=${PROJECT_NAME}"
    exit 1
  fi
}

build_compose_args() {
  detect_project_name
  if [[ -L "${DIR}/docker-compose.yml" ]]; then
    red "✗ 安全拦截：检测到 ${DIR}/docker-compose.yml 为符号链接，拒绝加载！"
    exit 1
  fi
  COMPOSE_ARGS=(-p "${PROJECT_NAME}" -f "${DIR}/docker-compose.yml")
  if [[ "${OS_NAME}" == "Linux" && ! -r /sys/class/dmi/id/product_uuid && ! -r /sys/class/dmi/id/board_serial && ! -r /sys/firmware/devicetree/base/serial-number && -f /etc/machine-id ]]; then
    local ov="${DIR}/.docker-compose.host-mounts.yml"
    local stage
    stage="$(mktemp "${DIR}/.docker-compose.host-mounts.XXXXXX")"
    chmod 600 "${stage}"
    cat > "${stage}" <<'EOF'
services:
  suricata:
    volumes:
      - /etc/machine-id:/host/machine-id:ro
EOF
    mv -f "${stage}" "${ov}"
    COMPOSE_ARGS+=(-f "${ov}")
  else
    rm -f "${DIR}/.docker-compose.host-mounts.yml"
  fi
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

install_docker_linux() {
  if [[ "${OS_NAME}" != "Linux" ]]; then
    red "✗ 当前为 ${OS_NAME}，请先手动安装并启动 Docker Desktop 后重新运行 ./main.sh"
    exit 1
  fi
  if [[ "$(id -u)" -ne 0 ]]; then
    red "✗ 自动安装 Docker 需要 root 权限，请执行：sudo ./main.sh"
    exit 1
  fi
  if [[ -d "${DIR}/docker-offline" ]]; then
    amber "  -> 检测到本地离线 Docker 目录 (${DIR}/docker-offline)，尝试离线安装..."
    if compgen -G "${DIR}/docker-offline/*.rpm" >/dev/null 2>&1 && command -v rpm >/dev/null 2>&1; then
      rpm -Uvh --replacepkgs --nodeps "${DIR}"/docker-offline/*.rpm || true
    elif compgen -G "${DIR}/docker-offline/*.deb" >/dev/null 2>&1 && command -v dpkg >/dev/null 2>&1; then
      dpkg -i "${DIR}"/docker-offline/*.deb || true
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
        dnf install -y dnf-plugins-core || true
        dnf config-manager --add-repo https://mirrors.aliyun.com/docker-ce/linux/centos/docker-ce.repo || true
        dnf install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin || dnf install -y docker docker-compose-plugin
      elif command -v yum >/dev/null 2>&1; then
        yum install -y yum-utils || true
        yum-config-manager --add-repo https://mirrors.aliyun.com/docker-ce/linux/centos/docker-ce.repo || true
        yum install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin || yum install -y docker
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
        dnf install -y docker-compose-plugin || true
      elif command -v yum >/dev/null 2>&1; then
        yum install -y docker-compose-plugin || true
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
  if [[ -L "${DIR}/.env" ]]; then
    red "✗ 安全拦截：检测到 ${DIR}/.env 为符号链接，拒绝写入！"
    exit 1
  fi
  if ! validate_image_ref "${eng_img}" || ! validate_image_ref "${srv_img}"; then
    red "✗ 检测到非法镜像名称：ENGINE_IMAGE=${eng_img}, SERVER_IMAGE=${srv_img}"
    exit 1
  fi
  local tmp_env
  tmp_env="$(mktemp "${DIR}/.env.XXXXXX")"
  chmod 600 "${tmp_env}"
  cat > "${tmp_env}" <<EOF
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
  mv -f "${tmp_env}" "${DIR}/.env"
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
  local curl_proto_args=(--proto '=https' --proto-redir '=https')
  if [[ "${url}" =~ ^http:// ]]; then
    curl_proto_args=(--proto '=http,https' --proto-redir '=http,https')
  fi
  raw="$(curl -fsSL "${curl_proto_args[@]}" --connect-timeout 8 --max-time 20 --max-filesize 262144 "${url}")" || return 1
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

data = json.loads(os.fdopen(3, "r", encoding="utf-8").read())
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
log = (m.get("changelog") or "").replace("\n", " | ").strip()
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
  chmod 750 "${tmp_updater}"
  {
    printf '#!/usr/bin/env bash\n'
    printf 'set -euo pipefail\n\n'
    printf 'DEPLOY_DIR=%s\n' "${q_dir}"
    printf 'PROJECT_NAME=%s\n' "${q_proj}"
    printf 'VOL_MOUNT=%s\n\n' "${q_vol}"
    cat <<'UPDATER_EOF'
umask 077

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
  local v=""
  v="$(docker inspect -f '{{index .Config.Labels "org.jingjie.version"}}' jingjie-server 2>/dev/null || true)"
  if [[ ! "${v}" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    local img=""
    img="$(docker inspect -f '{{.Config.Image}}' jingjie-server 2>/dev/null || true)"
    if [[ "${img}" =~ :(v[0-9]+\.[0-9]+\.[0-9]+)$ ]]; then
      v="${BASH_REMATCH[1]}"
    else
      v=""
    fi
  fi
  printf '%s' "${v}"
}

write_status() {
  local state="$1" prog="$2" ver="$3" msg="$4"
  local now
  now="$(date '+%Y-%m-%d %H:%M:%S')"
  safe_run_ops write_status "${state}" "${prog}" "${ver}" "${msg}" "${now}" || true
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
  if [[ -L "${DEPLOY_DIR}/.env" ]]; then
    write_status "failed" 0 "${ver}" "检测到异常符号链接 .env 文件，已拒绝执行升级"
    return
  fi
  if [[ -f "${DEPLOY_DIR}/.env" ]]; then
    prev_env="$(mktemp "${DEPLOY_DIR}/.env.bak.XXXXXX")"
    chmod 600 "${prev_env}"
    cat "${DEPLOY_DIR}/.env" > "${prev_env}"
  fi

  write_status "restarting" 65 "${ver}" "镜像拉取完成，正在平滑重建容器（业务数据与授权证书 100% 保留）..."
  local tmp_env
  tmp_env="$(mktemp "${DEPLOY_DIR}/.env.upg.XXXXXX")"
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

  if [[ -L "${DEPLOY_DIR}/docker-compose.yml" || -L "${DEPLOY_DIR}/.docker-compose.host-mounts.yml" ]]; then
    if [[ -n "${prev_env}" && -f "${prev_env}" ]]; then
      mv -f "${prev_env}" "${DEPLOY_DIR}/.env"
    fi
    write_status "failed" 0 "${ver}" "检测到异常符号链接编排文件，已拒绝执行升级"
    return
  fi
  local compose_args=(-p "${PROJECT_NAME}" -f "${DEPLOY_DIR}/docker-compose.yml")
  if [[ -f "${DEPLOY_DIR}/.docker-compose.host-mounts.yml" ]]; then
    compose_args+=(-f "${DEPLOY_DIR}/.docker-compose.host-mounts.yml")
  fi

  # 兼容从旧容器名 (openips-server / openips-suricata) 平滑迁移至 jingjie-server / jingjie-engine
  docker rm -f openips-server openips-suricata >/dev/null 2>&1 || true

  # 若纯内存临时规则卷与新版 compose 配置不一致，仅平滑重建该临时卷（绝不触碰持久化业务卷 openips_data）
  local mem_vol="${PROJECT_NAME}_openips_rules_mem"
  local mem_vol_opts
  mem_vol_opts="$(docker volume inspect -f '{{index .Options "o"}}' "${mem_vol}" 2>/dev/null || true)"
  if [[ -n "${mem_vol_opts}" && "${mem_vol_opts}" == *"uid=10001"* ]]; then
    docker compose "${compose_args[@]}" rm -sf server suricata >/dev/null 2>&1 < /dev/null || true
    docker volume rm "${mem_vol}" >/dev/null 2>&1 || true
  fi

  if ! docker compose "${compose_args[@]}" up -d --no-build >/dev/null 2>&1 < /dev/null; then
    if [[ -n "${prev_env}" && -f "${prev_env}" ]]; then
      mv -f "${prev_env}" "${DEPLOY_DIR}/.env"
      docker compose "${compose_args[@]}" up -d --no-build >/dev/null 2>&1 < /dev/null || true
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
    write_status "succeeded" 100 "${ver}" "已成功平滑升级至 ${ver}，全部容器健康在线"
  else
    if [[ -n "${prev_env}" && -f "${prev_env}" ]]; then
      mv -f "${prev_env}" "${DEPLOY_DIR}/.env"
      docker compose "${compose_args[@]}" up -d --no-build >/dev/null 2>&1 < /dev/null || true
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
  mv -f "${tmp_updater}" /usr/local/bin/jingjie-updater.sh

  local protect_home_line="ProtectHome=true"
  case "${DIR}" in
    /root|/root/*|/home|/home/*)
      protect_home_line="# ProtectHome disabled because DEPLOY_DIR resides under /root or /home"
      ;;
  esac
  local tmp_unit
  tmp_unit="$(mktemp /etc/systemd/system/.jingjie-updater.service.XXXXXX)"
  chmod 644 "${tmp_unit}"
  cat > "${tmp_unit}" <<EOF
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
  mv -f "${tmp_unit}" /etc/systemd/system/jingjie-updater.service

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
    if [[ "${TARGET_TAR}" != /* && "${TARGET_TAR}" != ./* ]]; then
      TARGET_TAR="./${TARGET_TAR}"
    fi
    local PKG_BASE UNPACK_ROOT UNPACK_DIR
    PKG_BASE="$(basename -- "${TARGET_TAR}" .tar.gz)"
    if command -v python3 >/dev/null 2>&1; then
      if ! python3 - "${TARGET_TAR}" <<'PYEOF'
import posixpath, sys, tarfile
tar_path = sys.argv[1]
MAX_MEMBERS = 64
MAX_TOTAL_BYTES = 6 * 1024 * 1024 * 1024  # 6 GiB uncompressed cap against tar bombs
try:
    with tarfile.open(tar_path, "r:gz") as tf:
        members = tf.getmembers()
        if not members or len(members) > MAX_MEMBERS:
            sys.exit(1)
        total_bytes = 0
        for m in members:
            name = m.name
            if not name or name.startswith("-") or any(ord(c) < 32 or ord(c) == 127 for c in name):
                sys.exit(1)
            if name.startswith("/") or name.startswith("\\") or ".." in name.replace("\\", "/").split("/"):
                sys.exit(1)
            norm = posixpath.normpath(name.replace("\\", "/"))
            if norm.startswith("..") or norm.startswith("/") or m.islnk() or m.issym() or not (m.isreg() or m.isdir()):
                sys.exit(1)
            if (m.mode & 0o6000) != 0 or m.size < 0:
                sys.exit(1)
            total_bytes += m.size
            if total_bytes > MAX_TOTAL_BYTES:
                sys.exit(1)
except Exception:
    sys.exit(1)
PYEOF
      then
        red "✗ 拒绝解压：离线包未通过安全完整性与防路径穿越预检"
        exit 1
      fi
    else
      # 无 python3 时的纯 Shell Fail-Closed 防路径穿越与防符号链接预检（兼容 GNU tar 与 BSD tar）
      local tar_list tar_paths tar_line entry_type entry_path
      tar_list="$(tar -tvzf "${TARGET_TAR}" 2>/dev/null)" || {
        red "✗ 拒绝解压：离线包无法读取或已损坏"
        exit 1
      }
      tar_paths="$(tar -tzf "${TARGET_TAR}" 2>/dev/null)" || {
        red "✗ 拒绝解压：离线包路径列表无法读取或已损坏"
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
      while IFS= read -r tar_line; do
        [[ -z "${tar_line}" ]] && continue
        entry_type="${tar_line:0:1}"
        if [[ "${entry_type}" != "-" && "${entry_type}" != "d" ]]; then
          red "✗ 拒绝解压：离线包包含非普通文件/目录条目（疑似符号链接或设备节点）"
          exit 1
        fi
        if [[ "${tar_line:1:9}" == *[sS]* ]]; then
          red "✗ 拒绝解压：离线包包含异常 SUID/SGID 特殊权限位条目"
          exit 1
        fi
        if [[ "${tar_line}" == *" -> "* || "${tar_line}" == *" link to "* ]]; then
          red "✗ 拒绝解压：离线包包含符号链接或硬链接条目"
          exit 1
        fi
      done <<< "${tar_list}"
      while IFS= read -r entry_path; do
        [[ -z "${entry_path}" ]] && continue
        if [[ "${entry_path}" == /* || "${entry_path}" == -* || "${entry_path}" == \\* || "${entry_path}" == *"\\"* || "${entry_path}" == ".." || "${entry_path}" == "../"* || "${entry_path}" == *"/.." || "${entry_path}" == *"/../"* || "${entry_path}" =~ [[:cntrl:]] ]]; then
          red "✗ 拒绝解压：离线包包含非法绝对路径或路径穿越条目: ${entry_path}"
          exit 1
        fi
      done <<< "${tar_paths}"
    fi
    UNPACK_ROOT="$(mktemp -d "${DIR}/.unpack.XXXXXX")"
    chmod 700 "${UNPACK_ROOT}"
    _ACTIVE_UNPACK_ROOT="${UNPACK_ROOT}"
    trap '_cleanup_unpack_root' EXIT
    echo "  -> 发现离线包: $(basename "${TARGET_TAR}")，正在安全解压..."
    tar --no-same-owner --no-same-permissions -xzf "${TARGET_TAR}" -C "${UNPACK_ROOT}"
    if [[ -d "${UNPACK_ROOT}/${PKG_BASE}" ]]; then
      UNPACK_DIR="${UNPACK_ROOT}/${PKG_BASE}"
    else
      UNPACK_DIR="$(find "${UNPACK_ROOT}" -mindepth 1 -maxdepth 1 -type d | head -n 1 || true)"
      [[ -z "${UNPACK_DIR}" ]] && UNPACK_DIR="${UNPACK_ROOT}"
    fi

    if [[ "${JINGJIE_REQUIRE_PKG_SIG:-0}" == "1" ]]; then
      if [[ ! -f "${UNPACK_DIR}/SHA256SUMS" || ! -f "${UNPACK_DIR}/SHA256SUMS.sig" ]]; then
        red "✗ 已开启强制验签 (JINGJIE_REQUIRE_PKG_SIG=1)，但离线包缺少 SHA256SUMS 或 SHA256SUMS.sig，中止部署！"
        exit 1
      fi
    fi

    if [[ -f "${UNPACK_DIR}/SHA256SUMS" ]]; then
      echo "[3/6] 校验离线包 SHA-256 完整性..."
      if [[ -L "${UNPACK_DIR}/SHA256SUMS" ]]; then
        red "✗ 拒绝校验：SHA256SUMS 为符号链接"
        exit 1
      fi
      if [[ -f "${UNPACK_DIR}/SHA256SUMS.sig" || -L "${UNPACK_DIR}/SHA256SUMS.sig" ]]; then
        if [[ -L "${UNPACK_DIR}/SHA256SUMS.sig" ]]; then
          red "✗ 拒绝校验：SHA256SUMS.sig 为符号链接"
          exit 1
        fi
        local sig_ok=0
        if command -v python3 >/dev/null 2>&1; then
          if python3 - "${UNPACK_DIR}/SHA256SUMS" "${UNPACK_DIR}/SHA256SUMS.sig" <<'PYEOF'
import base64, hashlib, sys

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

with open(sys.argv[1], "rb") as f:
    sums_raw = f.read()
with open(sys.argv[2], "r", encoding="utf-8") as f:
    sig_b64 = f.read().strip()
try:
    sig_raw = base64.b64decode(sig_b64, validate=True)
except Exception:
    sys.exit(2)
msg = b"JINGJIE-SHA256SUMS-SIG-V1|" + sums_raw
sys.exit(0 if any(_verify_vendor_sig(pub, msg, sig_raw) for pub in PUBS) else 3)
PYEOF
          then
            sig_ok=1
          fi
        elif command -v openssl >/dev/null 2>&1; then
          local sig_tmpd
          sig_tmpd="$(mktemp -d "${UNPACK_ROOT}/.sig.XXXXXX")"
          chmod 700 "${sig_tmpd}"
          printf 'JINGJIE-SHA256SUMS-SIG-V1|' > "${sig_tmpd}/msg.bin"
          cat "${UNPACK_DIR}/SHA256SUMS" >> "${sig_tmpd}/msg.bin"
          if tr -d ' \t\r\n' < "${UNPACK_DIR}/SHA256SUMS.sig" | openssl base64 -d -A > "${sig_tmpd}/sig.bin" 2>/dev/null; then
            local spki
            for spki in \
              "MCowBQYDK2VwAyEAQ3PNmeoCQJq7GmHofe2Z+LuLiJsPW7XblgoINVHUm1w=" \
              "MCowBQYDK2VwAyEAoSY0tJLGIKJmh8Z/2kcp/CE9JDbLa4BuIs13bMSdLgo="; do
              printf '-----BEGIN PUBLIC KEY-----\n%s\n-----END PUBLIC KEY-----\n' "${spki}" > "${sig_tmpd}/pub.pem"
              if openssl pkeyutl -verify -pubin -inkey "${sig_tmpd}/pub.pem" -rawin -in "${sig_tmpd}/msg.bin" -sigfile "${sig_tmpd}/sig.bin" >/dev/null 2>&1; then
                sig_ok=1
                break
              fi
            done
          fi
          rm -rf "${sig_tmpd}"
        else
          red "✗ 宿主机缺少 python3 与 openssl，无法校验官方数字签名"
          exit 1
        fi
        if [[ "${sig_ok}" -ne 1 ]]; then
          red "✗ 离线交付包官方数字签名校验失败 (SHA256SUMS.sig)，疑似被篡改，立即中止部署！"
          exit 1
        fi
        green "✓ 离线交付包官方数字签名校验通过 (SHA256SUMS.sig)"
      else
        amber "⚠ 未检测到 SHA256SUMS.sig（旧版离线包兼容模式；如需强制要求官方签名请设置 JINGJIE_REQUIRE_PKG_SIG=1）"
      fi
      local sums_count=0 sums_has_tgz=0 sums_has_tar=0 sum_line sum_fname
      local sums_line_re='^[0-9a-fA-F]{64} [ *][A-Za-z0-9][A-Za-z0-9._-]*$'
      while IFS= read -r sum_line || [[ -n "${sum_line}" ]]; do
        [[ -z "${sum_line}" ]] && continue
        if [[ ! "${sum_line}" =~ ${sums_line_re} ]]; then
          red "✗ 拒绝校验：SHA256SUMS 包含非法格式、绝对路径或路径穿越条目"
          exit 1
        fi
        sum_fname="${sum_line:66}"
        if [[ "${sum_fname}" == *".."* ]]; then
          red "✗ 拒绝校验：SHA256SUMS 包含非法路径条目: ${sum_fname}"
          exit 1
        fi
        if [[ -L "${UNPACK_DIR}/${sum_fname}" ]]; then
          red "✗ 拒绝校验：解压目标文件为符号链接: ${sum_fname}"
          exit 1
        fi
        if [[ "${sum_fname}" == "images.tar.gz" ]]; then
          sums_has_tgz=1
        elif [[ "${sum_fname}" == "images.tar" ]]; then
          sums_has_tar=1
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
      LOAD_OUT="$(gzip -dc "${UNPACK_DIR}/images.tar.gz" | docker load | tee /dev/stderr)"
    elif [[ -f "${UNPACK_DIR}/images.tar" ]]; then
      LOAD_OUT="$(docker load -i "${UNPACK_DIR}/images.tar" | tee /dev/stderr)"
    else
      red "✗ 解压目录中未找到 images.tar.gz 或 images.tar"
      exit 1
    fi
    ENGINE_IMG="$(printf '%s\n' "${LOAD_OUT}" | awk '/Loaded image:.*(jingjie-engine|ips-suricata):/ {print $NF; exit}' || true)"
    SERVER_IMG="$(printf '%s\n' "${LOAD_OUT}" | awk '/Loaded image:.*(jingjie-server|ips-server):/ {print $NF; exit}' || true)"
    PULL_POL="never"
    _cleanup_unpack_root
    _ACTIVE_UNPACK_ROOT=""
    trap - EXIT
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
      ENGINE_IMG="$(docker images --format '{{.Repository}}:{{.Tag}}' | grep -E "^(${TCR_NS}/)?(jingjie-engine|ips-suricata):" | head -n 1 || true)"
      SERVER_IMG="$(docker images --format '{{.Repository}}:{{.Tag}}' | grep -E "^(${TCR_NS}/)?(jingjie-server|ips-server):" | head -n 1 || true)"
      if [[ -z "${ENGINE_IMG}" || -z "${SERVER_IMG}" ]]; then
        red "✗ 未找到离线包、无法联网拉取 TCR 镜像且本地无现成镜像，请检查网络或放入离线包后重试。"
        exit 1
      fi
      PULL_POL="never"
      green "✓ 使用本地现有镜像：${ENGINE_IMG} & ${SERVER_IMG}"
    fi
  fi

  check_port_available "${HTTP_PORT}" "OPENIPS_PORT=9081"
  check_port_available "${HTTPS_PORT}" "OPENIPS_HTTPS_PORT=9444"
  check_port_available "${DECOY_PORT}" "OPENIPS_DECOY_PORT=9089"
  check_port_available "${TLS_IN_PORT}" "OPENIPS_TLS_INBOUND_PORT=9455"
  check_port_available "${TLS_OUT_PORT}" "OPENIPS_TLS_OUTBOUND_PORT=9456"

  write_env_file "${ENGINE_IMG}" "${SERVER_IMG}" "${PULL_POL}"

  echo "[5/6] 启动靖界检测引擎与安全控制台..."
  build_compose_args
  local MEM_VOL="${PROJECT_NAME}_openips_rules_mem"
  local MEM_VOL_OPTS
  MEM_VOL_OPTS="$(docker volume inspect -f '{{index .Options "o"}}' "${MEM_VOL}" 2>/dev/null || true)"
  if [[ -n "${MEM_VOL_OPTS}" && "${MEM_VOL_OPTS}" == *"uid=10001"* ]]; then
    "${COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" rm -sf server suricata >/dev/null 2>&1 < /dev/null || true
    docker volume rm "${MEM_VOL}" >/dev/null 2>&1 || true
  fi
  # 若存在旧版容器名，先平滑移除（绝不触碰数据卷 openips_data），避免端口占用
  docker rm -f openips-server openips-suricata >/dev/null 2>&1 || true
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
  if [[ -L "${DIR}/.env" ]]; then
    red "✗ 安全拦截：检测到 ${DIR}/.env 为符号链接，拒绝读取或覆盖"
    exit 1
  fi
  if [[ -f "${DIR}/.env" ]]; then
    prev_env="$(mktemp "${DIR}/.env.bak.XXXXXX")"
    chmod 600 "${prev_env}"
    cat "${DIR}/.env" > "${prev_env}"
  fi

  echo "[3/4] 平滑切换至 ${target_ver}（业务数据卷、自定义端口配置与授权证书 100% 保留）..."
  if [[ -f "${DIR}/.env" ]]; then
    if ! validate_image_ref "${eng_img}" || ! validate_image_ref "${srv_img}"; then
      [[ -n "${prev_env}" ]] && rm -f "${prev_env}" 2>/dev/null || true
      red "✗ 检测到非法镜像名称：ENGINE_IMAGE=${eng_img}, SERVER_IMAGE=${srv_img}"
      exit 1
    fi
    local tmp_upg_env
    tmp_upg_env="$(mktemp "${DIR}/.env.upg.XXXXXX")"
    chmod 600 "${tmp_upg_env}"
    grep -Ev '^(ENGINE_IMAGE|SURICATA_IMAGE|SERVER_IMAGE|PULL_POLICY)=' "${DIR}/.env" > "${tmp_upg_env}" || true
    {
      echo "ENGINE_IMAGE=${eng_img}"
      echo "SURICATA_IMAGE=${eng_img}"
      echo "SERVER_IMAGE=${srv_img}"
      echo "PULL_POLICY=missing"
    } >> "${tmp_upg_env}"
    mv -f "${tmp_upg_env}" "${DIR}/.env"
  else
    write_env_file "${eng_img}" "${srv_img}" "missing"
  fi
  build_compose_args
  local MEM_VOL="${PROJECT_NAME}_openips_rules_mem"
  local MEM_VOL_OPTS
  MEM_VOL_OPTS="$(docker volume inspect -f '{{index .Options "o"}}' "${MEM_VOL}" 2>/dev/null || true)"
  if [[ -n "${MEM_VOL_OPTS}" && "${MEM_VOL_OPTS}" == *"uid=10001"* ]]; then
    "${COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" rm -sf server suricata >/dev/null 2>&1 < /dev/null || true
    docker volume rm "${MEM_VOL}" >/dev/null 2>&1 || true
  fi
  docker rm -f openips-server openips-suricata >/dev/null 2>&1 || true
  if ! "${COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" up -d --no-build < /dev/null; then
    red "✗ 新版容器启动失败，正在自动回滚..."
    if [[ -n "${prev_env}" && -f "${prev_env}" ]]; then
      mv -f "${prev_env}" "${DIR}/.env"
      "${COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" up -d --no-build < /dev/null || true
    fi
    exit 1
  fi

  echo "[4/4] 等待新版容器健康自检（最多 36 秒，失败自动回滚）..."
  if wait_containers_healthy 18; then
    rm -f "${prev_env}" 2>/dev/null || true
    do_install_updater 1 || true
    green "✓ 靖界已成功平滑升级至 ${target_ver}！"
    docker ps --filter "name=jingjie-" --format "table {{.Names}}\t{{.Image}}\t{{.Status}}"
  else
    red "✗ 新版健康自检未通过，正在自动回滚到升级前版本..."
    if [[ -n "${prev_env}" && -f "${prev_env}" ]]; then
      mv -f "${prev_env}" "${DIR}/.env"
      "${COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" up -d --no-build < /dev/null || true
    fi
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
  "${COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" restart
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
    "${COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" down -v
    green "✓ 已彻底卸载容器及业务数据卷。"
  else
    "${COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" down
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
