# 节点之王 · NodeKing

> 一条命令，把一台干净的 Ubuntu 服务器变成「能跑满带宽」的代理节点。
> 一个内核覆盖 7 种主流协议，顺便把 SSH 也加固好。

```bash
bash install.sh --all --harden --gh-user yourname
```

---

## 为什么是它

搭节点最烦的三件事：

1. **协议五花八门** —— Xray 装 VLESS、sing-box 装 Hysteria2、再单独装个 SS……端口打架、配置打架、升级打架。
2. **装了却跑不满** —— 默认 `cubic + fq_codel`、socket 缓冲偏小、`tcp_slow_start_after_idle=1`，跨境长肥管道根本吃不满。
3. **加固靠自觉** —— 密码登录、root 直连、无失败限制，机器上线几小时就被爆破。

NodeKing 把这三件事一次性做完：

| 能力 | 说明 |
|---|---|
| **单内核** | 只用 sing-box 一个二进制，7 种协议共用，无冲突 |
| **真·跑满** | BBR + fq + 128MB 缓冲 + fastopen + 关慢启动，按实测调参 |
| **开箱加固** | 密钥登录、禁 root 密码、限尝试次数，带 10 分钟自动回滚保险 |
| **幂等** | 重复执行不会重复建号、不会覆盖已有凭据 |
| **自校验** | 生成配置后立刻 `sing-box check`，非法直接拒绝启动 |

---

## 支持协议

| 协议 | 传输 | 端口默认 | 特点 | 适用 |
|---|---|---|---|---|
| **Hysteria2** | QUIC/UDP | 8443 | brutal 拥塞控制，抗丢包极强 | **跨境首选** |
| **VLESS-REALITY** | TCP | 443 | 复用真实 TLS 站点，无证书、抗主动探测 | 抗封锁首选 |
| **Trojan** | TCP+TLS | 2087 | 伪装成 HTTPS | 兼容性好 |
| **Shadowsocks 2022** | TCP+UDP | 8388 | AEAD，轻量 | 老客户端兼容 |
| **TUIC v5** | QUIC/UDP | 8445 | 0-RTT，低延迟 | 游戏/实时 |
| **SOCKS5** | TCP | 1080 | 极简无加密 | 内网/跳板 |
| **AnyTLS** | TCP+TLS | 2088 | 填充抗流量分析 | 新协议尝鲜 |

> 全部由 sing-box 原生支持，不需要装第二个内核。

---

## 一键部署

### 方式一：本机一条命令（真正的一键 SSH）⭐

不用先登录服务器。在你自己的电脑上，一条命令推上去装好：

```powershell
# Windows
.\tools\oneclick.ps1 203.0.113.10 --all

# 指定密钥 / 非标端口 / 加固
.\tools\oneclick.ps1 203.0.113.10:2222 -Key C:\Users\me\.ssh\id_ed25519 --all --harden --gh-user yourname
```

```bash
# Linux / macOS
bash tools/oneclick.sh root@203.0.113.10 --all
bash tools/oneclick.sh -i ~/.ssh/id_ed25519 root@203.0.113.10 --proto hy2,reality
```

原理：`scp` 上传 `install.sh` → `ssh` 远端执行 → 终端直接打印节点信息。**前提是本机已能免密登录目标机。**

```bash
# 还没配免密？先来这一条
ssh-copy-id root@203.0.113.10
```

### 方式二：登录服务器后跑（curl | bash）

```bash
# 交互菜单
bash <(curl -fsSL https://raw.githubusercontent.com/USER/nodeking/main/install.sh)

# 全协议 + 加固（公钥从 GitHub 拉）
bash <(curl -fsSL https://raw.githubusercontent.com/USER/nodeking/main/install.sh) \
  --all --harden --gh-user yourname

# 只要跨境最快的两个
bash <(curl -fsSL https://raw.githubusercontent.com/USER/nodeking/main/install.sh) \
  --proto hy2,reality --harden --pubkey "ssh-ed25519 AAAA... you@host"
```

> ⚠️ 这条命令要等仓库推到 GitHub 并把 `USER` 换成你的用户名后才可用。

### 方式三：先下载再跑

```bash
git clone https://github.com/USER/nodeking.git
cd nodeking
sudo bash install.sh --all
```

### 方式四：先看会改什么

```bash
# 只生成并校验配置，不装服务、不改系统（产物在 /tmp）
sudo bash install.sh --all --config-only
```

---

## 常用命令

```bash
# 只装 Hysteria2，换端口
sudo bash install.sh --proto hy2 --port hy2=9443

# REALITY 换个伪装站
sudo bash install.sh --proto reality --sni www.apple.com

# 跳过内核调优（已有自己的 sysctl）
sudo bash install.sh --proto hy2 --no-tune

# 卸载（含移除 SSH 加固配置）
sudo bash install.sh --uninstall
```

| 参数 | 说明 |
|---|---|
| `--proto LIST` | 协议列表，逗号分隔 |
| `--all` | 全部 7 种 |
| `--port NAME=N` | 改端口，如 `--port hy2=9443` |
| `--sni DOMAIN` | REALITY 伪装域名，默认 `www.microsoft.com` |
| `--harden` | 部署后加固 SSH |
| `--pubkey "KEY"` | 加固用公钥 |
| `--gh-user NAME` | 从 `github.com/NAME.keys` 拉公钥 |
| `--no-tune` | 跳过内核调优 |
| `--config-only` | 只生成+校验配置 |
| `--uninstall` | 卸载 |
| `--sb-version VER` | 指定 sing-box 版本 |

---

## 部署完你会看到

```
══════════════════ 节点之王 · 部署结果 ══════════════════
 服务器: 203.0.113.10
 协议:   hy2 reality trojan ss2022 tuic socks5 anytls
──────────────────────────────────────────────────────
 Hysteria2   hysteria2://xxxx@203.0.113.10:8443/?sni=203.0.113.10&insecure=1#HY2
 REALITY     vless://uuid@203.0.113.10:443?security=reality&sni=...&pbk=...&sid=...&type=tcp#REALITY
 Trojan      trojan://xxxx@203.0.113.10:2087?sni=203.0.113.10&allowInsecure=1#TROJAN
 SS2022      ss://xxxx@203.0.113.10:8388#SS2022
 TUIC        tuic://uuid:xxxx@203.0.113.10:8445?...&alpn=h3&allow_insecure=1#TUIC
 SOCKS5      socks5://user:xxxx@203.0.113.10:1080#SOCKS5
 AnyTLS      anytls://xxxx@203.0.113.10:2088?sni=203.0.113.10&insecure=1#ANYTLS
──────────────────────────────────────────────────────
 凭据文件: /etc/sing-box/credentials.env
 Clash 配置: /etc/sing-box/clash.yaml
══════════════════════════════════════════════════════
```

直接把 `clash.yaml` 拖进 Clash Verge Rev 就能用。

---

## 性能：到底能不能跑满

在 1 台 **香港 / 2 vCPU / 2GB / 100 Mbps 端口** 的 KVM 上实测（服务器本地经代理，排除跨境线路因素）：

| 协议 | 单流 | 8 并发聚合 |
|---|---|---|
| SOCKS5 | 79.5 Mbps | **83.8 Mbps** |
| Hysteria2 | 69.8 Mbps | 72.7 Mbps |
| 裸机基线（调优前） | 68 Mbps | 87 Mbps |

结论：**调优后经代理已贴近裸机天花板**，说明瓶颈是 100 Mbps 端口本身，不是软件。

> 跨境实测另说：中国 → 香港的 TCP 路径常有严重限速/丢包（见过单流 1.1~1.4 Mbps 的线路），此时 **HY2 能到 31~37 Mbps（≈TCP 的 27 倍）**。这就是为什么默认推荐 Hysteria2。

详见 [docs/performance.md](docs/performance.md)。

---

## SSH 加固做了什么

执行 `--harden` 后：

```
PubkeyAuthentication yes
PermitRootLogin prohibit-password     # root 只能用密钥
PasswordAuthentication no             # 密码登录全关
KbdInteractiveAuthentication no
MaxAuthTries 3
LoginGraceTime 20
```

**安全网**：加固前会布一个 **10 分钟自动回滚** 的 systemd timer。如果你用密钥登不进去，10 分钟后自动恢复密码登录，不会把机器锁死。

验证成功后记得撤销：

```bash
systemctl stop sshrevertsafe.timer && rm -f /root/ssh-revert.sh
```

---

## 目录结构

```
nodeking/
├── install.sh            # 主安装脚本（自包含，单文件可 curl 执行）
├── docs/
│   ├── performance.md    # 实测数据与调优原理
│   ├── protocols.md      # 各协议选型与参数说明
│   ├── clash.md          # Clash 配置与常见问题
│   └── faq.md            # 排障
├── tools/
│   ├── oneclick.sh       # 单机一键 SSH 部署（Linux/macOS）
│   ├── oneclick.ps1      # 单机一键 SSH 部署（Windows）
│   ├── batch-deploy.sh   # 批量部署（Linux/macOS）
│   └── batch-deploy.ps1  # 批量部署（Windows）
└── LICENSE
```

---

## 常见问题

**Q：为什么只有 sing-box，不用 Xray？**
A：Xray 的 REALITY 确实成熟，但 sing-box 已原生支持 REALITY，且同一内核能跑 HY2/TUIC/AnyTLS。单内核 = 单端口管理 + 单次升级，运维成本低得多。

**Q：UDP 协议连不上？**
A：99% 是**云安全组没放行 UDP**。ufw 只是本机防火墙，云厂商的安全组是另一层。

**Q：自签证书安全吗？**
A：传输是加密的，只是客户端要 `skip-cert-verify: true`，失去对中间人的校验。要更安全就上域名 + ACME 真证书（见 docs/protocols.md）。

**Q：能跑满 1Gbps 吗？**
A：1Gbps 需要至少 2~4 核。单核 sing-box 在 QUIC 加密下大约能到 300~500 Mbps。本脚本默认参数针对 100M~500M 优化。

更多见 [docs/faq.md](docs/faq.md)。

---

## 免责声明

本项目仅供**自有服务器运维、网络技术学习与合规的远程访问**使用。
请遵守你所在国家/地区的法律法规以及服务器提供商的服务条款。
作者不对任何滥用行为负责。

---

## License

[MIT](LICENSE)
