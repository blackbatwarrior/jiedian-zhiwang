# 协议选型与参数

## 速查表

| 需求 | 选它 |
|---|---|
| 跨境速度最快 | **Hysteria2** |
| 抗封锁最强 | **VLESS-REALITY** |
| 客户端兼容性最好 | **Trojan** 或 **SS2022** |
| 游戏/低延迟 | **TUIC** |
| 内网跳板 | **SOCKS5** |
| 抗流量分析 | **AnyTLS** |

---

## Hysteria2

**原理**：基于 QUIC，自带 Brutal 拥塞控制——**不等丢包信号，直接按你声明的带宽发**。丢包 5% 的线路上，TCP 会腰斩，HY2 几乎不掉速。

**服务端配置要点**

```json
{
  "type": "hysteria2",
  "up_mbps": 100,
  "down_mbps": 100,
  "ignore_client_bandwidth": false
}
```

- `up_mbps` / `down_mbps` **必须填真实带宽**。填大了 brutal 猛冲导致丢包反噬，填小了自废武功。
- `ignore_client_bandwidth: false` 表示信任客户端声明的带宽（客户端也能控制）。
- 必须配 TLS 证书（自签即可，客户端 `insecure`）。

**客户端（Clash Meta）**

```yaml
- name: HY2
  type: hysteria2
  server: 1.2.3.4
  port: 8443
  password: "xxx"
  sni: 1.2.3.4
  skip-cert-verify: true
  alpn: [h3]
  up: "100 Mbps"
  down: "100 Mbps"
```

**注意**：走 **UDP**。云安全组要放行 UDP，不是 TCP。

---

## VLESS-REALITY

**原理**：不申请自己的证书，而是**借用真实网站（如 www.microsoft.com）的 TLS 握手**。中间人探测时看到的就是那个网站，无法区分。

**服务端**

```json
{
  "type": "vless",
  "users": [{ "uuid": "...", "flow": "xtls-rprx-vision" }],
  "tls": {
    "enabled": true,
    "server_name": "www.microsoft.com",
    "reality": {
      "enabled": true,
      "handshake": { "server": "www.microsoft.com", "server_port": 443 },
      "private_key": "...",
      "short_id": ["a1b2c3d4"]
    }
  }
}
```

**选伪装站的原则**

1. 支持 TLS 1.3 + HTTP/2
2. 境外站点（不要选国内）
3. 延迟低、稳定（`www.microsoft.com`、`www.apple.com`、`www.cloudflare.com`）
4. **不要选 CDN 站点**（IP 会变，握手对不上）

**客户端（Clash Meta）**

```yaml
- name: REALITY
  type: vless
  server: 1.2.3.4
  port: 443
  uuid: "xxx"
  network: tcp
  tls: true
  flow: xtls-rprx-vision
  servername: www.microsoft.com
  client-fingerprint: chrome
  reality-opts:
    public-key: "xxx"
    short-id: "a1b2c3d4"
```

> `client-fingerprint` 必须和真实浏览器一致（`chrome`），否则指纹对不上。

---

## Trojan

最"老实"的方案：真的跑一个 HTTPS 服务，密码对了才转发。兼容性极好，几乎所有客户端都支持。

```yaml
- name: TROJAN
  type: trojan
  server: 1.2.3.4
  port: 2087
  password: "xxx"
  sni: 1.2.3.4
  skip-cert-verify: true
```

缺点：流量特征较明显，主动探测防护弱于 REALITY。

---

## Shadowsocks 2022

AEAD 加密（`2022-blake3-aes-128-gcm`），轻量、CPU 占用低。新版修了重放攻击。

```yaml
- name: SS2022
  type: ss
  server: 1.2.3.4
  port: 8388
  cipher: 2022-blake3-aes-128-gcm
  password: "base64key=="
```

> 密码必须是 **base64 编码的 16 字节**（`sing-box generate rand --base64 16`）。

---

## TUIC v5

QUIC + 0-RTT，握手快，适合游戏和实时应用。和 HY2 同族但更"温和"。

```yaml
- name: TUIC
  type: tuic
  server: 1.2.3.4
  port: 8445
  uuid: "xxx"
  password: "xxx"
  sni: 1.2.3.4
  alpn: [h3]
  skip-cert-verify: true
  congestion-controller: bbr
  udp-relay-mode: native
```

---

## SOCKS5

无加密，纯转发。**不要暴露在公网长期使用**——你的流量对路径上的任何人都可见。

```yaml
- name: SOCKS5
  type: socks5
  server: 1.2.3.4
  port: 1080
  username: user
  password: "xxx"
  udp: true
```

适合：内网跳板、本地开发、临时调试。

---

## AnyTLS

新协议，通过**填充（padding）**抹平流量特征，抗流量分析。sing-box 1.12+ 支持。

```yaml
- name: ANYTLS
  type: anytls
  server: 1.2.3.4
  port: 2088
  password: "xxx"
  sni: 1.2.3.4
  skip-cert-verify: true
```

---

## 换真证书（去掉 insecure）

自签证书要客户端 `skip-cert-verify`，等于放弃中间人防护。有域名的话：

```bash
# 1. 域名 A 记录指向服务器 IP
# 2. 装 certbot
apt install -y certbot
certbot certonly --standalone -d node.example.com

# 3. 改配置指向真证书
#    /etc/letsencrypt/live/node.example.com/fullchain.pem
#    /etc/letsencrypt/live/node.example.com/privkey.pem

# 4. 自动续期后重启服务
echo '0 3 * * * certbot renew --quiet && systemctl restart sing-box' | crontab -
```

然后把 `sni` 改成域名、去掉 `skip-cert-verify`。
