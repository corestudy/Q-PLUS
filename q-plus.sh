#!/usr/bin/env bash
# ============================================================================
# q-plus.sh  —  Q-PLUS (sing-box / AdGuardHome / Teleproxy 跨发行版一键管理脚本)
#
# 兼容主流 Linux 发行版 (Debian / Ubuntu / CentOS / Rocky / Alma / Fedora /
# Alpine / Arch / openSUSE), 自动适配包管理器与 systemd / OpenRC:
#   * 一键全套部署: 自动依次执行 sing-box / 系统自动补丁重启 / 软件周更 / AGH / 规则 / Teleproxy / TP自更
#   * sing-box    : VLESS-Reality / Hysteria2 / TUIC v5 (SagerNet 官方内核, 无 Argo)
#   * 系统补丁    : 各发行版原生自动安全更新 (每日北京时间 07:00, 内核更新自动重启) + 漏洞扫描
#   * 软件自动更新: 每周日北京时间 07:00 (可自定义) 自动更新 sing-box / AGH / Teleproxy (失败回滚)
#   * 去广告 DNS  : AdGuardHome (127.0.0.1:5353) + adblockdns.txt + anti-AD (支持轻量模式)
#                   订阅前后自检 + 关键域名白名单 + DNS 看门狗 (异常自动切回系统 DNS)
#   * Teleproxy   : Telegram MTProto Docker 容器部署 + 独立镜像自动更新 (Direct-to-DC + Fake-TLS)
#   * 维护工具    : 需开放端口总览、配置备份/恢复、删备份清缓存、节点凭据重置、自动 Swap、日志查看
#
# 用法:  sudo bash q-plus.sh   (首次运行后可直接输入 q 或 Q, 支持 q status|update|backup|clean|links)
# ============================================================================
export LANG=C.UTF-8
export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_MODE=a

# ----------------------------- 常量 -----------------------------------------
SCRIPT_URL=https://raw.githubusercontent.com/corestudy/Q-PLUS/main/q-plus.sh
SHORTCUT_BIN=/usr/local/bin/q-plus.sh
WORK_DIR=/etc/sing-box
CONF_DIR=$WORK_DIR/conf
TPL_DIR=$WORK_DIR/dns-tpl
SB_BIN=$WORK_DIR/sing-box
SB_LOG_DIR=/var/log/sing-box
SB_LOG=$SB_LOG_DIR/sing-box.log
URL_FILE=$WORK_DIR/url.txt
STATE=$WORK_DIR/state.env

LIB_DIR=/usr/local/lib/sb
SCHED_ENV=$LIB_DIR/schedule.env
UPD_LOG=/var/log/sb-autoupdate.log
DNS_LOG=/var/log/sb-dns.log
VULN_LOG=/var/log/sb-vuln-scan.log
OS_UPD_LOG=/var/log/sb-os-upgrade.log

AGH_DIR=/opt/AdGuardHome
AGH_CURLRC=$AGH_DIR/.agh.curlrc
AGH_ENV=$AGH_DIR/.agh.env
AGH_INSTALL_URL=https://raw.githubusercontent.com/AdguardTeam/AdGuardHome/master/scripts/install.sh

TP_DIR=/etc/teleproxy
TP_DATA_DIR=$TP_DIR/data
TP_ENV=$TP_DIR/docker.env
TP_URL_FILE=$TP_DIR/url.txt
TP_NAME=teleproxy
TP_IMAGE_DEFAULT=ghcr.io/teleproxy/teleproxy:latest

REALITY_SNI=www.iij.ad.jp

# AdGuardHome 订阅的去广告规则 (名称|地址)
AGH_LISTS=(
    "adblockfilters (adblockdns)|https://raw.githubusercontent.com/217heidai/adblockfilters/main/rules/adblockdns.txt"
    "anti-AD|https://anti-ad.net/easylist.txt"
)
AGH_URL_ADBLOCKDNS=https://raw.githubusercontent.com/217heidai/adblockfilters/main/rules/adblockdns.txt
AGH_URL_ANTIAD=https://anti-ad.net/easylist.txt

# 可被状态文件覆盖的默认值
AGH_DNS_PORT=5353
AGH_WEB_PORT=3000
DNS_STRATEGY=prefer_ipv4
UPDATE_TIME=07:00          # 北京时间 (UTC+8), 与服务器所在时区无关
TP_UPDATE_TIME=07:00       # 北京时间 (UTC+8), Teleproxy 独立自动更新默认时间
CACHED_IP=""
AUTO_CORE=1
AUTO_AGH=1
AUTO_TP=1
AGH_RULE_MODE=full
BJ_OFFSET_MIN=480
DOW_NAMES=(Sun Mon Tue Wed Thu Fri Sat)
DOW_CN=(日 一 二 三 四 五 六)
BACKUP_DIR=/root/q-plus-backups

# ----------------------------- 输出/交互 (深浅终端自适应设计系统) -----------
C_RST='\033[0m'
C_BOLD='\033[1m'
C_DIM='\033[2m'
C_BRAND='\033[1;36m'
C_RULE='\033[0;36m'
C_BLUE='\033[1;34m'
C_CYAN='\033[1;36m'
C_GREEN='\033[1;32m'
C_YELLOW='\033[1;33m'
C_RED='\033[1;31m'

red()     { printf '\033[1;31m%s\033[0m\n' "$*"; }
green()   { printf '\033[1;32m%s\033[0m\n' "$*"; }
yellow()  { printf '\033[1;33m%s\033[0m\n' "$*"; }
purple()  { printf '\033[1;35m%s\033[0m\n' "$*"; }
skyblue() { printf '\033[1;36m%s\033[0m\n' "$*"; }

# ---- 响应式终端版面引擎 (纯 Bash CJK 显示宽度对齐, 零外部依赖) -------------
UI_UTF8=0
[ "$(printf '%d' "'中" 2>/dev/null)" = "20013" ] && UI_UTF8=1
UI_PANEL_W=76
UI_TWO_COL=1
UI_COL_W=37
UI_W=0

ui_init_layout() {
    local cols=80
    if [ -t 1 ] && command -v tput >/dev/null 2>&1; then
        cols=$(tput cols 2>/dev/null || echo 80)
    elif [ -n "${COLUMNS:-}" ]; then
        cols=$COLUMNS
    fi
    [[ $cols =~ ^[0-9]+$ ]] || cols=80
    if [ "$cols" -ge 78 ]; then
        UI_PANEL_W=76; UI_TWO_COL=1; UI_COL_W=37
    else
        UI_PANEL_W=56; UI_TWO_COL=0; UI_COL_W=54
    fi
}

# 计算纯文本终端显示宽度 -> 写入全局变量 UI_W (避免子 Shell 开销)
ui_measure() {
    local s=$1 i ch cp w=0 len=${#1}
    for ((i = 0; i < len; i++)); do
        ch=${s:i:1}
        printf -v cp '%d' "'$ch" 2>/dev/null || cp=63
        if [ "$UI_UTF8" -eq 1 ]; then
            if [ "$cp" -ge 11904 ]; then w=$((w + 2)); else w=$((w + 1)); fi
        else
            if [ "$cp" -ge 224 ]; then w=$((w + 2))
            elif [ "$cp" -ge 192 ] || [ "$cp" -lt 128 ]; then w=$((w + 1))
            fi
        fi
    done
    UI_W=$w
}

ui_spaces() {
    local n=$1
    [ "$n" -gt 0 ] && printf "%${n}s" ""
}

ui_pad_str() { # ui_pad_str TEXT TARGET_WIDTH (纯文本按终端显示宽度右补空格)
    local s=$1 tw=$2
    ui_measure "$s"
    printf '%s' "$s"
    ui_spaces $((tw - UI_W))
}

ui_hr() { # ui_hr [heavy|light]
    local style=${1:-heavy} ch='━' col=$C_RULE out="" i
    [ "$style" = light ] && { ch='─'; col=$C_DIM; }
    for ((i = 0; i < UI_PANEL_W; i++)); do out+=$ch; done
    printf " ${col}%s${C_RST}\n" "$out"
}

ui_banner() { # ui_banner LEFT_TITLE [RIGHT_HINT_PLAIN] [RIGHT_HINT_STYLED]
    local title=$1 rplain=${2:-} rstyled=${3:-} tw rw gap
    ui_init_layout
    ui_hr heavy
    ui_measure "$title"; tw=$UI_W
    if [ -n "$rplain" ]; then
        ui_measure "$rplain"; rw=$UI_W
        gap=$((UI_PANEL_W - 2 - tw - rw))
        [ "$gap" -lt 2 ] && gap=2
        printf "  ${C_BRAND}%s${C_RST}" "$title"
        ui_spaces "$gap"
        printf "%b\n" "${rstyled:-${C_DIM}${rplain}${C_RST}}"
    else
        printf "  ${C_BRAND}%s${C_RST}\n" "$title"
    fi
    ui_hr heavy
}

ui_sec() { # ui_sec 标题 [副标题]
    printf " ${C_CYAN}▸${C_RST} ${C_BOLD}${C_BLUE}%s${C_RST}" "$1"
    [ -n "${2:-}" ] && printf " ${C_DIM}(%s)${C_RST}" "$2"
    printf '\n'
}

ui_item_print() { # ui_item_print NUM LABEL [STYLE]
    local n=$1 label=$2 style=${3:-}
    case $style in
        accent) printf "${C_GREEN}[%2s]${C_RST} ${C_BOLD}${C_GREEN}%s${C_RST}" "$n" "$label" ;;
        danger) printf "${C_RED}[%2s]${C_RST} ${C_RED}%s${C_RST}" "$n" "$label" ;;
        muted)  printf "${C_DIM}[%2s] %s${C_RST}" "$n" "$label" ;;
        *)      printf "${C_CYAN}[%2s]${C_RST} %s" "$n" "$label" ;;
    esac
}

# 响应式双列菜单行: 宽终端 (>=78列) 双列精确对齐, 窄终端自动单列堆叠
ui_row2() { # ui_row2 N1 L1 S1 [N2 L2 S2]
    local n1=$1 l1=$2 s1=$3 n2=${4:-} l2=${5:-} s2=${6:-} pad
    if [ "$UI_TWO_COL" -eq 1 ] && [ -n "$n2" ]; then
        ui_measure "$l1"
        pad=$((UI_COL_W - 5 - UI_W))
        [ "$pad" -lt 2 ] && pad=2
        printf "   "
        ui_item_print "$n1" "$l1" "$s1"
        ui_spaces "$pad"
        ui_item_print "$n2" "$l2" "$s2"
        printf '\n'
    else
        printf "   "
        ui_item_print "$n1" "$l1" "$s1"
        printf '\n'
        if [ -n "$n2" ]; then
            printf "   "
            ui_item_print "$n2" "$l2" "$s2"
            printf '\n'
        fi
    fi
}

ui_row1() { # ui_row1 NUM LABEL [DESC] [STYLE] [LABEL_WIDTH]
    local n=$1 label=$2 desc=${3:-} style=${4:-} lw=${5:-0}
    printf "   "
    ui_item_print "$n" "$label" "$style"
    if [ -n "$desc" ]; then
        if [ "$lw" -gt 0 ]; then
            ui_measure "$label"
            ui_spaces $((lw - UI_W))
        fi
        printf "  ${C_DIM}— %s${C_RST}" "$desc"
    fi
    printf '\n'
}

# 紧凑资源占用条 (0-100%, 自动语义着色)
ui_bar() { # ui_bar PCT [WIDTH]
    local pct=${1:-0} width=${2:-8} filled empty col=$C_GREEN bar="" i
    [ "$pct" -lt 0 ] && pct=0
    [ "$pct" -gt 100 ] && pct=100
    filled=$(( (pct * width + 50) / 100 ))
    empty=$((width - filled))
    if [ "$pct" -ge 85 ]; then col=$C_RED
    elif [ "$pct" -ge 70 ]; then col=$C_YELLOW; fi
    for ((i = 0; i < filled; i++)); do bar+="█"; done
    printf "${col}%s${C_RST}" "$bar"
    bar=""
    for ((i = 0; i < empty; i++)); do bar+="░"; done
    printf "${C_DIM}%s${C_RST} %s%%" "$bar" "$pct"
}

ui_dot_on()  { printf "${C_GREEN}●${C_RST}"; }
ui_dot_off() { printf "${C_YELLOW}▲${C_RST}"; }
ui_dot_dim() { printf "${C_DIM}○${C_RST}"; }

ask_yn() { # ask_yn "提示 [Y/n]" 默认(y|n)
    local a
    read -rp "$1 " a
    a=${a:-$2}
    [[ $a =~ ^[Yy]$ ]]
}

pause() { read -rp "按回车返回..." _; }

AGH_TMP=$(mktemp)
trap 'rm -f "$AGH_TMP"' EXIT

# ----------------------------- 通用工具函数 ---------------------------------
get_hostname() {
    local h=""
    [ -r /etc/hostname ] && h=$(head -n 1 /etc/hostname | tr -d '[:space:]')
    [ -z "$h" ] && h=$(uname -n 2>/dev/null || echo vps)
    echo "$h"
}

# 纯 bash 将 ASCII 域名转为小写十六进制 (不依赖 od / xxd / hexdump)
str_to_hex() {
    local s=$1 i c out=""
    for ((i = 0; i < ${#s}; i++)); do
        c=${s:i:1}
        printf -v out '%s%02x' "$out" "'$c"
    done
    printf '%s\n' "$out"
}

# 跨发行版监听端口检测 (兼容 GNU/BusyBox ss 与 netstat)
port_in_use() { # port proto(tcp|udp)
    local p=$1 t=${2:0:1}
    if command -v ss >/dev/null 2>&1; then
        ss -ln"$t" 2>/dev/null | awk 'NR>1{print $4}' | grep -Eq "[:.]$p\$"
    elif command -v netstat >/dev/null 2>&1; then
        netstat -ln"$t" 2>/dev/null | awk 'NR>2{print $4}' | grep -Eq "[:.]$p\$"
    else
        return 1
    fi
}

list_listening() { # list_listening [grep_pattern]
    local pat=${1:-.}
    if command -v ss >/dev/null 2>&1; then
        ss -tulnp 2>/dev/null | grep -E "$pat" || ss -tuln 2>/dev/null | grep -E "$pat" || true
    elif command -v netstat >/dev/null 2>&1; then
        netstat -tulnp 2>/dev/null | grep -E "$pat" || netstat -tuln 2>/dev/null | grep -E "$pat" || true
    fi
}

# 纯 bash 随机选空闲端口 (不依赖 shuf)
USED_PORTS=" "
pick_port() { # pick_port 变量名 proto
    local __v=$1 proto=$2 p
    while :; do
        p=$((10000 + ((RANDOM << 15 | RANDOM) % 50001)))
        if ! port_in_use "$p" "$proto" && [[ $USED_PORTS != *" $p "* ]]; then
            USED_PORTS+="$p "
            printf -v "$__v" '%s' "$p"
            return
        fi
    done
}

# 通用随机字母数字串 (仅依赖 /dev/urandom 或 openssl)
rand_alnum() {
    local n=${1:-20} s=""
    if command -v openssl >/dev/null 2>&1; then
        s=$(openssl rand -base64 $((n * 2)) 2>/dev/null | tr -dc 'A-Za-z0-9' | cut -c1-"$n")
    fi
    if [ "${#s}" -lt "$n" ]; then
        s=$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom 2>/dev/null | head -c "$n")
    fi
    echo "$s"
}

rand_hex16() {
    if command -v openssl >/dev/null 2>&1; then
        openssl rand -hex 16 2>/dev/null && return 0
    fi
    od -An -tx1 -N 16 /dev/urandom 2>/dev/null | tr -d ' \n'
    echo
}

# 通用 DNS A 记录查询 (优先 dig, 回退 nslookup)
dns_query_a() { # dns_query_a domain port
    local d=$1 p=$2
    if command -v dig >/dev/null 2>&1; then
        dig +time=3 +tries=2 +short @127.0.0.1 -p "$p" "$d" A 2>/dev/null | grep -E '^[0-9]+\.' | head -n 1
    elif command -v nslookup >/dev/null 2>&1; then
        nslookup -port="$p" "$d" 127.0.0.1 2>/dev/null | awk '/^Address/{a=$2} END{if(a ~ /^[0-9]+\./ && a != "127.0.0.1") print a}'
    fi
}

dns_probe_agh() { # dns_probe_agh port
    local p=$1
    if command -v dig >/dev/null 2>&1; then
        dig +time=3 +tries=1 +noall +comments @127.0.0.1 -p "$p" www.cloudflare.com A 2>/dev/null | grep -q 'status: NOERROR'
    else
        [ -n "$(dns_query_a www.cloudflare.com "$p")" ]
    fi
}

# ----------------------------- 环境与发行版检测 -----------------------------
check_env() {
    [[ $EUID -eq 0 ]] || { red "请使用 root 运行 (sudo -i 或 su -)"; exit 1; }
    OS_ID=unknown; OS_PRETTY="Linux"
    if [ -r /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release
        OS_ID=${ID:-unknown}
        OS_PRETTY=${PRETTY_NAME:-$OS_ID}
    fi

    if command -v apt-get >/dev/null 2>&1; then PKG_MGR=apt
    elif command -v dnf >/dev/null 2>&1; then PKG_MGR=dnf
    elif command -v yum >/dev/null 2>&1; then PKG_MGR=yum
    elif command -v apk >/dev/null 2>&1; then PKG_MGR=apk
    elif command -v pacman >/dev/null 2>&1; then PKG_MGR=pacman
    elif command -v zypper >/dev/null 2>&1; then PKG_MGR=zypper
    else red "未检测到受支持的包管理器 (apt/dnf/yum/apk/pacman/zypper)"; exit 1
    fi

    if command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
        INIT_SYS=systemd
    elif command -v rc-service >/dev/null 2>&1; then
        INIT_SYS=openrc
    else
        red "未检测到受支持的服务管理器 (需要 systemd 或 OpenRC)"; exit 1
    fi
}

# ----------------------------- 通用包管理封装 -------------------------------
PKG_UPDATED=0
pkg_update() {
    [ "$PKG_UPDATED" -eq 1 ] && return 0
    case $PKG_MGR in
        apt)    apt-get update -qq || yellow "apt update 失败, 继续尝试安装" ;;
        dnf)    dnf -q makecache || true ;;
        yum)    yum -q makecache || true ;;
        apk)    apk update -q || yellow "apk update 失败, 继续尝试安装" ;;
        pacman) pacman -Sy --noconfirm >/dev/null || yellow "pacman -Sy 失败, 继续尝试安装" ;;
        zypper) zypper --non-interactive refresh >/dev/null 2>&1 || true ;;
    esac
    PKG_UPDATED=1
}

pkg_install_raw() {
    pkg_update
    case $PKG_MGR in
        apt)    apt-get install -y -qq --no-install-recommends -o Dpkg::Options::=--force-confold "$@" >/dev/null ;;
        dnf)    dnf install -y -q "$@" >/dev/null ;;
        yum)    yum install -y -q "$@" >/dev/null ;;
        apk)    apk add --no-cache -q "$@" >/dev/null ;;
        pacman) pacman -S --noconfirm --needed "$@" >/dev/null ;;
        zypper) zypper --non-interactive install --no-recommends "$@" >/dev/null ;;
    esac
}

# 逻辑包名映射: curl ca-certificates openssl jq tar iproute dnsutils
pkg_install() {
    local mapped=() p
    for p in "$@"; do
        case $p in
            iproute)
                case $PKG_MGR in
                    dnf|yum) mapped+=(iproute) ;;
                    *)       mapped+=(iproute2) ;;
                esac ;;
            dnsutils)
                case $PKG_MGR in
                    apt)     pkg_install_raw bind9-dnsutils 2>/dev/null || pkg_install_raw dnsutils; continue ;;
                    dnf|yum|zypper) mapped+=(bind-utils) ;;
                    apk)     mapped+=(bind-tools) ;;
                    pacman)  mapped+=(bind) ;;
                esac ;;
            *) mapped+=("$p") ;;
        esac
    done
    [ "${#mapped[@]}" -gt 0 ] && pkg_install_raw "${mapped[@]}"
    return 0
}

# ----------------------------- 通用服务管理封装 -----------------------------
svc_is_active() {
    local s=$1
    if [ "$INIT_SYS" = systemd ]; then
        systemctl is-active --quiet "$s" 2>/dev/null
    else
        rc-service "$s" status >/dev/null 2>&1
    fi
}

svc_status_text() {
    svc_is_active "$1" && echo "active" || echo "inactive"
}

svc_restart() {
    local s=$1
    if [ "$INIT_SYS" = systemd ]; then systemctl restart "$s"
    else rc-service "$s" restart; fi
}

svc_enable_now() {
    local s=$1
    if [ "$INIT_SYS" = systemd ]; then
        systemctl enable --now "$s" >/dev/null 2>&1
    else
        rc-update add "$s" default >/dev/null 2>&1
        rc-service "$s" start >/dev/null 2>&1
    fi
}

svc_disable_now() {
    local s=$1
    if [ "$INIT_SYS" = systemd ]; then
        systemctl disable --now "$s" >/dev/null 2>&1 || true
    else
        rc-service "$s" stop >/dev/null 2>&1 || true
        rc-update del "$s" default >/dev/null 2>&1 || true
    fi
}

# ----------------------------- 状态读写 -------------------------------------
load_state() {
    # shellcheck disable=SC1090
    [ -f "$STATE" ] && . "$STATE"
    # shellcheck disable=SC1090
    [ -f "$AGH_ENV" ] && . "$AGH_ENV"
    # shellcheck disable=SC1090
    [ -f "$SCHED_ENV" ] && . "$SCHED_ENV"
    # 旧版本的时间按服务器时区保存, 统一迁移为北京时间默认 07:00
    SCHED_LEGACY=0
    if [ -f "$SCHED_ENV" ] && ! grep -q '^UPDATE_TZ=bj' "$SCHED_ENV"; then
        UPDATE_TIME=07:00
        SCHED_LEGACY=1
    fi
    TP_SCHED_LEGACY=0
    if [ -f "$SCHED_ENV" ] && grep -q '^TP_UPDATE_TIME=' "$SCHED_ENV" && ! grep -q '^TP_UPDATE_TZ=bj' "$SCHED_ENV"; then
        TP_UPDATE_TIME=07:00
        TP_SCHED_LEGACY=1
    fi
    return 0
}

kv_set() { # kv_set FILE KEY VALUE [MODE]
    local f=$1 k=$2 v=$3 m=${4:-} tmp
    mkdir -p "$(dirname "$f")"
    tmp=$(mktemp)
    [ -f "$f" ] && grep -v "^${k}=" "$f" >"$tmp" 2>/dev/null || true
    printf '%s=%s\n' "$k" "$v" >>"$tmp"
    mv -f "$tmp" "$f"
    [ -n "$m" ] && chmod "$m" "$f"
}

set_state()   { kv_set "$STATE" "$1" "$2"; }
set_agh_env() { kv_set "$AGH_ENV" "$1" "$2" 600; }

get_ip() {
    if [ -n "$CACHED_IP" ]; then
        echo "$CACHED_IP"
        return 0
    fi
    local ip=""
    ip=$(curl -4 -fsS -m 5 https://api.ipify.org 2>/dev/null) || ip=$(curl -4 -fsS -m 5 https://ipv4.icanhazip.com 2>/dev/null) || true
    ip=${ip//[$'\r\n ']/}
    if [ -z "$ip" ]; then
        ip=$(curl -6 -fsS -m 5 https://api64.ipify.org 2>/dev/null) || true
        ip=${ip//[$'\r\n ']/}
        [ -n "$ip" ] && ip="[$ip]"
    fi
    [ -n "$ip" ] && CACHED_IP=$ip
    echo "$ip"
}

open_ports() { # 参数: 端口/协议 ...
    local r
    if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q '^Status: active'; then
        for r in "$@"; do ufw allow "$r" >/dev/null 2>&1; done
        green "ufw 已放行: $*"
    elif command -v firewall-cmd >/dev/null 2>&1 && svc_is_active firewalld; then
        for r in "$@"; do firewall-cmd --permanent --add-port="$r" >/dev/null 2>&1; done
        firewall-cmd --reload >/dev/null 2>&1
        green "firewalld 已放行: $*"
    else
        yellow "未检测到已启用的 ufw/firewalld, 系统内不修改防火墙。"
    fi
    yellow "若云厂商控制台有安全组/防火墙, 请手动放行: $*"
}

# 解析用户输入的时间: 空 -> 默认; 0-23 -> HH:00; H:MM / HH:MM -> HH:MM
parse_time() {
    local inp=${1:-} def=${2:-07:00} h m
    if [ -z "$inp" ]; then
        echo "$def"; return 0
    fi
    if [[ $inp =~ ^[0-9]{1,2}$ ]]; then
        h=$((10#$inp))
        if [ "$h" -ge 0 ] && [ "$h" -le 23 ]; then
            printf '%02d:00\n' "$h"; return 0
        fi
    elif [[ $inp =~ ^([0-9]{1,2}):([0-9]{2})$ ]]; then
        h=$((10#${BASH_REMATCH[1]}))
        m=$((10#${BASH_REMATCH[2]}))
        if [ "$h" -ge 0 ] && [ "$h" -le 23 ] && [ "$m" -ge 0 ] && [ "$m" -le 59 ]; then
            printf '%02d:%02d\n' "$h" "$m"; return 0
        fi
    fi
    return 1
}

# ---- 北京时间 (UTC+8) -> 服务器本地时间 换算 (不依赖 GNU date) ----------------
local_offset_min() { # 当前服务器 UTC 偏移 (分钟), 例 +0800 -> 480
    local z sign=1 hh mm
    z=$(date +%z 2>/dev/null); z=${z:-+0000}
    [ "${z:0:1}" = "-" ] && sign=-1
    hh=$((10#${z:1:2})); mm=$((10#${z:3:2}))
    echo $((sign * (hh * 60 + mm)))
}

# bj_to_local DOW(0-6|*) HH MM -> "DOW HH MM" (服务器本地时间, 跨日自动换算星期)
bj_to_local() {
    local dow=$1 hh=$((10#$2)) mm=$((10#$3)) delta total dshift=0
    delta=$(($(local_offset_min) - BJ_OFFSET_MIN))
    total=$((hh * 60 + mm + delta))
    while [ "$total" -lt 0 ]; do total=$((total + 1440)); dshift=$((dshift - 1)); done
    while [ "$total" -ge 1440 ]; do total=$((total - 1440)); dshift=$((dshift + 1)); done
    if [ "$dow" != "*" ]; then dow=$((((dow + dshift) % 7 + 7) % 7)); fi
    printf '%s %02d %02d\n' "$dow" $((total / 60)) $((total % 60))
}

# bj_oncalendar DOW(0-6|*) HH:MM -> systemd OnCalendar 表达式 (优先直接带 Asia/Shanghai 时区)
bj_oncalendar() {
    local dow=$1 hhmm=$2 out d h m
    if command -v systemd-analyze >/dev/null 2>&1 \
        && systemd-analyze calendar "*-*-* 07:00:00 Asia/Shanghai" >/dev/null 2>&1; then
        if [ "$dow" = "*" ]; then printf '*-*-* %s:00 Asia/Shanghai\n' "$hhmm"
        else printf '%s *-*-* %s:00 Asia/Shanghai\n' "${DOW_NAMES[$dow]}" "$hhmm"; fi
        return 0
    fi
    out=$(bj_to_local "$dow" "${hhmm%:*}" "${hhmm#*:}")
    read -r d h m <<<"$out"
    if [ "$d" = "*" ]; then printf '*-*-* %s:%s:00\n' "$h" "$m"
    else printf '%s *-*-* %s:%s:00\n' "${DOW_NAMES[$d]}" "$h" "$m"; fi
}

# bj_cron_fields DOW(0-6|*) HH:MM -> "MM HH * * DOW" (cron 用, 已换算为服务器本地时间)
bj_cron_fields() {
    local out d h m
    out=$(bj_to_local "$1" "${2%:*}" "${2#*:}")
    read -r d h m <<<"$out"
    printf '%s %s * * %s\n' "$m" "$h" "$d"
}

# 给现有 systemd 定时器写入"北京时间"覆盖配置 (drop-in)
set_bj_timer() { # set_bj_timer UNIT DOW(*|0-6) HH:MM RANDOM_DELAY
    [ "$INIT_SYS" = systemd ] || return 0
    local unit=$1 dow=$2 hhmm=$3 rnd=${4:-15m} d
    d=/etc/systemd/system/${unit}.d
    mkdir -p "$d"
    cat >"$d/q-plus.conf" <<EOF
[Timer]
OnCalendar=
OnCalendar=$(bj_oncalendar "$dow" "$hhmm")
RandomizedDelaySec=$rnd
Persistent=true
EOF
    systemctl daemon-reload
    systemctl restart "$unit" >/dev/null 2>&1 || true
}

# OpenRC / cron 通用定时任务读写 (按标记行精确替换)
cron_set() { # cron_set TAG "EXPR CMD"
    local tag=$1 entry=$2 tmp
    tmp=$(mktemp)
    (crontab -l 2>/dev/null || true) | grep -vE "# (sb|q)-plus:${tag}$" >"$tmp"
    printf '%s # q-plus:%s\n' "$entry" "$tag" >>"$tmp"
    crontab "$tmp" && rm -f "$tmp"
    if [ "$INIT_SYS" = openrc ]; then
        svc_enable_now crond 2>/dev/null || svc_enable_now cron 2>/dev/null || true
    fi
}

cron_del() { # cron_del TAG
    local tag=$1 tmp
    command -v crontab >/dev/null 2>&1 || return 0
    tmp=$(mktemp)
    (crontab -l 2>/dev/null || true) | grep -vE "# (sb|q)-plus:${tag}$" >"$tmp"
    crontab "$tmp" 2>/dev/null || true
    rm -f "$tmp"
}

cron_has() {
    command -v crontab >/dev/null 2>&1 && (crontab -l 2>/dev/null || true) | grep -qE "# (sb|q)-plus:${1}$"
}

# ============================================================================
# 辅助脚本 (写入 /usr/local/lib/sb, 供定时器/cron 与菜单共用, 跨发行版通用)
# ============================================================================
ensure_helpers() {
    load_state
    mkdir -p "$LIB_DIR"

    # ---- 1. 软件更新 (sing-box / AdGuardHome / Teleproxy Docker) + 漏洞扫描 --
    cat >"$LIB_DIR/autoupdate.sh" <<'HELPER_EOF'
#!/usr/bin/env bash
# sb-autoupdate: sing-box / AdGuardHome / Teleproxy(Docker) 更新 + 漏洞扫描
# 跨发行版通用 (systemd / OpenRC, apt / dnf / yum / apk / pacman / zypper)
# shellcheck disable=SC1090
export DEBIAN_FRONTEND=noninteractive LANG=C
WORK_DIR=/etc/sing-box
CONF_DIR=$WORK_DIR/conf
SB_BIN=$WORK_DIR/sing-box
AGH_DIR=/opt/AdGuardHome
CURLRC=$AGH_DIR/.agh.curlrc
AGH_ENV=$AGH_DIR/.agh.env
TP_ENV=/etc/teleproxy/docker.env
TP_DATA_DIR=/etc/teleproxy/data
TP_NAME=teleproxy
UPD_LOG=/var/log/sb-autoupdate.log
VULN_LOG=/var/log/sb-vuln-scan.log
AGH_WEB_PORT=3000
[ -f "$WORK_DIR/state.env" ] && . "$WORK_DIR/state.env"
[ -f "$AGH_ENV" ] && . "$AGH_ENV"
[ ! -f "$CURLRC" ] && [ -f "$WORK_DIR/agh.curlrc" ] && CURLRC=$WORK_DIR/agh.curlrc
[ -f /usr/local/lib/sb/schedule.env ] && . /usr/local/lib/sb/schedule.env

log() {
    local line
    line="[$(date '+%F %T')] $*"
    echo "$line"
    echo "$line" >>"$UPD_LOG" 2>/dev/null || true
    command -v logger >/dev/null 2>&1 && logger -t sb-autoupdate -- "$*" 2>/dev/null || true
}

trim_log() {
    if [ -f "$UPD_LOG" ] && [ "$(wc -l <"$UPD_LOG" 2>/dev/null || echo 0)" -gt 600 ]; then
        tail -n 400 "$UPD_LOG" >"$UPD_LOG.tmp" && mv -f "$UPD_LOG.tmp" "$UPD_LOG"
    fi
}

# 通用互斥锁 (有 flock 用 flock, 否则用原子目录锁)
LOCK_DIR=/run/sb-maint.lock.d
if command -v flock >/dev/null 2>&1; then
    exec 9>/run/sb-maint.lock
    flock -w 900 9 || { log "另一个维护任务正在运行, 退出"; exit 0; }
else
    if ! mkdir "$LOCK_DIR" 2>/dev/null; then
        old_pid=$(cat "$LOCK_DIR/pid" 2>/dev/null || echo 0)
        if [ "$old_pid" -gt 0 ] && kill -0 "$old_pid" 2>/dev/null; then
            log "另一个维护任务正在运行 (PID $old_pid), 退出"; exit 0
        fi
        rm -rf "$LOCK_DIR" && mkdir "$LOCK_DIR" || exit 0
    fi
    echo $$ >"$LOCK_DIR/pid"
    trap 'rm -rf "$LOCK_DIR"' EXIT
fi

if command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then INIT_SYS=systemd
elif command -v rc-service >/dev/null 2>&1; then INIT_SYS=openrc
else INIT_SYS=unknown; fi

svc_active() {
    if [ "$INIT_SYS" = systemd ]; then systemctl is-active --quiet "$1" 2>/dev/null
    elif [ "$INIT_SYS" = openrc ]; then rc-service "$1" status >/dev/null 2>&1
    else return 1; fi
}

svc_restart() {
    if [ "$INIT_SYS" = systemd ]; then systemctl restart "$1"
    elif [ "$INIT_SYS" = openrc ]; then rc-service "$1" restart; fi
}

# 通用版本比较 ($1 > $2 返回 0, 不依赖 GNU sort -V)
ver_gt() {
    awk -v a="$1" -v b="$2" 'BEGIN{
        na=split(a,va,"[.-]"); nb=split(b,vb,"[.-]"); n=(na>nb?na:nb)
        for(i=1;i<=n;i++){ x=va[i]+0; y=vb[i]+0; if(x>y) exit 0; if(x<y) exit 1 }
        exit 1
    }'
}

# curl 重试参数: 旧版 curl 不支持 --retry-all-errors 时自动降级
CURL_RETRY=(--retry 3 --retry-delay 3)
if curl --help all 2>/dev/null | grep -q -- '--retry-all-errors'; then
    CURL_RETRY+=(--retry-all-errors)
fi

# 大文件下载: 连接超时 15s, 速度低于 20KB/s 持续 30s 视为卡死; 失败后回退 HTTP/1.1 再试
dl() { # dl URL OUT
    local url=$1 out=$2 n
    for n in 1 2 3; do
        curl -fsSL --connect-timeout 15 --speed-limit 20480 --speed-time 30 -m 600 "${CURL_RETRY[@]}" -o "$out" "$url" && return 0
        log "下载失败 (第 ${n}/3 次, HTTP/2), 改用 HTTP/1.1 重试 ..."
        curl -fsSL --http1.1 --connect-timeout 15 --speed-limit 20480 --speed-time 30 -m 600 "${CURL_RETRY[@]}" -o "$out" "$url" && return 0
        sleep 5
    done
    return 1
}

case "$(uname -m)" in
    x86_64|amd64)  ARCH=amd64 ;;
    aarch64|arm64) ARCH=arm64 ;;
    armv7l)        ARCH=armv7 ;;
    i386|i686)     ARCH=386 ;;
    s390x)         ARCH=s390x ;;
    *) log "不支持的架构: $(uname -m)"; exit 1 ;;
esac

cur_ver() { "$SB_BIN" version 2>/dev/null | awk 'NR==1{print $3}'; }

update_core() { # install | update
    local mode=${1:-update} json ver url cur tmp new digest actual
    # 上次升级已验证服务运行正常, 清理旧内核备份 (约 80MB), 节省小硬盘空间
    [ "$mode" = update ] && svc_active sing-box && rm -f "$SB_BIN.bak"
    if [ "$mode" = update ] && [ ! -x "$SB_BIN" ]; then
        log "sing-box 未安装, 跳过"; return 0
    fi
    json=$(curl -fsSL "${CURL_RETRY[@]}" -m 30 -H 'Accept: application/vnd.github+json' \
        https://api.github.com/repos/SagerNet/sing-box/releases/latest) \
        || { log "无法获取 sing-box 最新版本信息"; return 1; }
    ver=$(jq -r '.tag_name // empty' <<<"$json"); ver=${ver#v}
    url=$(jq -r --arg s "linux-${ARCH}.tar.gz" \
        '[.assets[].browser_download_url | select(endswith($s))][0] // empty' <<<"$json")
    if [ -z "$ver" ] || [ -z "$url" ]; then log "解析 sing-box 版本信息失败"; return 1; fi
    digest=$(jq -r --arg s "linux-${ARCH}.tar.gz" \
        '[.assets[] | select(.browser_download_url | endswith($s)) | .digest][0] // empty' <<<"$json")

    if [ "$mode" = update ]; then
        cur=$(cur_ver)
        if [ "$cur" = "$ver" ]; then log "sing-box 已是最新 ($cur)"; return 0; fi
        if ! ver_gt "$ver" "$cur"; then
            log "当前版本 $cur 不低于最新稳定版 $ver, 跳过"; return 0
        fi
    fi

    tmp=$(mktemp -d) || return 1
    if ! dl "$url" "$tmp/sb.tgz"; then
        log "下载 sing-box $ver 失败 (已重试 3 轮, 将在下次定时任务再试)"; rm -rf "$tmp"; return 1
    fi
    if [[ $digest == sha256:* ]] && command -v sha256sum >/dev/null 2>&1; then
        actual=$(sha256sum "$tmp/sb.tgz" | awk '{print $1}')
        if [ "$actual" != "${digest#sha256:}" ]; then
            log "sing-box $ver SHA256 校验失败 (期望 ${digest#sha256:}, 实际 $actual), 放弃安装"
            rm -rf "$tmp"; return 1
        fi
    fi
    if ! tar -xzf "$tmp/sb.tgz" -C "$tmp"; then
        log "解压 sing-box $ver 失败"; rm -rf "$tmp"; return 1
    fi
    new=$(find "$tmp" -type f -name sing-box | head -n 1)
    if [ -z "$new" ] || ! chmod 755 "$new" || ! "$new" version >/dev/null 2>&1; then
        log "新内核无法运行"; rm -rf "$tmp"; return 1
    fi

    if [ "$mode" = install ]; then
        mkdir -p "$WORK_DIR"
        cp -f "$new" "$SB_BIN" && chmod 755 "$SB_BIN"
        rm -rf "$tmp"
        log "sing-box $ver 安装完成"; return 0
    fi

    if ! "$new" check -C "$CONF_DIR" >/dev/null 2>&1; then
        log "新内核 $ver 与现有配置不兼容 (check 失败), 放弃升级, 仍使用 $cur"
        rm -rf "$tmp"; return 1
    fi
    cp -p "$SB_BIN" "$SB_BIN.bak"
    cp -f "$new" "$SB_BIN.new" && chmod 755 "$SB_BIN.new" && mv -f "$SB_BIN.new" "$SB_BIN"
    rm -rf "$tmp"
    svc_restart sing-box; sleep 6
    if svc_active sing-box; then
        log "sing-box 已从 $cur 升级到 $ver (旧版本备份: $SB_BIN.bak, 下次检查确认正常后自动清理)"
    else
        log "升级后服务异常, 回滚到 $cur"
        mv -f "$SB_BIN.bak" "$SB_BIN"; svc_restart sing-box
        return 1
    fi
}

agh_get() { curl -fsS -K "$CURLRC" -m 15 "http://127.0.0.1:${AGH_WEB_PORT}/control$1" 2>/dev/null; }

update_agh() {
    if [ ! -x "$AGH_DIR/AdGuardHome" ] || [ ! -f "$CURLRC" ]; then log "AdGuardHome 未安装或无凭据, 跳过"; return 0; fi
    local base="http://127.0.0.1:${AGH_WEB_PORT}/control" info new can cur v
    info=$(curl -fsS -K "$CURLRC" -m 60 -H 'Content-Type: application/json' \
        -d '{"recheck_now":true}' "$base/version.json") \
        || { log "AdGuardHome API 不可用, 跳过"; return 1; }
    new=$(jq -r '.new_version // empty' <<<"$info")
    can=$(jq -r '.can_autoupdate // false' <<<"$info")
    cur=$(agh_get /status | jq -r '.version // empty')
    if [ -z "$new" ] || [ "$new" = "$cur" ]; then log "AdGuardHome 已是最新 ($cur)"; return 0; fi
    if [ "$can" != true ]; then log "AdGuardHome 有新版本 $new, 但不支持自动更新, 请手动处理"; return 0; fi
    cp -p "$AGH_DIR/AdGuardHome.yaml" "$AGH_DIR/AdGuardHome.yaml.bak" 2>/dev/null || true
    log "AdGuardHome $cur -> $new 更新中 (配置已备份为 AdGuardHome.yaml.bak)"
    curl -fsS -K "$CURLRC" -m 300 -X POST "$base/update" >/dev/null || { log "AdGuardHome 更新请求失败"; return 1; }
    for _ in $(seq 1 40); do
        sleep 3
        v=$(agh_get /status | jq -r '.version // empty')
        if [ -n "$v" ] && [ "$v" != "$cur" ]; then log "AdGuardHome 已更新到 $v"; return 0; fi
    done
    log "更新后 AdGuardHome 长时间未恢复, 请检查服务状态 (DNS 看门狗会临时切回系统 DNS)"
    return 1
}

update_teleproxy() {
    if [ ! -f "$TP_ENV" ] || ! command -v docker >/dev/null 2>&1; then
        log "Teleproxy (Docker) 未安装, 跳过"; return 0
    fi
    local TP_IMAGE="" TP_PORT="" TP_STATS_PORT="" TP_SECRET="" TP_EE_DOMAIN="" TP_EXT_IP=""
    # shellcheck disable=SC1090
    . "$TP_ENV"
    [ -n "$TP_IMAGE" ] || TP_IMAGE=ghcr.io/teleproxy/teleproxy:latest
    if ! docker inspect "$TP_NAME" >/dev/null 2>&1; then
        log "未找到容器 $TP_NAME, 跳过"; return 0
    fi
    local old_id new_id
    old_id=$(docker inspect -f '{{.Image}}' "$TP_NAME" 2>/dev/null)
    if ! docker pull "$TP_IMAGE" >/dev/null 2>&1; then
        log "拉取 Teleproxy 镜像 ($TP_IMAGE) 失败, 保持现有容器"; return 1
    fi
    new_id=$(docker image inspect -f '{{.Id}}' "$TP_IMAGE" 2>/dev/null)
    if [ -n "$old_id" ] && [ "$old_id" = "$new_id" ]; then
        log "Teleproxy 镜像已是最新 (${new_id:7:12})"; return 0
    fi

    log "Teleproxy 发现新镜像 (${old_id:7:12} -> ${new_id:7:12}), 重建容器中 ..."
    docker rm -f "${TP_NAME}-old" >/dev/null 2>&1 || true
    docker stop "$TP_NAME" >/dev/null 2>&1 || true
    docker rename "$TP_NAME" "${TP_NAME}-old" >/dev/null 2>&1 || { log "重命名旧容器失败"; docker start "$TP_NAME" >/dev/null 2>&1; return 1; }

    local args=(
        -d --name "$TP_NAME"
        --restart unless-stopped
        --log-opt max-size=5m --log-opt max-file=2
        -p "${TP_PORT}:443"
        -p "127.0.0.1:${TP_STATS_PORT}:8888"
        -v "${TP_DATA_DIR}:/opt/teleproxy/data"
        -e "PORT=443"
        -e "EXTERNAL_PORT=${TP_PORT}"
        -e "STATS_PORT=8888"
        -e "DIRECT_MODE=true"
        -e "WORKERS=1"
        -e "SECRET=${TP_SECRET}"
    )
    [ -n "$TP_EE_DOMAIN" ] && args+=(-e "EE_DOMAIN=${TP_EE_DOMAIN}")
    [ -n "$TP_EXT_IP" ]    && args+=(-e "EXTERNAL_IP=${TP_EXT_IP}")

    if docker run "${args[@]}" "$TP_IMAGE" >/dev/null 2>&1; then
        sleep 4
        if [ "$(docker inspect -f '{{.State.Running}}' "$TP_NAME" 2>/dev/null)" = "true" ]; then
            docker rm -f "${TP_NAME}-old" >/dev/null 2>&1 || true
            [ -n "$old_id" ] && docker rmi "$old_id" >/dev/null 2>&1 || true
            log "Teleproxy 已更新至新镜像 (${new_id:7:12}), 旧镜像已清理"
            return 0
        fi
    fi

    log "Teleproxy 新容器启动失败, 回滚到旧容器"
    docker rm -f "$TP_NAME" >/dev/null 2>&1 || true
    docker rename "${TP_NAME}-old" "$TP_NAME" >/dev/null 2>&1 || true
    docker start "$TP_NAME" >/dev/null 2>&1 || true
    return 1
}

scan_vuln() {
    local ID="" VERSION_CODENAME=""
    [ -r /etc/os-release ] && . /etc/os-release
    if [ "$ID" = debian ] && command -v apt-get >/dev/null 2>&1; then
        if ! command -v debsecan >/dev/null 2>&1; then
            apt-get update -qq >/dev/null 2>&1
            apt-get install -y -qq --no-install-recommends debsecan >/dev/null 2>&1 || { log "debsecan 安装失败"; return 1; }
            [ -f /etc/default/debsecan ] && sed -i 's/^REPORT=.*/REPORT=false/' /etc/default/debsecan
        fi
        local suite=${VERSION_CODENAME:-} total pk high rc=0
        [ -z "$suite" ] && command -v lsb_release >/dev/null 2>&1 && suite=$(lsb_release -sc 2>/dev/null)
        debsecan --suite "$suite" --only-fixed >"$VULN_LOG" 2>&1 || rc=$?
        if [ "$rc" -ne 0 ]; then
            if [ "$rc" -eq 137 ]; then
                log "debsecan 被系统 OOM 终止 (退出码 137, 内存不足; 建议为小内存 VPS 添加 Swap 后重试)"
            else
                log "debsecan 运行失败 (退出码 $rc), 请查看 $VULN_LOG"
            fi
            return 1
        fi
        total=$(grep -c '^CVE-' "$VULN_LOG" || true)
        pk=$(grep '^CVE-' "$VULN_LOG" | awk '{print $2}' | sort -u | wc -l)
        high=$(grep -c 'high urgency' "$VULN_LOG" || true)
        log "debsecan: 已有修复版本的漏洞 ${total} 条, 涉及 ${pk} 个软件包, 其中 high urgency ${high} 条 (详情: $VULN_LOG)"
        if [ "$total" -gt 0 ]; then
            echo "涉及的软件包 (条数 包名), 升级后应消失:"
            grep '^CVE-' "$VULN_LOG" | awk '{print $2}' | sort | uniq -c | sort -rn | head -n 20
        elif grep -qiE 'error|traceback' "$VULN_LOG"; then
            log "debsecan 运行出错, 请查看 $VULN_LOG"
        fi
    elif command -v apt-get >/dev/null 2>&1; then
        apt-get update -qq >/dev/null 2>&1
        apt list --upgradable 2>/dev/null | grep -i security >"$VULN_LOG" || true
        log "系统安全更新扫描 ($ID): 待装安全更新 $(wc -l <"$VULN_LOG") 项 (详情: $VULN_LOG)"
        [ -s "$VULN_LOG" ] && head -n 20 "$VULN_LOG" || echo "(没有待安装的安全更新)"
    elif command -v dnf >/dev/null 2>&1; then
        dnf -q updateinfo list security --available >"$VULN_LOG" 2>&1 || true
        log "dnf 安全公告扫描: 待装安全公告 $(grep -cE '^[A-Z0-9-]+' "$VULN_LOG" || true) 项 (详情: $VULN_LOG)"
        [ -s "$VULN_LOG" ] && head -n 25 "$VULN_LOG" || echo "(没有待安装的安全公告)"
    elif command -v yum >/dev/null 2>&1; then
        yum -q updateinfo list security >"$VULN_LOG" 2>&1 || true
        log "yum 安全公告扫描完成 (详情: $VULN_LOG)"
        [ -s "$VULN_LOG" ] && head -n 25 "$VULN_LOG" || echo "(没有待安装的安全公告)"
    elif command -v apk >/dev/null 2>&1; then
        apk update -q >/dev/null 2>&1 || true
        apk version -l '<' >"$VULN_LOG" 2>&1 || true
        log "apk 可升级软件包: $(grep -c '<' "$VULN_LOG" || true) 项 (详情: $VULN_LOG)"
        [ -s "$VULN_LOG" ] && head -n 25 "$VULN_LOG" || echo "(全部已是最新)"
    elif command -v zypper >/dev/null 2>&1; then
        zypper --non-interactive list-patches --category security >"$VULN_LOG" 2>&1 || true
        log "zypper 安全补丁扫描完成 (详情: $VULN_LOG)"
        head -n 25 "$VULN_LOG"
    elif command -v pacman >/dev/null 2>&1; then
        if command -v arch-audit >/dev/null 2>&1; then
            arch-audit >"$VULN_LOG" 2>&1 || true
            log "arch-audit 漏洞扫描完成 (详情: $VULN_LOG)"
        else
            pacman -Sy --noconfirm >/dev/null 2>&1 || true
            pacman -Qu >"$VULN_LOG" 2>&1 || true
            log "pacman 待升级软件包: $(wc -l <"$VULN_LOG") 项 (如需 CVE 扫描可安装 arch-audit, 详情: $VULN_LOG)"
        fi
        [ -s "$VULN_LOG" ] && head -n 25 "$VULN_LOG" || echo "(没有待升级软件包)"
    fi
    return 0
}

case "${1:-all}" in
    core-install) update_core install ;;
    core)         update_core update ;;
    agh)          update_agh ;;
    teleproxy)    update_teleproxy ;;
    scan)         scan_vuln ;;
    all)
        if [ "${AUTO_CORE:-1}" = 1 ]; then update_core update; else log "sing-box 已设为仅手动更新, 跳过 (菜单 12 可手动更新)"; fi
        if [ "${AUTO_AGH:-1}" = 1 ]; then update_agh; else log "AdGuardHome 已设为仅手动更新, 跳过 (菜单 13 可手动更新)"; fi
        if [ "${AUTO_TP:-1}" = 1 ]; then update_teleproxy; else log "Teleproxy 已设为仅手动更新, 跳过 (菜单 21 可手动更新)"; fi
        scan_vuln
        ;;
    *) echo "usage: $0 {core-install|core|agh|teleproxy|scan|all}"; exit 2 ;;
esac
trim_log
exit 0
HELPER_EOF

    # ---- 2. DNS 看门狗 (跨发行版通用) ----------------------------------------
    cat >"$LIB_DIR/dns-watchdog.sh" <<'HELPER_EOF'
#!/usr/bin/env bash
# sb-dns-watchdog: AdGuardHome 无响应时, 把 sing-box 的 DNS 切回系统 DNS; 恢复后自动切回。
# shellcheck disable=SC1090
WORK_DIR=/etc/sing-box
CONF_DIR=$WORK_DIR/conf
TPL_DIR=$WORK_DIR/dns-tpl
ACTIVE=$WORK_DIR/dns.active
FAILF=/run/sb-dns.fail
DNS_LOG=/var/log/sb-dns.log
AGH_DIR=/opt/AdGuardHome
AGH_DNS_PORT=5353
[ -f "$WORK_DIR/state.env" ] && . "$WORK_DIR/state.env"
[ -f "$AGH_DIR/.agh.env" ] && . "$AGH_DIR/.agh.env"

if command -v flock >/dev/null 2>&1; then
    exec 9>/run/sb-maint.lock
    flock -n 9 || exit 0
elif [ -d /run/sb-maint.lock.d ]; then
    exit 0
fi

log() {
    local line
    line="[$(date '+%F %T')] $*"
    echo "$line" >>"$DNS_LOG" 2>/dev/null || true
    command -v logger >/dev/null 2>&1 && logger -t sb-dns -- "$*" 2>/dev/null || true
    if [ -f "$DNS_LOG" ] && [ "$(wc -l <"$DNS_LOG" 2>/dev/null || echo 0)" -gt 500 ]; then
        tail -n 300 "$DNS_LOG" >"$DNS_LOG.tmp" && mv -f "$DNS_LOG.tmp" "$DNS_LOG"
    fi
}

svc_restart() {
    if command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
        systemctl restart "$1"
    elif command -v rc-service >/dev/null 2>&1; then
        rc-service "$1" restart
    fi
}

probe() {
    local d
    for d in www.cloudflare.com github.com; do
        if command -v dig >/dev/null 2>&1; then
            dig +time=3 +tries=1 +noall +comments @127.0.0.1 -p "$AGH_DNS_PORT" "$d" A 2>/dev/null \
                | grep -q 'status: NOERROR' && return 0
        elif command -v nslookup >/dev/null 2>&1; then
            nslookup -port="$AGH_DNS_PORT" "$d" 127.0.0.1 2>/dev/null \
                | awk '/^Address/{a=$2} END{if(a ~ /^[0-9]+\./ && a != "127.0.0.1") exit 0; exit 1}' && return 0
        fi
    done
    return 1
}

switch_to() { # agh | system
    [ -f "$TPL_DIR/$1.json" ] || return 1
    cp -f "$CONF_DIR/dns.json" /run/sb-dns.prev 2>/dev/null || true
    cp -f "$TPL_DIR/$1.json" "$CONF_DIR/dns.json"
    if "$WORK_DIR/sing-box" check -C "$CONF_DIR" >/dev/null 2>&1; then
        svc_restart sing-box
        echo "$1" >"$ACTIVE"
        log "sing-box DNS 已切换为: $1"
    else
        [ -f /run/sb-dns.prev ] && cp -f /run/sb-dns.prev "$CONF_DIR/dns.json"
        log "切换到 $1 后配置校验失败, 已还原"
    fi
}

active=$(cat "$ACTIVE" 2>/dev/null || echo system)
fail=$(cat "$FAILF" 2>/dev/null || echo 0)

if probe; then
    echo 0 >"$FAILF"
    [ "$active" = system ] && switch_to agh
else
    fail=$((fail + 1))
    echo "$fail" >"$FAILF"
    if [ "$active" = agh ] && [ "$fail" -ge 3 ]; then
        log "AdGuardHome 连续 ${fail} 次无响应, 尝试重启"
        "$AGH_DIR/AdGuardHome" -s restart >/dev/null 2>&1 || svc_restart AdGuardHome
        sleep 8
        if probe; then
            echo 0 >"$FAILF"; log "AdGuardHome 重启后恢复"
        else
            switch_to system
        fi
    fi
fi
exit 0
HELPER_EOF

    chmod 755 "$LIB_DIR/autoupdate.sh" "$LIB_DIR/dns-watchdog.sh"

    # ---- 3. systemd 定时器单元 (仅 systemd 系统写入; OpenRC 使用 cron) --------
    if [ "$INIT_SYS" = systemd ]; then
        local sched_time=${UPDATE_TIME:-07:00} sched_cal
        local tp_sched_time=${TP_UPDATE_TIME:-07:00} tp_sched_cal
        sched_cal=$(bj_oncalendar 0 "$sched_time")
        tp_sched_cal=$(bj_oncalendar 0 "$tp_sched_time")
        cat >/etc/systemd/system/sb-autoupdate.service <<EOF
[Unit]
Description=sing-box / AdGuardHome / Teleproxy auto update and vulnerability scan
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
Nice=10
ExecStart=$LIB_DIR/autoupdate.sh all
EOF
        cat >/etc/systemd/system/sb-autoupdate.timer <<EOF
[Unit]
Description=Weekly sing-box / AdGuardHome / Teleproxy update and vulnerability scan

[Timer]
OnCalendar=${sched_cal}
RandomizedDelaySec=5m
Persistent=true

[Install]
WantedBy=timers.target
EOF
        cat >/etc/systemd/system/sb-teleproxy-autoupdate.service <<EOF
[Unit]
Description=Teleproxy Docker image auto update
After=network-online.target docker.service
Wants=network-online.target

[Service]
Type=oneshot
Nice=10
ExecStart=$LIB_DIR/autoupdate.sh teleproxy
EOF
        cat >/etc/systemd/system/sb-teleproxy-autoupdate.timer <<EOF
[Unit]
Description=Weekly Teleproxy Docker image auto update

[Timer]
OnCalendar=${tp_sched_cal}
RandomizedDelaySec=5m
Persistent=true

[Install]
WantedBy=timers.target
EOF
        cat >/etc/systemd/system/sb-dns-watchdog.service <<EOF
[Unit]
Description=sing-box DNS watchdog (AdGuardHome fallback)

[Service]
Type=oneshot
ExecStart=$LIB_DIR/dns-watchdog.sh
EOF
        cat >/etc/systemd/system/sb-dns-watchdog.timer <<'EOF'
[Unit]
Description=Run sing-box DNS watchdog every minute

[Timer]
OnBootSec=2min
OnUnitActiveSec=1min
AccuracySec=10s

[Install]
WantedBy=timers.target
EOF
        systemctl daemon-reload
    fi
}

# ============================================================================
# sing-box 安装 / 配置 / 彻底卸载
# ============================================================================
write_dns_tpl() {
    load_state
    mkdir -p "$TPL_DIR"
    cat >"$TPL_DIR/system.json" <<EOF
{
  "dns": {
    "servers": [
      { "tag": "resolver", "type": "local" }
    ],
    "final": "resolver",
    "strategy": "$DNS_STRATEGY"
  }
}
EOF
    cat >"$TPL_DIR/agh.json" <<EOF
{
  "dns": {
    "servers": [
      {
        "tag": "resolver",
        "type": "udp",
        "server": "127.0.0.1",
        "server_port": $AGH_DNS_PORT
      }
    ],
    "final": "resolver",
    "strategy": "$DNS_STRATEGY"
  }
}
EOF
}

apply_dns() { # agh | system
    write_dns_tpl
    cp -f "$CONF_DIR/dns.json" /run/sb-dns.prev 2>/dev/null || true
    cp -f "$TPL_DIR/$1.json" "$CONF_DIR/dns.json"
    if "$SB_BIN" check -C "$CONF_DIR"; then
        svc_restart sing-box
        echo "$1" >"$WORK_DIR/dns.active"
        green "sing-box DNS 已切换为: $1"
    else
        red "配置校验失败, 已还原"
        [ -f /run/sb-dns.prev ] && cp -f /run/sb-dns.prev "$CONF_DIR/dns.json"
        return 1
    fi
}

gen_config() {
    mkdir -p "$SB_LOG_DIR"
    cat >"$CONF_DIR/log.json" <<EOF
{
  "log": {
    "disabled": false,
    "level": "warn",
    "output": "$SB_LOG",
    "timestamp": true
  }
}
EOF

    cat >"$CONF_DIR/inbounds.json" <<EOF
{
  "inbounds": [
    {
      "type": "vless",
      "tag": "vless-reality",
      "listen": "::",
      "listen_port": $vless_port,
      "users": [
        { "uuid": "$uuid", "flow": "xtls-rprx-vision" }
      ],
      "tls": {
        "enabled": true,
        "server_name": "$REALITY_SNI",
        "reality": {
          "enabled": true,
          "handshake": { "server": "$REALITY_SNI", "server_port": 443 },
          "private_key": "$private_key",
          "short_id": ["$short_id"]
        }
      }
    },
    {
      "type": "hysteria2",
      "tag": "hysteria2",
      "listen": "::",
      "listen_port": $hy2_port,
      "users": [
        { "password": "$uuid" }
      ],
      "ignore_client_bandwidth": false,
      "masquerade": "https://bing.com",
      "tls": {
        "enabled": true,
        "alpn": ["h3"],
        "min_version": "1.3",
        "max_version": "1.3",
        "certificate_path": "$WORK_DIR/cert.pem",
        "key_path": "$WORK_DIR/private.key"
      }
    },
    {
      "type": "tuic",
      "tag": "tuic",
      "listen": "::",
      "listen_port": $tuic_port,
      "users": [
        { "uuid": "$uuid", "password": "$uuid" }
      ],
      "congestion_control": "bbr",
      "tls": {
        "enabled": true,
        "alpn": ["h3"],
        "certificate_path": "$WORK_DIR/cert.pem",
        "key_path": "$WORK_DIR/private.key"
      }
    }
  ]
}
EOF

    cat >"$CONF_DIR/outbounds.json" <<EOF
{
  "outbounds": [
    { "type": "direct", "tag": "direct" }
  ]
}
EOF

    cat >"$CONF_DIR/route.json" <<EOF
{
  "route": {
    "default_domain_resolver": "resolver",
    "final": "direct"
  }
}
EOF

    write_dns_tpl
    cp -f "$TPL_DIR/system.json" "$CONF_DIR/dns.json"
    echo system >"$WORK_DIR/dns.active"
}

write_service() {
    if [ "$INIT_SYS" = systemd ]; then
        cat >/etc/systemd/system/sing-box.service <<EOF
[Unit]
Description=sing-box service
Documentation=https://sing-box.sagernet.org
After=network.target nss-lookup.target

[Service]
User=root
WorkingDirectory=$WORK_DIR
CapabilityBoundingSet=CAP_NET_ADMIN CAP_NET_BIND_SERVICE CAP_NET_RAW
AmbientCapabilities=CAP_NET_ADMIN CAP_NET_BIND_SERVICE CAP_NET_RAW
ExecStartPre=$SB_BIN check -C $CONF_DIR
ExecStart=$SB_BIN run -C $CONF_DIR
ExecReload=/bin/kill -HUP \$MAINPID
Restart=on-failure
RestartSec=5
LimitNOFILE=1048576

[Install]
WantedBy=multi-user.target
EOF
        systemctl daemon-reload
    else
        cat >/etc/init.d/sing-box <<EOF
#!/sbin/openrc-run
description="sing-box service"
command="$SB_BIN"
command_args="run -C $CONF_DIR"
command_background=true
pidfile="/run/sing-box.pid"

depend() {
    need net
    after AdGuardHome
}

start_pre() {
    $SB_BIN check -C $CONF_DIR
}
EOF
        chmod 755 /etc/init.d/sing-box
    fi

    if [ -d /etc/logrotate.d ]; then
        cat >/etc/logrotate.d/sing-box <<EOF
$SB_LOG_DIR/*.log {
    weekly
    size 5M
    rotate 2
    missingok
    notifempty
    compress
    delaycompress
    copytruncate
}
EOF
    fi
}

# shellcheck disable=SC2120
install_singbox() { # install_singbox [auto]
    local mode=${1:-interactive}
    if [ -x "$SB_BIN" ] && [ -f "$CONF_DIR/inbounds.json" ]; then
        yellow "检测到已安装 sing-box, 跳过安装。(如需重装请先卸载)"
        return 0
    fi
    purple "安装依赖 ..."
    pkg_install curl ca-certificates openssl jq tar iproute || { red "依赖安装失败"; return 1; }
    ensure_helpers
    mkdir -p "$CONF_DIR" "$SB_LOG_DIR"

    purple "下载 sing-box 官方内核 ..."
    bash "$LIB_DIR/autoupdate.sh" core-install || { red "sing-box 内核下载失败"; return 1; }

    local ip uuid keys private_key public_key short_id fp name
    local vless_port hy2_port tuic_port
    ip=$(get_ip)
    if [ -z "$ip" ]; then yellow "无法获取公网 IP, 链接中使用占位符 <服务器IP>"; ip='<服务器IP>'; fi
    if [[ $ip == \[* ]]; then set_state DNS_STRATEGY prefer_ipv6; else set_state DNS_STRATEGY prefer_ipv4; fi

    pick_port vless_port tcp
    pick_port hy2_port udp
    pick_port tuic_port udp

    uuid=$("$SB_BIN" generate uuid)
    keys=$("$SB_BIN" generate reality-keypair)
    private_key=$(awk '/PrivateKey:/ {print $2}' <<<"$keys")
    public_key=$(awk '/PublicKey:/ {print $2}' <<<"$keys")
    [ -n "$private_key" ] && [ -n "$public_key" ] || { red "生成 Reality 密钥失败"; return 1; }
    short_id=$(openssl rand -hex 4 2>/dev/null)
    [ -n "$short_id" ] || short_id=$(rand_hex16 | cut -c1-8)

    openssl ecparam -genkey -name prime256v1 -out "$WORK_DIR/private.key" 2>/dev/null
    openssl req -new -x509 -days 3650 -key "$WORK_DIR/private.key" -out "$WORK_DIR/cert.pem" -subj "/CN=www.bing.com" 2>/dev/null
    chmod 600 "$WORK_DIR/private.key"
    fp=$(openssl x509 -noout -fingerprint -sha256 -in "$WORK_DIR/cert.pem" | cut -d= -f2 | sed 's/:/%3A/g')

    load_state
    gen_config
    write_service
    open_ports "$vless_port/tcp" "$hy2_port/udp" "$tuic_port/udp"

    svc_enable_now sing-box
    sleep 2
    if ! svc_is_active sing-box; then
        red "sing-box 启动失败, 日志如下:"
        [ "$INIT_SYS" = systemd ] && journalctl -u sing-box -n 20 --no-pager 2>/dev/null || true
        [ -s "$SB_LOG" ] && tail -n 20 "$SB_LOG"
        return 1
    fi

    name=$(get_hostname)
    umask 077
    cat >"$URL_FILE" <<EOF
vless://${uuid}@${ip}:${vless_port}?encryption=none&flow=xtls-rprx-vision&security=reality&sni=${REALITY_SNI}&fp=firefox&pbk=${public_key}&sid=${short_id}&type=tcp&headerType=none#${name}-reality

hysteria2://${uuid}@${ip}:${hy2_port}/?sni=www.bing.com&insecure=1&pinSHA256=${fp}&alpn=h3&obfs=none#${name}-hy2

tuic://${uuid}:${uuid}@${ip}:${tuic_port}?sni=www.bing.com&congestion_control=bbr&udp_relay_mode=native&alpn=h3&allow_insecure=1#${name}-tuic
EOF
    umask 022
    green "sing-box 安装完成, 节点链接 (已保存到 $URL_FILE):"
    echo
    cat "$URL_FILE"
    echo

    if [ "$(get_swap_mb)" -eq 0 ] && [ "$(get_mem_mb)" -le 1024 ]; then
        local rec_sw; rec_sw=$(calc_swap_mb "$(get_mem_mb)")
        if [ "$mode" = auto ]; then
            purple "检测到本机内存较小 ($(get_mem_mb)Mi) 且无 Swap, 自动创建 ${rec_sw}Mi Swap 防 OOM ..."
            setup_swap auto || true
        elif ask_yn "检测到本机内存较小 ($(get_mem_mb)Mi) 且无 Swap, 是否自动创建 ${rec_sw}Mi Swap (上限 2G, 防 OOM)? [Y/n]" y; then
            setup_swap auto
        fi
    fi
    [ "$mode" = auto ] && return 0
    if ask_yn "是否开启系统安全补丁自动安装? [Y/n]" y; then enable_os_autoupdate; fi
    if ask_yn "是否开启每周日自动更新已装代理软件 (sing-box / AdGuardHome / Teleproxy)? [Y/n]" y; then enable_sw_autoupdate; fi
    if ask_yn "是否安装 AdGuardHome 去广告 (adblockdns + anti-AD)? [Y/n]" y; then setup_agh; fi
}

show_nodes() {
    if [ -f "$URL_FILE" ]; then cat "$URL_FILE"; else yellow "未找到节点信息, 请先安装"; fi
}

uninstall_singbox() {
    ask_yn "确认彻底卸载 sing-box (删除程序、配置、证书、logrotate 及全部日志)? [y/N]" n || return
    if [ -d "$AGH_DIR" ] && ask_yn "同时卸载 AdGuardHome (会删除其全部配置与日志)? [y/N]" n; then
        uninstall_agh
    fi
    svc_disable_now sing-box
    if [ "$INIT_SYS" = systemd ]; then
        systemctl disable --now sb-dns-watchdog.timer >/dev/null 2>&1 || true
        rm -f /etc/systemd/system/sing-box.service \
              /etc/systemd/system/sb-dns-watchdog.service \
              /etc/systemd/system/sb-dns-watchdog.timer
        rm -rf /etc/systemd/system/sing-box.service.d
    else
        rm -f /etc/init.d/sing-box
        cron_del dns-watchdog
    fi

    rm -f /etc/logrotate.d/sing-box \
          /run/sb-dns.fail /run/sb-dns.prev "$DNS_LOG" "$DNS_LOG.tmp"
    rm -rf "$WORK_DIR" "$SB_LOG_DIR" /var/lib/sing-box /tmp/sing-box*

    # 若不再保留 AdGuardHome 与 Teleproxy, 则一并清理自动更新辅助脚本与日志
    if [ ! -d "$AGH_DIR" ] && [ ! -f "$TP_ENV" ]; then
        if [ "$INIT_SYS" = systemd ]; then
            systemctl disable --now sb-autoupdate.timer >/dev/null 2>&1 || true
            rm -f /etc/systemd/system/sb-autoupdate.service /etc/systemd/system/sb-autoupdate.timer
        else
            cron_del autoupdate
        fi
        rm -f "$UPD_LOG" "$UPD_LOG.tmp" "$VULN_LOG" /run/sb-maint.lock
        rm -rf "$LIB_DIR" /run/sb-maint.lock.d
    else
        yellow "检测到 AdGuardHome 或 Teleproxy 仍在系统中, 保留每周自动更新任务。"
    fi

    if [ "$INIT_SYS" = systemd ]; then
        systemctl daemon-reload
        systemctl reset-failed sing-box sb-dns-watchdog sb-autoupdate 2>/dev/null || true
        if ask_yn "是否同时清空 systemd 历史日志 (journalctl --vacuum-time=1s, 会清除本机所有服务历史日志)? [y/N]" n; then
            journalctl --rotate >/dev/null 2>&1
            journalctl --vacuum-time=1s >/dev/null 2>&1
            green "已清理 systemd 历史日志"
        fi
    fi
    green "已彻底卸载 sing-box 及其全部文件与日志 (系统级自动安全更新设置保留)"
}

# ============================================================================
# 系统安全补丁 (跨发行版, 内核更新后自动重启) 与漏洞扫描
# ============================================================================
# shellcheck disable=SC2120
enable_os_autoupdate() { # enable_os_autoupdate [auto]
    local mode=${1:-interactive}
    case $PKG_MGR in
        apt)
            purple "配置 Debian/Ubuntu 系统安全补丁每日自动安装 (unattended-upgrades + needrestart + 自动重启) ..."
            pkg_install_raw unattended-upgrades needrestart || { red "安装失败"; return 1; }
            echo 'unattended-upgrades unattended-upgrades/enable_auto_updates boolean true' | debconf-set-selections 2>/dev/null || true
            cat >/etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
EOF
            cat >/etc/apt/apt.conf.d/52sb-unattended-upgrades <<'EOF'
Unattended-Upgrade::Remove-Unused-Kernel-Packages "true";
Unattended-Upgrade::Remove-Unused-Dependencies "true";
Unattended-Upgrade::Automatic-Reboot "true";
Unattended-Upgrade::Automatic-Reboot-WithUsers "true";
Unattended-Upgrade::Automatic-Reboot-Time "now";
EOF
            mkdir -p /etc/needrestart/conf.d
            echo "\$nrconf{restart} = 'a';" >/etc/needrestart/conf.d/50-sb-auto.conf
            set_bj_timer apt-daily.timer "*" 06:30 20m
            set_bj_timer apt-daily-upgrade.timer "*" 07:00 15m
            svc_enable_now apt-daily.timer
            svc_enable_now apt-daily-upgrade.timer
            green "系统安全补丁每日自动安装与自动重启已开启 (每日北京时间 07:00 前后, 先 06:30 刷新软件列表), 当前生效配置:"
            apt-config dump | grep -E 'APT::Periodic::(Update-Package-Lists|Unattended-Upgrade)|Unattended-Upgrade::(Remove-Unused|Automatic-Reboot)' | sed 's/^/  /'
            ;;
        dnf)
            purple "配置 RHEL/Rocky/Alma/Fedora 安全补丁自动安装 (dnf-automatic + 自动重启) ..."
            pkg_install_raw dnf-automatic || { red "dnf-automatic 安装失败"; return 1; }
            if [ -f /etc/dnf/automatic.conf ]; then
                sed -i 's/^upgrade_type.*/upgrade_type = security/' /etc/dnf/automatic.conf
                sed -i 's/^apply_updates.*/apply_updates = yes/' /etc/dnf/automatic.conf
            fi
            if [ "$INIT_SYS" = systemd ]; then
                mkdir -p /etc/systemd/system/dnf-automatic.service.d
                cat >/etc/systemd/system/dnf-automatic.service.d/sb-reboot.conf <<'EOF'
[Service]
ExecStartPost=/bin/sh -c 'dnf needs-restarting -r >/dev/null 2>&1; [ $? -eq 1 ] && systemctl reboot || true'
EOF
                systemctl daemon-reload
            fi
            set_bj_timer dnf-automatic.timer "*" 07:00 15m
            svc_enable_now dnf-automatic.timer
            green "dnf-automatic 安全补丁自动安装与自动重启已开启 (每日北京时间 07:00 前后)"
            ;;
        yum)
            purple "配置 CentOS/RHEL 安全补丁自动安装 (yum-cron + 自动重启) ..."
            pkg_install_raw yum-cron yum-utils || pkg_install_raw yum-cron || { red "yum-cron 安装失败"; return 1; }
            if [ -f /etc/yum/yum-cron.conf ]; then
                sed -i 's/^update_cmd.*/update_cmd = security/' /etc/yum/yum-cron.conf
                sed -i 's/^apply_updates.*/apply_updates = yes/' /etc/yum/yum-cron.conf
            fi
            if [ -d /etc/cron.daily ]; then
                cat >/etc/cron.daily/99-sb-reboot-check <<'EOF'
#!/bin/sh
if command -v needs-restarting >/dev/null 2>&1; then
    needs-restarting -r >/dev/null 2>&1
    [ $? -eq 1 ] && reboot
fi
EOF
                chmod 755 /etc/cron.daily/99-sb-reboot-check
            fi
            svc_enable_now yum-cron
            green "yum-cron 安全补丁自动安装与自动重启已开启"
            ;;
        apk)
            purple "配置 Alpine 每日自动更新与内核更新自动重启 (cron) ..."
            cron_set os-upgrade "$(bj_cron_fields '*' 07:00) /bin/sh -c 'apk update -q && apk upgrade >> $OS_UPD_LOG 2>&1 && { [ -d \"/lib/modules/\$(uname -r)\" ] || reboot; }'"
            green "已配置每日北京时间 07:00 自动执行 apk upgrade, 内核更新后自动重启 (日志: $OS_UPD_LOG)"
            ;;
        zypper)
            purple "配置 openSUSE 每日安全补丁自动安装与自动重启 ..."
            if [ "$INIT_SYS" = systemd ]; then
                cat >/etc/systemd/system/sb-os-upgrade.service <<EOF
[Unit]
Description=Daily openSUSE security patches with auto reboot
After=network-online.target
[Service]
Type=oneshot
ExecStart=/bin/sh -c 'zypper --non-interactive patch --category security >> $OS_UPD_LOG 2>&1; zypper needs-rebooting >/dev/null 2>&1; [ \$? -eq 102 ] && systemctl reboot || true'
EOF
                cat >/etc/systemd/system/sb-os-upgrade.timer <<EOF
[Unit]
Description=Run openSUSE security patches daily
[Timer]
OnCalendar=$(bj_oncalendar "*" 07:00)
Persistent=true
[Install]
WantedBy=timers.target
EOF
                systemctl daemon-reload
                systemctl enable --now sb-os-upgrade.timer >/dev/null 2>&1
            else
                cron_set os-upgrade "$(bj_cron_fields '*' 07:00) /bin/sh -c 'zypper --non-interactive patch --category security >> $OS_UPD_LOG 2>&1; zypper needs-rebooting >/dev/null 2>&1; [ \$? -eq 102 ] && reboot || true'"
            fi
            green "openSUSE 每日安全补丁自动安装与自动重启已开启 (每日北京时间 07:00, 日志: $OS_UPD_LOG)"
            ;;
        pacman)
            yellow "Arch Linux 为滚动发行版, 官方不建议无人值守自动全量升级 (pacman -Syu)。"
            if [ "$mode" != auto ]; then
                yellow "建议定期手动执行菜单第 7 项升级, 或确认要开启每周自动升级。"
                ask_yn "仍要开启每周日 07:00 (北京时间) 自动执行 pacman -Syu (内核更新后自动重启)? [y/N]" n || return 0
            fi
            cat >/etc/systemd/system/sb-os-upgrade.service <<EOF
[Unit]
Description=Weekly Arch Linux upgrade with auto reboot
After=network-online.target
[Service]
Type=oneshot
ExecStart=/bin/sh -c 'pacman -Syu --noconfirm >> $OS_UPD_LOG 2>&1 && { [ -d "/usr/lib/modules/\$(uname -r)" ] || systemctl reboot; }'
EOF
            cat >/etc/systemd/system/sb-os-upgrade.timer <<EOF
[Unit]
Description=Run Arch Linux upgrade weekly
[Timer]
OnCalendar=$(bj_oncalendar 0 07:00)
Persistent=true
[Install]
WantedBy=timers.target
EOF
            systemctl daemon-reload
            systemctl enable --now sb-os-upgrade.timer >/dev/null 2>&1
            green "Arch Linux 每周自动升级与自动重启已开启 (每周日北京时间 07:00, 日志: $OS_UPD_LOG)"
            ;;
    esac
    green "已配置自动重启: 每日自动安全更新涉及内核或核心组件时, 将自动重启 (reboot) 使更新生效。"
}

# shellcheck disable=SC2120
upgrade_now() { # upgrade_now [auto]
    local mode=${1:-interactive} need_reboot=0 rc=0
    purple "立即升级系统软件包并应用补丁 ($PKG_MGR) ..."
    case $PKG_MGR in
        apt)
            apt-get update && apt-get -y -o Dpkg::Options::=--force-confold upgrade || { red "apt upgrade 失败"; return 1; }
            PKG_UPDATED=1
            apt-get clean
            command -v needrestart >/dev/null 2>&1 || pkg_install_raw needrestart || true
            if command -v needrestart >/dev/null 2>&1; then
                needrestart -r a 2>/dev/null || true
                needrestart -b 2>/dev/null | grep -qE 'NEEDRESTART-KSTA: [23]' && need_reboot=1
            fi
            [ -f /var/run/reboot-required ] && need_reboot=1
            ;;
        dnf)
            dnf -y upgrade || { red "dnf upgrade 失败"; return 1; }
            PKG_UPDATED=1
            dnf clean all >/dev/null 2>&1 || true
            rc=0; dnf needs-restarting -r >/dev/null 2>&1 || rc=$?
            [ "$rc" -eq 1 ] && need_reboot=1
            ;;
        yum)
            yum -y update || { red "yum update 失败"; return 1; }
            PKG_UPDATED=1
            yum clean all >/dev/null 2>&1 || true
            if command -v needs-restarting >/dev/null 2>&1; then
                rc=0; needs-restarting -r >/dev/null 2>&1 || rc=$?
                [ "$rc" -eq 1 ] && need_reboot=1
            fi
            ;;
        apk)
            apk update && apk upgrade || { red "apk upgrade 失败"; return 1; }
            PKG_UPDATED=1
            [ -d "/lib/modules/$(uname -r)" ] || need_reboot=1
            ;;
        pacman)
            pacman -Syu --noconfirm || { red "pacman -Syu 失败"; return 1; }
            PKG_UPDATED=1
            [ -d "/usr/lib/modules/$(uname -r)" ] || need_reboot=1
            ;;
        zypper)
            zypper --non-interactive update || { red "zypper update 失败"; return 1; }
            PKG_UPDATED=1
            rc=0; zypper needs-rebooting >/dev/null 2>&1 || rc=$?
            [ "$rc" -eq 102 ] && need_reboot=1
            ;;
    esac
    green "系统软件包升级完成"
    if [ "$need_reboot" -eq 1 ]; then
        if [ "$mode" = auto ]; then
            AUTO_NEED_REBOOT=1
            yellow "检测到内核或核心组件已更新, 将在全套部署完成并输出链接后提示重启生效。"
        else
            yellow "检测到内核或核心组件已更新, 需要重启生效。"
            if ask_yn "是否立即重启服务器 (reboot)? [Y/n]" y; then
                reboot
            fi
        fi
    fi
}

scan_vuln() {
    ensure_helpers
    bash "$LIB_DIR/autoupdate.sh" scan
    echo
    yellow "修复方法: 执行主菜单第 7 项『立即升级系统软件』, 随后重新扫描。"
}

# ============================================================================
# 自动 Swap 交换空间 (根据物理内存自动计算, 上限 2048 MiB / 2G)
# ============================================================================
get_mem_mb() {
    awk '/^MemTotal:/{printf "%d\n", int($2/1024); exit}' /proc/meminfo 2>/dev/null || echo 0
}

get_swap_mb() {
    awk '/^SwapTotal:/{printf "%d\n", int($2/1024); exit}' /proc/meminfo 2>/dev/null || echo 0
}

# 根据物理内存计算推荐 Swap (MiB), 严格不超过 2048 MiB (2G):
#   <= 512 MiB -> 1024 MiB (1G)
#   <= 768 MiB -> 1536 MiB (1.5G)
#   >  768 MiB -> 2048 MiB (2G 上限)
calc_swap_mb() {
    local m=${1:-512}
    if [ "$m" -le 512 ]; then echo 1024
    elif [ "$m" -le 768 ]; then echo 1536
    else echo 2048; fi
}

remove_swap() {
    if [ ! -f /swapfile ] && ! grep -q '^/swapfile ' /proc/swaps 2>/dev/null; then
        yellow "未检测到 /swapfile, 无需关闭"
        return 0
    fi
    swapoff /swapfile 2>/dev/null || true
    rm -f /swapfile /etc/sysctl.d/99-sb-swap.conf
    if [ -f /etc/fstab ]; then
        local tmp; tmp=$(mktemp)
        grep -v '^[[:space:]]*/swapfile[[:space:]]' /etc/fstab >"$tmp" 2>/dev/null || true
        mv -f "$tmp" /etc/fstab
    fi
    green "已关闭并删除 /swapfile (当前 Swap: $(get_swap_mb) MiB)"
}

setup_swap() { # setup_swap [auto]
    local mode=${1:-interactive} mem_mb cur_swap rec_mb target_mb avail_mb old_file_mb max_disk_mb fstype inp c
    mem_mb=$(get_mem_mb)
    cur_swap=$(get_swap_mb)
    rec_mb=$(calc_swap_mb "$mem_mb")

    if [ "$mode" != auto ] && { [ -f /swapfile ] || [ "$cur_swap" -gt 0 ]; }; then
        echo "当前物理内存: ${mem_mb} MiB  |  当前 Swap: ${cur_swap} MiB"
        [ -f /proc/swaps ] && cat /proc/swaps | sed 's/^/  /'
        echo
        echo "1. 按内存重新自动生成/调整 /swapfile (推荐 ${rec_mb} MiB, 上限 2048 MiB)"
        echo "2. 关闭并删除 /swapfile"
        echo "0. 返回"
        read -rp "请选择: " c
        case $c in
            1) ;;
            2) remove_swap; return ;;
            *) return 0 ;;
        esac
    fi

    avail_mb=$(df -Pm / 2>/dev/null | awk 'NR==2{print $4}')
    avail_mb=${avail_mb:-0}
    old_file_mb=0
    if [ -f /swapfile ]; then
        old_file_mb=$(du -m /swapfile 2>/dev/null | awk '{print $1}')
        old_file_mb=${old_file_mb:-0}
    fi
    max_disk_mb=$((avail_mb + old_file_mb - 1024))
    if [ "$max_disk_mb" -lt 256 ]; then
        red "根分区可用空间不足 (剩余 ${avail_mb} MiB, 至少需保留 1024 MiB 空间), 无法创建 Swap"
        return 1
    fi
    if [ "$rec_mb" -gt "$max_disk_mb" ]; then
        rec_mb=$(( (max_disk_mb / 128) * 128 ))
        [ "$rec_mb" -lt 256 ] && rec_mb=256
    fi

    target_mb=$rec_mb
    if [ "$mode" != auto ]; then
        echo "检测到物理内存: ${mem_mb} MiB, 根分区可用: ${avail_mb} MiB"
        echo "按内存自动推荐 Swap 大小: ${rec_mb} MiB (不超过 2048 MiB / 2G)"
        read -rp "请输入 Swap 大小 (单位 MiB, 范围 256-2048, 回车使用推荐值 ${rec_mb}): " inp
        if [ -n "$inp" ]; then
            if ! [[ $inp =~ ^[0-9]+$ ]] || [ "$inp" -lt 256 ] || [ "$inp" -gt 2048 ]; then
                red "无效大小: 请输入 256 到 2048 之间的整数 (不超过 2G)"; return 1
            fi
            if [ "$inp" -gt "$max_disk_mb" ]; then
                red "超过安全磁盘上限 (${max_disk_mb} MiB, 需为根分区保留至少 1G 空间)"; return 1
            fi
            target_mb=$inp
        fi
    fi

    purple "正在创建 ${target_mb} MiB 交换文件 /swapfile ..."
    swapoff /swapfile 2>/dev/null || true
    rm -f /swapfile

    fstype=$(df -PT / 2>/dev/null | awk 'NR==2{print $2}')
    if [ "$fstype" = btrfs ]; then
        : >/swapfile
        command -v chattr >/dev/null 2>&1 && chattr +C /swapfile 2>/dev/null || true
    fi

    if ! dd if=/dev/zero of=/swapfile bs=1M count="$target_mb" >/dev/null 2>&1; then
        rm -f /swapfile; red "写入 /swapfile 失败"; return 1
    fi
    chmod 600 /swapfile
    if ! mkswap /swapfile >/dev/null 2>&1 || ! swapon /swapfile 2>/dev/null; then
        rm -f /swapfile
        red "启用 Swap 失败 (OpenVZ / 非特权 LXC 容器通常不允许自行挂载 Swap)"
        return 1
    fi

    if [ -f /etc/fstab ]; then
        local tmp; tmp=$(mktemp)
        grep -v '^[[:space:]]*/swapfile[[:space:]]' /etc/fstab >"$tmp" 2>/dev/null || true
        echo '/swapfile none swap sw 0 0' >>"$tmp"
        mv -f "$tmp" /etc/fstab
    fi
    if [ -d /etc/sysctl.d ]; then
        echo 'vm.swappiness = 20' >/etc/sysctl.d/99-sb-swap.conf
    fi
    command -v sysctl >/dev/null 2>&1 && sysctl -w vm.swappiness=20 >/dev/null 2>&1 || true

    green "Swap 创建并启用成功 (当前总 Swap: $(get_swap_mb) MiB, swappiness=20, 已写入 /etc/fstab 开机自启)"
    [ -f /proc/swaps ] && cat /proc/swaps | sed 's/^/  /'
}

# ============================================================================
# 代理软件更新 (sing-box / AdGuardHome / Teleproxy)
# ============================================================================
sw_autoupdate_enabled() {
    if [ "$INIT_SYS" = systemd ]; then
        systemctl is-enabled --quiet sb-autoupdate.timer 2>/dev/null
    else
        cron_has autoupdate
    fi
}

# 按当前 UPDATE_TIME (北京时间) 重新生成并启用每周更新定时任务
apply_sw_schedule() {
    ensure_helpers
    if [ "$INIT_SYS" = systemd ]; then
        systemctl enable --now sb-autoupdate.timer >/dev/null 2>&1
        systemctl restart sb-autoupdate.timer >/dev/null 2>&1
    else
        cron_set autoupdate "$(bj_cron_fields 0 "$UPDATE_TIME") /usr/bin/env bash $LIB_DIR/autoupdate.sh all >/dev/null 2>&1"
    fi
}

# 按当前 TP_UPDATE_TIME (北京时间) 重新生成并启用 Teleproxy 独立定时任务
apply_tp_schedule() {
    ensure_helpers
    if [ "$INIT_SYS" = systemd ]; then
        systemctl enable --now sb-teleproxy-autoupdate.timer >/dev/null 2>&1
        systemctl restart sb-teleproxy-autoupdate.timer >/dev/null 2>&1
    else
        cron_set teleproxy-autoupdate "$(bj_cron_fields 0 "$TP_UPDATE_TIME") /usr/bin/env bash $LIB_DIR/autoupdate.sh teleproxy >/dev/null 2>&1"
    fi
}

# 旧版本按服务器时区保存的时间, 启动时自动迁移为 北京时间 07:00
migrate_schedule() {
    if [ "${SCHED_LEGACY:-0}" = 1 ] && sw_autoupdate_enabled; then
        kv_set "$SCHED_ENV" UPDATE_TIME 07:00
        kv_set "$SCHED_ENV" UPDATE_TZ bj
        UPDATE_TIME=07:00
        apply_sw_schedule
        yellow "已将每周自动更新时间统一迁移为: 北京时间 每周日 07:00"
    fi
    if [ "${TP_SCHED_LEGACY:-0}" = 1 ] && tp_autoupdate_enabled; then
        kv_set "$SCHED_ENV" TP_UPDATE_TIME 07:00
        kv_set "$SCHED_ENV" TP_UPDATE_TZ bj
        TP_UPDATE_TIME=07:00
        apply_tp_schedule
        yellow "已将 Teleproxy 独立自动更新时间统一迁移为: 北京时间 每周日 07:00"
    fi
    if [ "$INIT_SYS" = systemd ] && [ "$PKG_MGR" = apt ] \
        && [ -f /etc/apt/apt.conf.d/52sb-unattended-upgrades ] \
        && [ ! -f /etc/systemd/system/apt-daily-upgrade.timer.d/q-plus.conf ]; then
        set_bj_timer apt-daily.timer "*" 06:30 20m
        set_bj_timer apt-daily-upgrade.timer "*" 07:00 15m
        yellow "已将系统自动安全补丁时间统一迁移为: 每日北京时间 07:00 前后"
    fi
}

# shellcheck disable=SC2120
enable_sw_autoupdate() { # enable_sw_autoupdate [auto]
    local mode=${1:-interactive}
    load_state
    pkg_install curl jq ca-certificates || return 1
    local cur_t=${UPDATE_TIME:-07:00} inp parsed out d h m
    if [ "$mode" = auto ]; then
        parsed=$cur_t
        AUTO_CORE=${AUTO_CORE:-1}; AUTO_AGH=${AUTO_AGH:-1}; AUTO_TP=${AUTO_TP:-1}
    else
        echo "更新时间按【北京时间 (UTC+8)】计算, 与服务器所在时区无关。"
        while true; do
            read -rp "请输入每周日自动更新的时间 (0-23 表示整点, 或 HH:MM, 回车默认 ${cur_t}): " inp
            if parsed=$(parse_time "$inp" "$cur_t"); then
                break
            fi
            red "时间格式无效, 请输入 0-23 (例如 7) 或 HH:MM (例如 07:30)"
        done

        echo "选择需要自动更新的组件 (回车=是; 选否则只能在菜单里手动更新):"
        if ask_yn "  - sing-box 内核 [Y/n]" "$([ "${AUTO_CORE:-1}" = 1 ] && echo y || echo n)"; then AUTO_CORE=1; else AUTO_CORE=0; fi
        if ask_yn "  - AdGuardHome [Y/n]" "$([ "${AUTO_AGH:-1}" = 1 ] && echo y || echo n)"; then AUTO_AGH=1; else AUTO_AGH=0; fi
        if ask_yn "  - Teleproxy 镜像 (跟随 :latest) [Y/n]" "$([ "${AUTO_TP:-1}" = 1 ] && echo y || echo n)"; then AUTO_TP=1; else AUTO_TP=0; fi
    fi

    mkdir -p "$LIB_DIR"
    kv_set "$SCHED_ENV" UPDATE_TIME "$parsed"
    kv_set "$SCHED_ENV" UPDATE_TZ bj
    kv_set "$SCHED_ENV" AUTO_CORE "$AUTO_CORE"
    kv_set "$SCHED_ENV" AUTO_AGH "$AUTO_AGH"
    kv_set "$SCHED_ENV" AUTO_TP "$AUTO_TP"
    UPDATE_TIME=$parsed
    apply_sw_schedule

    out=$(bj_to_local 0 "${parsed%:*}" "${parsed#*:}")
    read -r d h m <<<"$out"
    green "已开启: 每周日 ${parsed} (北京时间, ±5分钟) 自动更新, 并扫描一次系统漏洞"
    echo "  对应服务器本地时间: 周${DOW_CN[$d]} ${h}:${m} (时区 $(date +%Z))"
    echo "  自动更新组件: sing-box=$([ "$AUTO_CORE" = 1 ] && echo 是 || echo 否)  AdGuardHome=$([ "$AUTO_AGH" = 1 ] && echo 是 || echo 否)  Teleproxy=$([ "$AUTO_TP" = 1 ] && echo 是 || echo 否)"
    if [ "$INIT_SYS" = systemd ]; then
        systemctl list-timers sb-autoupdate.timer --no-pager 2>/dev/null | sed 's/^/  /'
    fi
    echo "  说明: sing-box 与 Teleproxy 升级失败会自动回滚; 下载失败会自动重试并校验 SHA256。"
    echo "  日志: $UPD_LOG (主菜单选 26 查看)"
}

disable_sw_autoupdate() {
    if [ "$INIT_SYS" = systemd ]; then
        systemctl disable --now sb-autoupdate.timer >/dev/null 2>&1 || true
    else
        cron_del autoupdate
    fi
    yellow "已关闭每周日自动更新定时任务 (不影响第 6 项的系统安全补丁自动安装)"
}

update_singbox_now() {
    [ -x "$SB_BIN" ] || { red "sing-box 未安装"; return 1; }
    ensure_helpers
    pkg_install curl jq ca-certificates tar || return 1
    bash "$LIB_DIR/autoupdate.sh" core
}

update_agh_now() {
    [ -x "$AGH_DIR/AdGuardHome" ] || { red "AdGuardHome 未安装"; return 1; }
    ensure_helpers
    pkg_install curl jq ca-certificates || return 1
    bash "$LIB_DIR/autoupdate.sh" agh
}

update_teleproxy_now() {
    [ -f "$TP_ENV" ] || { red "Teleproxy (Docker) 未安装"; return 1; }
    ensure_helpers
    bash "$LIB_DIR/autoupdate.sh" teleproxy
}

tp_autoupdate_enabled() {
    if [ "$INIT_SYS" = systemd ]; then
        systemctl is-enabled --quiet sb-teleproxy-autoupdate.timer 2>/dev/null
    else
        cron_has teleproxy-autoupdate
    fi
}

# shellcheck disable=SC2120
enable_teleproxy_autoupdate() { # enable_teleproxy_autoupdate [auto]
    local mode=${1:-interactive}
    load_state
    local cur_t=${TP_UPDATE_TIME:-07:00} inp parsed out d h m
    if [ "$mode" = auto ]; then
        parsed=$cur_t
    else
        echo "更新时间按【北京时间 (UTC+8)】计算, 与服务器所在时区无关。"
        while true; do
            read -rp "请输入每周日 Teleproxy 自动更新的时间 (0-23 表示整点, 或 HH:MM, 回车默认 ${cur_t}): " inp
            if parsed=$(parse_time "$inp" "$cur_t"); then
                break
            fi
            red "时间格式无效, 请输入 0-23 (例如 7) 或 HH:MM (例如 07:30)"
        done
    fi

    mkdir -p "$LIB_DIR"
    kv_set "$SCHED_ENV" TP_UPDATE_TIME "$parsed"
    kv_set "$SCHED_ENV" TP_UPDATE_TZ bj
    TP_UPDATE_TIME=$parsed
    apply_tp_schedule

    out=$(bj_to_local 0 "${parsed%:*}" "${parsed#*:}")
    read -r d h m <<<"$out"
    green "已开启 Teleproxy 独立自动更新: 每周日 ${parsed} (北京时间, ±5分钟) 自动拉取最新镜像并安全重建 (失败自动回滚)"
    echo "  对应服务器本地时间: 周${DOW_CN[$d]} ${h}:${m} (时区 $(date +%Z))"
    if [ "$INIT_SYS" = systemd ]; then
        systemctl list-timers sb-teleproxy-autoupdate.timer --no-pager 2>/dev/null | sed 's/^/  /'
    fi
    echo "  日志: $UPD_LOG (主菜单选 26 查看)"
}

disable_teleproxy_autoupdate() {
    if [ "$INIT_SYS" = systemd ]; then
        systemctl disable --now sb-teleproxy-autoupdate.timer >/dev/null 2>&1 || true
    else
        cron_del teleproxy-autoupdate
    fi
    yellow "已关闭 Teleproxy 独立自动更新定时任务"
}

manage_teleproxy_autoupdate() {
    load_state
    if tp_autoupdate_enabled; then
        local c
        green "当前 Teleproxy 自动更新已开启 (每周日 ${TP_UPDATE_TIME:-07:00} 北京时间)"
        echo "1. 修改自动更新时间"
        echo "2. 关闭 Teleproxy 自动更新"
        echo "0. 返回"
        read -rp "请选择: " c
        case $c in
            1) enable_teleproxy_autoupdate ;;
            2) disable_teleproxy_autoupdate ;;
            *) return 0 ;;
        esac
    else
        enable_teleproxy_autoupdate
    fi
}

update_self() {
    command -v curl >/dev/null 2>&1 || pkg_install curl ca-certificates || { red "缺少 curl, 无法更新脚本"; return 1; }
    local tmp
    tmp=$(mktemp) || return 1
    purple "正在从 GitHub 获取最新版 Q-PLUS 脚本 ..."
    if ! curl -fsSL --retry 3 -m 30 -H 'Cache-Control: no-cache' "${SCRIPT_URL}?_=$(date +%s)" -o "$tmp"; then
        rm -f "$tmp"
        red "下载失败, 请检查服务器到 GitHub 的网络连接 ($SCRIPT_URL)"
        return 1
    fi
    sed -i 's/\r$//' "$tmp" 2>/dev/null || true
    if [ ! -s "$tmp" ] || ! head -n 1 "$tmp" | grep -q '^#!/usr/bin/env bash'; then
        rm -f "$tmp"
        red "下载内容校验失败 (非有效 Bash 脚本), 已中止更新"
        return 1
    fi
    if ! bash -n "$tmp" 2>/dev/null; then
        rm -f "$tmp"
        red "新版脚本语法检查未通过, 已中止更新"
        return 1
    fi
    if [ -f "$SHORTCUT_BIN" ] && cmp -s "$tmp" "$SHORTCUT_BIN"; then
        rm -f "$tmp"
        green "当前 Q-PLUS 脚本已是最新版本, 无需更新。"
        return 0
    fi
    mkdir -p /usr/local/bin
    [ -f "$SHORTCUT_BIN" ] && cp -p "$SHORTCUT_BIN" "$SHORTCUT_BIN.bak" 2>/dev/null || true
    mv -f "$tmp" "$SHORTCUT_BIN"
    chmod 755 "$SHORTCUT_BIN"
    local src=${BASH_SOURCE[0]:-$0} name link
    if [ -f "$src" ] && [ -w "$src" ] && [ ! "$src" -ef "$SHORTCUT_BIN" ]; then
        cp -f "$SHORTCUT_BIN" "$src" 2>/dev/null || true
    fi
    for name in q Q; do
        link="/usr/local/bin/$name"
        if [ ! -e "$link" ] || [ -L "$link" ]; then
            ln -sf "$SHORTCUT_BIN" "$link" 2>/dev/null || true
        fi
    done
    green "Q-PLUS 脚本已更新至最新版本 (旧版备份: $SHORTCUT_BIN.bak), 正在重新加载面板 ..."
    sleep 1
    exec bash "$SHORTCUT_BIN"
}

# ============================================================================
# AdGuardHome 去广告
# ============================================================================
agh_curlrc_path() {
    if [ -f "$AGH_CURLRC" ]; then echo "$AGH_CURLRC"
    elif [ -f "$WORK_DIR/agh.curlrc" ]; then echo "$WORK_DIR/agh.curlrc"
    else echo "$AGH_CURLRC"; fi
}

agh_call() { # agh_call METHOD PATH [JSON]  -> AGH_CODE / AGH_BODY
    local m=$1 p=$2 d=${3:-} rc
    rc=$(agh_curlrc_path)
    if [ -n "$d" ]; then
        AGH_CODE=$(curl -sS -K "$rc" -m 120 -o "$AGH_TMP" -w '%{http_code}' -X "$m" \
            -H 'Content-Type: application/json' --data-binary @- \
            "http://127.0.0.1:${AGH_WEB_PORT}/control${p}" <<<"$d" 2>/dev/null) || AGH_CODE=000
    else
        AGH_CODE=$(curl -sS -K "$rc" -m 120 -o "$AGH_TMP" -w '%{http_code}' -X "$m" \
            "http://127.0.0.1:${AGH_WEB_PORT}/control${p}" 2>/dev/null) || AGH_CODE=000
    fi
    AGH_BODY=$(cat "$AGH_TMP" 2>/dev/null)
}

agh_sanity() {
    local d ans bad=0 list=(www.cloudflare.com github.com api.github.com raw.githubusercontent.com www.iij.ad.jp www.bing.com anti-ad.net)
    case $OS_ID in
        ubuntu) list+=(archive.ubuntu.com security.ubuntu.com) ;;
        debian) list+=(deb.debian.org security.debian.org) ;;
        alpine) list+=(dl-cdn.alpinelinux.org) ;;
    esac
    for d in "${list[@]}"; do
        ans=$(dns_query_a "$d" "$AGH_DNS_PORT")
        if [ -z "$ans" ] || [ "$ans" = 0.0.0.0 ]; then
            red "  ✗ $d 解析异常 (结果: ${ans:-空})"; bad=1
        fi
    done
    return $bad
}

agh_allowlist() {
    local domains=(github.com githubusercontent.com ghcr.io docker.io debian.org ubuntu.com alpinelinux.org fedoraproject.org rockylinux.org almalinux.org archlinux.org opensuse.org adguard.com adtidy.org cloudflare.com iij.ad.jp bing.com anti-ad.net)
    local add rules
    agh_call GET /filtering/status
    [ "$AGH_CODE" = 200 ] || return 1
    add=$(printf '%s\n' "${domains[@]}" | jq -R '"@@||" + . + "^$important"' | jq -sc .)
    rules=$(jq -c --argjson add "$add" '(.user_rules // []) as $u | $u + ($add - $u)' <<<"$AGH_BODY")
    agh_call POST /filtering/set_rules "$(jq -nc --argjson r "$rules" '{rules:$r}')"
    [ "$AGH_CODE" = 200 ]
}

# 缩短查询日志与统计保留期 (默认 90 天, 小机器磁盘写入/占用偏大)
agh_tune() {
    local body
    agh_call GET /querylog/config
    if [ "$AGH_CODE" = 200 ]; then
        body=$(jq -c '.interval = 86400000' <<<"$AGH_BODY")
        agh_call PUT /querylog/config/update "$body"
        if [ "$AGH_CODE" = 200 ]; then green "查询日志保留期已设为 24 小时 (默认 90 天, 减少磁盘占用)"; else yellow "查询日志保留期设置失败 (HTTP $AGH_CODE, 不影响使用)"; fi
    fi
    agh_call GET /stats/config
    if [ "$AGH_CODE" = 200 ]; then
        body=$(jq -c '.interval = 86400000' <<<"$AGH_BODY")
        agh_call PUT /stats/config/update "$body"
    fi
}

# 规则模式: full=adblockdns+anti-AD (约34万条) / light=仅 anti-AD (约9.6万条, 更省内存)
agh_choose_mode() {
    load_state
    local cur=${AGH_RULE_MODE:-full} c label=标准 keep=1
    [ "$cur" = light ] && { label=轻量; keep=2; }
    echo "去广告规则模式 (当前: $label):"
    echo "  1. 标准  adblockdns + anti-AD  约 34 万条, AdGuardHome 约占 90MB 内存"
    echo "  2. 轻量  仅 anti-AD            约 9.6 万条, 更省内存, 适合 512MB 以下机器"
    read -rp "请选择 [回车保持 $keep]: " c
    case $c in 1) AGH_RULE_MODE=full ;; 2) AGH_RULE_MODE=light ;; *) AGH_RULE_MODE=$cur ;; esac
    set_agh_env AGH_RULE_MODE "$AGH_RULE_MODE"
}

agh_rules_menu() {
    [ -f "$(agh_curlrc_path)" ] || { red "未找到 AdGuardHome 凭据, 请先安装 AdGuardHome (菜单 15)"; return 1; }
    agh_choose_mode
    agh_subscribe
}

# 下载 AdGuardHome 官方安装/卸载脚本: 优先固定到最新发行版 tag, 失败再回退 master
agh_fetch_installer() { # agh_fetch_installer OUTFILE
    local out=$1 tag
    tag=$(curl -fsS -m 15 -H 'Accept: application/vnd.github+json' \
        https://api.github.com/repos/AdguardTeam/AdGuardHome/releases/latest 2>/dev/null | jq -r '.tag_name // empty' 2>/dev/null)
    if [ -n "$tag" ] && curl -fsSL -m 30 -o "$out" \
        "https://raw.githubusercontent.com/AdguardTeam/AdGuardHome/${tag}/scripts/install.sh" && [ -s "$out" ]; then
        return 0
    fi
    curl -fsSL -m 30 -o "$out" "$AGH_INSTALL_URL" && [ -s "$out" ]
}

agh_subscribe() {
    load_state
    local rc; rc=$(agh_curlrc_path)
    [ -f "$rc" ] || { red "未找到 AdGuardHome 凭据, 请先安装 AdGuardHome"; return 1; }
    purple "订阅前自检 ..."
    if ! agh_sanity; then
        red "AdGuardHome 当前解析自检未通过, 为避免影响使用, 不订阅规则。"
        return 1
    fi
    local item name url lists=("${AGH_LISTS[@]}")
    [ "${AGH_RULE_MODE:-full}" = light ] && lists=("${AGH_LISTS[@]:1}")
    for item in "${lists[@]}"; do
        name=${item%%|*}; url=${item#*|}
        agh_call GET /filtering/status
        if jq -e --arg u "$url" '[.filters[]?.url] | index($u)' <<<"$AGH_BODY" >/dev/null 2>&1; then
            yellow "已订阅, 跳过: $name"
            continue
        fi
        purple "订阅 $name ..."
        agh_call POST /filtering/add_url "$(jq -nc --arg n "$name" --arg u "$url" '{name:$n,url:$u,whitelist:false}')"
        if [ "$AGH_CODE" != 200 ]; then red "  订阅失败 (HTTP $AGH_CODE): $AGH_BODY"; continue; fi
        sleep 3
        if agh_sanity; then
            green "  ✓ $name 订阅成功"
        else
            agh_call POST /filtering/remove_url "$(jq -nc --arg u "$url" '{url:$u,whitelist:false}')"
            red "  $name 订阅后关键域名解析异常, 已自动移除, 对现有使用无影响。"
        fi
    done
    if [ "${AGH_RULE_MODE:-full}" = light ]; then
        agh_call GET /filtering/status
        if jq -e --arg u "$AGH_URL_ADBLOCKDNS" '[.filters[]?.url] | index($u)' <<<"$AGH_BODY" >/dev/null 2>&1; then
            agh_call POST /filtering/remove_url "$(jq -nc --arg u "$AGH_URL_ADBLOCKDNS" '{url:$u,whitelist:false}')"
            yellow "轻量模式: 已移除 adblockdns 规则, 仅保留 anti-AD"
        fi
    fi
    # 移除与我们订阅的规则重复的 AdGuardHome 自带默认规则 (filter_1.txt / filter_2.txt), 节省小机器内存
    agh_call GET /filtering/status
    if jq -e --arg a "$AGH_URL_ADBLOCKDNS" --arg b "$AGH_URL_ANTIAD" \
        '[.filters[]?.url] | (index($a) != null or index($b) != null)' <<<"$AGH_BODY" >/dev/null 2>&1; then
        local dup
        for dup in \
            "https://adguardteam.github.io/HostlistsRegistry/assets/filter_1.txt" \
            "https://adguardteam.github.io/HostlistsRegistry/assets/filter_2.txt"; do
            if jq -e --arg u "$dup" '[.filters[]?.url] | index($u)' <<<"$AGH_BODY" >/dev/null 2>&1; then
                agh_call POST /filtering/remove_url "$(jq -nc --arg u "$dup" '{url:$u,whitelist:false}')"
            fi
        done
    fi
    agh_tune
    agh_call POST /filtering/config '{"enabled":true,"interval":24}'
    agh_call GET /filtering/status
    green "规则每 24 小时自动更新。当前已启用的规则:"
    jq -r '.filters[]? | select(.enabled) | "  \(.name): \(.rules_count) 条"' <<<"$AGH_BODY"
}

# shellcheck disable=SC2120
setup_agh() { # setup_agh [auto]
    local mode=${1:-interactive}
    [ -x "$SB_BIN" ] || { red "请先安装 sing-box"; return 1; }
    load_state
    purple "安装依赖 (curl jq dnsutils) ..."
    pkg_install curl jq ca-certificates openssl dnsutils || return 1
    if ! command -v dig >/dev/null 2>&1 && ! command -v nslookup >/dev/null 2>&1; then
        red "未找到 dig 或 nslookup, 无法自检 DNS"; return 1
    fi
    ensure_helpers

    local u pw payload code i flags=""
    if [ -f "$AGH_DIR/AdGuardHome.yaml" ]; then
        yellow "检测到已有 AdGuardHome 配置, 跳过安装, 直接接入。"
        local yp yd
        yp=$(awk '/^http:/{f=1;next} f&&/address:/{print $2; exit}' "$AGH_DIR/AdGuardHome.yaml" | sed 's/.*://')
        yd=$(awk '/^dns:/{f=1;next} f&&/^  port:/{print $2; exit}' "$AGH_DIR/AdGuardHome.yaml")
        [ -n "$yp" ] && { AGH_WEB_PORT=$yp; set_agh_env AGH_WEB_PORT "$yp"; }
        [ -n "$yd" ] && { AGH_DNS_PORT=$yd; set_agh_env AGH_DNS_PORT "$yd"; }
        if [ ! -f "$(agh_curlrc_path)" ]; then
            if [ "$mode" = auto ]; then
                red "已有 AdGuardHome 但缺少凭据 ($AGH_CURLRC), 请先手动运行菜单 15 输入管理员账号密码"
                return 1
            fi
            read -rp "AdGuardHome 管理员用户名: " u
            read -rsp "AdGuardHome 管理员密码: " pw; echo
            (umask 077; printf 'user = "%s:%s"\n' "$u" "$pw" >"$AGH_CURLRC")
        fi
        agh_call GET /status
        [ "$AGH_CODE" = 200 ] || { red "无法登录 AdGuardHome API (HTTP $AGH_CODE), 请检查凭据"; rm -f "$AGH_CURLRC"; return 1; }
    else
        for i in udp tcp; do
            if port_in_use "$AGH_DNS_PORT" "$i"; then red "$i/$AGH_DNS_PORT 已被占用 (可能是 avahi/mDNS), 请先处理"; return 1; fi
        done
        if port_in_use "$AGH_WEB_PORT" tcp; then red "tcp/$AGH_WEB_PORT 已被占用, 请先处理"; return 1; fi

        if [ "$mode" = auto ]; then
            u="admin"
            pw=$(rand_alnum 20)
        else
            read -rp "管理员用户名 [admin]: " u; u=${u:-admin}
            [[ $u =~ ^[A-Za-z0-9_.-]{3,32}$ ]] || { red "用户名只能含字母数字 _ . -, 3-32 位"; return 1; }
            read -rsp "管理员密码 (8位以上, 留空自动生成): " pw; echo
            [ -z "$pw" ] && pw=$(rand_alnum 20)
            [[ $pw =~ ^[A-Za-z0-9._@#%+=-]{8,64}$ ]] || { red "密码仅允许字母数字及 ._@#%+=- , 8-64 位"; return 1; }
        fi

        [ -d "$AGH_DIR" ] && flags="-r"
        local inst; inst=$(mktemp)
        agh_fetch_installer "$inst" || { red "下载 AdGuardHome 安装脚本失败"; rm -f "$inst"; return 1; }
        purple "安装 AdGuardHome ..."
        # shellcheck disable=SC2086
        sh "$inst" -v $flags || { red "AdGuardHome 安装失败"; rm -f "$inst"; return 1; }
        rm -f "$inst"

        for i in $(seq 1 30); do
            curl -fsS -m 3 "http://127.0.0.1:3000/control/install/get_addresses" >/dev/null 2>&1 && break
            sleep 1
        done
        payload=$(jq -nc --arg u "$u" --arg p "$pw" --argjson wp "$AGH_WEB_PORT" --argjson dp "$AGH_DNS_PORT" \
            '{web:{ip:"0.0.0.0",port:$wp},dns:{ip:"127.0.0.1",port:$dp},username:$u,password:$p}')
        code=$(curl -sS -m 60 -o "$AGH_TMP" -w '%{http_code}' -H 'Content-Type: application/json' \
            --data-binary @- "http://127.0.0.1:3000/control/install/configure" <<<"$payload") || code=000
        if [ "$code" != 200 ]; then red "AdGuardHome 初始化失败 (HTTP $code): $(cat "$AGH_TMP")"; return 1; fi

        (umask 077; printf 'user = "%s:%s"\n' "$u" "$pw" >"$AGH_CURLRC")
        set_agh_env AGH_WEB_PORT "$AGH_WEB_PORT"
        set_agh_env AGH_DNS_PORT "$AGH_DNS_PORT"
        for i in $(seq 1 30); do
            agh_call GET /status
            [ "$AGH_CODE" = 200 ] && break
            sleep 1
        done
        [ "$AGH_CODE" = 200 ] || { red "AdGuardHome 初始化后未能就绪, 请检查 AdGuardHome 服务状态"; return 1; }
        green "AdGuardHome 已初始化。管理员: $u  密码: $pw  (凭据保存在 $AGH_CURLRC, 权限 600)"
        yellow "网页管理: http://$(get_ip):$AGH_WEB_PORT  (HTTP 明文, 请使用强密码; 打不开请放行 tcp/$AGH_WEB_PORT)"
    fi

    if ! list_listening "127\.0\.0\.1:$AGH_DNS_PORT\b" | grep -q .; then
        yellow "AdGuardHome DNS 未只监听 127.0.0.1, 修正 dns.bind_hosts 中 ..."
        local ytmp; ytmp=$(mktemp)
        awk '
            /^dns:/ { in_dns=1; print; next }
            /^[^[:space:]]/ { in_dns=0; in_bind=0 }
            in_dns && /^  bind_hosts:/ { in_bind=1; print; next }
            in_bind && /^  [^[:space:]-]/ { in_bind=0 }
            in_bind { sub(/- 0\.0\.0\.0/, "- 127.0.0.1") }
            { print }
        ' "$AGH_DIR/AdGuardHome.yaml" >"$ytmp" && mv -f "$ytmp" "$AGH_DIR/AdGuardHome.yaml"
        "$AGH_DIR/AdGuardHome" -s restart >/dev/null 2>&1
        sleep 3
    fi
    for i in $(seq 1 20); do dns_probe_agh "$AGH_DNS_PORT" && break; sleep 1; done
    dns_probe_agh "$AGH_DNS_PORT" || { red "AdGuardHome DNS 无响应 (127.0.0.1:$AGH_DNS_PORT)"; return 1; }
    green "AdGuardHome DNS 正常监听:"
    list_listening "[:.]$AGH_DNS_PORT\b" | sed 's/^/  /'

    if agh_allowlist; then
        green "已写入白名单 (github/ghcr/各发行版源/cloudflare 等关键域名), 避免规则误杀系统与软件更新"
    else
        yellow "写入白名单失败 (不影响使用)"
    fi

    if [ "$INIT_SYS" = systemd ]; then
        mkdir -p /etc/systemd/system/sing-box.service.d
        cat >/etc/systemd/system/sing-box.service.d/adguard.conf <<EOF
[Unit]
After=AdGuardHome.service
Wants=AdGuardHome.service
EOF
        systemctl daemon-reload
    fi
    apply_dns agh || return 1

    if [ "$INIT_SYS" = systemd ]; then
        systemctl enable --now sb-dns-watchdog.timer >/dev/null 2>&1
    else
        cron_set dns-watchdog "* * * * * /usr/bin/env bash $LIB_DIR/dns-watchdog.sh >/dev/null 2>&1"
    fi
    green "已启用 DNS 看门狗: AdGuardHome 异常 3 分钟后自动切回系统 DNS, 恢复后自动切回"

    echo "sing-box 监听情况:"
    list_listening sing-box | sed 's/^/  /'

    if [ "$mode" != auto ]; then
        agh_choose_mode
        agh_subscribe
    fi
    echo
    echo "测试拦截 (被拦截的域名应返回空或 0.0.0.0): dig +short @127.0.0.1 -p $AGH_DNS_PORT doubleclick.net"
    [ "${AGH_RULE_MODE:-full}" = full ] && yellow "提示: 标准模式两份规则合计约 34 万条, AdGuardHome 约占 90MB 内存; 小内存机器可用菜单 16 切换为轻量模式。"
}

uninstall_agh() {
    load_state
    if [ -x "$SB_BIN" ] && [ -f "$CONF_DIR/dns.json" ]; then apply_dns system; fi
    if [ "$INIT_SYS" = systemd ]; then
        systemctl disable --now sb-dns-watchdog.timer >/dev/null 2>&1 || true
        rm -f /etc/systemd/system/sing-box.service.d/adguard.conf
        systemctl daemon-reload
    else
        cron_del dns-watchdog
    fi
    local inst; inst=$(mktemp)
    if agh_fetch_installer "$inst"; then sh "$inst" -u -v; else red "下载卸载脚本失败"; fi
    rm -f "$inst" "$AGH_CURLRC" "$AGH_ENV" "$WORK_DIR/agh.curlrc"
    green "AdGuardHome 已卸载, sing-box DNS 已切回系统 DNS"
}

# ============================================================================
# Teleproxy (Telegram MTProto Docker 容器部署, Direct-to-DC + Fake-TLS)
# ============================================================================
ensure_docker() {
    if ! command -v docker >/dev/null 2>&1; then
        purple "未检测到 Docker, 安装中 ..."
        case $PKG_MGR in
            apt)
                pkg_install_raw docker.io || curl -fsSL https://get.docker.com | sh
                command -v docker >/dev/null 2>&1 || pkg_install_raw docker-cli || true
                ;;
            apk)    pkg_install_raw docker docker-cli 2>/dev/null || pkg_install_raw docker ;;
            pacman) pkg_install_raw docker ;;
            zypper) pkg_install_raw docker ;;
            dnf|yum) pkg_install_raw docker 2>/dev/null || curl -fsSL https://get.docker.com | sh ;;
        esac || { red "Docker 安装失败"; return 1; }
    fi
    svc_enable_now docker
    sleep 2
    docker info >/dev/null 2>&1 || { red "Docker 服务未就绪, 请检查 docker 服务状态"; return 1; }
}

# shellcheck disable=SC2120
install_teleproxy() { # install_teleproxy [auto]
    local mode=${1:-interactive}
    if [ -f "$TP_ENV" ] && command -v docker >/dev/null 2>&1 && docker inspect "$TP_NAME" >/dev/null 2>&1; then
        yellow "检测到已部署 Teleproxy (Docker), 跳过安装。(如需升级请选菜单 21)"
        return 0
    fi

    purple "安装依赖与检查 Docker ..."
    pkg_install curl ca-certificates openssl iproute || { red "依赖安装失败"; return 1; }
    ensure_docker || return 1
    ensure_helpers

    local tp_port=443 tp_stats=8888 ee_domain secret full domain_hex ip ip_bare ext_ipv4 link_out inp
    local tp_image=$TP_IMAGE_DEFAULT

    if port_in_use 443 tcp; then
        yellow "注意: tcp/443 已被其他程序占用, 自动推荐一个空闲端口。"
        pick_port tp_port tcp
    fi
    if [ "$mode" = auto ]; then
        ee_domain=www.cloudflare.com
    else
        read -rp "Teleproxy 监听端口 [$tp_port]: " inp
        tp_port=${inp:-$tp_port}
        if ! [[ $tp_port =~ ^[0-9]+$ ]] || [ "$tp_port" -lt 1 ] || [ "$tp_port" -gt 65535 ]; then
            red "端口无效: $tp_port"; return 1
        fi
        if port_in_use "$tp_port" tcp; then
            red "tcp/$tp_port 已被占用, 请换一个端口"; return 1
        fi
        read -rp "Fake-TLS 伪装域名 (回车默认 www.cloudflare.com, 输入 none 关闭): " ee_domain
        ee_domain=${ee_domain:-www.cloudflare.com}
        [ "$ee_domain" = none ] && ee_domain=""
        if [ -n "$ee_domain" ] && ! [[ $ee_domain =~ ^[A-Za-z0-9.-]+$ ]]; then
            red "域名格式不合法: $ee_domain"; return 1
        fi
    fi

    if port_in_use "$tp_stats" tcp; then pick_port tp_stats tcp; fi

    purple "拉取 Teleproxy 官方镜像 ($tp_image) ..."
    if ! docker pull "$tp_image"; then
        yellow "从 ghcr.io 拉取失败, 尝试 Docker Hub 备用镜像 rkline0x/teleproxy:latest ..."
        tp_image=rkline0x/teleproxy:latest
        docker pull "$tp_image" || { red "镜像拉取失败, 请检查网络"; return 1; }
    fi

    secret=$(rand_hex16)
    ip=$(get_ip)
    ip_bare=${ip#[}; ip_bare=${ip_bare%]}
    ext_ipv4=""
    if [[ $ip_bare =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then ext_ipv4=$ip_bare; fi

    mkdir -p "$TP_DATA_DIR"
    docker rm -f "$TP_NAME" "${TP_NAME}-old" >/dev/null 2>&1 || true

    local args=(
        -d --name "$TP_NAME"
        --restart unless-stopped
        --log-opt max-size=5m --log-opt max-file=2
        -p "${tp_port}:443"
        -p "127.0.0.1:${tp_stats}:8888"
        -v "${TP_DATA_DIR}:/opt/teleproxy/data"
        -e "PORT=443"
        -e "EXTERNAL_PORT=${tp_port}"
        -e "STATS_PORT=8888"
        -e "DIRECT_MODE=true"
        -e "WORKERS=1"
        -e "SECRET=${secret}"
    )
    [ -n "$ee_domain" ] && args+=(-e "EE_DOMAIN=${ee_domain}")
    [ -n "$ext_ipv4" ]  && args+=(-e "EXTERNAL_IP=${ext_ipv4}")

    purple "启动 Teleproxy 容器 ..."
    docker run "${args[@]}" "$tp_image" >/dev/null || { red "容器启动失败"; return 1; }
    sleep 3
    if [ "$(docker inspect -f '{{.State.Running}}' "$TP_NAME" 2>/dev/null)" != "true" ]; then
        red "Teleproxy 容器启动异常, 日志如下:"
        docker logs --tail 30 "$TP_NAME" 2>&1
        return 1
    fi

    umask 077
    cat >"$TP_ENV" <<EOF
TP_IMAGE=$tp_image
TP_PORT=$tp_port
TP_STATS_PORT=$tp_stats
TP_SECRET=$secret
TP_EE_DOMAIN=$ee_domain
TP_EXT_IP=$ext_ipv4
EOF
    umask 022

    open_ports "$tp_port/tcp"

    [ -z "$ip_bare" ] && ip_bare='<服务器IP>'
    if [ -n "$ee_domain" ]; then
        domain_hex=$(str_to_hex "$ee_domain")
        full="ee${secret}${domain_hex}"
    else
        full="$secret"
    fi

    link_out=$(docker exec "$TP_NAME" /opt/teleproxy/teleproxy link --server "$ip_bare" --port "$tp_port" --secret "$full" 2>/dev/null || true)
    if [ -z "$link_out" ]; then
        link_out=$(printf 'tg://proxy?server=%s&port=%s&secret=%s\nhttps://t.me/proxy?server=%s&port=%s&secret=%s\n' \
            "$ip_bare" "$tp_port" "$full" "$ip_bare" "$tp_port" "$full")
    fi

    umask 077
    {
        echo "# Teleproxy (Docker: $tp_image) — 端口: $tp_port  伪装域名: ${ee_domain:-无}"
        echo "$link_out"
        echo ""
        echo "# 本地统计与二维码 (仅限本机访问, 远程可用 SSH 隧道: ssh -L ${tp_stats}:127.0.0.1:${tp_stats} root@${ip_bare})"
        echo "# 统计: http://127.0.0.1:${tp_stats}/stats   二维码: http://127.0.0.1:${tp_stats}/link"
    } >"$TP_URL_FILE"
    umask 022

    green "Teleproxy (Docker) 部署完成, 连接链接 (已保存到 $TP_URL_FILE):"
    echo
    cat "$TP_URL_FILE"
    echo

    [ "$mode" = auto ] && return 0
    if ! tp_autoupdate_enabled; then
        if ask_yn "是否开启 Teleproxy 独立每周自动更新 (拉取最新镜像并安全重建)? [Y/n]" y; then
            enable_teleproxy_autoupdate
        fi
    else
        green "Teleproxy 自动更新定时器已启用, 后续将自动拉取最新镜像并安全重建容器。"
    fi
}

show_teleproxy_link() {
    if [ -f "$TP_URL_FILE" ]; then cat "$TP_URL_FILE"; else yellow "未找到 Teleproxy 链接, 请先部署"; fi
}

uninstall_teleproxy() {
    ask_yn "确认彻底卸载 Teleproxy (删除容器、配置与链接文件)? [y/N]" n || return
    local img=""
    [ -f "$TP_ENV" ] && img=$(awk -F= '/^TP_IMAGE=/{print $2}' "$TP_ENV")
    if [ "$INIT_SYS" = systemd ]; then
        systemctl disable --now sb-teleproxy-autoupdate.timer >/dev/null 2>&1 || true
        rm -f /etc/systemd/system/sb-teleproxy-autoupdate.service /etc/systemd/system/sb-teleproxy-autoupdate.timer
    else
        cron_del teleproxy-autoupdate
    fi
    if command -v docker >/dev/null 2>&1; then
        docker rm -f "$TP_NAME" "${TP_NAME}-old" >/dev/null 2>&1 || true
        if [ -n "$img" ] && ask_yn "同时删除 Teleproxy 镜像 ($img) 以释放磁盘空间? [Y/n]" y; then
            docker rmi "$img" >/dev/null 2>&1 || true
        fi
    fi
    # 兼容清理旧版静态二进制残留 (如有)
    svc_disable_now teleproxy
    rm -f /etc/systemd/system/teleproxy.service /etc/init.d/teleproxy /usr/local/bin/teleproxy /usr/local/bin/teleproxy.bak
    rm -rf "$TP_DIR"
    if command -v userdel >/dev/null 2>&1; then userdel teleproxy 2>/dev/null || true
    elif command -v deluser >/dev/null 2>&1; then deluser teleproxy 2>/dev/null || true; fi
    if [ ! -x "$SB_BIN" ] && [ ! -d "$AGH_DIR" ]; then
        if [ "$INIT_SYS" = systemd ]; then
            systemctl disable --now sb-autoupdate.timer >/dev/null 2>&1 || true
            rm -f /etc/systemd/system/sb-autoupdate.service /etc/systemd/system/sb-autoupdate.timer
        else
            cron_del autoupdate
        fi
        rm -rf "$LIB_DIR"
    fi
    [ "$INIT_SYS" = systemd ] && systemctl daemon-reload 2>/dev/null || true
    green "Teleproxy 已彻底卸载 (Docker 引擎本身保留)"
}

# ============================================================================
# 一键全套部署 (先升级系统软件, 再依次执行: 2 → 6 → 10 → 15 → 16 → 18 → 19)
# ============================================================================
quick_deploy_all() {
    clear
    AUTO_NEED_REBOOT=0
    ui_banner "Q-PLUS  ·  一键全套部署" "7 → 2 → 6 → 10 → 15 → 16 → 18 → 19"
    echo
    echo " 即将自动执行以下 8 项任务 (全程免重复交互, 使用推荐默认配置):"
    printf "   ${C_CYAN}[1/8]${C_RST} 菜单  7  — 立即升级系统软件并应用补丁 ${C_DIM}(含内核更新则在最后提示重启)${C_RST}\n"
    printf "   ${C_CYAN}[2/8]${C_RST} 菜单  2  — 安装 sing-box ${C_DIM}(VLESS-Reality / Hysteria2 / TUIC, 小内存自动建 Swap)${C_RST}\n"
    printf "   ${C_CYAN}[3/8]${C_RST} 菜单  6  — 开启系统每日自动打补丁 ${C_DIM}(北京时间 07:00, 内核更新自动重启)${C_RST}\n"
    printf "   ${C_CYAN}[4/8]${C_RST} 菜单 10  — 开启每周日 ${UPDATE_TIME:-07:00} (北京时间) 代理软件自动更新\n"
    printf "   ${C_CYAN}[5/8]${C_RST} 菜单 15  — 安装 AdGuardHome ${C_DIM}(127.0.0.1:5353, 接入 sing-box + 看门狗)${C_RST}\n"
    printf "   ${C_CYAN}[6/8]${C_RST} 菜单 16  — 订阅并自检去广告规则 ${C_DIM}(adblockdns + anti-AD, 日志保留 24h)${C_RST}\n"
    printf "   ${C_CYAN}[7/8]${C_RST} 菜单 18  — 部署 Teleproxy Telegram 代理 ${C_DIM}(Fake-TLS: www.cloudflare.com)${C_RST}\n"
    printf "   ${C_CYAN}[8/8]${C_RST} 菜单 19  — 开启每周日 ${TP_UPDATE_TIME:-07:00} (北京时间) Teleproxy 独立自动更新\n"
    echo
    ui_hr light
    ask_yn " 确认开始一键全套部署? [Y/n]" y || return 0

    local steps=() status=()
    run_deploy_step() {
        local label=$1; shift
        echo
        skyblue "================ ${label} ================"
        if "$@"; then
            steps+=("$label"); status+=("OK")
        else
            steps+=("$label"); status+=("FAIL")
            red "步骤执行失败: $label (继续执行后续步骤)"
        fi
    }

    run_deploy_step "[1/8] 菜单  7 · 立即升级系统软件"              upgrade_now auto
    run_deploy_step "[2/8] 菜单  2 · 安装 sing-box"                install_singbox auto
    run_deploy_step "[3/8] 菜单  6 · 开启系统自动打补丁与自动重启" enable_os_autoupdate auto
    run_deploy_step "[4/8] 菜单 10 · 开启每周软件自动更新"         enable_sw_autoupdate auto
    run_deploy_step "[5/8] 菜单 15 · 安装并接入 AdGuardHome"       setup_agh auto
    run_deploy_step "[6/8] 菜单 16 · 订阅并校验去广告规则"         agh_subscribe
    run_deploy_step "[7/8] 菜单 18 · 部署 Teleproxy"               install_teleproxy auto
    run_deploy_step "[8/8] 菜单 19 · 开启 Teleproxy 自动更新"      enable_teleproxy_autoupdate auto

    echo
    ui_banner "一键全套部署结果汇总"
    local idx
    for ((idx = 0; idx < ${#steps[@]}; idx++)); do
        if [ "${status[$idx]}" = "OK" ]; then
            printf "  ${C_GREEN}✓${C_RST} %s\n" "${steps[$idx]}"
        else
            printf "  ${C_RED}✗${C_RST} %s\n" "${steps[$idx]}"
        fi
    done

    if [ -f "$URL_FILE" ]; then
        echo
        green "=== sing-box 节点链接 ($URL_FILE) ==="
        cat "$URL_FILE"
    fi
    if [ -f "$(agh_curlrc_path)" ]; then
        local agh_cred
        agh_cred=$(sed -n 's/^user = "\(.*\)"/\1/p' "$(agh_curlrc_path)" 2>/dev/null)
        echo
        green "=== AdGuardHome 管理面板 ==="
        echo "  地址: http://$(get_ip):${AGH_WEB_PORT}  (建议安全组仅放行必要端口或用 SSH 隧道)"
        [ -n "$agh_cred" ] && echo "  账号密码: $agh_cred  (保存在 $(agh_curlrc_path))"
    fi
    if [ -f "$TP_URL_FILE" ]; then
        echo
        green "=== Teleproxy Telegram 代理 ($TP_URL_FILE) ==="
        cat "$TP_URL_FILE"
    fi
    echo
    show_required_ports brief
    echo
    if [ "${AUTO_NEED_REBOOT:-0}" -eq 1 ]; then
        yellow "提示: 本次系统升级包含内核或核心组件更新, 请先保存上方节点链接与账号密码。"
        if ask_yn "是否现在重启服务器 (reboot) 使新内核生效? [y/N]" n; then
            reboot
        fi
    fi
}

# ============================================================================
# 查看当前需要开放的端口与协议 (实时检测监听状态 + 可一键放行本机防火墙)
# ============================================================================
show_required_ports() { # show_required_ports [brief]
    local mode=${1:-full}
    load_state
    local req_rules=() opt_rules=() rows=0
    local proto_txt tag ptype pport

    port_state_badge() { # port proto(tcp|udp|tcp/udp)
        local pt=$1 pr=$2
        case $pr in
            tcp) port_in_use "$pt" tcp && printf "${C_GREEN}● 监听中${C_RST}" || printf "${C_YELLOW}○ 未监听${C_RST}" ;;
            udp) port_in_use "$pt" udp && printf "${C_GREEN}● 监听中${C_RST}" || printf "${C_YELLOW}○ 未监听${C_RST}" ;;
            *)   (port_in_use "$pt" tcp || port_in_use "$pt" udp) && printf "${C_GREEN}● 监听中${C_RST}" || printf "${C_YELLOW}○ 未监听${C_RST}" ;;
        esac
    }

    port_row() { # port_row PORT PROTO SVC_LABEL STATE_PROTO BADGE_COLOR BADGE_TEXT [DIM]
        local pt=$1 pr=$2 svc=$3 spr=$4 bc=$5 bt=$6 isdim=${7:-0}
        if [ "$isdim" -eq 1 ]; then
            printf "  ${C_DIM}%-6s  %-7s  %s${C_RST}  %b  ${bc}%s${C_RST}\n" \
                "$pt" "$pr" "$(ui_pad_str "$svc" 26)" "$(port_state_badge "$pt" "$spr")" "$bt"
        else
            printf "  ${C_CYAN}%-6s${C_RST}  ${C_BOLD}%-7s${C_RST}  %s  %b  ${bc}%s${C_RST}\n" \
                "$pt" "$pr" "$(ui_pad_str "$svc" 26)" "$(port_state_badge "$pt" "$spr")" "$bt"
        fi
    }

    ui_banner "当前需开放的端口与协议" "云安全组 / 防火墙放行参考"
    printf "  ${C_DIM}%s  %s  %s  %s  %s${C_RST}\n" \
        "$(ui_pad_str "端口" 6)" "$(ui_pad_str "协议" 7)" "$(ui_pad_str "服务" 26)" "$(ui_pad_str "状态" 8)" "放行建议"
    ui_hr light

    # 1. sing-box 入站端口
    if [ -f "$CONF_DIR/inbounds.json" ]; then
        if command -v jq >/dev/null 2>&1; then
            while IFS=$'\t' read -r tag ptype pport; do
                [ -n "$pport" ] || continue
                case $ptype in
                    hysteria2|tuic|hysteria) proto_txt="UDP"; req_rules+=("${pport}/udp") ;;
                    shadowsocks|mixed|socks|http) proto_txt="TCP/UDP"; req_rules+=("${pport}/tcp" "${pport}/udp") ;;
                    *) proto_txt="TCP"; req_rules+=("${pport}/tcp") ;;
                esac
                port_row "$pport" "$proto_txt" "sing-box (${tag:-$ptype})" "${proto_txt,,}" "$C_GREEN" "[必须放行]" 0
                rows=$((rows + 1))
            done < <(jq -r '.inbounds[]? | [(.tag // .type // "inbound"), (.type // "tcp"), (.listen_port // empty | tostring)] | @tsv' "$CONF_DIR/inbounds.json" 2>/dev/null)
        else
            while IFS=$'\t' read -r ptype tag pport; do
                [ -n "$pport" ] || continue
                case $ptype in
                    hysteria2|tuic|hysteria) proto_txt="UDP"; req_rules+=("${pport}/udp") ;;
                    shadowsocks|mixed|socks|http) proto_txt="TCP/UDP"; req_rules+=("${pport}/tcp" "${pport}/udp") ;;
                    *) proto_txt="TCP"; req_rules+=("${pport}/tcp") ;;
                esac
                port_row "$pport" "$proto_txt" "sing-box (${tag:-$ptype})" "${proto_txt,,}" "$C_GREEN" "[必须放行]" 0
                rows=$((rows + 1))
            done < <(awk '
                /"type"[[:space:]]*:/ { s=$0; sub(/.*"type"[[:space:]]*:[[:space:]]*"/, "", s); sub(/".*/, "", s); t=s }
                /"tag"[[:space:]]*:/  { s=$0; sub(/.*"tag"[[:space:]]*:[[:space:]]*"/, "", s); sub(/".*/, "", s); g=s }
                /"listen_port"[[:space:]]*:/ { s=$0; sub(/.*"listen_port"[[:space:]]*:[[:space:]]*/, "", s); sub(/[^0-9].*/, "", s); if (s != "") { print t "\t" g "\t" s; t=""; g="" } }
            ' "$CONF_DIR/inbounds.json" 2>/dev/null)
        fi
    fi

    # 2. Teleproxy (Telegram MTProto)
    if [ -f "$TP_ENV" ]; then
        local tp_p tp_sp
        tp_p=$(awk -F= '/^TP_PORT=/{print $2}' "$TP_ENV" 2>/dev/null)
        tp_sp=$(awk -F= '/^TP_STATS_PORT=/{print $2}' "$TP_ENV" 2>/dev/null)
        if [ -n "$tp_p" ]; then
            req_rules+=("${tp_p}/tcp")
            port_row "$tp_p" "TCP" "Teleproxy (MTProto)" "tcp" "$C_GREEN" "[必须放行]" 0
            rows=$((rows + 1))
        fi
        if [ -n "$tp_sp" ]; then
            port_row "$tp_sp" "TCP" "Teleproxy (本地统计)" "tcp" "$C_DIM" "[仅本机, 勿开放公网]" 1
            rows=$((rows + 1))
        fi
    fi

    # 3. AdGuardHome
    if [ -d "$AGH_DIR" ] || [ -f "$AGH_DIR/AdGuardHome.yaml" ]; then
        local agh_wp=${AGH_WEB_PORT:-3000} agh_dp=${AGH_DNS_PORT:-5353}
        if [ -f "$AGH_DIR/AdGuardHome.yaml" ]; then
            local yp yd
            yp=$(awk '/^http:/{f=1;next} f&&/address:/{print $2; exit}' "$AGH_DIR/AdGuardHome.yaml" | sed 's/.*://')
            yd=$(awk '/^dns:/{f=1;next} f&&/^  port:/{print $2; exit}' "$AGH_DIR/AdGuardHome.yaml")
            [ -n "$yp" ] && agh_wp=$yp
            [ -n "$yd" ] && agh_dp=$yd
        fi
        opt_rules+=("${agh_wp}/tcp")
        port_row "$agh_wp" "TCP" "AdGuardHome (Web 面板)" "tcp" "$C_YELLOW" "[按需放行, 建议SSH隧道]" 0
        port_row "$agh_dp" "TCP/UDP" "AdGuardHome (本地 DNS)" "tcp/udp" "$C_DIM" "[仅本机, 勿开放公网]" 1
        rows=$((rows + 1))
    fi

    if [ "$rows" -eq 0 ]; then
        yellow "当前未检测到已安装的代理或管理服务, 暂无需要开放的端口。"
        return 0
    fi

    echo
    if [ "${#req_rules[@]}" -gt 0 ]; then
        green "云安全组 / 防火墙【必须放行】汇总: ${req_rules[*]}"
    fi
    if [ "${#opt_rules[@]}" -gt 0 ]; then
        yellow "【可选放行】Web 面板端口: ${opt_rules[*]}  (HTTP 明文, 推荐用 SSH 隧道访问)"
    fi

    local fw_state="未启用 (系统内无 ufw/firewalld 拦截)"
    if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q '^Status: active'; then
        fw_state="ufw 已启用"
    elif command -v firewall-cmd >/dev/null 2>&1 && svc_is_active firewalld; then
        fw_state="firewalld 已启用"
    fi
    echo "本机防火墙状态: $fw_state"

    if [ "$mode" != brief ] && [ "${#req_rules[@]}" -gt 0 ] && [[ $fw_state == *已启用 ]]; then
        echo
        if ask_yn "是否立即使用本机防火墙放行上述所有【必须放行】端口 (${req_rules[*]})? [y/N]" n; then
            open_ports "${req_rules[@]}"
        fi
    fi
}

# ============================================================================
# 查看日志 (通用, 不强依赖 journalctl)
# ============================================================================
follow_log() {
    yellow "正在实时跟踪日志, 按 Ctrl+C 返回日志菜单 ..."
    (
        trap 'exit 0' INT
        "$@"
    ) || true
    echo
}

view_logs() {
    while true; do
        clear
        ui_banner "Q-PLUS  ·  运行与更新日志中心" "输入 0 返回主菜单"
        echo
        ui_sec "服务运行日志" "最近 80 行"
        ui_row2 1 "sing-box 运行日志 (+systemd)" "" 2 "sing-box 实时滚动日志 (Ctrl+C)" ""
        ui_row2 3 "AdGuardHome 服务日志" ""          4 "Teleproxy 容器日志 (docker)" ""
        echo
        ui_sec "维护与安全日志"
        ui_row2 5 "软件每周自动更新日志" ""          6 "DNS 看门狗切换日志" ""
        ui_row2 7 "系统安全补丁自动安装日志" ""      8 "系统漏洞 / 安全更新报告" ""
        echo
        ui_row1 0 "返回主菜单" "" "muted"
        ui_hr light
        read -rp "$(printf " ${C_CYAN}▸${C_RST} 请选择日志 [0-8]: ")" lc
        echo
        case $lc in
            1)
                if [ -s "$SB_LOG" ]; then
                    purple "=== $SB_LOG (最近 80 行) ==="
                    tail -n 80 "$SB_LOG"
                else
                    yellow "$SB_LOG 暂无内容"
                fi
                if [ "$INIT_SYS" = systemd ]; then
                    echo
                    purple "=== systemd 启动/异常记录 (最近 20 行) ==="
                    journalctl -u sing-box -n 20 --no-pager 2>/dev/null || true
                fi
                pause
                ;;
            2)
                if [ -f "$SB_LOG" ]; then
                    follow_log tail -n 30 -f "$SB_LOG"
                elif [ "$INIT_SYS" = systemd ]; then
                    follow_log journalctl -u sing-box -n 30 -f
                else
                    yellow "未找到 sing-box 日志文件"; pause
                fi
                ;;
            3)
                if [ "$INIT_SYS" = systemd ]; then
                    journalctl -u AdGuardHome -n 80 --no-pager 2>/dev/null || yellow "暂无 AdGuardHome 日志"
                elif [ -f /var/log/messages ]; then
                    grep -i AdGuardHome /var/log/messages | tail -n 80 || yellow "暂无 AdGuardHome 日志"
                else
                    "$AGH_DIR/AdGuardHome" -s status 2>&1 || yellow "暂无 AdGuardHome 日志"
                fi
                pause
                ;;
            4)
                if command -v docker >/dev/null 2>&1 && docker inspect "$TP_NAME" >/dev/null 2>&1; then
                    docker logs --tail 80 "$TP_NAME" 2>&1
                else
                    yellow "未检测到运行中的 Teleproxy 容器"
                fi
                pause
                ;;
            5)
                if [ -s "$UPD_LOG" ]; then
                    tail -n 80 "$UPD_LOG"
                elif [ "$INIT_SYS" = systemd ]; then
                    journalctl -t sb-autoupdate -n 80 --no-pager 2>/dev/null || yellow "暂无自动更新日志"
                else
                    yellow "暂无自动更新日志"
                fi
                pause
                ;;
            6)
                if [ -s "$DNS_LOG" ]; then
                    tail -n 80 "$DNS_LOG"
                elif [ "$INIT_SYS" = systemd ]; then
                    journalctl -t sb-dns -n 80 --no-pager 2>/dev/null || yellow "暂无 DNS 看门狗日志"
                else
                    yellow "暂无 DNS 看门狗日志"
                fi
                pause
                ;;
            7)
                if [ -f /var/log/unattended-upgrades/unattended-upgrades.log ]; then
                    tail -n 80 /var/log/unattended-upgrades/unattended-upgrades.log
                elif [ -f "$OS_UPD_LOG" ]; then
                    tail -n 80 "$OS_UPD_LOG"
                elif [ "$INIT_SYS" = systemd ] && [ "$PKG_MGR" = dnf ]; then
                    journalctl -u dnf-automatic -n 80 --no-pager 2>/dev/null || yellow "暂无 dnf-automatic 日志"
                elif [ -f /var/log/yum.log ]; then
                    tail -n 80 /var/log/yum.log
                else
                    yellow "暂无系统自动补丁日志"
                fi
                pause
                ;;
            8)
                if [ -f "$VULN_LOG" ]; then
                    head -n 100 "$VULN_LOG"
                    local lines; lines=$(wc -l <"$VULN_LOG")
                    [ "$lines" -gt 100 ] && yellow "(共 $lines 行, 仅显示前 100 行, 完整文件: $VULN_LOG)"
                else
                    yellow "暂无扫描报告, 请先执行主菜单第 8 项"
                fi
                pause
                ;;
            0) return ;;
            *) red "无效选择"; sleep 1 ;;
        esac
    done
}

# ============================================================================
# 状态 / 主菜单
# ============================================================================
# ============================================================================
# 配置备份 / 恢复 与 节点凭据重置
# ============================================================================
do_backup() {
    local f items=() p old
    mkdir -p "$BACKUP_DIR" && chmod 700 "$BACKUP_DIR"
    f="$BACKUP_DIR/q-plus-$(date +%Y%m%d-%H%M%S).tar.gz"
    for p in etc/sing-box etc/teleproxy opt/AdGuardHome/AdGuardHome.yaml opt/AdGuardHome/.agh.env \
        opt/AdGuardHome/.agh.curlrc usr/local/lib/sb/schedule.env; do
        [ -e "/$p" ] && items+=("$p")
    done
    if [ "${#items[@]}" -eq 0 ]; then yellow "没有可备份的配置 (尚未安装任何组件)"; return 1; fi
    ( umask 077; tar -C / -czf "$f" --exclude='etc/sing-box/sing-box' --exclude='etc/sing-box/sing-box.bak' "${items[@]}" ) 2>/dev/null \
        || { red "备份失败"; rm -f "$f"; return 1; }
    green "已备份到: $f ($(du -h "$f" | awk '{print $1}'))"
    yellow "备份包含私钥与密码 (目录权限 700), 请勿上传到公开位置; 内核二进制不备份, 恢复前请先安装。"
    ls -1t "$BACKUP_DIR"/q-plus-*.tar.gz 2>/dev/null | tail -n +6 | while read -r old; do rm -f "$old"; done
}

do_restore() {
    local files=() f n c
    # shellcheck disable=SC2207
    files=($(ls -1t "$BACKUP_DIR"/q-plus-*.tar.gz 2>/dev/null))
    if [ "${#files[@]}" -eq 0 ]; then yellow "未找到备份 (目录: $BACKUP_DIR)"; return 1; fi
    echo "可用备份 (新 -> 旧, 仅保留最近 5 份):"
    n=1
    for f in "${files[@]}"; do
        echo "  $n. $(basename "$f")  ($(du -h "$f" | awk '{print $1}'))"
        n=$((n + 1))
    done
    read -rp "选择要恢复的编号 [1], 输入 0 取消: " c
    c=${c:-1}
    if ! [[ $c =~ ^[0-9]+$ ]] || [ "$c" -lt 1 ] || [ "$c" -gt "${#files[@]}" ]; then yellow "已取消"; return 0; fi
    f=${files[$((c - 1))]}
    ask_yn "将用 $(basename "$f") 覆盖当前配置并重启相关服务, 继续? [y/N]" n || return 0
    tar -C / -xzf "$f" || { red "恢复失败"; return 1; }
    if [ -x "$SB_BIN" ]; then
        if "$SB_BIN" check -C "$CONF_DIR" >/dev/null 2>&1 && svc_restart sing-box; then
            green "sing-box 配置已恢复并重启"
        else
            red "sing-box 配置校验失败, 请检查 $CONF_DIR"
        fi
    fi
    if [ -x "$AGH_DIR/AdGuardHome" ]; then
        "$AGH_DIR/AdGuardHome" -s restart >/dev/null 2>&1 && green "AdGuardHome 配置已恢复并重启"
    fi
    load_state
    sw_autoupdate_enabled && apply_sw_schedule
    tp_autoupdate_enabled && apply_tp_schedule
    [ -f "$TP_ENV" ] && yellow "Teleproxy 配置文件已恢复; 若要让运行中的容器使用恢复的密钥, 请先卸载 (菜单 22) 再重新部署 (菜单 18)。"
    return 0
}

backup_menu() {
    local c bk_cnt=0
    [ -d "$BACKUP_DIR" ] && bk_cnt=$(find "$BACKUP_DIR" -maxdepth 1 -name 'q-plus-*.tar.gz' 2>/dev/null | wc -l)
    ui_banner "配置备份与恢复" "当前已有 ${bk_cnt} 份备份"
    echo
    ui_row1 1 "立即备份配置" "打包 sing-box / AGH / Teleproxy 配置至 $BACKUP_DIR" "accent" 12
    ui_row1 2 "从备份恢复"   "选择历史备份覆盖配置并重启相关服务" "" 12
    ui_row1 3 "删除历史备份" "清理单份、仅留最新 1 份或清空备份目录" "danger" 12
    ui_row1 0 "返回主菜单"   "" "muted"
    ui_hr light
    read -rp "$(printf " ${C_CYAN}▸${C_RST} 请选择 [0-3]: ")" c
    echo
    case $c in 1) do_backup ;; 2) do_restore ;; 3) delete_backups_interactive ;; *) return 0 ;; esac
}

delete_backups_interactive() {
    local files=() f n c
    # shellcheck disable=SC2207
    files=($(ls -1t "$BACKUP_DIR"/q-plus-*.tar.gz 2>/dev/null))
    if [ "${#files[@]}" -eq 0 ]; then yellow "暂无历史配置备份 ($BACKUP_DIR)"; return 0; fi
    echo "当前历史配置备份 (共 ${#files[@]} 份, 目录 $BACKUP_DIR):"
    n=1
    for f in "${files[@]}"; do
        echo "  $n. $(basename "$f")  ($(du -h "$f" | awk '{print $1}'))"
        n=$((n + 1))
    done
    read -rp "输入编号删除单份, 输入 a 删除全部, 输入 k 仅保留最新 1 份 [0 取消]: " c
    case $c in
        a|A)
            if ask_yn "确认删除全部 ${#files[@]} 份配置备份? [y/N]" n; then
                rm -f "$BACKUP_DIR"/q-plus-*.tar.gz
                green "已删除全部配置备份"
            fi
            ;;
        k|K)
            if [ "${#files[@]}" -le 1 ]; then
                yellow "当前只有 1 份备份, 无需删减"
            else
                ls -1t "$BACKUP_DIR"/q-plus-*.tar.gz 2>/dev/null | tail -n +2 | while read -r f; do rm -f "$f"; done
                green "已保留最新 1 份配置备份, 其余旧备份已删除"
            fi
            ;;
        *)
            if [[ $c =~ ^[0-9]+$ ]] && [ "$c" -ge 1 ] && [ "$c" -le "${#files[@]}" ]; then
                f=${files[$((c - 1))]}
                rm -f "$f"
                green "已删除备份: $(basename "$f")"
            else
                yellow "已取消"
            fi
            ;;
    esac
}

clean_caches_and_baks() { # clean_caches_and_baks [keep_all|keep1|delete_all]
    local bk_mode=${1:-keep1} before after f removed_bak=0
    before=$(get_disk_avail)

    # 1. 配置备份清理
    if [ -d "$BACKUP_DIR" ]; then
        case $bk_mode in
            keep1)
                local old_cnt
                old_cnt=$(ls -1t "$BACKUP_DIR"/q-plus-*.tar.gz 2>/dev/null | tail -n +2 | wc -l)
                if [ "${old_cnt:-0}" -gt 0 ]; then
                    ls -1t "$BACKUP_DIR"/q-plus-*.tar.gz 2>/dev/null | tail -n +2 | while read -r f; do rm -f "$f"; done
                    green "已清理旧配置备份 ${old_cnt} 份 (保留最新 1 份)"
                fi
                ;;
            delete_all)
                if ls "$BACKUP_DIR"/q-plus-*.tar.gz >/dev/null 2>&1; then
                    rm -f "$BACKUP_DIR"/q-plus-*.tar.gz
                    green "已删除全部配置备份 ($BACKUP_DIR)"
                fi
                ;;
        esac
    fi

    # 2. 组件升级遗留的 .bak 与临时文件
    if [ -f "$SB_BIN.bak" ]; then
        if [ ! -x "$SB_BIN" ] || svc_is_active sing-box; then
            rm -f "$SB_BIN.bak"; removed_bak=$((removed_bak + 1))
        else
            yellow "sing-box 当前未运行, 保留 $SB_BIN.bak 以便回滚"
        fi
    fi
    for f in "$AGH_DIR/AdGuardHome.yaml.bak" "$SHORTCUT_BIN.bak" "$CONF_DIR/inbounds.json.bak" \
             "$UPD_LOG.tmp" "$DNS_LOG.tmp"; do
        if [ -f "$f" ]; then rm -f "$f"; removed_bak=$((removed_bak + 1)); fi
    done
    rm -rf /tmp/sing-box* 2>/dev/null || true
    [ "$removed_bak" -gt 0 ] && green "已清理升级遗留 .bak / 临时文件 (${removed_bak} 项)"

    # 3. 系统包管理器缓存与无用依赖
    purple "清理系统包缓存 ($PKG_MGR) ..."
    case $PKG_MGR in
        apt)
            apt-get autoremove -y -qq >/dev/null 2>&1 || true
            apt-get autoclean -qq >/dev/null 2>&1 || true
            apt-get clean >/dev/null 2>&1 || true
            ;;
        dnf)
            dnf autoremove -y -q >/dev/null 2>&1 || true
            dnf clean all >/dev/null 2>&1 || true
            ;;
        yum)    yum clean all >/dev/null 2>&1 || true ;;
        apk)    rm -rf /var/cache/apk/* 2>/dev/null || true ;;
        pacman) pacman -Sc --noconfirm >/dev/null 2>&1 || true ;;
        zypper) zypper --non-interactive clean --all >/dev/null 2>&1 || true ;;
    esac
    green "系统包缓存与无用依赖已清理"

    # 4. Docker 悬空镜像与构建缓存 (不影响正在运行的容器及在用镜像)
    if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
        docker image prune -f >/dev/null 2>&1 || true
        docker builder prune -f >/dev/null 2>&1 || true
        green "Docker 悬空镜像与构建缓存已清理 (运行中容器不受影响)"
    fi

    # 5. 压缩系统日志与旧轮转日志
    if [ "$INIT_SYS" = systemd ] && command -v journalctl >/dev/null 2>&1; then
        journalctl --vacuum-size=50M >/dev/null 2>&1 || true
        green "systemd 日志已压缩至 50MB 以内"
    fi
    rm -f "$SB_LOG_DIR"/*.gz 2>/dev/null || true

    after=$(get_disk_avail)
    green "清理完成! 根分区剩余空间: ${before} -> ${after}"
}

cleanup_menu() {
    local bk_cnt=0 bk_sz="0" bak_list=() bak_sz="0" j_sz="无" f c
    if [ -d "$BACKUP_DIR" ]; then
        bk_cnt=$(find "$BACKUP_DIR" -maxdepth 1 -name 'q-plus-*.tar.gz' 2>/dev/null | wc -l)
        [ "$bk_cnt" -gt 0 ] && bk_sz=$(du -sh "$BACKUP_DIR" 2>/dev/null | awk '{print $1}')
    fi
    for f in "$SB_BIN.bak" "$AGH_DIR/AdGuardHome.yaml.bak" "$SHORTCUT_BIN.bak" "$CONF_DIR/inbounds.json.bak"; do
        [ -f "$f" ] && bak_list+=("$f")
    done
    [ "${#bak_list[@]}" -gt 0 ] && bak_sz=$(du -ch "${bak_list[@]}" 2>/dev/null | awk 'END{print $1}')
    if [ "$INIT_SYS" = systemd ] && command -v journalctl >/dev/null 2>&1; then
        j_sz=$(journalctl --disk-usage 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="up"){print $(i+1); exit}}')
        [ -z "$j_sz" ] && j_sz="未知"
    fi

    ui_banner "删除备份与清理缓存" "根分区剩余: $(get_disk_avail)"
    printf "  ${C_DIM}配置备份${C_RST}  %s 份 (%s)  ${C_DIM}·${C_RST}  %s\n" "${bk_cnt}" "${bk_sz}" "$BACKUP_DIR"
    printf "  ${C_DIM}旧版残留${C_RST}  %s 个 .bak 文件 (%s)  ${C_DIM}·${C_RST}  ${C_DIM}systemd 日志${C_RST} %s\n" "${#bak_list[@]}" "${bak_sz}" "${j_sz}"
    ui_hr light
    ui_row1 1 "一键安全清理" "留最新 1 份备份, 清旧备份 + 包缓存 + Docker 悬空镜像 + 压日志" "accent" 12
    ui_row1 2 "仅清理缓存"   "保留全部配置备份, 仅清 .bak / 包缓存 / Docker 悬空镜像 / 旧日志" "" 12
    ui_row1 3 "删除配置备份" "查看并按需删除单份、仅留 1 份或清空 $BACKUP_DIR" "" 12
    ui_row1 4 "深度清空"     "删除全部配置备份 + 全部缓存、.bak、Docker 悬空镜像与旧日志" "danger" 12
    ui_row1 0 "返回主菜单"   "" "muted"
    ui_hr light
    read -rp "$(printf " ${C_CYAN}▸${C_RST} 请选择 [0-4]: ")" c
    echo
    case $c in
        1) clean_caches_and_baks keep1 ;;
        2) clean_caches_and_baks keep_all ;;
        3) delete_backups_interactive ;;
        4)
            ask_yn "确认删除全部配置备份并清理全部缓存 (操作不可恢复)? [y/N]" n || return 0
            clean_caches_and_baks delete_all
            ;;
        *) return 0 ;;
    esac
}

close_ports() { # 参数: 端口/协议 ...
    local r
    if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q '^Status: active'; then
        for r in "$@"; do ufw --force delete allow "$r" >/dev/null 2>&1; done
    elif command -v firewall-cmd >/dev/null 2>&1 && svc_is_active firewalld; then
        for r in "$@"; do firewall-cmd --permanent --remove-port="$r" >/dev/null 2>&1; done
        firewall-cmd --reload >/dev/null 2>&1
    fi
}

reset_credentials() {
    local f=$CONF_DIR/inbounds.json uuid short_id vp hp tp ov oh ot ip fp pbk sni name tmp
    [ -x "$SB_BIN" ] && [ -f "$f" ] || { red "请先安装 sing-box"; return 1; }
    pbk=$(grep -o 'pbk=[^&]*' "$URL_FILE" 2>/dev/null | head -n 1 | cut -d= -f2)
    [ -n "$pbk" ] || { red "未能从 $URL_FILE 读取 Reality 公钥, 无法重建节点链接"; return 1; }
    ask_yn "将重新生成 UUID、short_id 与三个端口, 旧节点链接立即失效。继续? [y/N]" n || return 0

    ov=$(jq -r '.inbounds[] | select(.tag=="vless-reality") | .listen_port' "$f")
    oh=$(jq -r '.inbounds[] | select(.tag=="hysteria2") | .listen_port' "$f")
    ot=$(jq -r '.inbounds[] | select(.tag=="tuic") | .listen_port' "$f")
    USED_PORTS=" "
    pick_port vp tcp; pick_port hp udp; pick_port tp udp
    uuid=$("$SB_BIN" generate uuid)
    short_id=$(openssl rand -hex 4 2>/dev/null)
    [ -n "$short_id" ] || short_id=$(rand_hex16 | cut -c1-8)

    cp -f "$f" "$f.bak"
    tmp=$(mktemp)
    if ! jq --arg u "$uuid" --arg sid "$short_id" --argjson v "$vp" --argjson h "$hp" --argjson t "$tp" '
        (.inbounds[] | select(.tag=="vless-reality")) |= (.listen_port = $v | .users[0].uuid = $u | .tls.reality.short_id = [$sid]) |
        (.inbounds[] | select(.tag=="hysteria2"))     |= (.listen_port = $h | .users[0].password = $u) |
        (.inbounds[] | select(.tag=="tuic"))          |= (.listen_port = $t | .users[0].uuid = $u | .users[0].password = $u)
        ' "$f" >"$tmp"; then
        rm -f "$tmp"; red "修改配置失败, 已保持原配置"; return 1
    fi
    cp -f "$tmp" "$f"; rm -f "$tmp"
    if ! "$SB_BIN" check -C "$CONF_DIR"; then
        cp -f "$f.bak" "$f"; red "配置校验失败, 已还原"; return 1
    fi
    svc_restart sing-box; sleep 2
    if ! svc_is_active sing-box; then
        cp -f "$f.bak" "$f"; svc_restart sing-box
        red "新配置启动失败, 已回滚到原配置"; return 1
    fi
    rm -f "$f.bak"

    open_ports "$vp/tcp" "$hp/udp" "$tp/udp"
    close_ports "$ov/tcp" "$oh/udp" "$ot/udp"

    ip=$(get_ip); [ -n "$ip" ] || ip='<服务器IP>'
    fp=$(openssl x509 -noout -fingerprint -sha256 -in "$WORK_DIR/cert.pem" | cut -d= -f2 | sed 's/:/%3A/g')
    sni=$(jq -r '.inbounds[] | select(.tag=="vless-reality") | .tls.server_name' "$f")
    name=$(get_hostname)
    umask 077
    cat >"$URL_FILE" <<EOF
vless://${uuid}@${ip}:${vp}?encryption=none&flow=xtls-rprx-vision&security=reality&sni=${sni}&fp=firefox&pbk=${pbk}&sid=${short_id}&type=tcp&headerType=none#${name}-reality

hysteria2://${uuid}@${ip}:${hp}/?sni=www.bing.com&insecure=1&pinSHA256=${fp}&alpn=h3&obfs=none#${name}-hy2

tuic://${uuid}:${uuid}@${ip}:${tp}?sni=www.bing.com&congestion_control=bbr&udp_relay_mode=native&alpn=h3&allow_insecure=1#${name}-tuic
EOF
    umask 022
    green "已重置 UUID、short_id 与端口, 新节点链接 (已保存到 $URL_FILE):"
    echo
    cat "$URL_FILE"
    echo
}

os_autoupdate_status() {
    case $PKG_MGR in
        apt)    svc_is_active apt-daily-upgrade.timer && [ -f /etc/apt/apt.conf.d/20auto-upgrades ] && echo "已启用 (unattended-upgrades)" || echo "未启用" ;;
        dnf)    svc_is_active dnf-automatic.timer && echo "已启用 (dnf-automatic)" || echo "未启用" ;;
        yum)    svc_is_active yum-cron && echo "已启用 (yum-cron)" || echo "未启用" ;;
        apk)    cron_has os-upgrade && echo "已启用 (cron)" || echo "未启用" ;;
        *)      (svc_is_active sb-os-upgrade.timer || cron_has os-upgrade) && echo "已启用" || echo "未启用" ;;
    esac
}

get_mem_avail_mb() {
    awk '/^MemAvailable:/{printf "%d\n", int($2/1024); f=1; exit} END{if(!f) print 0}' /proc/meminfo 2>/dev/null || echo 0
}

get_disk_avail() {
    df -Ph / 2>/dev/null | awk 'NR==2{print $4}' || echo "?"
}

show_status() {
    load_state
    ui_init_layout
    local mem_t mem_a mem_pct=0 sw_t dsk tz os_st sb_s agh_s tp_s upd_s tp_upd_s
    mem_t=$(get_mem_mb); mem_a=$(get_mem_avail_mb); sw_t=$(get_swap_mb); dsk=$(get_disk_avail)
    if [ "$mem_t" -gt 0 ]; then
        mem_pct=$(( (mem_t - mem_a) * 100 / mem_t ))
    fi
    tz=$(date +%Z 2>/dev/null || echo UTC)

    if [ -x "$SB_BIN" ]; then
        local sb_v sb_dns
        sb_v=$("$SB_BIN" version 2>/dev/null | awk 'NR==1{print $3}')
        sb_dns=$(cat "$WORK_DIR/dns.active" 2>/dev/null || echo system)
        sb_s="$(svc_is_active sing-box && ui_dot_on || ui_dot_off) sing-box ${C_DIM}v${sb_v:-?}(${sb_dns})${C_RST}"
    else
        sb_s="$(ui_dot_dim) ${C_DIM}sing-box 未装${C_RST}"
    fi

    if [ -d "$AGH_DIR" ]; then
        agh_s="$(svc_is_active AdGuardHome && ui_dot_on || ui_dot_off) AGH ${C_DIM}:${AGH_DNS_PORT}/:${AGH_WEB_PORT}${C_RST}"
    else
        agh_s="$(ui_dot_dim) ${C_DIM}AGH 未装${C_RST}"
    fi

    if [ -f "$TP_ENV" ] && command -v docker >/dev/null 2>&1; then
        local tp_st tp_p
        tp_st=$(docker inspect -f '{{.State.Status}}' "$TP_NAME" 2>/dev/null || echo stopped)
        tp_p=$(awk -F= '/^TP_PORT=/{print $2}' "$TP_ENV" 2>/dev/null)
        tp_s="$([ "$tp_st" = running ] && ui_dot_on || ui_dot_off) Teleproxy ${C_DIM}:${tp_p:-?}${C_RST}"
    else
        tp_s="$(ui_dot_dim) ${C_DIM}Teleproxy 未装${C_RST}"
    fi

    os_st=$(os_autoupdate_status)
    if [[ $os_st == 已启用* ]]; then
        os_st="$(ui_dot_on) 补丁 ${C_DIM}每日07:00${C_RST}"
    else
        os_st="$(ui_dot_dim) ${C_DIM}补丁 未启${C_RST}"
    fi

    if sw_autoupdate_enabled; then
        upd_s="$(ui_dot_on) 周更 ${C_DIM}周日${UPDATE_TIME:-07:00}${C_RST}"
    else
        upd_s="$(ui_dot_dim) ${C_DIM}周更 未启${C_RST}"
    fi

    if tp_autoupdate_enabled; then
        tp_upd_s="$(ui_dot_on) TP自更 ${C_DIM}周日${TP_UPDATE_TIME:-07:00}${C_RST}"
    else
        tp_upd_s="$(ui_dot_dim) ${C_DIM}TP自更 未启${C_RST}"
    fi

    ui_banner "Q-PLUS  ·  VPS 代理与安全运维面板" "快捷键: q / Q" "${C_DIM}快捷键: ${C_CYAN}q${C_DIM} / ${C_CYAN}Q${C_RST}"
    printf "  ${C_DIM}系统环境${C_RST}  %s ${C_DIM}(%s · %s · %s)${C_RST}\n" "$OS_PRETTY" "$PKG_MGR" "$INIT_SYS" "$tz"
    printf "  ${C_DIM}资源状态${C_RST}  内存 %sM${C_DIM}(余%sM)${C_RST} %b  ${C_DIM}·${C_RST}  Swap %sM  ${C_DIM}·${C_RST}  磁盘余 %s\n" \
        "$mem_t" "$mem_a" "$(ui_bar "$mem_pct" 8)" "$sw_t" "$dsk"
    ui_hr light
    if [ "$UI_TWO_COL" -eq 1 ]; then
        printf "  ${C_DIM}核心服务${C_RST}  %b ${C_DIM}│${C_RST} %b ${C_DIM}│${C_RST} %b\n" "$sb_s" "$agh_s" "$tp_s"
        printf "  ${C_DIM}定时维护${C_RST}  %b ${C_DIM}│${C_RST} %b ${C_DIM}│${C_RST} %b ${C_DIM}(北京)${C_RST}\n" "$os_st" "$upd_s" "$tp_upd_s"
    else
        printf "  ${C_DIM}核心服务${C_RST}  %b  %b\n" "$sb_s" "$agh_s"
        printf "            %b\n" "$tp_s"
        printf "  ${C_DIM}定时维护${C_RST}  %b  %b\n" "$os_st" "$upd_s"
        printf "            %b ${C_DIM}(北京时间)${C_RST}\n" "$tp_upd_s"
    fi
    ui_hr heavy
}

main_menu() {
    while true; do
        clear
        show_status
        echo
        printf " ${C_GREEN}★${C_RST} ${C_BOLD}${C_GREEN}快速部署${C_RST}  "
        ui_item_print 1 "一键全套部署" "accent"
        if [ "$UI_TWO_COL" -eq 1 ]; then
            printf " ${C_DIM}(升级系统 → sing-box → 补丁 → 周更 → AGH → Teleproxy)${C_RST}\n"
        else
            printf "\n             ${C_DIM}(升级系统 → sing-box → 补丁 → AGH → Teleproxy)${C_RST}\n"
        fi
        echo
        ui_sec "代理节点" "sing-box · VLESS-Reality / Hysteria2 / TUIC"
        ui_row2 2  "安装 sing-box" ""                  3  "彻底卸载 sing-box (含日志)" "danger"
        ui_row2 4  "查看节点链接" ""                   5  "重置 UUID / short_id 与端口" ""

        echo
        ui_sec "系统安全与小机器优化" "${PKG_MGR} · 北京时间 07:00"
        ui_row2 6  "开启系统自动打补丁 (自动重启)" ""  7  "立即升级系统软件" ""
        ui_row2 8  "扫描系统漏洞 / 安全更新" ""        9  "自动配置 Swap 交换空间 (≤2G)" ""

        echo
        ui_sec "软件与脚本更新" "每周日北京时间 07:00"
        ui_row2 10 "开启/修改每周自动更新 (按组件)" "" 11 "关闭每周自动更新" ""
        ui_row2 12 "立即更新 sing-box 内核" ""         13 "立即更新 AdGuardHome" ""
        ui_row2 14 "更新 Q-PLUS 脚本 (GitHub 最新)" ""

        echo
        ui_sec "去广告 DNS" "AdGuardHome · 标准 / 轻量模式"
        ui_row2 15 "安装并接入 sing-box" ""            16 "订阅 / 校验规则 (切换模式)" ""
        ui_row2 17 "卸载 AdGuardHome" "danger"

        echo
        ui_sec "Telegram 代理" "Teleproxy Docker · Fake-TLS"
        ui_row2 18 "部署 Teleproxy" ""                 19 "开启/管理 Teleproxy 自动更新" ""
        ui_row2 20 "查看连接链接与二维码" ""           21 "立即更新 Teleproxy 镜像" ""
        ui_row2 22 "卸载 Teleproxy" "danger"

        echo
        ui_sec "诊断、维护与退出"
        ui_row2 23 "查看需开放的端口与协议" ""         24 "配置备份与恢复" ""
        ui_row2 25 "删除备份与清理缓存" ""             26 "查看运行与更新日志" ""
        ui_row2 0  "退出面板" "muted"

        ui_hr light
        printf " ${C_DIM}快捷命令: q status │ q update │ q backup │ q clean │ q links${C_RST}\n"
        read -rp "$(printf " ${C_CYAN}▸${C_RST} 请输入编号 [0-26]: ")" choice
        echo
        case $choice in
            1)  quick_deploy_all; pause ;;
            2)  install_singbox; pause ;;
            3)  uninstall_singbox; pause ;;
            4)  show_nodes; pause ;;
            5)  reset_credentials; pause ;;
            6)  enable_os_autoupdate; pause ;;
            7)  upgrade_now; pause ;;
            8)  scan_vuln; pause ;;
            9)  setup_swap; pause ;;
            10) enable_sw_autoupdate; pause ;;
            11) disable_sw_autoupdate; pause ;;
            12) update_singbox_now; pause ;;
            13) update_agh_now; pause ;;
            14) update_self; pause ;;
            15) setup_agh; pause ;;
            16) agh_rules_menu; pause ;;
            17) ask_yn "确认卸载 AdGuardHome (删除其全部配置)? [y/N]" n && uninstall_agh; pause ;;
            18) install_teleproxy; pause ;;
            19) manage_teleproxy_autoupdate; pause ;;
            20) show_teleproxy_link; pause ;;
            21) update_teleproxy_now; pause ;;
            22) uninstall_teleproxy; pause ;;
            23) show_required_ports; pause ;;
            24) backup_menu; pause ;;
            25) cleanup_menu; pause ;;
            26) view_logs ;;
            0)  exit 0 ;;
            *)  red "无效选择"; sleep 1 ;;
        esac
    done
}

# 创建快捷命令 q / Q -> /usr/local/bin/q-plus.sh (本地副本, 不联网拉取第三方脚本)
setup_shortcut() {
    local src=${BASH_SOURCE[0]:-$0} name link
    mkdir -p /usr/local/bin
    if [ -f "$src" ] && [ -r "$src" ] && [ ! "$src" -ef "$SHORTCUT_BIN" ]; then
        cp -f "$src" "$SHORTCUT_BIN" && chmod 755 "$SHORTCUT_BIN"
    fi
    if [ -x "$SHORTCUT_BIN" ]; then
        for name in q Q; do
            link="/usr/local/bin/$name"
            if [ ! -e "$link" ] || [ -L "$link" ]; then
                ln -sf "$SHORTCUT_BIN" "$link" 2>/dev/null || true
            fi
        done
        rm -f /usr/local/bin/sb-plus.sh 2>/dev/null || true
        hash -r 2>/dev/null || true
    fi
}

check_env
setup_shortcut
load_state
migrate_schedule

case "${1:-menu}" in
    menu|"") main_menu ;;
    status)  show_status ;;
    update)
        if ! command -v curl >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1 || ! command -v tar >/dev/null 2>&1; then
            pkg_install curl jq ca-certificates tar >/dev/null 2>&1
        fi
        ensure_helpers
        bash "$LIB_DIR/autoupdate.sh" all
        ;;
    backup)  do_backup ;;
    clean)   clean_caches_and_baks keep1 ;;
    links)   show_nodes; echo; show_teleproxy_link ;;
    *)       echo "用法: q [menu|status|update|backup|clean|links]   (不带参数进入菜单)"; exit 2 ;;
esac
