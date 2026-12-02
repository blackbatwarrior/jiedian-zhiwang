#!/bin/bash
export LC_ALL=C
echo "=== oneclick.sh 语法 ==="
bash -n /root/oneclick.sh 2>/dev/null && echo "OK" || echo "未上传或语法错"
echo "=== install.sh 语法 ==="
bash -n /root/nodeking-install.sh && echo "OK"
echo "=== 线上服务 ==="
systemctl is-active sing-box
systemctl is-active xray 2>/dev/null || echo "xray 未启用（预期：还没正式部署 dual）"