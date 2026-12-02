#!/bin/bash
export LC_ALL=C
CFG=/tmp/nodeking-config.json
echo "=== 入站清单 ==="
grep -E '^    "(type|tag)"' "$CFG" | paste - - | sed 's/  */ /g'
echo
echo "=== 端口 ==="
grep -E 'listen_port' "$CFG" | tr -d ' ' | paste -sd' ' -
echo
echo "=== 校验 ==="
/usr/local/bin/sing-box check -c "$CFG" && echo "CHECK OK"
echo
echo "=== 体积 / 行数 ==="
wc -c "$CFG"; wc -l "$CFG"