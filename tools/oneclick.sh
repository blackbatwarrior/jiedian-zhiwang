#!/usr/bin/env bash
# =============================================================================
#  一键 SSH 部署（Linux / macOS）—— 本机一条命令，推到远端装好
#
#  用法:
#     bash tools/oneclick.sh 203.0.113.10
#     bash tools/oneclick.sh root@203.0.113.10 --all
#     bash tools/oneclick.sh root@203.0.113.10:2222 --proto hy2,reality --harden
#     bash tools/oneclick.sh -i ~/.ssh/id_ed25519 root@203.0.113.10 --all
# =============================================================================
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(dirname "$HERE")"
INSTALL="$ROOT/install.sh"
REMOTE="/root/nodeking-install.sh"

[ -f "$INSTALL" ] || { echo "找不到 $INSTALL"; exit 1; }

KEY_OPT=()
if [ "${1:-}" = "-i" ]; then
  KEY_OPT=(-i "$2" -o IdentitiesOnly=yes)
  shift 2
fi

[ $# -ge 1 ] || { echo "用法: $0 [-i 私钥] [user@]host[:port] [install 参数...]"; exit 1; }

TARGET="$1"; shift
ARGS=("$@")
[ ${#ARGS[@]} -eq 0 ] && ARGS=("--all")

USER_PART="root"; HOST_PORT="$TARGET"
if [[ "$TARGET" == *"@"* ]]; then
  USER_PART="${TARGET%%@*}"
  HOST_PORT="${TARGET##*@}"
fi
HOSTNAME_="${HOST_PORT%%:*}"; PORT="22"
[ "$HOST_PORT" != "$HOSTNAME_" ] && PORT="${HOST_PORT##*:}"

SSH_OPTS=(-o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=15)

echo "=== 节点之王 · 一键部署 ==="
echo " 目标 : ${USER_PART}@${HOSTNAME_}:${PORT}"
echo " 参数 : ${ARGS[*]}"
echo

echo "[1/2] 上传 install.sh ..."
scp -P "$PORT" "${SSH_OPTS[@]}" "${KEY_OPT[@]}" "$INSTALL" "${USER_PART}@${HOSTNAME_}:${REMOTE}" >/dev/null

echo "[2/2] 远端执行 ..."
ssh -p "$PORT" "${SSH_OPTS[@]}" "${KEY_OPT[@]}" "${USER_PART}@${HOSTNAME_}" \
  "bash ${REMOTE} ${ARGS[*]}"

echo
echo "=== 完成。上面的节点信息直接复制到客户端即可 ==="
