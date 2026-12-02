#!/bin/bash
export LC_ALL=C
cd /tmp
echo "=== python3 ==="
command -v python3 && python3 -V

echo "=== 端口 443 是否空闲 ==="
ss -lntp | grep ':443\b' || echo "443 free"

echo "=== 下载 Xray（仅解压到 /tmp，不装服务）==="
rm -rf /tmp/xray-bin /tmp/xray.zip
curl -fsSL --max-time 120 -o /tmp/xray.zip \
  https://github.com/XTLS/Xray-core/releases/latest/download/Xray-linux-64.zip \
  && echo "downloaded $(stat -c%s /tmp/xray.zip) bytes" || echo "DOWNLOAD FAILED"

python3 -m zipfile -e /tmp/xray.zip /tmp/xray-bin/ 2>/dev/null && echo "extracted" || echo "extract failed"
chmod +x /tmp/xray-bin/xray 2>/dev/null

echo "=== version ==="
/tmp/xray-bin/xray version 2>&1 | head -3

echo "=== x25519 输出格式 ==="
/tmp/xray-bin/xray x25519 2>&1

echo "=== uuid 输出格式 ==="
/tmp/xray-bin/xray uuid 2>&1

echo "=== 帮助里和密钥相关的子命令 ==="
/tmp/xray-bin/xray help 2>&1 | grep -iE 'x25519|uuid|reality|wg' | head -10