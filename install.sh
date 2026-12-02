#!/usr/bin/env bash
# =============================================================================
#  节点之王 · NodeKing
#  One-click deploy of mainstream proxy nodes + SSH hardening.
#  一个 sing-box 内核覆盖：Hysteria2 / VLESS-REALITY / Trojan / SS2022 / TUIC
#                          / SOCKS5 / AnyTLS
#
#  用法:
#    bash install.sh                         交互菜单
#    bash install.sh --all                   全部协议
#    bash install.sh --proto hy2,reality     指定协议
#    bash install.sh --proto hy2 --harden --gh-user yourname
#    bash install.sh --config-only           只生成并校验配置，不改系统
#    bash install.sh --uninstall             卸载
#    bash install.sh --help
# =============================================================================
set -euo pipefail

VERSION="1.0.0"
REPO="nodeking"

# ---------- 默认值 ----------
SB_DIR="/etc/sing-box"
SB_BIN="/usr/local/bin/sing-box"
SB_CONF="$SB_DIR/config.json"
CRED_FILE="$SB_DIR/credentials.env"
CLASH_FILE="$SB_DIR/clash.yaml"
CERT="$SB_DIR/cert.pem"
KEY="$SB_DIR/key.pem"

PROTOS=""
DO_TUNE=1
DO_HARDEN=0
DO_SERVICE=1
CONFIG_ONLY=0
UNINSTALL=0
PUBKEY=""
GH_USER=""
SNI="www.microsoft.com"
SB_VER=""

# 端口
P_HY2=${P_HY2:-8443}
P_REALITY=${P_REALITY:-443}
P_TROJAN=${P_TROJAN:-2087}
P_SS=${P_SS:-8388}
P_TUIC=${P_TUIC:-8445}
P_SOCKS=${P_SOCKS:-1080}
P_ANYTLS=${P_ANYTLS:-2088}

# ---------- 输出 ----------
if [ -t 1 ]; then
  C_R=$'\033[1;31m'; C_G=$'\033[1;32m'; C_Y=$'\033[1;33m'; C_C=$'\033[1;36m'; C_0=$'\033[0m'
else
  C_R=""; C_G=""; C_Y=""; C_C=""; C_0=""
fi
log()  { printf '%s[nodeking]%s %s\n' "$C_C" "$C_0" "$*"; }
ok()   { printf '  %s✓%s %s\n' "$C_G" "$C_0" "$*"; }
warn() { printf '  %s!%s %s\n' "$C_Y" "$C_0" "$*"; }
die()  { printf '%s[x]%s %s\n' "$C_R" "$C_0" "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
节点之王 · NodeKing — 一键部署主流代理节点 + SSH 密钥加固

用法:
  bash install.sh                         交互菜单
  bash install.sh --all                   全部协议
  bash install.sh --proto hy2,reality     指定协议
  bash install.sh --proto hy2 --harden --gh-user yourname
  bash install.sh --config-only           只生成并校验配置，不改系统
  bash install.sh --uninstall             卸载
  bash install.sh --help

参数:
  --proto LIST      协议，逗号分隔: hy2,reality,trojan,ss2022,tuic,socks5,anytls
  --all             启用全部协议
  --port NAME=N     自定义端口，如 --port hy2=9443 --port reality=8443
  --sni DOMAIN      REALITY 伪装域名（默认 www.microsoft.com）
  --harden          部署后加固 SSH（关密码登录）
  --pubkey "KEY"    加固时使用的公钥
  --gh-user NAME    加固时从 https://github.com/NAME.keys 拉取公钥
  --no-tune         跳过内核调优
  --config-only     只生成并校验配置，不安装服务、不改系统
  --uninstall       卸载 sing-box 与配置
  --sb-version VER  指定 sing-box 版本
  -h, --help        显示帮助
EOF
}

# ---------- 参数解析 ----------
parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --proto)   PROTOS="${2:-}"; shift 2 ;;
      --proto=*) PROTOS="${1#*=}"; shift ;;
      --all)     PROTOS="hy2,reality,trojan,ss2022,tuic,socks5,anytls"; shift ;;
      --port)
        kv="${2:-}"; shift 2
        k="${kv%%=*}"; v="${kv##*=}"
        case "$k" in
          hy2) P_HY2=$v;; reality) P_REALITY=$v;; trojan) P_TROJAN=$v;;
          ss2022) P_SS=$v;; tuic) P_TUIC=$v;; socks5) P_SOCKS=$v;; anytls) P_ANYTLS=$v;;
          *) die "未知端口名: $k" ;;
        esac ;;
      --port=*) kv="${1#*=}"; shift; k="${kv%%=*}"; v="${kv##*=}"
        case "$k" in
          hy2) P_HY2=$v;; reality) P_REALITY=$v;; trojan) P_TROJAN=$v;;
          ss2022) P_SS=$v;; tuic) P_TUIC=$v;; socks5) P_SOCKS=$v;; anytls) P_ANYTLS=$v;;
          *) die "未知端口名: $k" ;;
        esac ;;
      --sni)     SNI="${2:-}"; shift 2 ;;
      --sni=*)   SNI="${1#*=}"; shift ;;
      --harden)  DO_HARDEN=1; shift ;;
      --pubkey)  PUBKEY="${2:-}"; shift 2 ;;
      --gh-user) GH_USER="${2:-}"; shift 2 ;;
      --no-tune) DO_TUNE=0; shift ;;
      --config-only) CONFIG_ONLY=1; DO_SERVICE=0; shift ;;
      --uninstall) UNINSTALL=1; shift ;;
      --sb-version) SB_VER="${2:-}"; shift 2 ;;
      -h|--help) usage; exit 0 ;;
      *) die "未知参数: $1（用 --help 查看）" ;;
    esac
  done
}

# ---------- 交互菜单 ----------
interactive_menu() {
  echo
  echo "  节点之王 NodeKing v$VERSION"
  echo "  ─────────────────────────────"
  echo "  1) Hysteria2        跨境最快（QUIC/brutal）"
  echo "  2) VLESS-REALITY    抗封锁最强（TCP）"
  echo "  3) Trojan           TLS 伪装"
  echo "  4) Shadowsocks 2022 经典 AEAD"
  echo "  5) TUIC v5          QUIC"
  echo "  6) SOCKS5           极简/内网"
  echo "  7) AnyTLS           新协议，伪装好"
  echo "  8) 全部协议"
  echo "  ─────────────────────────────"
  printf '  选择（逗号分隔，如 1,2）：'
  read -r sel
  local m=""
  for n in $(echo "$sel" | tr ',' ' '); do
    case "$n" in
      1) m="$m,hy2";; 2) m="$m,reality";; 3) m="$m,trojan";;
      4) m="$m,ss2022";; 5) m="$m,tuic";; 6) m="$m,socks5";; 7) m="$m,anytls";;
      8) m="$m,hy2,reality,trojan,ss2022,tuic,socks5,anytls";;
      *) die "无效选项: $n";;
    esac
  done
  PROTOS="${m#,}"
  printf '  部署后加固 SSH（关密码登录）？[y/N] '  read -r h
  case "$h" in y|Y) DO_HARDEN=1;; esac
  if [ "$DO_HARDEN" = 1 ] && [ -z "$PUBKEY" ] && [ -z "$GH_USER" ]; then
    printf '  你的公钥（粘贴 ssh-ed25519 ...）或 GitHub 用户名：'
    read -r pk
    case "$pk" in
      ssh-*) PUBKEY="$pk";;
      "") warn "未提供公钥，跳过加固"; DO_HARDEN=0;;
      *) GH_USER="$pk";;
    esac
  fi
}

# ---------- 环境检查 ----------
check_env() {
  [ "$(id -u)" = "0" ] || die "请用 root 运行"
  [ -r /etc/os-release ] || die "无法识别系统"
  . /etc/os-release
  case "${ID:-}" in
    ubuntu|debian) : ;;
    *) warn "未在 Ubuntu/Debian 上测试（当前: ${ID:-unknown}），继续" ;;
  esac
  ARCH="$(dpkg --print-architecture 2>/dev/null || uname -m)"
  case "$ARCH" in amd64|arm64) : ;; *) die "不支持的架构: $ARCH" ;; esac
  command -v curl >/dev/null || die "缺少 curl"
  command -v openssl >/dev/null || die "缺少 openssl"
}

need() {
  # 统一逗号/空格分隔
  PROTOS="$(printf '%s' "$PROTOS" | tr ',' ' ' | tr -s ' ' | sed 's/^ //; s/ $//')"
  for p in $PROTOS; do
    case "$p" in
      hy2|reality|trojan|ss2022|tuic|socks5|anytls) : ;;
      *) die "未知协议: $p" ;;
    esac
  done
  [ -n "$PROTOS" ] || die "未指定协议（--proto 或 --all）"
}

# ---------- 安装 sing-box ----------
install_singbox() {
  log "安装 sing-box"
  if [ -x "$SB_BIN" ] && "$SB_BIN" version >/dev/null 2>&1; then
    ok "已存在: $("$SB_BIN" version | head -1)"
    return
  fi
  local ver="$SB_VER"
  if [ -z "$ver" ]; then
    ver="$(curl -fsSL --max-time 20 https://api.github.com/repos/SagerNet/sing-box/releases/latest 2>/dev/null \
          | grep -oP '"tag_name":\s*"v\K[^"]+' | head -1 || true)"
  fi
  [ -n "$ver" ] || ver="1.10.0"
  ok "版本 v$ver ($ARCH)"
  local tmp; tmp=$(mktemp -d)
  local url="https://github.com/SagerNet/sing-box/releases/download/v${ver}/sing-box-${ver}-linux-${ARCH}.tar.gz"
  if curl -fsSL --max-time 180 -o "$tmp/sb.tgz" "$url"; then
    tar -xzf "$tmp/sb.tgz" -C "$tmp"
    install -m 0755 "$tmp/sing-box-${ver}-linux-${ARCH}/sing-box" "$SB_BIN"
    ok "已安装 $("$SB_BIN" version | head -1)"
  else
    warn "GitHub 下载失败，尝试官方 apt 源"
    bash -c "$(curl -fsSL --max-time 30 https://sing-box.app/deb-install.sh)" \
      || die "sing-box 安装失败"
    command -v sing-box >/dev/null && ln -sf "$(command -v sing-box)" "$SB_BIN"
  fi
  rm -rf "$tmp"
}

# ---------- 内核调优 ----------
tune_kernel() {
  log "内核调优 (BBR + fq)"
  cat >/etc/sysctl.d/99-nodeking.conf <<'EOF'
# ---- 拥塞控制 / 队列 ----
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
# ---- socket 缓冲（抬高长肥管道 BDP 上限）----
net.core.rmem_max = 134217728
net.core.wmem_max = 134217728
net.core.rmem_default = 1048576
net.core.wmem_default = 1048576
net.ipv4.tcp_rmem = 4096 87380 134217728
net.ipv4.tcp_wmem = 4096 65536 134217728
# ---- 吞吐辅助 ----
net.ipv4.tcp_fastopen = 3
net.ipv4.tcp_slow_start_after_idle = 0
net.ipv4.tcp_mtu_probing = 1
net.ipv4.tcp_sack = 1
net.ipv4.tcp_window_scaling = 1
net.ipv4.tcp_notsent_lowat = 131072
# ---- 连接容量 ----
net.core.somaxconn = 65535
net.core.netdev_max_backlog = 65535
net.ipv4.ip_local_port_range = 1024 65000
net.ipv4.tcp_max_syn_backlog = 8192
net.ipv4.tcp_tw_reuse = 1
fs.file-max = 1048576
EOF
  sysctl --system >/dev/null 2>&1 || warn "sysctl 应用有报错"
  grep -qF '* soft nofile 1048576' /etc/security/limits.conf 2>/dev/null || cat >>/etc/security/limits.conf <<'EOF'
* soft nofile 1048576
* hard nofile 1048576
root soft nofile 1048576
root hard nofile 1048576
EOF
  local cc qd
  cc=$(sysctl -n net.ipv4.tcp_congestion_control)
  qd=$(sysctl -n net.core.default_qdisc)
  [ "$cc" = bbr ] && ok "congestion_control=bbr" || warn "当前 cc=$cc"
  [ "$qd" = fq ]  && ok "qdisc=fq"              || warn "当前 qdisc=$qd"
}

# ---------- 凭据 ----------
# 注意：不要用 `tr </dev/urandom | head -c`——pipefail 下 head 提前退出会让 tr 吃 SIGPIPE(141)，
# 整个脚本会在 set -e 下静默死掉。改用有界读取。
rand_alnum() {
  local n="${1:-20}" s
  s=$(head -c 512 /dev/urandom | base64 | tr -dc 'A-Za-z0-9')
  printf '%s' "${s:0:n}"
}
rand_lower() {
  local n="${1:-8}"
  rand_alnum "$n" | tr 'A-Z' 'a-z'
}

gen_creds() {
  log "生成凭据"
  mkdir -p "$SB_DIR"
  # 复用已有凭据，保证幂等
  if [ -f "$CRED_FILE" ]; then . "$CRED_FILE"; fi

  SERVER_IP="$(curl -fsSL --max-time 8 https://api.ipify.org 2>/dev/null || true)"
  [ -n "$SERVER_IP" ] || SERVER_IP="$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{print $7; exit}')"
  [ -n "$SERVER_IP" ] || die "无法获取公网 IP，请用 --ip 指定"

  UUID="${UUID:-$("$SB_BIN" generate uuid)}"
  HY2_PASS="${HY2_PASS:-$(rand_alnum 20)}"
  TROJAN_PASS="${TROJAN_PASS:-$(rand_alnum 20)}"
  SS_PASS="${SS_PASS:-$("$SB_BIN" generate rand --base64 16)}"
  TUIC_UUID="${TUIC_UUID:-$("$SB_BIN" generate uuid)}"
  TUIC_PASS="${TUIC_PASS:-$(rand_alnum 20)}"
  SOCKS_USER="${SOCKS_USER:-$(rand_lower 8)}"
  SOCKS_PASS="${SOCKS_PASS:-$(rand_alnum 20)}"
  ANYTLS_PASS="${ANYTLS_PASS:-$(rand_alnum 20)}"

  if [ -z "${REALITY_PRIV:-}" ]; then
    local kp; kp=$("$SB_BIN" generate reality-keypair)
    REALITY_PRIV=$(echo "$kp" | awk '/PrivateKey/{print $2}')
    REALITY_PUB=$(echo "$kp" | awk '/PublicKey/{print $2}')
  fi
  SHORT_ID="${SHORT_ID:-$(openssl rand -hex 4)}"

  cat >"$CRED_FILE" <<EOF
SERVER_IP=$SERVER_IP
UUID=$UUID
HY2_PASS=$HY2_PASS
TROJAN_PASS=$TROJAN_PASS
SS_PASS=$SS_PASS
TUIC_UUID=$TUIC_UUID
TUIC_PASS=$TUIC_PASS
SOCKS_USER=$SOCKS_USER
SOCKS_PASS=$SOCKS_PASS
ANYTLS_PASS=$ANYTLS_PASS
REALITY_PRIV=$REALITY_PRIV
REALITY_PUB=$REALITY_PUB
SHORT_ID=$SHORT_ID
P_HY2=$P_HY2
P_REALITY=$P_REALITY
P_TROJAN=$P_TROJAN
P_SS=$P_SS
P_TUIC=$P_TUIC
P_SOCKS=$P_SOCKS
P_ANYTLS=$P_ANYTLS
SNI=$SNI
EOF
  chmod 600 "$CRED_FILE"
  ok "凭据已保存 $CRED_FILE"
}

# ---------- 证书 ----------
gen_cert() {
  need_tls=0
  for p in $PROTOS; do
    case "$p" in hy2|trojan|tuic|anytls) need_tls=1 ;; esac
  done
  [ "$need_tls" = 1 ] || return 0
  log "生成自签证书（10 年）"
  if [ -f "$CERT" ] && [ -f "$KEY" ]; then
    ok "证书已存在，复用"
    return
  fi
  openssl req -x509 -newkey rsa:2048 -nodes \
    -keyout "$KEY" -out "$CERT" -days 3650 \
    -subj "/CN=$SERVER_IP" \
    -addext "subjectAltName=IP:$SERVER_IP" >/dev/null 2>&1
  chmod 600 "$KEY"
  ok "证书已生成 (CN=$SERVER_IP)"
}

# ---------- 各协议 inbound JSON ----------
tls_block() {
  cat <<JSON
    "tls": {
      "enabled": true,
      "server_name": "$SERVER_IP",
      "alpn": ["h3"],
      "certificate_path": "$CERT",
      "key_path": "$KEY"
    }
JSON
}

inb_hy2() {
  cat <<JSON
  {
    "type": "hysteria2",
    "tag": "hy2-in",
    "listen": "0.0.0.0",
    "listen_port": $P_HY2,
    "up_mbps": 100,
    "down_mbps": 100,
    "ignore_client_bandwidth": false,
    "users": [ { "password": "$HY2_PASS" } ],
    "tls": {
      "enabled": true,
      "server_name": "$SERVER_IP",
      "alpn": ["h3"],
      "certificate_path": "$CERT",
      "key_path": "$KEY"
    }
  }
JSON
}

inb_reality() {
  cat <<JSON
  {
    "type": "vless",
    "tag": "reality-in",
    "listen": "0.0.0.0",
    "listen_port": $P_REALITY,
    "users": [ { "uuid": "$UUID", "flow": "xtls-rprx-vision" } ],
    "tls": {
      "enabled": true,
      "server_name": "$SNI",
      "reality": {
        "enabled": true,
        "handshake": { "server": "$SNI", "server_port": 443 },
        "private_key": "$REALITY_PRIV",
        "short_id": [ "$SHORT_ID" ]
      }
    }
  }
JSON
}

inb_trojan() {
  cat <<JSON
  {
    "type": "trojan",
    "tag": "trojan-in",
    "listen": "0.0.0.0",
    "listen_port": $P_TROJAN,
    "users": [ { "password": "$TROJAN_PASS" } ],
    "tls": {
      "enabled": true,
      "server_name": "$SERVER_IP",
      "certificate_path": "$CERT",
      "key_path": "$KEY"
    }
  }
JSON
}

inb_ss2022() {
  cat <<JSON
  {
    "type": "shadowsocks",
    "tag": "ss-in",
    "listen": "0.0.0.0",
    "listen_port": $P_SS,
    "method": "2022-blake3-aes-128-gcm",
    "password": "$SS_PASS"
  }
JSON
}

inb_tuic() {
  cat <<JSON
  {
    "type": "tuic",
    "tag": "tuic-in",
    "listen": "0.0.0.0",
    "listen_port": $P_TUIC,
    "users": [ { "uuid": "$TUIC_UUID", "password": "$TUIC_PASS" } ],
    "congestion_control": "bbr",
    "tls": {
      "enabled": true,
      "server_name": "$SERVER_IP",
      "alpn": ["h3"],
      "certificate_path": "$CERT",
      "key_path": "$KEY"
    }
  }
JSON
}

inb_socks5() {
  cat <<JSON
  {
    "type": "socks",
    "tag": "socks-in",
    "listen": "0.0.0.0",
    "listen_port": $P_SOCKS,
    "users": [ { "username": "$SOCKS_USER", "password": "$SOCKS_PASS" } ]
  }
JSON
}

inb_anytls() {
  cat <<JSON
  {
    "type": "anytls",
    "tag": "anytls-in",
    "listen": "0.0.0.0",
    "listen_port": $P_ANYTLS,
    "users": [ { "password": "$ANYTLS_PASS" } ],
    "tls": {
      "enabled": true,
      "server_name": "$SERVER_IP",
      "certificate_path": "$CERT",
      "key_path": "$KEY"
    }
  }
JSON
}

build_config() {
  log "生成配置"
  local out="${1:-$SB_CONF}"
  {
    echo '{'
    echo '  "log": { "level": "warn", "timestamp": true },'
    echo '  "inbounds": ['
    local first=1
    for p in $PROTOS; do
      [ $first -eq 1 ] || echo '  ,'
      first=0
      "inb_${p}"
    done
    echo '  ],'
    echo '  "outbounds": [ { "type": "direct", "tag": "direct" } ]'
    echo '}'
  } >"$out"

  if "$SB_BIN" check -c "$out"; then
    ok "配置校验通过"
  else
    die "配置校验失败: $out"
  fi
}

# ---------- systemd ----------
install_service() {
  log "安装 systemd 服务"
  cat >/etc/systemd/system/sing-box.service <<EOF
[Unit]
Description=NodeKing (sing-box) proxy service
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
ExecStart=$SB_BIN run -c $SB_CONF
Restart=on-failure
RestartSec=3
LimitNOFILE=1048576
NoNewPrivileges=true

[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload
  systemctl enable sing-box >/dev/null 2>&1
  systemctl restart sing-box
  sleep 1.5
  systemctl is-active --quiet sing-box && ok "服务运行中" || { journalctl -u sing-box -n 20 --no-pager; die "服务启动失败"; }
}

# ---------- 防火墙 ----------
open_firewall() {
  log "放行端口"
  local tcp_ports="22" udp_ports=""
  for p in $PROTOS; do
    case "$p" in
      hy2)     udp_ports="$udp_ports $P_HY2" ;;
      tuic)    udp_ports="$udp_ports $P_TUIC" ;;
      reality) tcp_ports="$tcp_ports $P_REALITY" ;;
      trojan)  tcp_ports="$tcp_ports $P_TROJAN" ;;
      ss2022)  tcp_ports="$tcp_ports $P_SS"; udp_ports="$udp_ports $P_SS" ;;
      socks5)  tcp_ports="$tcp_ports $P_SOCKS" ;;
      anytls)  tcp_ports="$tcp_ports $P_ANYTLS" ;;
    esac
  done
  if command -v ufw >/dev/null && ufw status 2>/dev/null | grep -q 'Status: active'; then
    for p in $tcp_ports; do ufw allow "$p"/tcp >/dev/null 2>&1 || true; done
    for p in $udp_ports; do ufw allow "$p"/udp >/dev/null 2>&1 || true; done
    ok "ufw 已放行"
  else
    ok "ufw 未启用（记得在云安全组放行）"
  fi
  for p in $tcp_ports; do iptables -I INPUT -p tcp --dport "$p" -j ACCEPT 2>/dev/null || true; done
  for p in $udp_ports; do iptables -I INPUT -p udp --dport "$p" -j ACCEPT 2>/dev/null || true; done
  ok "tcp:$tcp_ports  udp:${udp_ports:- 无}"
}

# ---------- Clash ----------
gen_clash() {
  log "生成 Clash 配置"
  {
    cat <<'YAML'
mixed-port: 7890
allow-lan: false
mode: rule
log-level: info
ipv6: false
unified-delay: true
tcp-concurrent: true
find-process-mode: off
profile:
  store-selected: true
  store-fake-ip: true
dns:
  enable: true
  ipv6: false
  enhanced-mode: fake-ip
  fake-ip-range: 198.18.0.1/16
  nameserver: [223.5.5.5, 119.29.29.29]
  fallback: [https://1.1.1.1/dns-query, https://8.8.8.8/dns-query]
proxies:
YAML
    for p in $PROTOS; do
      case "$p" in
        hy2) cat <<YAML
  - name: "HY2"
    type: hysteria2
    server: $SERVER_IP
    port: $P_HY2
    password: "$HY2_PASS"
    sni: $SERVER_IP
    skip-cert-verify: true
    alpn: [h3]
    up: "100 Mbps"
    down: "100 Mbps"
YAML
        ;;
        reality) cat <<YAML
  - name: "REALITY"
    type: vless
    server: $SERVER_IP
    port: $P_REALITY
    uuid: $UUID
    network: tcp
    udp: true
    tls: true
    flow: xtls-rprx-vision
    servername: $SNI
    client-fingerprint: chrome
    reality-opts:
      public-key: $REALITY_PUB
      short-id: "$SHORT_ID"
YAML
        ;;
        trojan) cat <<YAML
  - name: "TROJAN"
    type: trojan
    server: $SERVER_IP
    port: $P_TROJAN
    password: "$TROJAN_PASS"
    sni: $SERVER_IP
    skip-cert-verify: true
    udp: true
YAML
        ;;
        ss2022) cat <<YAML
  - name: "SS2022"
    type: ss
    server: $SERVER_IP
    port: $P_SS
    cipher: 2022-blake3-aes-128-gcm
    password: "$SS_PASS"
    udp: true
YAML
        ;;
        tuic) cat <<YAML
  - name: "TUIC"
    type: tuic
    server: $SERVER_IP
    port: $P_TUIC
    uuid: $TUIC_UUID
    password: "$TUIC_PASS"
    sni: $SERVER_IP
    alpn: [h3]
    skip-cert-verify: true
    congestion-controller: bbr
    udp-relay-mode: native
YAML
        ;;
        socks5) cat <<YAML
  - name: "SOCKS5"
    type: socks5
    server: $SERVER_IP
    port: $P_SOCKS
    username: $SOCKS_USER
    password: "$SOCKS_PASS"
    udp: true
YAML
        ;;
        anytls) cat <<YAML
  - name: "ANYTLS"
    type: anytls
    server: $SERVER_IP
    port: $P_ANYTLS
    password: "$ANYTLS_PASS"
    sni: $SERVER_IP
    skip-cert-verify: true
    udp: true
YAML
        ;;
      esac
    done
    cat <<'YAML'
proxy-groups:
  - name: "PROXY"
    type: select
    proxies: [AUTO, DIRECT]
  - name: "AUTO"
    type: url-test
    url: "http://www.gstatic.com/generate_204"
    interval: 300
    tolerance: 50
    proxies: []
rules:
  - GEOIP,CN,DIRECT
  - MATCH,PROXY
YAML
  } >"$CLASH_FILE"
  chmod 600 "$CLASH_FILE"
  ok "Clash 配置: $CLASH_FILE"
}

# ---------- 汇总 ----------
print_summary() {
  echo
  echo "══════════════════ 节点之王 · 部署结果 ══════════════════"
  echo " 服务器: $SERVER_IP"
  echo " 协议:   $PROTOS"
  echo "──────────────────────────────────────────────────────"
  for p in $PROTOS; do
    case "$p" in
      hy2) printf ' Hysteria2   hysteria2://%s@%s:%s/?sni=%s&insecure=1#HY2\n' "$HY2_PASS" "$SERVER_IP" "$P_HY2" "$SERVER_IP" ;;
      reality) printf ' REALITY     vless://%s@%s:%s?encryption=none&flow=xtls-rprx-vision&security=reality&sni=%s&fp=chrome&pbk=%s&sid=%s&type=tcp#REALITY\n' "$UUID" "$SERVER_IP" "$P_REALITY" "$SNI" "$REALITY_PUB" "$SHORT_ID" ;;
      trojan) printf ' Trojan      trojan://%s@%s:%s?sni=%s&allowInsecure=1#TROJAN\n' "$TROJAN_PASS" "$SERVER_IP" "$P_TROJAN" "$SERVER_IP" ;;
      ss2022) printf ' SS2022      ss://%s@%s:%s#SS2022\n' "$(printf '%s' "2022-blake3-aes-128-gcm:$SS_PASS" | base64 -w0)" "$SERVER_IP" "$P_SS" ;;
      tuic) printf ' TUIC        tuic://%s:%s@%s:%s?congestion_control=bbr&udp_relay_mode=native&alpn=h3&allow_insecure=1&sni=%s#TUIC\n' "$TUIC_UUID" "$TUIC_PASS" "$SERVER_IP" "$P_TUIC" "$SERVER_IP" ;;
      socks5) printf ' SOCKS5      socks5://%s:%s@%s:%s#SOCKS5\n' "$SOCKS_USER" "$SOCKS_PASS" "$SERVER_IP" "$P_SOCKS" ;;
      anytls) printf ' AnyTLS      anytls://%s@%s:%s?sni=%s&insecure=1#ANYTLS\n' "$ANYTLS_PASS" "$SERVER_IP" "$P_ANYTLS" "$SERVER_IP" ;;
    esac
  done
  echo "──────────────────────────────────────────────────────"
  echo " 凭据文件: $CRED_FILE"
  echo " Clash 配置: $CLASH_FILE"
  echo "══════════════════════════════════════════════════════"
  echo
  echo " 提示: UDP 协议(HY2/TUIC)需在云安全组放行对应 UDP 端口"
}

# ---------- SSH 加固 ----------
harden_ssh() {
  log "加固 SSH"
  local key="$PUBKEY"
  if [ -z "$key" ] && [ -n "$GH_USER" ]; then
    key=$(curl -fsSL --max-time 15 "https://github.com/${GH_USER}.keys" 2>/dev/null | head -1 || true)
  fi
  if [ -z "$key" ]; then
    warn "未提供公钥，跳过加固"
    return
  fi
  mkdir -p /root/.ssh && chmod 700 /root/.ssh
  touch /root/.ssh/authorized_keys && chmod 600 /root/.ssh/authorized_keys
  grep -qF "$key" /root/.ssh/authorized_keys || echo "$key" >>/root/.ssh/authorized_keys
  ok "公钥已安装"

  mkdir -p /etc/ssh/sshd_config.d
  grep -qE '^\s*Include\s+/etc/ssh/sshd_config\.d/\*\.conf' /etc/ssh/sshd_config || \
    sed -i '1i Include /etc/ssh/sshd_config.d/*.conf' /etc/ssh/sshd_config
  cp -n /etc/ssh/sshd_config "/etc/ssh/sshd_config.bak.$(date +%Y%m%d%H%M%S)" 2>/dev/null || true

  # 10 分钟自动回滚保险
  cat >/root/ssh-revert.sh <<'EOF'
#!/bin/bash
printf 'PubkeyAuthentication yes\nPasswordAuthentication yes\nPermitRootLogin yes\n' > /etc/ssh/sshd_config.d/99-nodeking.conf
sshd -t && (systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null)
echo "AUTO-REVERTED $(date -Is)" >> /root/ssh-revert.log
EOF
  chmod +x /root/ssh-revert.sh
  systemctl stop sshrevertsafe.timer 2>/dev/null || true
  systemd-run --unit=sshrevertsafe --on-active=600 /root/ssh-revert.sh >/dev/null 2>&1 \
    && ok "回滚保险已布防（10 分钟）" || warn "systemd-run 不可用，无自动回滚"

  cat >/etc/ssh/sshd_config.d/99-nodeking.conf <<'EOF'
PubkeyAuthentication yes
AuthorizedKeysFile .ssh/authorized_keys
PermitRootLogin prohibit-password
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitEmptyPasswords no
MaxAuthTries 3
LoginGraceTime 20
UseDNS no
X11Forwarding no
AllowAgentForwarding no
ClientAliveInterval 300
ClientAliveCountMax 2
EOF
  sshd -t && ok "sshd 配置合法" || { warn "配置非法，回滚"; /root/ssh-revert.sh; return 1; }
  systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null
  ok "密码登录已关闭"
  echo
  warn "请立刻用密钥另开一个窗口登录验证，成功后执行："
  echo "    systemctl stop sshrevertsafe.timer && rm -f /root/ssh-revert.sh"
}

# ---------- 卸载 ----------
do_uninstall() {
  log "卸载"
  systemctl stop sing-box 2>/dev/null || true
  systemctl disable sing-box 2>/dev/null || true
  rm -f /etc/systemd/system/sing-box.service
  systemctl daemon-reload
  rm -rf "$SB_DIR"
  rm -f "$SB_BIN"
  rm -f /etc/sysctl.d/99-nodeking.conf
  rm -f /etc/ssh/sshd_config.d/99-nodeking.conf
  ok "已卸载（SSH 加固配置也已移除）"
}

# ---------- main ----------
main() {
  parse_args "$@"
  if [ "$UNINSTALL" = 1 ]; then do_uninstall; exit 0; fi

  # --config-only：全部产物隔离到临时目录，绝不碰线上文件
  if [ "$CONFIG_ONLY" = 1 ]; then
    SB_DIR="$(mktemp -d /tmp/nodeking-test.XXXXXX)"
    SB_CONF="$SB_DIR/config.json"
    CRED_FILE="$SB_DIR/credentials.env"
    CLASH_FILE="$SB_DIR/clash.yaml"
    CERT="$SB_DIR/cert.pem"
    KEY="$SB_DIR/key.pem"
    DO_TUNE=0
    DO_HARDEN=0
    log "测试模式：产物写入 $SB_DIR"
  fi

  if [ -z "$PROTOS" ]; then
    if [ -t 0 ]; then interactive_menu; else die "非交互模式必须指定 --proto 或 --all"; fi
  fi
  need

  echo
  echo "  节点之王 NodeKing v$VERSION"
  echo

  check_env
  install_singbox
  [ "$DO_TUNE" = 1 ] && tune_kernel
  gen_creds
  gen_cert

  if [ "$CONFIG_ONLY" = 1 ]; then
    build_config "/tmp/nodeking-config.json"
    echo
    ok "配置已生成: /tmp/nodeking-config.json"
    head -c 400 "/tmp/nodeking-config.json"; echo
    exit 0
  fi

  build_config
  install_service
  open_firewall
  gen_clash
  print_summary

  if [ "$DO_HARDEN" = 1 ]; then harden_ssh || warn "SSH 加固未完成"; fi

  echo " 完成。"
}

main "$@"
