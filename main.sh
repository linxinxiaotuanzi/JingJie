#!/usr/bin/env bash
# ==============================================================================
# 靖界 · 边界入侵检测与防御系统 全自动一键部署脚本 (release/main.sh)
# 北京潜月科技有限公司
# 功能：
#   1. 自动检测当前系统架构 (amd64 / arm64)
#   2. 检测 Docker & Docker Compose v2：已安装则直接确保启动，未安装则自动安装
#   3. 自动匹配并解压 release/ 中对应架构的最新离线包 (.tar.gz) 并校验 SHA-256
#   4. 导入离线镜像、自动写入镜像标签至 .env 并通过 docker-compose.yml 启动服务
# 用法：
#   sudo ./main.sh                                 # 自动选择本机架构最新版本
#   sudo ./main.sh jingjie-offline-v1.0.1-amd64.tar.gz  # 指定离线归档包部署
# ==============================================================================
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${DIR}"

SPECIFIED_TAR="${1:-}"
HTTP_PORT="${OPENIPS_PORT:-9080}"
HTTPS_PORT="${OPENIPS_HTTPS_PORT:-9443}"
DECOY_PORT="${OPENIPS_DECOY_PORT:-9088}"
TLS_IN_PORT="${OPENIPS_TLS_INBOUND_PORT:-9445}"
TLS_OUT_PORT="${OPENIPS_TLS_OUTBOUND_PORT:-9446}"
CLOUD_URL="${OPENIPS_CLOUD_URL:-https://openips.fondness.com.cn}"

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
if [[ ! "${CLOUD_URL}" =~ ^https?://[A-Za-z0-9][A-Za-z0-9._:-]+(/[A-Za-z0-9._/-]*)?$ ]] || [[ "${CLOUD_URL}" == *".."* ]]; then
  printf '\033[31m✗ 非法云端地址 OPENIPS_CLOUD_URL=%s\033[0m\n' "${CLOUD_URL}" >&2
  exit 1
fi

red()   { printf '\033[31m%s\033[0m\n' "$*"; }
green() { printf '\033[32m%s\033[0m\n' "$*"; }
amber() { printf '\033[33m%s\033[0m\n' "$*"; }
cyan()  { printf '\033[36m%s\033[0m\n' "$*"; }

echo "============================================================"
cyan "  靖界 · 边界入侵检测与防御系统 全自动一键部署 (main.sh)"
cyan "  北京潜月科技有限公司"
echo "============================================================"

# ------------------------------------------------------------------------------
# 1. 检测操作系统与 CPU 架构
# ------------------------------------------------------------------------------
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
echo "  系统环境: ${OS_NAME} / ${RAW_ARCH} (目标架构: ${ARCH})"

if [[ "${OS_NAME}" == "Linux" && "$(id -u)" -ne 0 ]]; then
  if ! docker info >/dev/null 2>&1; then
    red "✗ 请使用 root 或 sudo 运行本脚本：sudo ./main.sh"
    exit 1
  fi
fi

# ------------------------------------------------------------------------------
# 2. 检测并自动安装 / 启动 Docker 与 Docker Compose v2
# ------------------------------------------------------------------------------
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

  # 优先检测同目录是否存在离线 Docker 安装包（纯内网断网场景）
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
  if [[ -f /etc/os-release ]]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    DISTRO_ID="${ID:-}"
  fi

  case "${DISTRO_ID}" in
    ubuntu|debian)
      apt-get update -y
      apt-get install -y ca-certificates curl gnupg
      apt-get install -y docker.io docker-compose-v2 || apt-get install -y docker.io docker-compose-plugin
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
      red "✗ 暂不支持当前发行版 (${DISTRO_ID}) 的包管理器自动安装，请使用系统官方软件源安装 Docker 20.10+ 与 docker-compose-plugin，或将离线包放入 ${DIR}/docker-offline/ 后重试"
      exit 1
      ;;
  esac

  if ! command -v docker >/dev/null 2>&1; then
    red "✗ Docker 自动安装失败（可能处于纯断网环境），请将离线 Docker RPM/DEB 包放入 ${DIR}/docker-offline/ 或手动安装 Docker 后重试"
    exit 1
  fi
  ensure_docker_running
}

echo "[1/6] 检查 Docker 与 Docker Compose 环境..."
if command -v docker >/dev/null 2>&1; then
  ensure_docker_running
  green "✓ 已检测到现有 Docker 环境：$(docker --version)，跳过安装，直接准备启动镜像"
else
  install_docker_linux
  green "✓ Docker 自动安装完成：$(docker --version)"
fi

if docker compose version >/dev/null 2>&1; then
  COMPOSE_CMD=(docker compose)
else
  amber "  -> 检测到 Docker 缺少 Compose v2 插件，正在尝试补装..."
  if [[ "${OS_NAME}" == "Linux" && "$(id -u)" -eq 0 ]]; then
    if command -v apt-get >/dev/null 2>&1; then
      apt-get update -y && (apt-get install -y docker-compose-plugin || apt-get install -y docker-compose-v2) || true
    elif command -v dnf >/dev/null 2>&1; then
      dnf install -y docker-compose-plugin || true
    elif command -v yum >/dev/null 2>&1; then
      yum install -y docker-compose-plugin || true
    fi
  fi
  if docker compose version >/dev/null 2>&1; then
    COMPOSE_CMD=(docker compose)
  else
    red "✗ 未检测到 Docker Compose v2 插件（docker compose），旧版 docker-compose v1 不支持离线安全编排，请安装 docker-compose-plugin 后重试"
    exit 1
  fi
fi
green "✓ Compose 环境就绪：$(${COMPOSE_CMD[@]} version 2>/dev/null | head -n 1)"

# ------------------------------------------------------------------------------
# 3. 自动查找并解压对应本机架构的离线发布包 (.tar.gz)
# ------------------------------------------------------------------------------
find_latest_pkg() {
  local candidates=()
  local f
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

TARGET_TAR=""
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

UNPACK_DIR=""
SURICATA_IMG=""
SERVER_IMG=""

echo "[2/6] 定位并解压离线交付包 (架构: ${ARCH})..."
if [[ -n "${TARGET_TAR}" ]]; then
  PKG_BASE="$(basename "${TARGET_TAR}" .tar.gz)"
  # 安全预检：解包前严禁绝对路径、.. 目录穿越、控制字符、软/硬链接及设备文件，防止恶意压缩包以 root 提权写盘
  if command -v python3 >/dev/null 2>&1; then
    if ! python3 - "${TARGET_TAR}" <<'PYEOF'
import posixpath, sys, tarfile

tar_path = sys.argv[1]
try:
    with tarfile.open(tar_path, "r:gz") as tf:
        members = tf.getmembers()
        if not members:
            sys.stderr.write("empty archive\n")
            sys.exit(1)
        for m in members:
            name = m.name
            if not name or any(ord(c) < 32 or ord(c) == 127 for c in name):
                sys.stderr.write(f"unsafe control char in member name: {name!r}\n")
                sys.exit(1)
            if name.startswith("/") or name.startswith("\\"):
                sys.stderr.write(f"absolute path rejected: {name}\n")
                sys.exit(1)
            parts = name.replace("\\", "/").split("/")
            if ".." in parts:
                sys.stderr.write(f"path traversal rejected: {name}\n")
                sys.exit(1)
            norm = posixpath.normpath(name.replace("\\", "/"))
            if norm.startswith("..") or norm.startswith("/"):
                sys.stderr.write(f"normalized traversal rejected: {name}\n")
                sys.exit(1)
            if not (m.isreg() or m.isdir()):
                sys.stderr.write(f"non-regular/non-dir entry rejected: {name} (type={m.type!r})\n")
                sys.exit(1)
except Exception as exc:
    sys.stderr.write(f"archive inspection failed: {exc}\n")
    sys.exit(1)
PYEOF
    then
      red "✗ 拒绝解压：离线包未通过安全完整性与防路径穿越预检（禁止绝对路径、..、链接或特殊文件）"
      exit 1
    fi
  else
    TAR_LIST="$(tar -tzf "${TARGET_TAR}")" || {
      red "✗ 离线包损坏或无法读取：${TARGET_TAR}"
      exit 1
    }
    if printf '%s\n' "${TAR_LIST}" | grep -Eq '(^/|(^|/)\.\.(/|$))'; then
      red "✗ 拒绝解压：离线包内包含非法绝对路径或目录穿越 (..)"
      exit 1
    fi
    TAR_VLIST="$(tar -tvzf "${TARGET_TAR}")" || {
      red "✗ 离线包条目清单校验失败：${TARGET_TAR}"
      exit 1
    }
    if printf '%s\n' "${TAR_VLIST}" | grep -Eq '^[^-d]'; then
      red "✗ 拒绝解压：离线包内包含不安全的特殊文件条目（仅允许普通文件与目录）"
      exit 1
    fi
  fi
  UNPACK_ROOT="$(mktemp -d "${DIR}/.unpack.XXXXXX")"
  chmod 700 "${UNPACK_ROOT}"
  trap 'rm -rf "${UNPACK_ROOT}"' EXIT
  echo "  -> 发现离线包: $(basename "${TARGET_TAR}")，正在安全解压..."
  tar --no-same-owner --no-same-permissions -xzf "${TARGET_TAR}" -C "${UNPACK_ROOT}"
  if [[ -d "${UNPACK_ROOT}/${PKG_BASE}" ]]; then
    UNPACK_DIR="${UNPACK_ROOT}/${PKG_BASE}"
  else
    # 兼容归档内顶层目录名与文件名不一致的情况；若无顶层子目录则回退至 UNPACK_ROOT（绝不留空导致读取根路径 /）
    UNPACK_DIR="$(find "${UNPACK_ROOT}" -mindepth 1 -maxdepth 1 -type d | head -n 1 || true)"
    if [[ -z "${UNPACK_DIR}" ]]; then
      UNPACK_DIR="${UNPACK_ROOT}"
    fi
  fi
  if [[ -z "${UNPACK_DIR}" || ! -d "${UNPACK_DIR}" || "${UNPACK_DIR}" != "${UNPACK_ROOT}"* ]]; then
    red "✗ 离线包解压目录异常，已中止部署"
    exit 1
  fi
  green "✓ 解压完成: ${UNPACK_DIR}"

  if [[ -f "${UNPACK_DIR}/SHA256SUMS" ]]; then
    echo "[3/6] 校验离线包 SHA-256 完整性..."
    (
      cd "${UNPACK_DIR}"
      if command -v sha256sum >/dev/null 2>&1; then
        sha256sum -c SHA256SUMS
      else
        shasum -a 256 -c SHA256SUMS
      fi
    )
    green "✓ SHA-256 完整性校验通过"
  else
    echo "[3/6] 跳过 SHA-256 校验（归档未包含 SHA256SUMS）"
  fi

  # 优先从离线包内的 docker-compose.offline.yml（旧包）或单文件 docker-compose.yml（新包）提取精确镜像标签
  if [[ -f "${UNPACK_DIR}/docker-compose.offline.yml" ]]; then
    SURICATA_IMG="$(awk '/image:[[:space:]]*ips-suricata:/ {print $2; exit}' "${UNPACK_DIR}/docker-compose.offline.yml" || true)"
    SERVER_IMG="$(awk '/image:[[:space:]]*ips-server:/ {print $2; exit}' "${UNPACK_DIR}/docker-compose.offline.yml" || true)"
  elif [[ -f "${UNPACK_DIR}/docker-compose.yml" ]]; then
    SURICATA_IMG="$(sed -nE 's/.*(ips-suricata:[A-Za-z0-9._-]+).*/\1/p' "${UNPACK_DIR}/docker-compose.yml" | head -n 1 || true)"
    SERVER_IMG="$(sed -nE 's/.*(ips-server:[A-Za-z0-9._-]+).*/\1/p' "${UNPACK_DIR}/docker-compose.yml" | head -n 1 || true)"
  fi

  echo "[4/6] 导入离线 Docker 容器镜像 (images.tar.gz)，请稍候..."
  LOAD_OUT=""
  if [[ -f "${UNPACK_DIR}/images.tar.gz" ]]; then
    LOAD_OUT="$(gzip -dc "${UNPACK_DIR}/images.tar.gz" | docker load | tee /dev/stderr)"
  elif [[ -f "${UNPACK_DIR}/images.tar" ]]; then
    LOAD_OUT="$(docker load -i "${UNPACK_DIR}/images.tar" | tee /dev/stderr)"
  else
    red "✗ 解压目录中未找到 images.tar.gz 或 images.tar"
    exit 1
  fi

  # 若未从 offline yml 读到标签，则从 docker load 输出兜底解析
  if [[ -z "${SURICATA_IMG}" ]]; then
    SURICATA_IMG="$(printf '%s\n' "${LOAD_OUT}" | awk '/Loaded image:.*ips-suricata:/ {print $NF; exit}' || true)"
  fi
  if [[ -z "${SERVER_IMG}" ]]; then
    SERVER_IMG="$(printf '%s\n' "${LOAD_OUT}" | awk '/Loaded image:.*ips-server:/ {print $NF; exit}' || true)"
  fi
  green "✓ 镜像导入完成：${SURICATA_IMG:-ips-suricata} & ${SERVER_IMG:-ips-server}"

  # 清理临时解压目录，节省磁盘空间
  rm -rf "${UNPACK_ROOT}"
else
  amber "⚠ 当前目录未找到 *-${ARCH}.tar.gz 离线包，将检查本地是否已存在 Docker 镜像..."
  echo "[3/6] 跳过解压与完整性校验"
  echo "[4/6] 检索本地已导入的靖界镜像..."
  SURICATA_IMG="$(docker images --format '{{.Repository}}:{{.Tag}}' 'ips-suricata' | grep -E "(-${ARCH}|latest)$" | head -n 1 || true)"
  SERVER_IMG="$(docker images --format '{{.Repository}}:{{.Tag}}' 'ips-server' | grep -E "(-${ARCH}|latest)$" | head -n 1 || true)"
  if [[ -z "${SURICATA_IMG}" || -z "${SERVER_IMG}" ]]; then
    red "✗ 未找到 *-${ARCH}.tar.gz 离线包，且本地 Docker 也没有 ips-suricata / ips-server 镜像！"
    echo "  请将对应架构的离线包（jingjie-offline-*-${ARCH}.tar.gz）放到 ${DIR}/ 目录后重新运行 sudo ./main.sh"
    exit 1
  fi
  green "✓ 使用本地现有镜像：${SURICATA_IMG} & ${SERVER_IMG}"
fi

# ------------------------------------------------------------------------------
# 4. 端口冲突预检与 .env 写入
# ------------------------------------------------------------------------------
check_port() {
  local port="$1"
  local env_hint="$2"
  if command -v ss >/dev/null 2>&1; then
    if ss -lnt | awk '{print $4}' | grep -Eq "(:|\\.)${port}$"; then
      if docker ps --format '{{.Names}}' | grep -q '^openips-server$'; then
        amber "  ℹ 端口 ${port} 当前由旧版 openips-server 占用（平滑升级将自动接管）"
      else
        red "✗ 端口 ${port} 已被其他进程占用！可通过环境变量改端口，例如：${env_hint} sudo -E ./main.sh"
        exit 1
      fi
    fi
  fi
}
check_port "${HTTP_PORT}" "OPENIPS_PORT=9081"
check_port "${HTTPS_PORT}" "OPENIPS_HTTPS_PORT=9444"
check_port "${DECOY_PORT}" "OPENIPS_DECOY_PORT=9089"
check_port "${TLS_IN_PORT}" "OPENIPS_TLS_INBOUND_PORT=9455"
check_port "${TLS_OUT_PORT}" "OPENIPS_TLS_OUTBOUND_PORT=9456"

if [[ -n "${SURICATA_IMG}" && -n "${SERVER_IMG}" ]]; then
  if [[ ! "${SURICATA_IMG}" =~ ^ips-suricata:[A-Za-z0-9._-]+$ ]] || [[ ! "${SERVER_IMG}" =~ ^ips-server:[A-Za-z0-9._-]+$ ]]; then
    red "✗ 检测到非法镜像标签：SURICATA_IMAGE=${SURICATA_IMG}, SERVER_IMAGE=${SERVER_IMG}"
    exit 1
  fi
  TMP_ENV="$(mktemp "${DIR}/.env.XXXXXX")"
  chmod 600 "${TMP_ENV}"
  cat > "${TMP_ENV}" <<EOF
# 由 main.sh 自动生成，记录当前运行的离线镜像版本与端口配置
SURICATA_IMAGE=${SURICATA_IMG}
SERVER_IMAGE=${SERVER_IMG}
OPENIPS_PORT=${HTTP_PORT}
OPENIPS_HTTPS_PORT=${HTTPS_PORT}
OPENIPS_DECOY_PORT=${DECOY_PORT}
OPENIPS_TLS_INBOUND_PORT=${TLS_IN_PORT}
OPENIPS_TLS_OUTBOUND_PORT=${TLS_OUT_PORT}
OPENIPS_CLOUD_URL=${CLOUD_URL}
EOF
  mv -f "${TMP_ENV}" "${DIR}/.env"
fi

# ------------------------------------------------------------------------------
# 5. 使用 release/docker-compose.yml 启动双容器并等待健康就绪
# ------------------------------------------------------------------------------
if [[ ! -f "${DIR}/docker-compose.yml" ]]; then
  red "✗ 缺失编排文件 ${DIR}/docker-compose.yml"
  exit 1
fi

echo "[5/6] 启动靖界检测引擎与安全控制台..."
# 优先继承存量已运行容器的 Compose 项目名，避免旧版本按目录名部署后升级出现容器重名与数据卷切换
PROJECT_NAME="${OPENIPS_PROJECT_NAME:-}"
if [[ -z "${PROJECT_NAME}" ]]; then
  for cname in openips-server openips-suricata; do
    EXISTING_PROJ="$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' "${cname}" 2>/dev/null || true)"
    if [[ -n "${EXISTING_PROJ}" && "${EXISTING_PROJ}" != "<no value>" ]]; then
      PROJECT_NAME="${EXISTING_PROJ}"
      amber "  ℹ 检测到存量部署项目名 ${PROJECT_NAME}，自动沿用以无缝保留数据卷与已激活授权"
      break
    fi
  done
fi
[[ -z "${PROJECT_NAME}" ]] && PROJECT_NAME="jingjie"
if [[ ! "${PROJECT_NAME}" =~ ^[a-z0-9][a-z0-9_-]{0,62}$ ]]; then
  red "✗ 非法 Compose 项目名 OPENIPS_PROJECT_NAME=${PROJECT_NAME}"
  exit 1
fi

COMPOSE_ARGS=(-p "${PROJECT_NAME}" -f "${DIR}/docker-compose.yml")
# Linux 容器原生直读内核 /sys/class/dmi/id 主板硬件指纹，常规物理机/虚拟机无需任何宿主机目录挂载；
# 仅在无 DMI 主板的特殊环境（且存在 /etc/machine-id）时按需叠加 /host/machine-id 兜底
if [[ "${OS_NAME}" == "Linux" && ! -r /sys/class/dmi/id/product_uuid && ! -r /sys/class/dmi/id/board_serial && ! -r /sys/firmware/devicetree/base/serial-number && -f /etc/machine-id ]]; then
  TMP_OVERRIDE="${DIR}/.docker-compose.host-mounts.yml"
  TMP_OVERRIDE_STAGE="$(mktemp "${DIR}/.docker-compose.host-mounts.XXXXXX")"
  chmod 600 "${TMP_OVERRIDE_STAGE}"
  cat > "${TMP_OVERRIDE_STAGE}" <<'EOF'
services:
  suricata:
    volumes:
      - /etc/machine-id:/host/machine-id:ro
EOF
  mv -f "${TMP_OVERRIDE_STAGE}" "${TMP_OVERRIDE}"
  COMPOSE_ARGS+=(-f "${TMP_OVERRIDE}")
else
  rm -f "${DIR}/.docker-compose.host-mounts.yml"
fi

# 若存量纯内存 tmpfs 卷仍为旧版 uid=10001 权限，先平滑重建该纯内存卷（绝不触碰持久化业务数据卷 openips_data）
MEM_VOL="${PROJECT_NAME}_openips_rules_mem"
MEM_VOL_OPTS="$(docker volume inspect -f '{{index .Options "o"}}' "${MEM_VOL}" 2>/dev/null || true)"
if [[ -n "${MEM_VOL_OPTS}" && "${MEM_VOL_OPTS}" == *"uid=10001"* ]]; then
  amber "  ℹ 检测到旧版纯内存规则卷 (${MEM_VOL})，自动平滑重建以启用只读隔离权限（业务数据卷 openips_data 保持原样）..."
  "${COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" rm -sf server suricata >/dev/null 2>&1 || true
  docker volume rm "${MEM_VOL}" >/dev/null 2>&1 || true
fi

"${COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" up -d --no-build

echo "[6/6] 等待容器自检就绪 (healthy)..."
for _ in $(seq 1 30); do
  s1="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' openips-suricata 2>/dev/null || echo "starting")"
  s2="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' openips-server 2>/dev/null || echo "starting")"
  if [[ "${s1}" == "healthy" && "${s2}" == "healthy" ]]; then
    break
  fi
  sleep 2
done

HOST_IP="$(hostname -I 2>/dev/null | awk '{print $1}' || true)"
[[ -z "${HOST_IP}" ]] && HOST_IP="127.0.0.1"

echo ""
echo "============================================================"
green "  ✓ 靖界 · 边界入侵检测与防御系统部署启动完成！"
echo "============================================================"
docker ps --filter "name=openips-" --format "table {{.Names}}\t{{.Image}}\t{{.Status}}"
echo ""
echo "  HTTPS 管理控制台： https://${HOST_IP}:${HTTPS_PORT}"
echo "  HTTP  备用地址：   http://${HOST_IP}:${HTTP_PORT}"
echo "  AI 反制诱捕端口：  http://${HOST_IP}:${DECOY_PORT}（默认关闭，按需开启）"
echo "  初始三权账号：     首次部署默认账号与口令请参阅离线包内 DEPLOY_README.txt（登录后请立即修改密码并启用 2FA）"
echo ""
amber "  日常运维快捷命令（在 ${DIR} 目录执行）："
echo "    查看状态：docker compose ps"
echo "    重启服务：docker compose restart"
echo "    查看日志：docker compose logs -f"
echo "============================================================"
