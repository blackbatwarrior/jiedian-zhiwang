# 排障 FAQ

## 部署阶段

### `sing-box: command not found`

```bash
# 手动装
curl -fsSL https://sing-box.app/deb-install.sh | bash
# 或直接下二进制
curl -L -o /tmp/sb.tgz https://github.com/SagerNet/sing-box/releases/latest/download/sing-box-1.11.0-linux-amd64.tar.gz
```

国内服务器 GitHub 可能很慢，用 `--sb-version` 指定版本，或先挂代理。

### `配置校验失败`

脚本会把非法配置直接拒绝。看 `sing-box check -c /etc/sing-box/config.json` 的具体报错：

- `unknown field` → 版本太新/太旧，字段变了
- `duplicate listen port` → 两个协议抢同一个端口，用 `--port` 改
- `certificate not found` → 证书没生成，重跑脚本

### `服务启动失败`

```bash
journalctl -u sing-box -n 50 --no-pager
```

常见：端口被占（`ss -lntup | grep 端口`）、证书权限、配置语法。

---

## 连接阶段

### 客户端连不上，服务器本地却正常

**90% 是云安全组。** 分两层：

| 层 | 检查 |
|---|---|
| 本机防火墙 | `ufw status` / `iptables -L -n` |
| 云厂商安全组 | 控制台 → 安全组 → 入站规则 |

**UDP 协议（HY2/TUIC）必须放行 UDP**，只放 TCP 是连不上的——这是最高频的坑。

### 能用但很慢

按这个顺序排查：

1. **服务器本地多流测速** —— 如果本地也慢，是端口/CPU 问题
2. **对比单流 vs 多流** —— 单流慢多流快 = BDP 限制，正常
3. **换协议** —— TCP 换 HY2，跨境常见 10~27 倍差距
4. **看线路** —— `mtr -rw 目标IP`，看丢包在哪一跳

### HY2 速度上不去

检查 `up_mbps` / `down_mbps` 是否填了真实带宽。填成 1000 但实际只有 100 Mbps，brutal 会疯狂重传，**反而更慢**。

### 晚高峰特别慢

线路拥塞，不是你的问题。换 CN2 GIA / CMI / 9929 线路，或换 HY2 抢带宽。

---

## SSH 加固

### 加固后登不进去了

**别慌。** 脚本布了 10 分钟自动回滚：

```bash
# 等 10 分钟，密码登录会自动恢复
```

如果已经过了 10 分钟，用**云厂商的 VNC 控制台**登录，然后：

```bash
printf 'PubkeyAuthentication yes\nPasswordAuthentication yes\nPermitRootLogin yes\n' \
  > /etc/ssh/sshd_config.d/99-nodeking.conf
sshd -t && systemctl reload ssh
```

### 怎么确认加固真的生效

```bash
sshd -T | grep -Ei 'passwordauthentication|permitrootlogin'
# 期望：
# passwordauthentication no
# permitrootlogin without-password
```

### 加固后怎么恢复密码登录

```bash
sudo bash install.sh --uninstall
# 或手动删掉 /etc/ssh/sshd_config.d/99-nodeking.conf
```

---

## 运维

### 怎么看当前跑的是哪个配置

```bash
sing-box check -c /etc/sing-box/config.json
cat /etc/sing-box/credentials.env     # 所有凭据
ss -lntup | grep sing-box             # 监听端口
```

### 怎么只重启某个协议

sing-box 是单进程，改配置后整体重启：

```bash
systemctl restart sing-box
```

### 升级 sing-box

```bash
sudo bash install.sh --proto <你的协议> --sb-version 1.11.0
```

脚本会复用已有凭据，不会重新生成。

### 日志在哪

```bash
journalctl -u sing-box -f
```

配置里 `log.level` 默认 `warn`，排查时改成 `debug` 再重启。

---

## 安全

### 裸 SOCKS5 能公网用吗

**不建议。** 无加密，流量对路径上任何节点可见。公网请用 HY2 / REALITY / Trojan。

### 自签证书的风险

传输加密没问题，但客户端 `skip-cert-verify: true` 后**无法发现中间人**。有域名就上 ACME 真证书。

### 被扫端口怎么办

- 换非标准端口：`--port hy2=39481`
- 装 fail2ban
- 只开需要的协议，不要 `--all`
