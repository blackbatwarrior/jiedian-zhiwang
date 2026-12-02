# AGENTS.md — 给 AI / 新维护者的上手说明

> 读完这一页，你应该能在 5 分钟内改对这个仓库，而不踩已知的坑。

## 这是什么

一台干净的 Ubuntu 服务器 → 一条命令变成能跑满带宽的代理节点。
双内核：**REALITY 走 Xray（原版实现），HY2/TUIC/AnyTLS 走 sing-box**。

```
bash install.sh --engine dual --all --profile max --harden --gh-user yourname
```

## 30 秒上手

```bash
# 1. 只生成并校验配置，不碰系统（改代码后先跑这个）
sudo bash install.sh --engine dual --all --config-only

# 2. 真正部署
sudo bash install.sh --engine dual --all

# 3. 卸载
sudo bash install.sh --uninstall
```

## 目录职责

| 路径 | 职责 | 改它的前提 |
|---|---|---|
| `install.sh` | **唯一**安装入口，自包含 | 改完必须 `bash -n` + `--config-only` 验证 |
| `tools/vault.*` | 把凭据拉回本地加密 | 改加解密必须做「正确/错误/篡改」三态测试 |
| `tools/oneclick.*` | 本机推单台主机 | 只做 scp + ssh，不碰配置逻辑 |
| `tools/batch-deploy.*` | 按 `servers.txt` 批量 | 同上 |
| `docs/` | 人读的文档 | 改行为必须同步改这里 |
| `tests/` | 在真实服务器上跑的验证脚本 | 不进 CI，手动执行 |

## 硬约束（违反了就会出事）

1. **所有 `.sh` / `.md` 必须是 LF 换行。**
   `.gitattributes` 已锁 `*.sh text eol=lf`。若变成 CRLF，`curl | bash` 会报 `\r: command not found`。
   提交前自检：`git ls-files --eol install.sh` 应为 `i/lf`。

2. **所有 `.ps1` 必须 UTF-8 with BOM。**
   PowerShell 5.1 把无 BOM 的 UTF-8 当 GBK 读，中文变乱码还会吃掉反引号导致解析失败。
   写文件后补 BOM：
   ```powershell
   $t=[IO.File]::ReadAllText($p,[Text.Encoding]::UTF8)
   [IO.File]::WriteAllText($p,$t,(New-Object Text.UTF8Encoding($true)))
   ```

3. **绝不提交凭据。**
   `.gitignore` 已排除 `*.env` `*.pem` `*.key` `clash.yaml` `nodes.txt` `*.nkenc` `id_*`。
   新增任何凭据类文件，先确认已被忽略。

4. **幂等。** 重复执行不得重建凭据、不得覆盖已有证书。凭据从 `/etc/nodeking/credentials.env` 读，缺了才生成。

5. **先校验再启动。** 配置写完必须 `sing-box check` / `xray -test`，失败就 `die`，不允许带着坏配置重启服务。

6. **加固必须有自动回滚。** 关密码登录前必须布 10 分钟 systemd timer，否则可能把用户锁死。

## 引擎归属（改协议时必须遵守）

```bash
# install.sh 里的 split_by_engine()
--engine singbox → 全部进 SB_PROTOS
--engine dual    → reality 进 XR_PROTOS，其余进 SB_PROTOS
--engine xray    → 全部进 XR_PROTOS（仅 reality，其他协议直接 die）
```

## 加一个新协议，改 4 处

1. `inb_<name>()` —— 输出该协议的 sing-box inbound JSON（参考 `inb_hy2`）
2. `split_by_engine()` —— 决定它归哪个内核
3. `build_nodes_file()` —— 输出分享 URI
4. `gen_clash()` —— 输出 Clash proxy 块

若协议需要 TLS，在 `gen_cert()` 的 `case` 里加上它，否则不会生成证书。

## 怎么验证（改完必做）

```bash
bash -n install.sh                                  # 语法
sudo bash install.sh --engine dual --all --config-only   # 配置生成 + 双内核校验
```

`--config-only` 会隔离到 `/tmp/nodeking-test.*`，**不碰线上文件**，可以放心在跑着生产节点的机器上执行。

## 已知坑（都真实踩过）

| 坑 | 现象 | 正确做法 |
|---|---|---|
| `set -o pipefail` + `tr </dev/urandom \| head -c` | 脚本在随机数处静默退出（141） | 用有界读取：`head -c 512 /dev/urandom \| base64` |
| `$Host` 是 PowerShell 保留变量 | 参数绑定失败 | 参数名用 `$Server` |
| `$aes.IV` 在 `Dispose()` 之后取 | IV 拿不到，解密必挂 | Dispose 前先 `$iv = $aes.IV` |
| `$ErrorActionPreference='Stop'` + 原生命令 stderr | 第一个失败就中断（scp/ssh 常见） | 局部设 `Continue`，靠 `$LASTEXITCODE` 判断 |
| PS 把 `byte[]` 展开成字符串 | `$aes.Key` 赋值报 cannot convert | 显式 `[byte[]]$key = ...` |
| Xray 新版公钥标签变成 `Password (PublicKey):` | 解析不到公钥 | 用 `/PublicKey/` 匹配后取最后一个字段 |
| 两个内核抢同一端口 | 第二个服务起不来 | 端口按协议分开：reality 443，其余见 `P_*` 变量 |

## 禁止事项

- ❌ 不要提交真实 IP / 密码 / 私钥（示例一律用 `203.0.113.x`、`1.2.3.4`）
- ❌ 不要在 `--config-only` 路径里写 `/etc/*`
- ❌ 不要用 `install.sh` 覆盖用户已有的 `/etc/sing-box` 配置而不备份（`backup_existing()` 已处理，别绕过）
- ❌ 不要声称「已验证跑满」——性能结论必须给多流实测数据
