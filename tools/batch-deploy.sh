#!/usr/bin/env bash
# =============================================================================
#  批量部署（Linux / macOS）
#  前置：本机已能免密 SSH 登录目标机（ssh-copy-id）
#
#  servers.txt 每行:  host[:port] [user]
#  例:
#     203.0.113.10
#     203.0.113.11:2222 root
#
#  用法:
#     bash tools/batch-deploy.sh                      默认 --all
#     bash tools/batch-deploy.sh --proto hy2,reality
#     bash tools/batch-deploy.sh --harden --gh-user yourname
# =============================================================================
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(dirname "$HERE")"
LIST="$ROOT/servers.txt"
INSTALL="$ROOT/install.sh"
REMOTE="/root/nodeking-install.sh"

ARGS=("$@")
[ ${#ARGS[@]} -eq 0 ] && ARGS=("--all")

[ -f "$LIST" ] || { echo "缺少 $LIST"; exit 1; }
[ -f "$INSTALL" ] || { echo "缺少 $INSTALL"; exit 1; }

SSH_OPTS=(-o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=15)

total=0; okc=0; failc=0
declare -a FAILED=()

while IFS= read -r line || [ -n "$line" ]; do
  line="${line%%#*}"; line="$(echo "$line" | xargs)"
  [ -z "$line" ] && continue

  target="${line%% *}"
  user="root"
  [ "$line" != "$target" ] && user="$(echo "$line" | awk '{print $2}')"

  host="${target%%:*}"; port="22"
  [ "$target" != "$host" ] && port="${target##*:}"

  total=$((total+1))
  printf '\n\033[1;36m=== [%d] %s:%s (%s) ===\033[0m\n' "$total" "$host" "$port" "$user"

  if scp -P "$port" "${SSH_OPTS[@]}" "$INSTALL" "$user@$host:$REMOTE" >/dev/null 2>&1; then
    if ssh -p "$port" "${SSH_OPTS[@]}" "$user@$host" "bash $REMOTE ${ARGS[*]}" 2>&1 | tee "/tmp/nodeking-$host.log"; then
      okc=$((okc+1))
      echo "  ✓ $host 完成（日志 /tmp/nodeking-$host.log）"
    else
      failc=$((failc+1)); FAILED+=("$host")
      echo "  ✗ $host 执行失败"
    fi
  else
    failc=$((failc+1)); FAILED+=("$host")
    echo "  ✗ $host 上传失败（检查免密登录）"
  fi
done <"$LIST"

echo
echo "════════════════════════════════════"
echo " 总计 $total  成功 $okc  失败 $failc"
[ ${#FAILED[@]} -gt 0 ] && printf ' 失败: %s\n' "${FAILED[*]}"
echo "════════════════════════════════════"
