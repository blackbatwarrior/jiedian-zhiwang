#!/usr/bin/env bash
# =============================================================================
#  NodeKing Vault —— 把服务器上的节点密钥/配置拉回本地，用口令加密保存
#
#  为什么需要：节点凭据只存在服务器上，一旦机器丢失/重装/被回收，
#  所有节点就废了。这个脚本把凭据拉回本地，用 AES-256 加密成一个文件。
#
#  用法:
#    bash tools/vault.sh --host 1.2.3.4
#    bash tools/vault.sh --host 1.2.3.4 --user root --port 22 \
#                        --key ~/.ssh/id_ed25519 --out ~/nodeking-vault \
#                        --with-ssh-key
#
#  解密:
#    bash tools/vault-open.sh ~/nodeking-vault/host-20260101-120000.tar.gz.enc
# =============================================================================
set -euo pipefail

HOST=""; USER="root"; PORT=22; KEYFILE=""; OUT="$HOME/nodeking-vault"
WITH_SSH_KEY=0

usage() {
  sed -n '3,20p' "$0" | sed 's/^# \{0,1\}//'
  exit 0
}

while [ $# -gt 0 ]; do
  case "$1" in
    --host) HOST="${2:-}"; shift 2 ;;
    --user) USER="${2:-}"; shift 2 ;;
    --port) PORT="${2:-}"; shift 2 ;;
    --key)  KEYFILE="${2:-}"; shift 2 ;;
    --out)  OUT="${2:-}"; shift 2 ;;
    --with-ssh-key) WITH_SSH_KEY=1; shift ;;
    -h|--help) usage ;;
    *) echo "未知参数: $1"; exit 1 ;;
  esac
done

[ -n "$HOST" ] || { echo "必须指定 --host"; exit 1; }

SSH_OPTS=(-o StrictHostKeyChecking=accept-new -o ConnectTimeout=15)
[ -n "$KEYFILE" ] && SSH_OPTS+=(-i "$KEYFILE" -o IdentitiesOnly=yes)

# 远端可能存在的文件（v1.1 与 v1.0 两套布局都兼容）
REMOTE_FILES=(
  "/etc/nodeking/credentials.env"
  "/etc/nodeking/nodes.txt"
  "/etc/nodeking/clash.yaml"
  "/etc/nodeking/cert.pem"
  "/etc/nodeking/key.pem"
  "/etc/sing-box/credentials.env"
  "/etc/sing-box/config.json"
  "/usr/local/etc/xray/config.json"
)

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
STAGE="$WORK/stage"
mkdir -p "$STAGE"

echo "[vault] 从 $USER@$HOST 收集文件…"
got=0
for f in "${REMOTE_FILES[@]}"; do
  name="$(echo "$f" | sed 's#/#_#g')"
  if scp -P "$PORT" "${SSH_OPTS[@]}" -q "$USER@$HOST:$f" "$STAGE/$name" 2>/dev/null; then
    printf '  ✓ %s\n' "$f"
    got=$((got+1))
  fi
done

if [ "$got" -eq 0 ]; then
  echo "[vault] 没取到任何文件，检查路径/权限/密钥" >&2
  exit 1
fi

if [ "$WITH_SSH_KEY" = 1 ]; then
  for k in "$HOME/.ssh/id_ed25519" "$HOME/.ssh/id_rsa" "$KEYFILE"; do
    [ -f "$k" ] && { cp "$k" "$STAGE/local_$(basename "$k")"; printf '  ✓ %s\n' "$k"; }
  done
fi

# 元信息
{
  echo "host=$HOST"
  echo "user=$USER"
  echo "collected_at=$(date -Is)"
  echo "files=$got"
} >"$STAGE/META.txt"

mkdir -p "$OUT"
TS="$(date +%Y%m%d-%H%M%S)"
BASE="$OUT/${HOST//[:\/]/_}-$TS"

tar -czf "$WORK/vault.tar.gz" -C "$STAGE" .

printf '[vault] 设置加密口令（解密时要用，丢了就没了）: '
read -r -s PASS
echo
[ -n "$PASS" ] || { echo "口令不能为空"; exit 1; }

printf '%s' "$PASS" | openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -salt \
  -in "$WORK/vault.tar.gz" -out "$BASE.tar.gz.enc" -pass stdin

# 明文立即删除（trap 也会删）
rm -f "$WORK/vault.tar.gz"

chmod 600 "$BASE.tar.gz.enc"
echo
echo "[vault] 已加密保存: $BASE.tar.gz.enc"
echo "        大小: $(wc -c <"$BASE.tar.gz.enc") 字节"
echo "        解密: bash tools/vault-open.sh \"$BASE.tar.gz.enc\""
