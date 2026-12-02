#!/usr/bin/env bash
# =============================================================================
#  节点之王 · NodeKing  v1.1
#  「最强形态」：每个协议都用最强实现
#    REALITY              → Xray-core（REALITY 原版实现）
#    HY2/TUIC/AnyTLS      → sing-box（Xray 不支持）
#    Trojan/SS2022/SOCKS5 → sing-box
#
#  用法:
#    bash install.sh                                   交互菜单
#    bash install.sh --engine dual --all               最强形态（双内核）
#    bash install.sh --engine dual --proto hy2,reality 只要最强的两个
#    bash install.sh --profile max --all               性能拉满档
#    bash install.sh --harden --gh-user yourname       顺带加固 SSH
#    bash install.sh --config-only                     只生成并校验配置
#    bash install.sh --uninstall                       卸载
#    bash install.sh --help
# =============================================================================
set -euo pipefail

VERSION="1.1.0"

# ---------- 路径 ----------
SB_DIR="/etc/sing-box";        SB_BIN="/usr/local/bin/sing-box"
SB_CONF="$SB_DIR/config.json"
XR_DIR="/usr/local/etc/xray";  XR_BIN="/usr/local/bin/xray"
XR_CONF="$XR_DIR/config.json"
NK_DIR="/etc/nodeking"
CRED_FILE="$NK_DIR/credentials.env"
NODES_FILE="$NK_DIR/nodes.txt"
CLASH_FILE="$NK_DIR/clash.yaml"
CERT="$NK_DIR/cert.pem"
KEY="$NK_DIR/key.pem"
BACKUP_ROOT="$NK_DIR/backups"

# ---------- 默认 ----------
ENGINE="singbox"
PROFILE="balanced"
PROTOS=""
DO_TUNE=1; DO_HARDEN=0; CONFIG_ONLY=0; UNINSTALL=0
PUBKEY=""; GH_USER=""
SNI="www.microsoft.com"
BW=100
SB_VER=""; XR_VER=""

P_HY2=8443; P_REALITY=443; P_TROJAN=2087; P_SS=8388
P_TUIC=8445; P_SOCKS=1080; P_ANYTLS=2088

SB_PROTOS=""; XR_PROTOS=""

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
节点之王 · NodeKing — 一键部署主流代理节点（最强形态）+ SSH 加固

用法:
  bash install.sh                                   交互菜单
  bash install.sh --engine dual --all               双内核最强形态
  bash install.sh --engine dual --proto hy2,reality 只要最强的两个
  bash install.sh --profile max --all               性能拉满档
  bash install.sh --config-only                     只生成并校验配置
  bash install.sh --uninstall                       卸载

引擎:
  --engine singbox   单内核（默认，省事）
  --engine dual      REALITY 用 Xray + 其余用 sing-box（最强，推荐）
  --engine xray      纯 Xray（仅支持 reality）

参数:
  --proto LIST       hy2,reality,trojan,ss2022,tuic,socks5,anytls
  --all              全部协议
  --profile NAME     balanced（默认）| max（大缓冲，适合 500M+）
  --bw N             Hysteria2 带宽 Mbps，默认 100（必须填真实值）
  --port NAME=N      改端口，如 --port hy2=9443
  --sni DOMAIN       REALITY 伪装域名，默认 www.microsoft.com
  --harden           部署后加固 SSH
  --pubkey "KEY"     加固用公钥
  --gh-user NAME     从 github.com/NAME.keys 拉公钥
  --no-tune          跳过内核调优
  --config-only      只生成并校验配置，不安装服务
  --uninstall        卸载
  --sb-version VER   指定 sing-box 版本
  --xray-version VER 指定 Xray 版本
  -h, --help         显示帮助
EOF
}

# ---------- 参数 ----------
set_port() {
  local kv="$1" k v
  k="${kv%%=*}"; v="${kv##*=}"
  [ -n "$v" ] || die "--port 格式应为 NAME=PORT"
  case "$k" in
    hy2) P_HY2=$v;; reality) P_REALITY=$v;; trojan) P_TROJAN=$v;;
    ss2022) P_SS=$v;; tuic) P_TUIC=$v;; socks5) P_SOCKS=$v;; anytls) P_ANYTLS=$v;;
    *) die "未知端口名: $k" ;;
  esac
}

parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --engine)  ENGINE="${2:-}"; shift 2 ;;
      --engine=*) ENGINE="${1#*=}"; shift ;;
      --profile) PROFILE="${2:-}"; shift 2 ;;
      --profile=*) PROFILE="${1#*=}"; shift ;;
      --proto)   PROTOS="${2:-}"; shift 2 ;;
      --proto=*) PROTOS="${1#*=}"; shift ;;
      --all)     PROTOS="hy2,reality,trojan,ss2022,tuic,socks5,anytls"; shift ;;
      --bw)      BW="${2:-100}"; shift 2 ;;
      --bw=*)    BW="${1#*=}"; shift ;;
      --port)    set_port "${2:-}"; shift 2 ;;
      --port=*)  set_port "${1#*=}"; shift ;;
      --sni)     SNI="${2:-}"; shift 2 ;;
      --sni=*)   SNI="${1#*=}"; shift ;;
      --harden)  DO_HARDEN=1; shift ;;
      --pubkey)  PUBKEY="${2:-}"; shift 2 ;;
      --gh-user) GH_USER="${2:-}"; shift 2 ;;
      --no-tune) DO_TUNE=0; shift ;;
      --config-only) CONFIG_ONLY=1; shift ;;
      --uninstall) UNINSTALL=1; shift ;;
      --sb-version) SB_VER="${2:-}"; shift 2 ;;
      --xray-version) XR_VER="${2:-}"; shift 2 ;;
      -h|--help) usage; exit 0 ;;
      *) die "未知参数: $1（用 --help 查看）" ;;
    esac
  done
}

interactive_menu() {
  echo
  echo "  节点之王 NodeKing v$VERSION"
  echo "  ─────────────────────────────"
  echo "  引擎:  1) sing-box 单内核   2) dual 双内核（最强，推荐）"
  printf '  选择引擎 [2]: '
  read -r e
  case "${e:-2}" in 1) ENGINE=singbox;; *) ENGINE=dual;; esac
  echo "  ─────────────────────────────"
  echo "  1 Hysteria2   2 REALITY   3 Trojan   4 SS2022"
  echo "  5 TUIC        6 SOCKS5    7 AnyTLS   8 全部"
  printf '  选择协议（逗号分隔）: '
  read -r sel
  local m="" n
  for n in $(echo "$sel" | tr ',' ' '); do
    case "$n" in
      1) m="$m hy2";; 2) m="$m reality";; 3) m="$m trojan";;
      4) m="$m ss2022";; 5) m="$m tuic";; 6) m="$m socks5";; 7) m="$m anytls";;
      8) m="$m hy2 reality trojan ss2022 tuic socks5 anytls";;
      *) die "无效选项: $n";;
    esac
  done
  PROTOS="$m"
  printf '  性能档位 1=balanced 2=max [1]: '
  read -r pf
  case "${pf:-1}" in 2) PROFILE=max;; *) PROFILE=balanced;; esac
  printf '  加固 SSH（关密码登录）？[y/N] '
  read -r h
  case "$h" in y|Y) DO_HARDEN=1;; esac
  if [ "$DO_HARDEN" = 1 ] && [ -z "$PUBKEY" ] && [ -z "$GH_USER" ]; then
    printf '  公钥或 GitHub 用户名: '
    read -r pk
    case "$pk" in
      ssh-*) PUBKEY="$pk";;
      "") warn "未提供公钥，跳过加固"; DO_HARDEN=0;;
      *) GH_USER="$pk";;
    esac
  fi
}

# ---------- 环境 ----------
check_env() {
  [ "$(id -u)" = "0" ] || die "请用 root 运行"
  . /etc/os-release 2>/dev/null || true
  case "${ID:-}" in
    ubuntu|debian) : ;;
    *) warn "未在 Ubuntu/Debian 测试（当前: ${ID:-unknown}），继续" ;;
  esac
  ARCH="$(dpkg --print-architecture 2>/dev/null || uname -m)"
  case "$ARCH" in
    amd64) XR_ARCH="64" ;;
    arm64) XR_ARCH="arm64-v8a" ;;
    *) die "不支持的架构: $ARCH" ;;
  esac
  command -v curl >/dev/null || die "缺少 curl"
  command -v openssl >/dev/null || die "缺少 openssl"
}

need() {
  PROTOS="$(printf '%s' "$PROTOS" | tr ',' ' ' | tr -s ' ' | sed 's/^ //; s/ $//')"
  [ -n "$PROTOS" ] || die "未指定协议（--proto 或 --all）"
  case "$ENGINE" in singbox|dual|xray) : ;; *) die "未知引擎: $ENGINE" ;; esac
  case "$PROFILE" in balanced|max) : ;; *) die "未知档位: $PROFILE" ;; esac
  local p
  for p in $PROTOS; do
    case "$p" in
      hy2|reality|trojan|ss2022|tuic|socks5|anytls) : ;;
      *) die "未知协议: $p" ;;
    esac
    if [ "$ENGINE" = xray ] && [ "$p" != reality ]; then
      die "xray 引擎仅支持 reality；混合部署请用 --engine dual"
    fi
  done
}

split_by_engine() {
  SB_PROTOS=""; XR_PROTOS=""
  local p
  for p in $PROTOS; do
    if [ "$ENGINE" = "dual" ] && [ "$p" = "reality" ]; then
      XR_PROTOS="$XR_PROTOS $p"
    elif [ "$ENGINE" = "xray" ]; then
      XR_PROTOS="$XR_PROTOS $p"
    else
      SB_PROTOS="$SB_PROTOS $p"
    fi
  done
  SB_PROTOS="${SB_PROTOS# }"; XR_PROTOS="${XR_PROTOS# }"
}

# ---------- 随机（避开 pipefail 下 SIGPIPE） ----------
rand_alnum() {
  local n="${1:-20}" s
  s=$(head -c 512 /dev/urandom | base64 | tr -dc 'A-Za-z0-9')
  printf '%s' "${s:0:n}"
}
rand_lower() { rand_alnum "${1:-8}" | tr 'A-Z' 'a-z'; }

# ---------- 安装内核 ----------
install_singbox() {
  [ -n "$SB_PROTOS" ] || return 0
  log "安装 sing-box"
  if [ -x "$SB_BIN" ] && "$SB_BIN" version >/dev/null 2>&1; then
    ok "已存在: $("$SB_BIN" version | head -1)"; return 0
  fi
  local ver="$SB_VER"
  [ -z "$ver" ] && ver="$(curl -fsSL --max-time 20 https://api.github.com/repos/SagerNet/sing-box/releases/latest 2>/dev/null \
        | grep -oP '"tag_name":\s*"v\K[^"]+' | head -1 || true)"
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
    bash -c "$(curl -fsSL --max-time 30 https://sing-box.app/deb-install.sh)" || die "sing-box 安装失败"
    command -v sing-box >/dev/null && ln -sf "$(command -v sing-box)" "$SB_BIN"
  fi
  rm -rf "$tmp"
}

install_xray() {
  [ -n "$XR_PROTOS" ] || return 0
  log "安装 Xray-core（REALITY 原版）"
  if [ -x "$XR_BIN" ] && "$XR_BIN" version >/dev/null 2>&1; then
    ok "已存在: $("$XR_BIN" version | head -1)"; return 0
  fi
  local tmp; tmp=$(mktemp -d)
  local url
  if [ -n "$XR_VER" ]; then
    url="https://github.com/XTLS/Xray-core/releases/download/v${XR_VER}/Xray-linux-${XR_ARCH}.zip"
  else
    url="https://github.com/XTLS/Xray-core/releases/latest/download/Xray-linux-${XR_ARCH}.zip"
  fi
  curl -fsSL --max-time 180 -o "$tmp/x.zip" "$url" || die "Xray 下载失败: $url"
  if command -v unzip >/dev/null; then
    unzip -oq "$tmp/x.zip" -d "$tmp"
  else
    ( cd "$tmp" && python3 -m zipfile -e x.zip . ) || die "解压失败（缺 unzip/python3）"
  fi
  install -m 0755 "$tmp/xray" "$XR_BIN"
  ok "已安装 $("$XR_BIN" version | head -1)"
  rm -rf "$tmp"
}

# ---------- 内核调优 ----------
tune_kernel() {
  log "内核调优（档位: $PROFILE）"
  local rmem=134217728 wmem=134217728 notsent=262144 udp_mem="32768 65536 131072"
  if [ "$PROFILE" = "max" ]; then
    rmem=268435456; wmem=268435456; notsent=1048576; udp_mem="65536 131072 262144"
  fi
  cat >/etc/sysctl.d/99-nodeking.conf <<EOF
# ===== TCP 拥塞控制 =====
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
# ===== 缓冲（BDP 上限）=====
net.core.rmem_max = $rmem
net.core.wmem_max = $wmem
net.core.rmem_default = 1048576
net.core.wmem_default = 1048576
net.ipv4.tcp_rmem = 4096 87380 $rmem
net.ipv4.tcp_wmem = 4096 65536 $wmem
# ===== QUIC/UDP 缓冲（HY2/TUIC 吃满带宽靠这个）=====
net.ipv4.udp_rmem_min = 16384
net.ipv4.udp_wmem_min = 16384
net.ipv4.udp_mem = $udp_mem
net.core.optmem_max = 131072
# ===== 吞吐辅助 =====
net.ipv4.tcp_fastopen = 3
net.ipv4.tcp_slow_start_after_idle = 0
net.ipv4.tcp_mtu_probing = 1
net.ipv4.tcp_sack = 1
net.ipv4.tcp_window_scaling = 1
net.ipv4.tcp_ecn = 1
net.ipv4.tcp_no_metrics_save = 1
net.ipv4.tcp_moderate_rcvbuf = 1
net.ipv4.tcp_notsent_lowat = $notsent
# ===== 连接容量 =====
net.core.somaxconn = 65535
net.core.netdev_max_backlog = 65535
net.ipv4.ip_local_port_range = 1024 65000
net.ipv4.tcp_max_syn_backlog = 8192
net.ipv4.tcp_tw_reuse = 1
fs.file-max = 2097152
EOF
  sysctl --system >/dev/null 2>&1 || warn "部分 sysctl 未生效"
  grep -qF '* soft nofile 1048576' /etc/security/limits.conf 2>/dev/null || cat >>/etc/security/limits.conf <<'EOF'
* soft nofile 1048576
* hard nofile 1048576
root soft nofile 1048576
root hard nofile 1048576
EOF
  local cc qd
  cc=$(sysctl -n net.ipv4.tcp_congestion_control); qd=$(sysctl -n net.core.default_qdisc)
  [ "$cc" = bbr ] && ok "cc=bbr" || warn "cc=$cc"
  [ "$qd" = fq ]  && ok "qdisc=fq" || warn "qdisc=$qd"
  ok "rmem_max=$(sysctl -n net.core.rmem_max)  udp_mem=$(sysctl -n net.ipv4.udp_mem)"
}

# ---------- 凭据 ----------
gen_reality_keypair() {
  if [ -x "$XR_BIN" ]; then
    local out priv pub
    out=$("$XR_BIN" x25519 2>/dev/null)
    priv=$(echo "$out" | awk -F': ' '/^PrivateKey/{print $2; exit}')
    # 新版标签 "Password (PublicKey):"，老版 "PublicKey:"
    pub=$(echo "$out"  | awk -F': ' '/PublicKey/{print $NF; exit}')
    [ -n "$priv" ] && [ -n "$pub" ] && { printf '%s\n%s\n' "$priv" "$pub"; return; }
  fi
  local out
  out=$("$SB_BIN" generate reality-keypair)
  printf '%s\n%s\n' \
    "$(echo "$out" | awk '/PrivateKey/{print $2}')" \
    "$(echo "$out" | awk '/PublicKey/{print $2}')"
}

gen_creds() {
  log "生成凭据"
  mkdir -p "$NK_DIR"
  # 从 v1.0 迁移已有凭据，避免重新生成导致断线
  if [ -f /etc/sing-box/credentials.env ] && [ ! -f "$CRED_FILE" ]; then
    cp /etc/sing-box/credentials.env "$CRED_FILE"
    ok "已从 v1.0 迁移凭据"
  fi
  [ -f "$CRED_FILE" ] && . "$CRED_FILE"

  SERVER_IP="${SERVER_IP:-$(curl -fsSL --max-time 8 https://api.ipify.org 2>/dev/null || true)}"
  [ -n "$SERVER_IP" ] || SERVER_IP="$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{print $7; exit}')"
  [ -n "$SERVER_IP" ] || die "无法获取公网 IP"

  UUID="${UUID:-$("$SB_BIN" generate uuid 2>/dev/null || "$XR_BIN" uuid)}"
  HY2_PASS="${HY2_PASS:-$(rand_alnum 20)}"
  TROJAN_PASS="${TROJAN_PASS:-$(rand_alnum 20)}"
  SS_PASS="${SS_PASS:-$("$SB_BIN" generate rand --base64 16 2>/dev/null || rand_alnum 16)}"
  TUIC_UUID="${TUIC_UUID:-$("$SB_BIN" generate uuid 2>/dev/null || "$XR_BIN" uuid)}"
  TUIC_PASS="${TUIC_PASS:-$(rand_alnum 20)}"
  SOCKS_USER="${SOCKS_USER:-$(rand_lower 8)}"
  SOCKS_PASS="${SOCKS_PASS:-$(rand_alnum 20)}"
  ANYTLS_PASS="${ANYTLS_PASS:-$(rand_alnum 20)}"

  if [ -z "${REALITY_PRIV:-}" ] || [ -z "${REALITY_PUB:-}" ]; then
    local kp
    kp="$(gen_reality_keypair)"
    REALITY_PRIV="$(echo "$kp" | sed -n 1p)"
    REALITY_PUB="$(echo "$kp"  | sed -n 2p)"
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
ENGINE=$ENGINE
BW=$BW
EOF
  chmod 600 "$CRED_FILE"
  ok "凭据: $CRED_FILE"
}

gen_cert() {
  local need_tls=0 p
  for p in $SB_PROTOS; do
    case "$p" in hy2|trojan|tuic|anytls) need_tls=1 ;; esac
  done
  [ "$need_tls" = 1 ] || return 0
  log "生成自签证书（10 年）"
  if [ -f "$CERT" ] && [ -f "$KEY" ]; then ok "复用已有证书"; return 0; fi
  openssl req -x509 -newkey rsa:2048 -nodes \
    -keyout "$KEY" -out "$CERT" -days 3650 \
    -subj "/CN=$SERVER_IP" -addext "subjectAltName=IP:$SERVER_IP" >/dev/null 2>&1
  chmod 600 "$KEY"
  ok "证书 CN=$SERVER_IP"
}

# ---------- 备份旧配置 ----------
backup_existing() {
  local src=() f
  for f in "$SB_CONF" "$XR_CONF"; do [ -f "$f" ] && src+=("$f"); done
  [ ${#src[@]} -eq 0 ] && return 0
  local d="$BACKUP_ROOT/$(date +%Y%m%d-%H%M%S)"
  mkdir -p "$d"
  for f in "${src[@]}"; do cp "$f" "$d/$(basename "$(dirname "$f")")-$(basename "$f")"; done
  ok "旧配置已备份: $d"
}

# ---------- sing-box 配置 ----------
inb_hy2() {
  cat <<JSON
  {
    "type": "hysteria2",
    "tag": "hy2-in",
    "listen": "0.0.0.0",
    "listen_port": $P_HY2,
    "up_mbps": $BW,
    "down_mbps": $BW,
    "ignore_client_bandwidth": false,
    "users": [ { "password": "$HY2_PASS" } ],
    "tls": { "enabled": true, "server_name": "$SERVER_IP", "alpn": ["h3"],
             "certificate_path": "$CERT", "key_path": "$KEY" }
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
    "tls": { "enabled": true, "server_name": "$SERVER_IP",
             "certificate_path": "$CERT", "key_path": "$KEY" }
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
    "tls": { "enabled": true, "server_name": "$SERVER_IP", "alpn": ["h3"],
             "certificate_path": "$CERT", "key_path": "$KEY" }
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
    "tls": { "enabled": true, "server_name": "$SERVER_IP",
             "certificate_path": "$CERT", "key_path": "$KEY" }
  }
JSON
}

build_sb_config() {
  [ -n "$SB_PROTOS" ] || return 0
  log "生成 sing-box 配置"
  mkdir -p "$SB_DIR"
  {
    echo '{'
    echo '  "log": { "level": "warn", "timestamp": true },'
    echo '  "inbounds": ['
    local first=1 p
    for p in $SB_PROTOS; do
      [ $first -eq 1 ] || echo '  ,'
      first=0
      "inb_${p}"
    done
    echo '  ],'
    echo '  "outbounds": [ { "type": "direct", "tag": "direct" } ]'
    echo '}'
  } >"$SB_CONF"
  "$SB_BIN" check -c "$SB_CONF" && ok "sing-box 配置校验通过" || die "sing-box 配置非法"
}

# ---------- Xray 配置 ----------
build_xr_config() {
  [ -n "$XR_PROTOS" ] || return 0
  log "生成 Xray 配置（REALITY）"
  mkdir -p "$XR_DIR"
  cat >"$XR_CONF" <<JSON
{
  "log": { "loglevel": "warning" },
  "inbounds": [
    {
      "tag": "reality-in",
      "listen": "0.0.0.0",
      "port": $P_REALITY,
      "protocol": "vless",
      "settings": {
        "clients": [ { "id": "$UUID", "flow": "xtls-rprx-vision" } ],
        "decryption": "none"
      },
      "streamSettings": {
        "network": "tcp",
        "security": "reality",
        "realitySettings": {
          "show": false,
          "dest": "$SNI:443",
          "xver": 0,
          "serverNames": [ "$SNI" ],
          "privateKey": "$REALITY_PRIV",
          "shortIds": [ "$SHORT_ID" ]
        }
      }
    }
  ],
  "outbounds": [ { "protocol": "freedom", "tag": "direct" } ]
}
JSON
  if "$XR_BIN" run -test -config "$XR_CONF" >/dev/null 2>&1; then
    ok "Xray 配置校验通过"
  elif "$XR_BIN" -test -config "$XR_CONF" >/dev/null 2>&1; then
    ok "Xray 配置校验通过"
  else
    "$XR_BIN" run -test -config "$XR_CONF" || true
    die "Xray 配置非法"
  fi
}

# ---------- systemd ----------
install_services() {
  if [ -n "$SB_PROTOS" ]; then
    log "安装 sing-box 服务"
    cat >/etc/systemd/system/sing-box.service <<EOF
[Unit]
Description=NodeKing sing-box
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
    sleep 1
    systemctl is-active --quiet sing-box && ok "sing-box 运行中" \
      || { journalctl -u sing-box -n 20 --no-pager; die "sing-box 启动失败"; }
  fi

  if [ -n "$XR_PROTOS" ]; then
    log "安装 Xray 服务"
    cat >/etc/systemd/system/xray.service <<EOF
[Unit]
Description=NodeKing Xray (REALITY)
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
ExecStart=$XR_BIN run -c $XR_CONF
Restart=on-failure
RestartSec=3
LimitNOFILE=1048576
NoNewPrivileges=true

[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
    systemctl enable xray >/dev/null 2>&1
    systemctl restart xray
    sleep 1
    systemctl is-active --quiet xray && ok "xray 运行中" \
      || { journalctl -u xray -n 20 --no-pager; die "xray 启动失败"; }
  fi
}

open_firewall() {
  log "放行端口"
  local tcp="22" udp="" p
  for p in $SB_PROTOS; do
    case "$p" in
      hy2) udp="$udp $P_HY2" ;;
      tuic) udp="$udp $P_TUIC" ;;
      trojan) tcp="$tcp $P_TROJAN" ;;
      ss2022) tcp="$tcp $P_SS"; udp="$udp $P_SS" ;;
      socks5) tcp="$tcp $P_SOCKS" ;;
      anytls) tcp="$tcp $P_ANYTLS" ;;
    esac
  done
  for p in $XR_PROTOS; do tcp="$tcp $P_REALITY"; done

  if command -v ufw >/dev/null && ufw status 2>/dev/null | grep -q 'Status: active'; then
    for p in $tcp; do ufw allow "$p"/tcp >/dev/null 2>&1 || true; done
    for p in $udp; do ufw allow "$p"/udp >/dev/null 2>&1 || true; done
    ok "ufw 已放行"
  else
    ok "ufw 未启用（云安全组需自行放行）"
  fi
  for p in $tcp; do iptables -I INPUT -p tcp --dport "$p" -j ACCEPT 2>/dev/null || true; done
  for p in $udp; do iptables -I INPUT -p udp --dport "$p" -j ACCEPT 2>/dev/null || true; done
  ok "tcp:$tcp"
  ok "udp:${udp:- 无}"
}

# ---------- 导出 ----------
build_nodes_file() {
  mkdir -p "$NK_DIR"
  {
    local p
    for p in $SB_PROTOS; do
      case "$p" in
        hy2) echo "hysteria2://$HY2_PASS@$SERVER_IP:$P_HY2/?sni=$SERVER_IP&insecure=1#HY2" ;;
        trojan) echo "trojan://$TROJAN_PASS@$SERVER_IP:$P_TROJAN?sni=$SERVER_IP&allowInsecure=1#TROJAN" ;;
        ss2022) echo "ss://$(printf '%s' "2022-blake3-aes-128-gcm:$SS_PASS" | base64 -w0)@$SERVER_IP:$P_SS#SS2022" ;;
        tuic) echo "tuic://$TUIC_UUID:$TUIC_PASS@$SERVER_IP:$P_TUIC?congestion_control=bbr&udp_relay_mode=native&alpn=h3&allow_insecure=1&sni=$SERVER_IP#TUIC" ;;
        socks5) echo "socks5://$SOCKS_USER:$SOCKS_PASS@$SERVER_IP:$P_SOCKS#SOCKS5" ;;
        anytls) echo "anytls://$ANYTLS_PASS@$SERVER_IP:$P_ANYTLS?sni=$SERVER_IP&insecure=1#ANYTLS" ;;
      esac
    done
    for p in $XR_PROTOS; do
      echo "vless://$UUID@$SERVER_IP:$P_REALITY?encryption=none&flow=xtls-rprx-vision&security=reality&sni=$SNI&fp=chrome&pbk=$REALITY_PUB&sid=$SHORT_ID&type=tcp#REALITY"
    done
  } >"$NODES_FILE"
  chmod 600 "$NODES_FILE"
}

gen_clash() {
  log "生成 Clash 配置"
  mkdir -p "$NK_DIR"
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
    local p
    for p in $SB_PROTOS; do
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
    up: "${BW} Mbps"
    down: "${BW} Mbps"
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
    for p in $XR_PROTOS; do
      cat <<YAML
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
  ok "Clash: $CLASH_FILE"
}

print_summary() {
  echo
  echo "══════════════ 节点之王 · 部署结果 ══════════════"
  echo " 服务器 : $SERVER_IP"
  echo " 引擎   : $ENGINE"
  echo "          sing-box → ${SB_PROTOS:-无}"
  echo "          xray     → ${XR_PROTOS:-无}"
  echo " 档位   : $PROFILE   HY2 带宽: ${BW} Mbps"
  echo "────────────────────────────────────────────────"
  cat "$NODES_FILE"
  echo "────────────────────────────────────────────────"
  echo " 凭据 : $CRED_FILE"
  echo " 节点 : $NODES_FILE"
  echo " Clash: $CLASH_FILE"
  echo "════════════════════════════════════════════════"
  echo
  echo " 下一步：在你自己电脑上把密钥拉回本地加密保存"
  echo "   bash tools/vault.sh --host $SERVER_IP --user root"
}

# ---------- SSH 加固 ----------
harden_ssh() {
  log "加固 SSH"
  local key="$PUBKEY"
  if [ -z "$key" ] && [ -n "$GH_USER" ]; then
    key=$(curl -fsSL --max-time 15 "https://github.com/${GH_USER}.keys" 2>/dev/null | head -1 || true)
  fi
  [ -n "$key" ] || { warn "无公钥，跳过加固"; return 0; }

  mkdir -p /root/.ssh && chmod 700 /root/.ssh
  touch /root/.ssh/authorized_keys && chmod 600 /root/.ssh/authorized_keys
  grep -qF "$key" /root/.ssh/authorized_keys || echo "$key" >>/root/.ssh/authorized_keys
  ok "公钥已安装"

  mkdir -p /etc/ssh/sshd_config.d
  grep -qE '^\s*Include\s+/etc/ssh/sshd_config\.d/\*\.conf' /etc/ssh/sshd_config || \
    sed -i '1i Include /etc/ssh/sshd_config.d/*.conf' /etc/ssh/sshd_config
  cp -n /etc/ssh/sshd_config "/etc/ssh/sshd_config.bak.$(date +%Y%m%d%H%M%S)" 2>/dev/null || true

  cat >/root/ssh-revert.sh <<'EOF'
#!/bin/bash
printf 'PubkeyAuthentication yes\nPasswordAuthentication yes\nPermitRootLogin yes\n' > /etc/ssh/sshd_config.d/99-nodeking.conf
sshd -t && (systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null)
echo "AUTO-REVERTED $(date -Is)" >> /root/ssh-revert.log
EOF
  chmod +x /root/ssh-revert.sh
  systemctl stop sshrevertsafe.timer 2>/dev/null || true
  systemd-run --unit=sshrevertsafe --on-active=600 /root/ssh-revert.sh >/dev/null 2>&1 \
    && ok "回滚保险已布防（10 分钟）" || warn "无自动回滚"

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
  sshd -t && ok "sshd 配置合法" || { warn "非法，回滚"; /root/ssh-revert.sh; return 1; }
  systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null
  ok "密码登录已关闭"
  warn "立刻用密钥另开窗口验证，成功后: systemctl stop sshrevertsafe.timer && rm -f /root/ssh-revert.sh"
}

do_uninstall() {
  log "卸载"
  local s
  for s in sing-box xray; do
    systemctl stop "$s" 2>/dev/null || true
    systemctl disable "$s" 2>/dev/null || true
    rm -f "/etc/systemd/system/$s.service"
  done
  systemctl daemon-reload
  rm -rf "$SB_DIR" "$XR_DIR" "$NK_DIR"
  rm -f "$SB_BIN" "$XR_BIN"
  rm -f /etc/sysctl.d/99-nodeking.conf
  rm -f /etc/ssh/sshd_config.d/99-nodeking.conf
  ok "已卸载"
}

main() {
  parse_args "$@"
  if [ "$UNINSTALL" = 1 ]; then do_uninstall; exit 0; fi

  if [ "$CONFIG_ONLY" = 1 ]; then
    local d; d="$(mktemp -d /tmp/nodeking-test.XXXXXX)"
    SB_DIR="$d/sing-box"; SB_CONF="$SB_DIR/config.json"
    XR_DIR="$d/xray";     XR_CONF="$XR_DIR/config.json"
    NK_DIR="$d"; CRED_FILE="$d/credentials.env"; NODES_FILE="$d/nodes.txt"
    CLASH_FILE="$d/clash.yaml"; CERT="$d/cert.pem"; KEY="$d/key.pem"
    BACKUP_ROOT="$d/backups"
    DO_TUNE=0; DO_HARDEN=0
    log "测试模式 → $d"
  fi

  if [ -z "$PROTOS" ]; then
    if [ -t 0 ]; then interactive_menu; else die "非交互需 --proto 或 --all"; fi
  fi
  need
  split_by_engine

  echo; echo "  节点之王 NodeKing v$VERSION"; echo

  check_env
  install_singbox
  install_xray
  if [ "$DO_TUNE" = 1 ]; then tune_kernel; fi
  gen_creds
  gen_cert
  backup_existing
  build_sb_config
  build_xr_config

  if [ "$CONFIG_ONLY" = 1 ]; then
    build_nodes_file; gen_clash
    echo; ok "产物目录: $NK_DIR"
    echo "--- nodes ---"; cat "$NODES_FILE"
    exit 0
  fi

  install_services
  open_firewall
  build_nodes_file
  gen_clash
  print_summary

  if [ "$DO_HARDEN" = 1 ]; then harden_ssh || warn "SSH 加固未完成"; fi
  echo " 完成。"
}

main "$@"
