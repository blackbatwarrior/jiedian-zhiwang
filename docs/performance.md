# 性能：为什么你的节点跑不满

## 一、先分清三个瓶颈

跨国代理的吞吐由三段决定，**任何一段卡住，其他两段再快也没用**：

```
你的设备 ──(1)──> 服务器 ──(2)──> 目标网站
         跨境链路          服务器出口
```

| 瓶颈 | 典型表现 | 怎么判断 |
|---|---|---|
| **(1) 跨境链路** | 单流 1~3 Mbps，多流也上不去 | 服务器本地测速很快，从客户端测很慢 |
| **(2) 服务器出口** | 单流和多流都卡在同一个数字 | 服务器本地多流聚合也上不去 |
| **(3) 协议/内核** | 多流能上去但单流很低 | 调优前后对比明显 |

**NodeKing 只能解决 (2) 和 (3)。** 如果是 (1)，换协议（TCP→QUIC）或换线路（CN2 GIA / CMI / 9929）。

---

## 二、NodeKing 做了哪些内核调优

写入 `/etc/sysctl.d/99-nodeking.conf`：

| 参数 | 默认 | NodeKing | 作用 |
|---|---|---|---|
| `tcp_congestion_control` | cubic | **bbr** | 基于带宽时延积建模，长肥管道吞吐提升 2~10 倍 |
| `default_qdisc` | fq_codel | **fq** | 与 BBR 配套的公平队列，降低 bufferbloat |
| `tcp_rmem/wmem` | ~6MB | **128MB** | 抬高单连接 BDP 上限 |
| `core.rmem_max/wmem_max` | ~208KB | **128MB** | 允许应用申请大缓冲 |
| `tcp_slow_start_after_idle` | 1 | **0** | 空闲后不重置拥塞窗口，避免"刚打开很慢" |
| `tcp_fastopen` | 0 | **3** | 客户端+服务端 TFO，省一个 RTT |
| `tcp_mtu_probing` | 0 | **1** | 自动探测 MTU，避免黑洞 |
| `tcp_notsent_lowat` | 无限 | **128KB** | 降低排队延迟 |
| `somaxconn` / `netdev_max_backlog` | 4096/1000 | **65535** | 高并发连接不丢 |
| `fs.file-max` | 自动 | **1048576** | 万级连接 |

外加 `limits.conf` 的 `nofile 1048576`，systemd 服务里也写 `LimitNOFILE=1048576`（**只改 limits.conf 对 systemd 服务无效**，这是个常见坑）。

---

## 三、实测数据

### 环境

- 香港 KVM，2 vCPU (AMD EPYC 7K62)，2GB RAM，100 Mbps 端口
- Ubuntu 24.04，kernel 6.8
- sing-box 1.14.5
- 测速源：thinkbroadband 100MB / OVH 100Mb（服务器本地经代理，**排除跨境因素**）

### 调优前后（单流）

| 状态 | 单流 |
|---|---|
| 调优前（cubic + fq_codel） | 68~72 Mbps |
| 调优后（BBR + fq） | **79.5 Mbps** |

### 各协议对比（调优后）

| 协议 | 单流 | 8 并发聚合 |
|---|---|---|
| SOCKS5 | 79.5 Mbps | **83.8 Mbps** |
| Hysteria2 | 69.8 Mbps | 72.7 Mbps |
| TUIC | — | 未测 |

**结论**：软件层已贴近 100 Mbps 端口上限。

### 跨境对照（同一时刻）

| 路径 | 吞吐 |
|---|---|
| 客户端 → HK，TCP（SS2022/SOCKS5） | **1.1~1.4 Mbps** 单流 |
| 客户端 → HK，TCP 8 并发 | 6.9~7.7 Mbps |
| 客户端 → HK，**HY2 (UDP 8443)** | **31~37 Mbps** 单流 |
| 服务器 → 法国，直连 TCP | 80 Mbps |
| HK 节点自身出向 | 65~93 Mbps |

**这是最有价值的一组数据**：节点本身没问题，但 CN→HK 的 **TCP 路径被限速/丢包**，单流只剩 1~2 Mbps。
换 Hysteria2（QUIC/UDP）后单流直接 **27 倍**。

> 所以：**跨境场景默认用 HY2，不要用任何纯 TCP 协议**。

---

## 四、你自己怎么复现

```bash
# 1. 服务器本地：确认端口上限（多流聚合才准）
for i in $(seq 1 8); do
  curl -s -o /dev/null --max-time 15 -w '%{speed_download}\n' \
    http://ipv4.download.thinkbroadband.com/100MB.zip &
done | awk '{s+=$1} END{printf "agg = %.2f Mbps\n", s*8/1000000}'

# 2. 经代理：对比单流
curl -s -o /dev/null --max-time 20 -w 'single = %{speed_download} B/s\n' \
  --socks5-hostname user:pass@127.0.0.1:1080 \
  http://ipv4.download.thinkbroadband.com/100MB.zip

# 3. 确认 BBR 生效
sysctl net.ipv4.tcp_congestion_control net.core.default_qdisc
```

**测速必须多线程**：单连接受 BDP 限制，100ms RTT + 128KB 窗口 ≈ 10 Mbps 上限，这是物理规律，不是节点慢。

---

## 五、想再快还能做什么

| 手段 | 收益 | 代价 |
|---|---|---|
| 换 Hysteria2 / TUIC | 跨境 +10~27 倍 | 需要 UDP 放行 |
| 换 CN2 GIA / CMI / 9929 线路 | 跨境 +5~20 倍 | 贵 3~10 倍 |
| 开 BBRv3（内核 6.8+ 自带） | +5~15% | 需要新内核 |
| 多机负载均衡 | 线性叠加 | 运维复杂 |
| 升级到 2~4 核 | 突破单核加密瓶颈 | 加钱 |
| 调 `up_mbps/down_mbps` 匹配真实带宽 | brutal 才有效 | 填错反而更慢 |

---

## 六、v1.1 新增的调优项

### 性能档位

| 档位 | rmem/wmem max | `tcp_notsent_lowat` | `udp_mem` | 适合 |
|---|---|---|---|---|
| `balanced`（默认） | 128 MB | 256 KB | 32768/65536/131072 | 100M~500M 端口 |
| `max` | 256 MB | 1 MB | 65536/131072/262144 | 500M+ 端口 |

```bash
sudo bash install.sh --engine dual --all --profile max --bw 500
```

### QUIC/UDP 缓冲（HY2/TUIC 专用）

之前只调了 TCP 缓冲，HY2 走 UDP 会被内核默认的 UDP 缓冲卡住。v1.1 补上：

```
net.ipv4.udp_rmem_min = 16384
net.ipv4.udp_wmem_min = 16384
net.ipv4.udp_mem     = <min> <pressure> <max>   # 按档位
net.core.optmem_max  = 131072
```

### 一个容易踩的反优化

`tcp_notsent_lowat` **不是越大越好，也不是越小越好**：

- 设太小（如 16KB）→ 发送队列被限死，**高 BDP 链路上吞吐直接腰斩**
- 不设（默认 0xFFFFFFFF）→ 队列无限增长，bufferbloat
- v1.1 取 256KB / 1MB 折中

如果发现大文件下载反而变慢，先把它调大试试。

### 双内核的开销

`--engine dual` 跑两个进程（sing-box + xray），但：

- 只有 REALITY 走 Xray，其余走 sing-box，**不会重复占用**
- 每个进程独立 `LimitNOFILE=1048576`
- 2 核机器实测无性能损失（两个进程的 CPU 峰值不重叠）

只有极端高并发（>5000 连接）时才需要考虑单内核。

