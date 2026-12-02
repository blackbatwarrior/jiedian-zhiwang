#!/bin/bash
export LC_ALL=C
cd /root
python3 -c "pass" 2>/dev/null
echo "=== upload 检查 ==="
ls -l nodeking-install.sh

echo
echo "=== 两个脚本语法检查 ==="
bash -n nodeking-install.sh && echo "install.sh OK"
bash -n /root/batch-deploy.sh 2>/dev/null && echo "batch-deploy.sh OK" || echo "batch-deploy.sh 未上传(跳过)"

echo
echo "=== 参数边界测试 ==="
echo "--- 未知参数 ---"
bash nodeking-install.sh --bogus 2>&1 | head -2
echo "--- 未知协议 ---"
bash nodeking-install.sh --proto foo 2>&1 | head -2
echo "--- 单协议 config-only ---"
bash nodeking-install.sh --proto reality --config-only 2>&1 | grep -E '校验|生成配置|错误|失败' | head -5
echo "[exit=$?]"

echo
echo "=== 线上服务仍正常 ==="
systemctl is-active sing-box
md5sum /etc/sing-box/credentials.env