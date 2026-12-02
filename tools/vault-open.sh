#!/usr/bin/env bash
# =============================================================================
#  NodeKing Vault —— 解密并展开本地密钥备份
#  用法: bash tools/vault-open.sh ~/nodeking-vault/1.2.3.4-20260101-120000.tar.gz.enc
#        加 --dir 指定解压目录
# =============================================================================
set -euo pipefail

FILE=""; DIR=""
while [ $# -gt 0 ]; do
  case "$1" in
    --dir) DIR="${2:-}"; shift 2 ;;
    -h|--help) echo "用法: $0 <file.tar.gz.enc> [--dir 目录]"; exit 0 ;;
    *) FILE="$1"; shift ;;
  esac
done

[ -n "$FILE" ] || { echo "必须指定加密文件"; exit 1; }
[ -f "$FILE" ] || { echo "文件不存在: $FILE"; exit 1; }
[ -z "$DIR" ] && DIR="$(dirname "$FILE")/$(basename "$FILE" .tar.gz.enc).open"

mkdir -p "$DIR"

printf '解密口令: '
read -r -s PASS
echo

TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

if printf '%s' "$PASS" | openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 \
      -in "$FILE" -out "$TMP" -pass stdin 2>/dev/null; then
  tar -xzf "$TMP" -C "$DIR"
  echo "已解密到: $DIR"
  echo "--- 内容 ---"
  ls -la "$DIR"
  [ -f "$DIR/META.txt" ] && { echo "--- 元信息 ---"; cat "$DIR/META.txt"; }
else
  echo "解密失败：口令错误或文件损坏" >&2
  exit 1
fi
