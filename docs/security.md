# 安全：SSH 加固与密钥管理

## 一、三层防护

| 层 | 做什么 | 命令 |
|---|---|---|
| **SSH 入口** | 关密码登录，只认密钥 | `--harden` |
| **传输加密** | TLS（REALITY/HY2/Trojan）或 AEAD（SS2022） | 默认 |
| **凭据留存** | 拉回本地加密保存 | `vault` |

---

## 二、SSH 加固

### 做了什么

写入 `/etc/ssh/sshd_config.d/99-nodeking.conf`：

```
PubkeyAuthentication yes
AuthorizedKeysFile .ssh/authorized_keys
PermitRootLogin prohibit-password     # root 只能密钥
PasswordAuthentication no             # 密码全关
KbdInteractiveAuthentication no
PermitEmptyPasswords no
MaxAuthTries 3                        # 防爆破
LoginGraceTime 20
UseDNS no                             # 减少登录延迟
X11Forwarding no
AllowAgentForwarding no
ClientAliveInterval 300
ClientAliveCountMax 2
```

### 10 分钟自动回滚保险

这是最关键的设计。流程：

```
1. 装公钥
2. 布 systemd timer（10 分钟后自动恢复密码登录）
3. 关密码登录
4. 你验证密钥能进
5. 验证成功 → 手动撤销 timer
```

即使公钥配错、sshd 起不来，10 分钟后自动恢复，**不会把机器锁死**。

```bash
# 验证成功后撤销
systemctl stop sshrevertsafe.timer && rm -f /root/ssh-revert.sh
```

### 加固后自检

```bash
sshd -T | grep -Ei 'passwordauthentication|permitrootlogin'
# passwordauthentication no
# permitrootlogin without-password
```

### 真的登不进去了

```bash
# 1. 等 10 分钟，密码登录自动恢复
# 2. 或用云厂商 VNC 控制台，执行：
printf 'PubkeyAuthentication yes\nPasswordAuthentication yes\nPermitRootLogin yes\n' \
  > /etc/ssh/sshd_config.d/99-nodeking.conf
sshd -t && systemctl reload ssh
```

---

## 三、密钥管理（vault）

### 为什么需要

节点凭据默认只存在服务器 `/etc/nodeking/credentials.env`。
服务器重装、被回收、磁盘损坏 → 所有节点凭据全丢，得重新部署。

vault 把凭据拉回本地，加密成一个文件。

### 加密方案

```
明文:  tar/zip（credentials.env + nodes.txt + clash.yaml + 证书 + 可选私钥）
       ↓
口令 → PBKDF2-SHA256，200,000 次迭代 → 32 字节密钥
       ↓
AES-256-CBC + 随机 salt(16) + 随机 IV(16)
       ↓
文件格式: "NKV1" | salt(16) | iv(16) | ciphertext
```

- **零外部依赖**：Windows 用 .NET，Linux/macOS 用 openssl
- **篡改检测**：CBC + PKCS7 填充，密钥不对或数据被改 → 解密直接失败
- **明文即焚**：加密完成后立即删除临时明文

### 用法

```powershell
# Windows：采集 + 加密
.\tools\vault.ps1 -Server 203.0.113.10 `
                  -Key "$env:USERPROFILE\.ssh\id_ed25519" `
                  -IncludeSshKey

# Windows：解密
.\tools\vault-open.ps1 -File "$env:USERPROFILE\nodeking-vault\203.0.113.10-20260101-120000.nkenc"
```

```bash
# Linux / macOS
bash tools/vault.sh --host 203.0.113.10 --with-ssh-key
bash tools/vault-open.sh ~/nodeking-vault/203.0.113.10-20260101-120000.tar.gz.enc
```

### 口令丢了怎么办

**没办法。** 这是设计如此——没有后门、没有恢复密钥。
所以：

1. 口令用**密码管理器**存（不要写在便签上）
2. 每次部署后立刻 vault 一次
3. 备份文件本身也要异地存一份（网盘/移动硬盘）

---

## 四、凭据分级

| 凭据 | 敏感度 | 泄露后果 |
|---|---|---|
| SSH 私钥 | **最高** | 服务器完全失控 |
| REALITY 私钥 | 高 | 可被用来冒充你的节点 |
| HY2/TUIC/SS 密码 | 中 | 被人白嫖流量 |
| SOCKS5 账密 | 中 | 同上，且流量明文 |

**建议**：

- SSH 私钥**绝不**上传到任何网盘/仓库
- vault 备份用强口令，且与私钥分开存放
- `.gitignore` 已排除 `*.env` / `*.pem` / `*.key` / `clash.yaml`

---

## 五、公网暴露面

部署后开放的端口：

| 端口 | 协议 | 风险 |
|---|---|---|
| 22/tcp | SSH | 已密钥加固 |
| 443/tcp | REALITY | 伪装成正常 HTTPS |
| 8443/udp | Hysteria2 | 需口令 |
| 8388/tcp+udp | SS2022 | 需口令 |
| 1080/tcp | SOCKS5 | **无加密，慎用** |

**降低风险**：

```bash
# 1. 换非标准端口
sudo bash install.sh --engine dual --all --port hy2=39481 --port socks5=39012

# 2. 不用 SOCKS5 就别装
sudo bash install.sh --engine dual --proto hy2,reality

# 3. 装 fail2ban 防 SSH 爆破
apt install -y fail2ban
```

---

## 六、自签证书 vs 真证书

| | 自签 | ACME 真证书 |
|---|---|---|
| 传输加密 | ✅ | ✅ |
| 客户端需 `skip-cert-verify` | 是 | 否 |
| 中间人防护 | ❌ 无 | ✅ 有 |
| 需要域名 | 否 | 是 |

有域名就上真证书：

```bash
apt install -y certbot
certbot certonly --standalone -d node.example.com
# 配置里改成 /etc/letsencrypt/live/node.example.com/{fullchain,privkey}.pem
echo '0 3 * * * certbot renew --quiet && systemctl restart sing-box xray' | crontab -
```
