<p align="center">
  <img src="assets/logo.png" width="128" alt="节点之王 logo">
</p>

<h1 align="center">节点之王 · NodeKing</h1>

<p align="center">
  一条命令，把一台干净的 Ubuntu 服务器变成「能跑满带宽」的代理节点。<br>
  <b>每个协议都用最强实现</b>：REALITY 走 Xray 原版，HY2/TUIC 走 sing-box。<br>
  顺手把 SSH 加固、把密钥加密存回本地。
</p>

<p align="center">
  <img src="assets/banner.jpg" alt="节点之王 — 一键拉满各种主流节点">
</p>

> 🤖 **给 AI / 自动化**：先读 [AGENTS.md](AGENTS.md)（不变量、已知坑、加协议改哪 4 处），
> 紧凑索引见 [llms.txt](llms.txt)。改完必须跑 `bash install.sh --engine dual --all --config-only` 自检。

```bash
bash install.sh --engine dual --all --profile max --harden --gh-user blackbatwarrior
```

---

## 为什么是它

搭节点最烦的四件事：

1. **协议实现各有最优** —— REALITY 是 Xray 作者发明的，Xray 才是原版；HY2/TUIC 只有 sing-box 支持。二选一总有一半是妥协。
2. **装了却跑不满** —— 默认 `cubic + fq_codel`、UDP 缓冲没调、`tcp_slow_start_after_idle=1`，跨境长肥管道吃不满。
3. **加固靠自觉** —— 密码登录、root 直连、无失败限制，上线几小时就被爆破。
4. **凭据只在服务器上** —— 机器一重装、一被回收，所有节点全废。

NodeKing 把这四件事一次做完：

| 能力 | 说明 |
|---|---|
| **最强形态** | `--engine dual`：REALITY→Xray，HY2/TUIC/AnyTLS→sing-box，各用各的最强实现 |
| **真·跑满** | BBR + fq + TCP/UDP 双缓冲 + fastopen + 关慢启动，分 balanced/max 两档 |
| **开箱加固** | 密钥登录、禁 root 密码、限尝试次数，带 10 分钟自动回滚保险 |
| **密钥留存** | `vault` 把凭据拉回本地，AES-256 + PBKDF2 加密成一个文件 |
| **幂等** | 重复执行不会重复建号、不会覆盖已有凭据，旧配置自动备份 |
| **自校验** | 生成配置后立刻 `sing-box check` / `xray -test`，非法拒绝启动 |

---

## 引擎与协议

### 三种引擎

| 引擎 | 说明 | 适合 |
|---|---|---|
| `singbox`（默认） | 单内核，7 协议全包 | 省事、单机运维 |
| **`dual`（推荐）** | REALITY→Xray，其余→sing-box | **最强形态** |
| `xray` | 纯 Xray（仅 reality） | 只做 REALITY |

### 协议归属

| 协议 | 传输 | 端口 | 实现 | 特点 |
|---|---|---|---|---|
| **Hysteria2** | QUIC/UDP | 8443 | sing-box | brutal 拥塞控制，抗丢包极强，**跨境首选** |
| **VLESS-REALITY** | TCP | 443 | **Xray** | 原版实现，复用真实 TLS 站点，抗主动探测 |
| **Trojan** | TCP+TLS | 2087 | sing-box | 伪装 HTTPS，兼容性好 |
| **Shadowsocks 2022** | TCP+UDP | 8388 | sing-box | AEAD，轻量 |
| **TUIC v5** | QUIC/UDP | 8445 | sing-box | 0-RTT，低延迟 |
| **SOCKS5** | TCP | 1080 | sing-box | 极简，内网跳板 |
| **AnyTLS** | TCP+TLS | 2088 | sing-box | 填充抗流量分析 |

> `dual` 模式下两个内核各自独立 systemd 服务、独立配置文件，互不干扰。

---

## 怎么用

### 方式一：交给 AI（推荐）

把仓库地址和服务器信息直接丢给任意编码 Agent，一句话就行：

```
https://github.com/blackbatwarrior/jiedian-zhiwang
服务器 root 密码 xxxxxxxx，IP 1.2.3.4，帮我部署好
```

Agent 会先读 [AGENTS.md](AGENTS.md)，然后按固定流程走：

1. `--config-only` 先自检（不碰系统）
2. 装 sing-box + Xray
3. 内核调优（BBR / fq / UDP 缓冲）
4. 生成配置 → `sing-box check` + `xray -test`
5. 起服务、放行端口
6. SSH 加固（带 10 分钟自动回滚保险）
7. 用 `vault` 把凭据加密拉回本地

你只需要拿到最后的节点链接和 `.nkenc` 备份文件。

### 方式二：自己跑命令

```bash
# 最强形态：双内核 + 全协议 + 性能拉满 + SSH 加固
bash <(curl -fsSL https://raw.githubusercontent.com/blackbatwarrior/jiedian-zhiwang/main/install.sh) \
  --engine dual --all --profile max --harden --gh-user blackbatwarrior

# 只要跨境最快的两个
bash <(curl -fsSL https://raw.githubusercontent.com/blackbatwarrior/jiedian-zhiwang/main/install.sh) \
  --engine dual --proto hy2,reality --harden --pubkey "ssh-ed25519 AAAA... you@host"

# 先看会改什么（不装服务、不改系统）
sudo bash install.sh --engine dual --all --config-only
```

---

## 常用命令

```bash
# 双内核 + 只装 Hysteria2
sudo bash install.sh --engine dual --proto hy2 --port hy2=9443

# 性能拉满档（256MB 缓冲，适合 500M+ 端口）
sudo bash install.sh --engine dual --all --profile max --bw 500

# REALITY 换伪装站
sudo bash install.sh --engine dual --proto reality --sni www.apple.com

# 卸载（含移除 SSH 加固配置）
sudo bash install.sh --uninstall
```

| 参数 | 说明 |
|---|---|
| `--engine singbox\|dual\|xray` | 内核组合，默认 singbox |
| `--proto LIST` | 协议列表，逗号分隔 |
| `--all` | 全部 7 种 |
| `--profile balanced\|max` | 性能档位 |
| `--bw N` | Hysteria2 带宽 Mbps（**必须填真实值**） |
| `--port NAME=N` | 改端口，如 `--port hy2=9443` |
| `--sni DOMAIN` | REALITY 伪装域名，默认 `www.microsoft.com` |
| `--harden` | 部署后加固 SSH |
| `--pubkey` / `--gh-user` | 加固用公钥来源 |
| `--config-only` | 只生成+校验配置 |
| `--uninstall` | 卸载 |

---

## 部署完你会看到

```
══════════════ 节点之王 · 部署结果 ══════════════
 服务器 : 203.0.113.10
 引擎   : dual
          sing-box → hy2 trojan ss2022 tuic socks5 anytls
          xray     → reality
 档位   : max   HY2 带宽: 500 Mbps
────────────────────────────────────────────────
hysteria2://xxxx@203.0.113.10:8443/?sni=...&insecure=1#HY2
trojan://xxxx@203.0.113.10:2087?sni=...&allowInsecure=1#TROJAN
ss://xxxx@203.0.113.10:8388#SS2022
tuic://uuid:xxxx@203.0.113.10:8445?...&alpn=h3&allow_insecure=1#TUIC
socks5://user:xxxx@203.0.113.10:1080#SOCKS5
anytls://xxxx@203.0.113.10:2088?sni=...&insecure=1#ANYTLS
vless://uuid@203.0.113.10:443?security=reality&sni=...&pbk=...&sid=...&type=tcp#REALITY
────────────────────────────────────────────────
 凭据 : /etc/nodeking/credentials.env
 Clash: /etc/nodeking/clash.yaml
════════════════════════════════════════════════
```

---

## 密钥存回本地（vault）

节点凭据不能只活在服务器上。部署完在**你自己电脑**执行：

```powershell
# Windows
.\tools\vault.ps1 -Server 203.0.113.10 -Key "$env:USERPROFILE\.ssh\id_ed25519" -IncludeSshKey
```

```bash
# Linux / macOS
bash tools/vault.sh --host 203.0.113.10 --with-ssh-key
```

它会把 `credentials.env`、`nodes.txt`、`clash.yaml`、证书、内核配置（可选私钥）打包，
用 **AES-256-CBC + PBKDF2-SHA256(200k)** 加密成一个 `.nkenc` 文件。

```powershell
# 解密
.\tools\vault-open.ps1 -File "$env:USERPROFILE\nodeking-vault\203.0.113.10-20260101-120000.nkenc"
```

- 零外部依赖（.NET / openssl 自带）
- 口令错误或文件被篡改 → 直接拒绝解密
- 明文在加密后立即删除

详见 [docs/security.md](docs/security.md)。

---

## 性能：到底能不能跑满

香港 / 2 vCPU / 2GB / 100 Mbps 端口，服务器本地经代理（排除跨境因素）：

| 协议 | 单流 | 8 并发聚合 |
|---|---|---|
| SOCKS5 | 79.5 Mbps | **83.8 Mbps** |
| Hysteria2 | 69.8 Mbps | 72.7 Mbps |
| 裸机基线（调优前） | 68 Mbps | 87 Mbps |

调优后已贴近 100 Mbps 端口上限，瓶颈不在软件。

**跨境另说**：中国 → 香港 TCP 路径常被限速（见过单流 1.1~1.4 Mbps），
换 HY2 后 **31~37 Mbps（≈27 倍）**。这就是为什么默认推荐 Hysteria2。

详见 [docs/performance.md](docs/performance.md)。

---

## SSH 加固

`--harden` 会写入：

```
PubkeyAuthentication yes
PermitRootLogin prohibit-password     # root 只能用密钥
PasswordAuthentication no             # 密码登录全关
MaxAuthTries 3
LoginGraceTime 20
```

**安全网**：加固前布一个 **10 分钟自动回滚** timer。密钥登不进去，10 分钟后自动恢复密码登录。

验证成功后记得撤销：

```bash
systemctl stop sshrevertsafe.timer && rm -f /root/ssh-revert.sh
```

---

## 目录结构

```
节点之王/
├── install.sh              # 主安装脚本（自包含，可 curl 执行）
├── AGENTS.md               # ← 给 AI / 新维护者：不变量、已知坑、加协议改哪 4 处
├── llms.txt                # ← 给 LLM 的紧凑索引
├── assets/
│   ├── logo.png            # 项目 logo（256×256）
│   └── banner.jpg          # GitHub 首页横幅（1600×533）
├── docs/
│   ├── performance.md      # 实测数据与调优原理
│   ├── protocols.md        # 协议选型与参数
│   ├── clash.md            # Clash 配置
│   ├── security.md         # 加固与密钥管理
│   └── faq.md              # 排障
├── tools/
│   ├── oneclick.sh         # 单台主机一条命令推过去装（Linux/macOS）
│   ├── oneclick.ps1        # 同上（Windows）
│   ├── vault.ps1           # 密钥加密备份（Windows）
│   ├── vault-open.ps1      # 解密（Windows）
│   ├── vault.sh            # 密钥加密备份（Linux/macOS）
│   ├── vault-open.sh       # 解密（Linux/macOS）
│   ├── batch-deploy.ps1    # 批量部署（Windows）
│   └── batch-deploy.sh     # 批量部署（Linux/macOS）
└── LICENSE
```

### 三种部署方式

```bash
# 1. 本机一条命令（最省事）
bash tools/oneclick.sh root@203.0.113.10 --engine dual --all

# 2. 登录服务器再跑
ssh root@203.0.113.10 'bash install.sh --engine dual --all'

# 3. 一次部署多台（先填 servers.txt）
bash tools/batch-deploy.sh --engine dual --all
```

---

## 常见问题

**Q：为什么 REALITY 用 Xray，其他用 sing-box？**
A：REALITY 是 Xray 作者 RPRX 发明的，Xray 是原版实现，参数最全；HY2/TUIC/AnyTLS 只有 sing-box 支持。
`--engine dual` 让每个协议都用最强实现，代价是双内核——脚本已自动处理端口与服务隔离。

**Q：UDP 协议连不上？**
A：99% 是**云安全组没放行 UDP**。ufw 只是本机防火墙，云厂商安全组是另一层。

**Q：自签证书安全吗？**
A：传输是加密的，只是客户端要 `skip-cert-verify`，失去中间人校验。要更安全就上域名 + ACME。

**Q：能跑满 1Gbps 吗？**
A：1Gbps 建议 4 核起，并用 `--profile max`。单核 QUIC 加密大约 300~500 Mbps。

更多见 [docs/faq.md](docs/faq.md)。

---

## 免责声明

本项目仅供**自有服务器运维、网络技术学习与合规的远程访问**使用。
请遵守你所在国家/地区的法律法规以及服务器提供商的服务条款。
作者不对任何滥用行为负责。

---

## License

[MIT](LICENSE)
