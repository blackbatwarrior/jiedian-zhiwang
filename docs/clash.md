# Clash 配置

## 自动生成的配置在哪

部署完成后：

```
/etc/sing-box/clash.yaml
```

直接拖进 **Clash Verge Rev** → 配置 → 导入，或用 `scp` 拉回本地。

> 文件权限 600，因为它含全部凭据。

---

## 内核选择

| 客户端 | 内核 | 支持 HY2/TUIC | 建议 |
|---|---|---|---|
| Clash Verge Rev | Mihomo (Meta) | ✅ | **推荐** |
| Mihomo Party | Mihomo | ✅ | 推荐 |
| Clash Nyanpasu | Mihomo | ✅ | 可用 |
| Clash for Windows | 原版 | ❌ 只支持 SS/Trojan/SOCKS5 | 淘汰 |
| ClashX Pro | Mihomo | ✅ | macOS 可用 |

**旧版 Clash for Windows 不认 `hysteria2`**，遇到「unknown proxy type」就是内核太旧。

---

## 跑满带宽的关键参数

```yaml
tcp-concurrent: true        # 同域名多 IP 并发握手，单站下载明显变快
find-process-mode: off      # 关进程匹配，2 核机器上很吃 CPU
unified-delay: true         # 延迟测量更准
ipv6: false                 # 没 IPv6 就别开，省一次超时
```

```yaml
dns:
  enable: true
  enhanced-mode: fake-ip     # 避免 DNS 泄漏 + 减少解析延迟
  fake-ip-range: 198.18.0.1/16
```

**别开 `allow-lan`**，除非你确实要给局域网其他设备用（开了等于把代理暴露到内网）。

---

## 多节点自动测速

```yaml
proxy-groups:
  - name: PROXY
    type: select
    proxies: [AUTO, HY2, REALITY, DIRECT]

  - name: AUTO
    type: url-test
    url: "http://www.gstatic.com/generate_204"
    interval: 300
    tolerance: 50
    proxies: [HY2, REALITY]
```

- `url-test` 每 5 分钟测一次，自动选延迟最低的。
- `tolerance: 50` 表示延迟差 50ms 以内不切换，避免频繁抖动。

---

## 分流规则

```yaml
rules:
  - GEOIP,CN,DIRECT        # 国内直连
  - MATCH,PROXY            # 其余走代理
```

更细的分流：

```yaml
rules:
  - DOMAIN-SUFFIX,cn,DIRECT
  - DOMAIN-KEYWORD,baidu,DIRECT
  - DOMAIN-SUFFIX,openai.com,PROXY
  - DOMAIN-SUFFIX,github.com,PROXY
  - GEOIP,CN,DIRECT
  - MATCH,PROXY
```

> 规则顺序 = 优先级，从上往下匹配，第一条命中即停。

---

## 常见报错

| 报错 | 原因 | 解决 |
|---|---|---|
| `unknown proxy type: hysteria2` | 内核不是 Meta | 换 Clash Verge Rev |
| `context deadline exceeded` | UDP 被墙/安全组没放行 | 检查云安全组 UDP 端口 |
| `tls: failed to verify certificate` | 自签证书没跳过校验 | 加 `skip-cert-verify: true` |
| `connection reset` | REALITY 的 SNI 不对 | 检查 `servername` 和 `public-key` |
| 全部节点超时 | 服务器挂了或端口被占 | `systemctl status sing-box` |

---

## 验证代理是否生效

```bash
# 期望输出服务器 IP
curl -x socks5h://127.0.0.1:7890 https://api.ipify.org

# 测速（多线程才准）
curl -x socks5h://127.0.0.1:7890 -o /dev/null -w '%{speed_download}\n' \
  http://ipv4.download.thinkbroadband.com/100MB.zip
```
