#!/bin/bash
export LC_ALL=C
cd /root
echo "===== 1. 语法检查 ====="
bash -n nodeking-install.sh && echo "SYNTAX OK" || echo "SYNTAX FAIL"

echo
echo "===== 2. 全协议 config-only（完整输出） ====="
bash nodeking-install.sh --all --config-only
echo "[exit=$?]"

echo
echo "===== 3. 生成的配置文件 ====="
CFG=$(ls -d /tmp/nodeking-test.* 2>/dev/null | tail -1)/config.json
echo "path=$CFG"
[ -f "$CFG" ] && /usr/local/bin/sing-box check -c "$CFG" && echo "SING-BOX CHECK OK"
echo "--- inbounds 摘要 ---"
grep -E '"(type|tag|listen_port)"' "$CFG" 2>/dev/null

echo
echo "===== 4. 线上未受影响 ====="
systemctl is-active sing-box
md5sum /etc/sing-box/credentials.env