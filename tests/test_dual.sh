#!/bin/bash
export LC_ALL=C
cd /root
echo "===== 1. 语法 ====="
bash -n nodeking-install.sh && echo "SYNTAX OK" || { echo "SYNTAX FAIL"; exit 1; }

echo
echo "===== 2. dual 全协议 config-only ====="
bash nodeking-install.sh --engine dual --all --config-only
echo "[exit=$?]"

echo
echo "===== 3. 双内核各自的校验 ====="
D=$(ls -d /tmp/nodeking-test.* 2>/dev/null | tail -1)
echo "dir=$D"
echo "--- sing-box check ---"
/usr/local/bin/sing-box check -c "$D/sing-box/config.json" && echo "SB CHECK OK"
echo "--- xray -test ---"
/usr/local/bin/xray run -test -config "$D/xray/config.json" && echo "XRAY CHECK OK"

echo
echo "===== 4. 引擎分流是否正确 ====="
echo "--- sing-box 入站 ---"
grep -E '^    "type"' "$D/sing-box/config.json" | tr -d ' '
echo "--- xray 入站 ---"
grep -E '"protocol"' "$D/xray/config.json"

echo
echo "===== 5. REALITY 密钥格式（Xray 生成）====="
/usr/local/bin/xray x25519 | head -3

echo
echo "===== 6. 线上服务未受影响 ====="
systemctl is-active sing-box
md5sum /etc/sing-box/credentials.env