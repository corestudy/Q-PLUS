#!/usr/bin/env bash
# ============================================================================
# q-plus.sh  —  Q-PLUS v1.0.9 (sing-box / AdGuardHome / Teleproxy 跨发行版一键管理脚本)
#
# 兼容主流 Linux 发行版 (Debian / Ubuntu / CentOS / Rocky / Alma / Fedora /
# Alpine / Arch / openSUSE), 自动适配包管理器与 systemd / OpenRC:
#   * 一键全套部署: 自动依次执行 sing-box / 系统自动补丁重启 / 软件日更 / AGH / 规则 / Teleproxy / TP自更
#   * 代理节点    : sing-box (VLESS-Reality / Hysteria2 / TUIC v5, 非共享CDN防偷跑 SNI 选优, 防 BT/SSRF 路由, 本地订阅/二维码)
#   * 网络加速    : 自适应 BBR 拥塞控制 + QUIC/UDP 缓冲区调优 + 内核防 SYN 洪水/路由重定向安全加固
#   * 系统补丁    : 各发行版原生自动安全更新 (每日北京时间 07:00, 内核更新自动重启) + 漏洞扫描
#   * 软件自动更新: 每日北京时间 07:30 (错峰避开 07:00 系统补丁重启) 自动更新 Q-PLUS / sing-box / AGH / Teleproxy (API 限流回退 + 失败回滚)
#   * 去广告 DNS  : AdGuardHome (127.0.0.1:5353, 并行 DoH + 乐观缓存 + 去限速) + adblockdns + anti-AD (支持轻量模式)
#                   订阅前后自检 + 关键域名白名单 + DNS 看门狗 (异常自动切回系统 DNS)
#   * Teleproxy   : Telegram MTProto Docker 容器部署 + 独立镜像自动更新 (Direct-to-DC + Fake-TLS + 随机填充 + 容器加固)
#   * 多节点汇总  : 多 VPS 节点变更自动更新并推送 YAML -> 汇总中心 VPS 自动合并去重 + >1k★ GitHub 主流分流规则 + 一键订阅
#   * 维护与诊断  : 一键健康诊断 (q doctor)、一键安全加固 (q harden)、网卡流量防偷跑审计 (q traffic)、更新变更查看 (q changelog/diff)、备份/清理、日志查看
#
# 用法:  sudo bash q-plus.sh   (首次运行后可直接输入 q 或 Q, 支持 q version|changelog|diff|status|doctor|harden|traffic|sni|sync|hub|sub|bbr|ports|update|restart|backup|clean)
# ============================================================================
export LANG=C.UTF-8
export LC_ALL=C.UTF-8
export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_MODE=a

# ----------------------------- 常量 -----------------------------------------
SCRIPT_VERSION="1.0.9"
SCRIPT_URL=https://raw.githubusercontent.com/corestudy/Q-PLUS/main/q-plus.sh
SCRIPT_COMMITS_API="https://api.github.com/repos/corestudy/Q-PLUS/commits?path=q-plus.sh&per_page=8"
SHORTCUT_BIN=/usr/local/bin/q-plus.sh
LAST_UPDATE_REPORT=/var/log/sb-last-update.log

# ----------------------------- 版本更新日志 (按倒序维护, 每次发版置顶追加) ---
# 格式约定: 标题行必须以 "=== vX.Y.Z (YYYY-MM-DD) ===" 开头, 供更新时自动截取新旧版本差异
read -r -d '' SCRIPT_CHANGELOG <<'CHANGELOG_EOF' || true
=== v1.0.9 (2026-12-31) ===
- 修复多台 VPS (3 机以上) 执行 sudo q hub qr 时因节点文本超 1600 字节不生成 v2rayNG 扫码二维码的问题:
  * HTTP 模式下节点较多时自动按单条节点拆分生成紧凑高清二维码 (每条 ~260 字节, 适配任意终端宽度, v2rayNG 点「+ -> 扫描二维码」秒识别)
  * 新增 sudo q hub v2ray 快捷命令: 一键输出全部 v2rayNG 兼容节点明文链接, 直接复制回 v2rayNG「从剪贴板导入」即可秒导全部节点
  * 同步校准 /import/<TOKEN> 与终端文案为 v2rayNG 最新官方中文界面名称:「订阅分组 -> + -> 允许不安全的 HTTP 地址」

=== v1.0.8 (2026-12-31) ===
- 彻底修复 v2rayNG 在 HTTP 汇总中心下扫码、一键导入或剪贴板导入无法识别的问题:
  * 根因: v2rayNG 源码 Utils.isValidSubUrl() 默认硬拦截所有公网 http:// 订阅地址，导致直接传 http://.../sub/TOKEN 给 v2rayNG 一键导入/扫码/剪贴板导入必定失败
  * 升级 /import/<TOKEN> 手机一键导入页: HTTP 模式下主按钮改用双重 URL 编码标准 Base64 节点直传 (v2rayng://install-config?url=...)，无需 HTTPS 即可一键唤起 v2rayNG 导入全部 VLESS/Hysteria2 节点；新增「一键复制全部节点链接」按钮兜底微信/内置浏览器，并附 HTTP 订阅开启「允许不安全的 URL」操作指引
  * 升级 sudo q hub qr 终端二维码: HTTP 模式下第 2 个二维码改为直接编码 v2rayNG 兼容节点 URI (VLESS/Hysteria2)，在 v2rayNG 内点「+ -> 扫描二维码」即可秒识别导入全部节点
  * 扩展 /sub/<TOKEN> User-Agent 识别规则新增 Dalvik/OkHttp，兼容老版本 v2rayNG 默认请求头

=== v1.0.7 (2026-12-31) ===
- 全栈纵深安全加固 (不影响任何日常代理速度、IPv6 与多设备体验):
  * 汇总中心 (q-plus-hub.py) 新增防爆破速率限制: 单 IP 5 分钟内认证失败 >=10 次自动限流封禁 10 分钟 (返回 HTTP 429 + Retry-After), 认证成功自动清零
  * 修复 /import/<TOKEN> 仅对本机回环反代信任 X-Forwarded-Proto (防止公网伪造协议头), 补全严格 CSP / X-Frame-Options: DENY / X-Content-Type-Options / Referrer-Policy 安全响应头, 隐藏 Server 版本指纹, 脱敏 500 内部异常, 启用 TLSv1.2+ 最低协议版本
  * 消除敏感临时文件 TOCTOU 竞态窗口 (mktemp 统一在 umask 077 下创建), 将 state.env 与历史备份恢复权限统一收紧至 600/700
  * 内核网络调优 (optimize_network) 同步启用防 SYN 洪水 (tcp_syncookies)、宽松反向路径校验 (rp_filter=2)、禁用 ICMP 路由重定向与源路由、防 TIME-WAIT 攻击 (tcp_rfc1337)
  * 强化 sing-box.service 与 q-plus-hub.service 的 systemd 沙箱隔离 (ProtectSystem/ProtectHome/ProtectKernel*/RestrictSUIDSGID/LockPersonality)
  * 新增菜单 14 / sudo q harden 一键安全加固: 自动校准敏感文件 600/700 权限、补齐旧节点 Reality max_time_difference 防重放、应用内核安全参数、刷新沙箱化服务单元、可选一键启用 Fail2ban SSH 防爆破
  * 升级 sudo q doctor 安全基线审计: 新增敏感文件权限、内核安全参数、SSH 防爆破状态与 Hub 明文暴露提醒; 主菜单顺延整理为 1-34

=== v1.0.6 (2026-12-31) ===
- 汇总中心客户端一键订阅全面支持 v2rayNG 一键导入:
  * 合并 YAML 时自动同步生成全节点标准 URI Base64 订阅 (/etc/q-plus-hub/merged.b64, 完整支持 VLESS-Reality / Hysteria2 / TUIC / Trojan / SS)
  * 同一订阅地址 /sub/<TOKEN> 自动根据 User-Agent 识别客户端 (Clash/Mihomo 返回 YAML, v2rayNG/v2rayN/Shadowrocket/NekoBox 自动返回 Base64), 亦支持 ?format=v2ray 与 ?format=clash 显式指定
  * 新增手机浏览器一键导入页 /import/<TOKEN>: 打开页面直接点击按钮唤起「一键导入到 v2rayNG」(支持 install-sub 与旧版 install-config) / Clash / Shadowrocket, 日志同样严格脱敏 /import/***
  * 新增 sudo q hub qr 命令与汇总信息页二维码展示, 手机扫码即可一键导入 v2rayNG

=== v1.0.5 (2026-12-11) ===
- 将原「重置凭据、密钥与端口」拆分为两个独立按钮: 菜单 5「重置凭据与密钥 (保留端口)」与菜单 6「修改 / 重置代理端口」
- 重置凭据与密钥时严格保留现有监听端口，避免触发 GCP / AWS / Oracle 云安全组重新放行
- 新增「修改 / 重置代理端口」(菜单 6 / q ports reset): 支持手动指定/还原原端口，也支持随机重新生成空闲端口，修改后自动校验重启并同步汇总中心
- 主菜单序号顺延整理为 1-33 并同步全仓库提示文案与文档

=== v1.0.4 (2026-12-11) ===
- 彻底修复修改 Reality SNI / 刷新订阅 / 重置凭据时因 state.env 缓存旧 REALITY_PBK 导致公私钥不匹配、Reality 全部报 processed invalid connection 的严重 Bug
- 新增 derive_reality_pbk(): 每次生成节点链接与 clash-meta.yaml 时直接从 inbounds.json 的 X25519 private_key 数学推导真实 public_key 并自动校准 state.env，永久杜绝公私钥漂移
- q doctor 新增 Reality 公私钥一致性校验: 自动核对 inbounds.json 私钥与 clash-meta.yaml 公钥是否严格匹配

=== v1.0.3 (2026-12-11) ===
- 修复 Clash Verge Rev / Mihomo 中「⚖️ 负载均衡」策略组测速显示 Error 的问题: 关闭负载均衡组 lazy 懒加载 (lazy: false) 并配置 max-failed-times: 2 与 timeout: 3000，主动健康检查并自动剔除超时死节点
- 修复汇总中心 (q-plus-hub.py) 开启本机收录时 nodes/<本机>.yaml 旧副本覆盖本机最新 clash-meta.yaml 导致换 SNI/改凭据后 Reality 节点不同步的 Bug
- 汇总中心 (菜单 31 -> 4 / q hub update) 新增「一键汇总所有 YAML 并更新订阅」按钮: 自动刷新本机最新 YAML、热更新汇总引擎、聚合全部 nodes/*.yaml、逐台检测节点连通性并标出超时僵尸节点、重启订阅服务刷新 ETag

=== v1.0.2 (2026-12-11) ===
- 新增脚本更新变更展示: 每次手动更新 (菜单 17) 或自动更新 (q update / 每日定时) 自动展示新旧版本之间的更新日志、GitHub 提交记录与代码行数变更摘要
- 手动更新完成后自动停留展示本次修改内容，支持输入 d 查看新旧脚本完整代码差异 (diff -u)，不再 1 秒清屏跳过
- 新增 q changelog / q diff 快捷命令与日志中心第 10 项「脚本版本日志与最近更新变更」，随时查看历史更新与最近一次自动更新改了什么

=== v1.0.1 (2026-12-11) ===
- 新增语义化脚本版本号体系 (SCRIPT_VERSION / q version / q -v)
- 防 REALITY 未认证回落流量偷跑: 默认候选池替换为 7 个非大型共享公共 CDN 且支持 TLS 1.3 + HTTP/2 的独立基础设施域名 (覆盖亚太/美西/欧洲)
- 新增三层共享 CDN 自动风险检测 (黑名单 + DNS CNAME + 单次复用 HTTPS 响应头) 与自定义域名告警确认
- 加固 vless-reality 默认启用 max_time_difference: "2m" 防重放
- 升级 q doctor 安全审计，新增菜单 32 / q traffic (网卡流量、Reality 端口来源 IP 排行、vnStat/iftop 监控) 与 q sni 快捷命令
- 主菜单序号严格按 1-32 顺序重排并同步全仓库提示文案与文档
CHANGELOG_EOF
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

# 默认 Reality 伪装域名与候选池: 仅内置经实测验证的非大型共享公共 CDN、支持 TLS 1.3 + HTTP/2 (h2)
# 且覆盖亚太 / 美西 / 欧洲的独立基础设施域名, 避免使用 Cloudflare / Akamai / Fastly / CloudFront / Azure 等共享 CDN
REALITY_SNI=www.debian.org
REALITY_SNI_CANDIDATES=(
    www.debian.org
    www.osaka-u.ac.jp
    www.washington.edu
    www.postgresql.org
    www.hetzner.com
    ethz.ch
    www.opensuse.org
)
REALITY_PBK=""
BLOCK_BT=1
BLOCK_PRIVATE=1
CLASH_FILE=$WORK_DIR/clash-meta.yaml
SUB_FILE=$WORK_DIR/sub.b64
SYNC_ENV=$WORK_DIR/sync.env
SYNC_LOG=/var/log/sb-sync.log
HUB_DIR=/etc/q-plus-hub
HUB_ENV=$HUB_DIR/hub.env
HUB_NODES_DIR=$HUB_DIR/nodes
HUB_MERGED_YAML=$HUB_DIR/merged.yaml
HUB_SCRIPT=$LIB_DIR/q-plus-hub.py
HUB_LOG=/var/log/q-plus-hub.log
NET_SYSCTL_CONF=/etc/sysctl.d/99-z-q-plus-net.conf
NET_SYSCTL_CONF_OLD=/etc/sysctl.d/99-q-plus-net.conf
AGH_WEB_BIND="127.0.0.1"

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
UPDATE_TIME=07:30          # 北京时间 (UTC+8), 错开 07:00 系统安全补丁与内核重启
TP_UPDATE_TIME=07:45       # 北京时间 (UTC+8), Teleproxy 独立自动更新默认时间 (错峰防抢锁)
CACHED_IP=""
AUTO_CORE=1
AUTO_AGH=1
AUTO_TP=1
AUTO_SELF=1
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

AGH_TMP=""
cleanup_on_exit() {
    [ -n "${AGH_TMP:-}" ] && rm -f "$AGH_TMP" 2>/dev/null || true
}
trap cleanup_on_exit EXIT

ensure_agh_tmp() {
    if [ -z "${AGH_TMP:-}" ] || [ ! -f "$AGH_TMP" ]; then
        AGH_TMP=$(umask 077; mktemp)
    fi
}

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

# 提取指定端口的全部本地监听地址 (兼容 ss 与 netstat 及 IPv4/IPv6)
port_local_addrs() { # port_local_addrs PORT
    local p=$1
    if command -v ss >/dev/null 2>&1; then
        ss -tuln 2>/dev/null | awk -v p="$p" '
            NR>1 {
                addr = $5
                if (addr ~ ("[:.]" p "$")) print addr
            }'
    elif command -v netstat >/dev/null 2>&1; then
        netstat -tuln 2>/dev/null | awk -v p="$p" '
            NR>2 {
                addr = $4
                if (addr ~ ("[:.]" p "$")) print addr
            }'
    fi
}

# 检测端口是否存在非回环 (公网/局域网/全网卡) 监听地址; 有暴露返回 0
port_exposed_nonlocal() { # port_exposed_nonlocal PORT
    local p=$1 addr host
    while IFS= read -r addr; do
        [ -n "$addr" ] || continue
        host=${addr%:*}
        case $host in
            127.*|"[::1]"|"::1"|"::ffff:127."*|"localhost") ;;
            *) return 0 ;;
        esac
    done < <(port_local_addrs "$p")
    return 1
}

# 检测端口是否仅在回环地址监听 (至少存在 1 条监听且全部为回环)
port_listening_local_only() { # port_listening_local_only PORT
    local p=$1 addr host seen=0
    while IFS= read -r addr; do
        [ -n "$addr" ] || continue
        seen=1
        host=${addr%:*}
        case $host in
            127.*|"[::1]"|"::1"|"::ffff:127."*|"localhost") ;;
            *) return 1 ;;
        esac
    done < <(port_local_addrs "$p")
    [ "$seen" -eq 1 ]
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
    head -c 16 /dev/urandom 2>/dev/null | od -An -tx1 2>/dev/null | tr -d ' \n'
    echo
}

# 通用 DNS A 记录查询 (优先 dig, 回退 nslookup, 兼容 bind-utils 与 BusyBox)
dns_query_a() { # dns_query_a domain port
    local d=$1 p=$2
    if command -v dig >/dev/null 2>&1; then
        dig +time=3 +tries=2 +short @127.0.0.1 -p "$p" "$d" A 2>/dev/null | grep -E '^[0-9]+\.' | head -n 1
    elif command -v nslookup >/dev/null 2>&1; then
        nslookup -port="$p" "$d" 127.0.0.1 2>/dev/null | awk '
            /^Name:/ { seen=1; next }
            seen && /^Address/ {
                for (i=2; i<=NF; i++) {
                    sub(/#.*/, "", $i)
                    if ($i ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/ && $i != "127.0.0.1") { print $i; exit }
                }
            }'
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
    if [[ $EUID -ne 0 ]]; then
        local src=${BASH_SOURCE[0]:-}
        if command -v sudo >/dev/null 2>&1 \
            && [ -n "$src" ] && [ -f "$src" ] && [ -r "$src" ] \
            && head -n 1 "$src" 2>/dev/null | grep -qx '#!/usr/bin/env bash'; then
            yellow "当前非 root 用户, 正在通过 sudo 自动提权 ..." >&2
            exec sudo bash -- "$src" "$@"
        fi
        red "请使用 root 或 sudo 运行 (例如: curl -fsSL $SCRIPT_URL | sudo bash -s -- auto)" >&2
        exit 1
    fi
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
        apt)    apt-get -o DPkg::Lock::Timeout=120 update -qq || yellow "apt update 失败, 继续尝试安装" ;;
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
        apt)    apt-get -o DPkg::Lock::Timeout=120 install -y -qq --no-install-recommends -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold "$@" >/dev/null ;;
        dnf)    dnf install -y -q "$@" >/dev/null ;;
        yum)    yum install -y -q "$@" >/dev/null ;;
        apk)    apk add --no-cache -q "$@" >/dev/null ;;
        pacman) pacman -S --noconfirm --needed "$@" >/dev/null ;;
        zypper) zypper --non-interactive install --no-recommends "$@" >/dev/null ;;
    esac
}

# 逻辑包名映射: curl ca-certificates openssl jq tar iproute dnsutils
pkg_install() {
    local mapped=() p rc=0
    for p in "$@"; do
        case $p in
            iproute)
                case $PKG_MGR in
                    dnf|yum) mapped+=(iproute) ;;
                    *)       mapped+=(iproute2) ;;
                esac ;;
            dnsutils)
                case $PKG_MGR in
                    apt)     pkg_install_raw bind9-dnsutils 2>/dev/null || pkg_install_raw dnsutils || rc=$?; continue ;;
                    dnf|yum|zypper) mapped+=(bind-utils) ;;
                    apk)     mapped+=(bind-tools) ;;
                    pacman)  mapped+=(bind) ;;
                esac ;;
            python3)
                case $PKG_MGR in
                    pacman)  mapped+=(python) ;;
                    *)       mapped+=(python3) ;;
                esac ;;
            *) mapped+=("$p") ;;
        esac
    done
    if [ "${#mapped[@]}" -gt 0 ]; then
        pkg_install_raw "${mapped[@]}" || rc=$?
    fi
    return "$rc"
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
    # 旧版本的时间按服务器时区保存, 统一迁移为北京时间错峰默认 (07:30 / 07:45)
    SCHED_LEGACY=0
    if [ -f "$SCHED_ENV" ] && ! grep -q '^UPDATE_TZ=bj' "$SCHED_ENV"; then
        UPDATE_TIME=07:30
        SCHED_LEGACY=1
    fi
    TP_SCHED_LEGACY=0
    if [ -f "$SCHED_ENV" ] && grep -q '^TP_UPDATE_TIME=' "$SCHED_ENV" && ! grep -q '^TP_UPDATE_TZ=bj' "$SCHED_ENV"; then
        TP_UPDATE_TIME=07:45
        TP_SCHED_LEGACY=1
    fi
    return 0
}

# 安全读取 key=value 文件 (不执行 shell source, 防止注入)
env_get() { # env_get FILE KEY [DEFAULT]
    local f=$1 k=$2 def=${3:-} val=""
    if [ -r "$f" ]; then
        val=$(awk -v key="$k" '
            /^[[:space:]]*#/ || /^[[:space:]]*$/ { next }
            {
                idx = index($0, "=")
                if (idx > 0 && substr($0, 1, idx - 1) == key) {
                    v = substr($0, idx + 1)
                }
            }
            END { print v }
        ' "$f" 2>/dev/null)
        # 去除成对首尾引号
        if [[ $val == \'*\' ]]; then val=${val#\'}; val=${val%\'}
        elif [[ $val == \"*\" ]]; then val=${val#\"}; val=${val%\"}; fi
    fi
    if [ -n "$val" ]; then printf '%s\n' "$val"; else printf '%s\n' "$def"; fi
}

kv_set() { # kv_set FILE KEY VALUE [MODE]
    local f=$1 k=$2 v=$3 m=${4:-} dir tmp old_mode=""
    [[ $k =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || return 1
    [[ $v != *$'\n'* && $v != *$'\r'* ]] || return 1
    dir=$(dirname "$f")
    mkdir -p "$dir"
    if [ -z "$m" ] && [ -f "$f" ]; then
        old_mode=$(stat -c '%a' "$f" 2>/dev/null || echo 644)
    fi
    tmp=$(umask 077; mktemp "$dir/.kv.XXXXXX") || return 1
    [ -f "$f" ] && grep -v "^${k}=" "$f" >"$tmp" 2>/dev/null || true
    printf '%s=%s\n' "$k" "$v" >>"$tmp" || { rm -f "$tmp"; return 1; }
    chmod "${m:-${old_mode:-644}}" "$tmp" 2>/dev/null || true
    mv -f "$tmp" "$f" || { rm -f "$tmp"; return 1; }
}

set_state()   { kv_set "$STATE" "$1" "$2" 600; }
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
    local r failed=0
    if command -v ufw >/dev/null 2>&1 && LC_ALL=C ufw status 2>/dev/null | grep -q '^Status: active'; then
        for r in "$@"; do
            [ -n "$r" ] || continue
            ufw allow "$r" >/dev/null 2>&1 || failed=1
        done
        if [ "$failed" -eq 0 ]; then green "ufw 已放行: $*"
        else yellow "ufw 放行部分端口失败, 请检查: $*"; fi
    elif command -v firewall-cmd >/dev/null 2>&1 && svc_is_active firewalld; then
        for r in "$@"; do
            [ -n "$r" ] || continue
            firewall-cmd --add-port="$r" >/dev/null 2>&1 || failed=1
            firewall-cmd --permanent --add-port="$r" >/dev/null 2>&1 || failed=1
        done
        if [ "$failed" -eq 0 ]; then green "firewalld 已放行 (运行时+永久): $*"
        else yellow "firewalld 放行部分端口失败, 请检查: $*"; fi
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
    local tag=$1 entry=$2 tmp rc=0
    tmp=$(mktemp)
    (crontab -l 2>/dev/null || true) | grep -vE "# (sb|q)-plus:${tag}$" >"$tmp"
    printf '%s # q-plus:%s\n' "$entry" "$tag" >>"$tmp"
    crontab "$tmp" || rc=$?
    rm -f "$tmp"
    if [ "$rc" -eq 0 ] && [ "$INIT_SYS" = openrc ]; then
        svc_enable_now crond 2>/dev/null || svc_enable_now cron 2>/dev/null || true
    fi
    return "$rc"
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
    local tmp_au tmp_wd

    # ---- 1. 软件更新 (sing-box / AdGuardHome / Teleproxy Docker) + 漏洞扫描 --
    # 使用同目录临时文件 + 原子 mv 替换新 inode, 防止正在运行的 autoupdate.sh 被原地截断
    tmp_au=$(mktemp "$LIB_DIR/.autoupdate.XXXXXX") || return 1
    cat >"$tmp_au" <<'HELPER_EOF'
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
        [ ! -f "$LOCK_DIR/pid" ] && sleep 1
        old_pid=$(cat "$LOCK_DIR/pid" 2>/dev/null || echo 0)
        if [[ $old_pid =~ ^[0-9]+$ ]] && [ "$old_pid" -gt 0 ] && kill -0 "$old_pid" 2>/dev/null; then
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

# 通用版本比较 ($1 > $2 返回 0; 正确处理预发布标签: 1.12.0 > 1.12.0-beta.1)
ver_gt() {
    awk -v a="$1" -v b="$2" 'BEGIN{
        pa = (index(a, "-") > 0) ? substr(a, index(a, "-") + 1) : ""
        pb = (index(b, "-") > 0) ? substr(b, index(b, "-") + 1) : ""
        ma = (index(a, "-") > 0) ? substr(a, 1, index(a, "-") - 1) : a
        mb = (index(b, "-") > 0) ? substr(b, 1, index(b, "-") - 1) : b
        na=split(ma,va,"."); nb=split(mb,vb,"."); n=(na>nb?na:nb)
        for(i=1;i<=n;i++){ x=va[i]+0; y=vb[i]+0; if(x>y) exit 0; if(x<y) exit 1 }
        if(pa=="" && pb!="") exit 0
        if(pa!="" && pb=="") exit 1
        exit (pa > pb ? 0 : 1)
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
    local mode=${1:-update} json="" ver="" url="" cur tmp new digest="" actual redir
    # 上次升级已验证服务运行正常, 清理旧内核备份 (约 80MB), 节省小硬盘空间
    [ "$mode" = update ] && svc_active sing-box && rm -f "$SB_BIN.bak"
    if [ "$mode" = update ] && [ ! -x "$SB_BIN" ]; then
        log "sing-box 未安装, 跳过"; return 0
    fi
    if json=$(curl -fsSL "${CURL_RETRY[@]}" -m 30 -H 'Accept: application/vnd.github+json' \
        https://api.github.com/repos/SagerNet/sing-box/releases/latest 2>/dev/null); then
        ver=$(jq -r '.tag_name // empty' <<<"$json"); ver=${ver#v}
        url=$(jq -r --arg s "linux-${ARCH}.tar.gz" \
            '[.assets[].browser_download_url | select(endswith($s))][0] // empty' <<<"$json")
        digest=$(jq -r --arg s "linux-${ARCH}.tar.gz" \
            '[.assets[] | select(.browser_download_url | endswith($s)) | .digest][0] // empty' <<<"$json")
    fi
    # GitHub API 限流 (403, 60次/小时) 时自动回退到 Releases 302 重定向解析版本号
    if [ -z "$ver" ] || [ -z "$url" ]; then
        log "GitHub API 获取失败或受限, 回退至 Releases 重定向解析 ..."
        redir=$(curl -fsSLI -m 20 -o /dev/null -w '%{url_effective}' \
            https://github.com/SagerNet/sing-box/releases/latest 2>/dev/null || true)
        ver=${redir##*/}
        ver=${ver#v}
        if [[ $ver =~ ^[0-9]+\.[0-9]+\.[0-9]+([.-][0-9A-Za-z]+)*$ ]]; then
            url="https://github.com/SagerNet/sing-box/releases/download/v${ver}/sing-box-${ver}-linux-${ARCH}.tar.gz"
        else
            log "无法获取 sing-box 最新版本信息"; return 1
        fi
    fi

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
    else
        log "警告: 未从 GitHub API 获取到 sing-box $ver 的 SHA256 摘要 (可能触发了 API 限流回退), 已跳过摘要比对"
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
    if ! cp -p "$SB_BIN" "$SB_BIN.bak" || ! cp -f "$new" "$SB_BIN.new"; then
        log "写入新内核或备份旧内核失败 (可能磁盘空间不足), 放弃升级"
        rm -f "$SB_BIN.new"; rm -rf "$tmp"; return 1
    fi
    chmod 755 "$SB_BIN.new" && mv -f "$SB_BIN.new" "$SB_BIN"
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
    local TP_IMAGE="" TP_PORT="" TP_STATS_PORT="" TP_SECRET="" TP_EE_DOMAIN="" TP_EXT_IP="" TP_RANDOM_PADDING="true"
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
        --security-opt no-new-privileges:true
        --cap-drop=ALL --cap-add=NET_BIND_SERVICE
        --pids-limit 128
        --memory 128m
        --log-opt max-size=5m --log-opt max-file=2
        -p "${TP_PORT}:443"
        -p "127.0.0.1:${TP_STATS_PORT}:8888"
        -v "${TP_DATA_DIR}:/opt/teleproxy/data"
        -e "PORT=443"
        -e "EXTERNAL_PORT=${TP_PORT}"
        -e "STATS_PORT=8888"
        -e "DIRECT_MODE=true"
        -e "RANDOM_PADDING=${TP_RANDOM_PADDING:-true}"
        -e "WORKERS=1"
        -e "SECRET=${TP_SECRET}"
    )
    [ -n "$TP_EE_DOMAIN" ] && args+=(-e "EE_DOMAIN=${TP_EE_DOMAIN}")
    [ -n "$TP_EXT_IP" ]    && args+=(-e "EXTERNAL_IP=${TP_EXT_IP}")

    if docker run "${args[@]}" "$TP_IMAGE" >/dev/null 2>&1; then
        sleep 5
        if [ "$(docker inspect -f '{{.State.Running}}' "$TP_NAME" 2>/dev/null)" = "true" ] \
            && [ "$(docker inspect -f '{{.RestartCount}}' "$TP_NAME" 2>/dev/null || echo 1)" = "0" ]; then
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
            apt-get -o DPkg::Lock::Timeout=120 update -qq >/dev/null 2>&1
            apt-get -o DPkg::Lock::Timeout=120 install -y -qq --no-install-recommends debsecan >/dev/null 2>&1 || { log "debsecan 安装失败"; return 1; }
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
        apt-get -o DPkg::Lock::Timeout=120 update -qq >/dev/null 2>&1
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

update_self_script() {
    local url="https://raw.githubusercontent.com/corestudy/Q-PLUS/main/q-plus.sh"
    local commits_api="https://api.github.com/repos/corestudy/Q-PLUS/commits?path=q-plus.sh&per_page=5"
    local target="/usr/local/bin/q-plus.sh"
    local report_file="/var/log/sb-last-update.log"
    local tmp old_ver new_ver chg_notes diff_stat commits_txt line
    mkdir -p /usr/local/bin
    tmp=$(mktemp /usr/local/bin/.q-plus.XXXXXX) || return 1
    if ! curl -fsSL "${CURL_RETRY[@]}" -m 30 -H 'Cache-Control: no-cache' "${url}?_=$(date +%s)" -o "$tmp" 2>/dev/null; then
        rm -f "$tmp"
        log "拉取 Q-PLUS 最新脚本失败, 跳过"
        return 1
    fi
    sed -i 's/\r$//' "$tmp" 2>/dev/null || true
    if [ ! -s "$tmp" ] || ! head -n 1 "$tmp" | grep -qx '#!/usr/bin/env bash' \
        || ! head -n 20 "$tmp" | grep -q 'q-plus.sh' || ! bash -n "$tmp" 2>/dev/null; then
        rm -f "$tmp"
        log "Q-PLUS 新版脚本校验未通过, 跳过更新"
        return 1
    fi
    old_ver=$(awk -F'"' '/^SCRIPT_VERSION=/{print $2; exit}' "$target" 2>/dev/null || true)
    new_ver=$(awk -F'"' '/^SCRIPT_VERSION=/{print $2; exit}' "$tmp" 2>/dev/null || true)
    if [ -f "$target" ] && cmp -s "$tmp" "$target"; then
        rm -f "$tmp"
        log "Q-PLUS 脚本已是最新 (v${old_ver:-unknown})"
        return 0
    fi
    [ -f "$target" ] && cp -p "$target" "$target.bak" 2>/dev/null || true
    chmod 755 "$tmp" && mv -f "$tmp" "$target" || { rm -f "$tmp"; log "写入新版 Q-PLUS 脚本失败"; return 1; }
    ln -sf "$target" /usr/local/bin/q 2>/dev/null || true
    ln -sf "$target" /usr/local/bin/Q 2>/dev/null || true
    log "Q-PLUS 脚本已自动更新: v${old_ver:-legacy} -> v${new_ver:-unknown}"

    # 提取本次更新变更说明、代码行数变动与 GitHub 提交记录, 写入日志与最近更新报告
    local stop_ver="$old_ver" max_sec=5
    if [ -n "$old_ver" ] && [ "$old_ver" = "$new_ver" ]; then
        stop_ver=""; max_sec=1
    fi
    chg_notes=$(awk -v old_v="$stop_ver" -v max_sec="$max_sec" '
        index($0, "SCRIPT_CHANGELOG") && index($0, "CHANGELOG_EOF") { in_blk=1; next }
        /^CHANGELOG_EOF$/ { in_blk=0; exit }
        !in_blk { next }
        /^=== v/ {
            sec_ver=$2; sub(/^v/, "", sec_ver)
            if (old_v != "" && old_v != "legacy" && old_v != "unknown" && sec_ver == old_v) exit
            sec_cnt++
            if (max_sec > 0 && sec_cnt > max_sec) exit
        }
        { print }
    ' "$target" 2>/dev/null || true)
    if [ -f "$target.bak" ]; then
        local ol nl add_c=0 del_c=0
        ol=$(wc -l <"$target.bak" 2>/dev/null | tr -d ' ')
        nl=$(wc -l <"$target" 2>/dev/null | tr -d ' ')
        if command -v diff >/dev/null 2>&1; then
            read -r add_c del_c < <(diff -u "$target.bak" "$target" 2>/dev/null | awk '
                /^\+\+\+|^---/ { next }
                /^\+/ { a++ }
                /^-/  { d++ }
                END { printf "%d %d\n", a+0, d+0 }
            ')
            diff_stat="代码变动: ${ol:-?} 行 -> ${nl:-?} 行 (+${add_c:-0} / -${del_c:-0} 行)"
        else
            diff_stat="代码变动: ${ol:-?} 行 -> ${nl:-?} 行"
        fi
    fi
    commits_txt=""
    if command -v jq >/dev/null 2>&1; then
        commits_txt=$(curl -fsSL --connect-timeout 3 -m 5 -H 'Accept: application/vnd.github+json' "$commits_api" 2>/dev/null \
            | jq -r 'if type=="array" then .[:5][] | "  - " + (.sha[0:7]) + " (" + ((.commit.committer.date // "")[0:10]) + ") " + ((.commit.message // "") | split("\n")[0]) else empty end' 2>/dev/null || true)
    fi
    {
        echo "========================================================================"
        echo "Q-PLUS 脚本更新变更报告: v${old_ver:-legacy} -> v${new_ver:-unknown} ($(date '+%F %T %Z'))"
        echo "========================================================================"
        [ -n "${diff_stat:-}" ] && echo "$diff_stat"
        if [ -n "$chg_notes" ]; then
            echo ""
            echo "[版本更新说明]"
            printf '%s\n' "$chg_notes"
        fi
        if [ -n "$commits_txt" ]; then
            echo ""
            echo "[GitHub 最近提交记录]"
            printf '%s\n' "$commits_txt"
        fi
    } >"$report_file" 2>/dev/null && chmod 644 "$report_file" 2>/dev/null || true

    [ -n "${diff_stat:-}" ] && log "  $diff_stat"
    if [ -n "$chg_notes" ]; then
        while IFS= read -r line; do
            [ -n "$line" ] && log "  $line"
        done <<<"$chg_notes"
    fi
    log "  详细变更报告已保存: $report_file (随时运行 q changelog 或 q diff 查看)"

    "$target" refresh-helpers >/dev/null 2>&1 || log "警告: refresh-helpers 执行失败"
    if [ -f "$CONF_DIR/inbounds.json" ]; then
        "$target" sub >/dev/null 2>&1 || true
    fi
    if [ -f /etc/q-plus-hub/hub.env ]; then
        "$target" hub merge >/dev/null 2>&1 && log "已热更新 q-plus-hub 引擎并重新合并 merged.yaml" || log "警告: hub merge 热更新失败"
    fi
    if [ -f "$AGH_DIR/AdGuardHome.yaml" ]; then
        "$target" agh-lock >/dev/null 2>&1 || log "警告: agh-lock 校验失败"
    fi
    return 0
}

rc=0
case "${1:-all}" in
    core-install) update_core install || rc=$? ;;
    core)         update_core update || rc=$? ;;
    agh)          update_agh || rc=$? ;;
    teleproxy)    update_teleproxy || rc=$? ;;
    self)         update_self_script || rc=$? ;;
    scan)         scan_vuln || rc=$? ;;
    all-force)
        update_self_script || rc=$?
        update_core update || rc=$?
        update_agh || rc=$?
        update_teleproxy || rc=$?
        if [ -f "$WORK_DIR/sync.env" ] && [ -x /usr/local/bin/q-plus.sh ]; then
            /usr/local/bin/q-plus.sh push >/dev/null 2>&1 && log "已检查并同步节点 YAML 至汇总中心" || log "同步节点 YAML 至汇总中心失败 (下次重试)"
        fi
        scan_vuln || true
        ;;
    all)
        if [ "${AUTO_SELF:-1}" = 1 ]; then update_self_script || rc=$?; else log "Q-PLUS 脚本已设为仅手动更新, 跳过 (菜单 19 可手动更新)"; fi
        if [ "${AUTO_CORE:-1}" = 1 ]; then update_core update || rc=$?; else log "sing-box 已设为仅手动更新, 跳过 (菜单 17 可手动更新)"; fi
        if [ "${AUTO_AGH:-1}" = 1 ]; then update_agh || rc=$?; else log "AdGuardHome 已设为仅手动更新, 跳过 (菜单 18 可手动更新)"; fi
        if [ "${AUTO_TP:-1}" = 1 ]; then update_teleproxy || rc=$?; else log "Teleproxy 已设为仅手动更新, 跳过 (菜单 26 可手动更新)"; fi
        if [ -f "$WORK_DIR/sync.env" ] && [ -x /usr/local/bin/q-plus.sh ]; then
            /usr/local/bin/q-plus.sh push >/dev/null 2>&1 && log "已检查并同步节点 YAML 至汇总中心" || log "同步节点 YAML 至汇总中心失败 (下次重试)"
        fi
        scan_vuln || true
        ;;
    *) echo "usage: $0 {core-install|core|agh|teleproxy|self|scan|all|all-force}"; exit 2 ;;
esac
trim_log
exit "$rc"
HELPER_EOF
    chmod 755 "$tmp_au" && mv -f "$tmp_au" "$LIB_DIR/autoupdate.sh" || { rm -f "$tmp_au"; return 1; }

    # ---- 2. DNS 看门狗 (跨发行版通用, 原子替换防止每分钟运行中被截断) ----------
    tmp_wd=$(mktemp "$LIB_DIR/.dns-watchdog.XXXXXX") || return 1
    cat >"$tmp_wd" <<'HELPER_EOF'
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

svc_active() {
    if command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
        systemctl is-active --quiet "$1" 2>/dev/null
    elif command -v rc-service >/dev/null 2>&1; then
        rc-service "$1" status >/dev/null 2>&1
    else
        return 1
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
            nslookup -port="$AGH_DNS_PORT" "$d" 127.0.0.1 2>/dev/null | awk '
                /^Name:/ { seen=1; next }
                seen && /^Address/ {
                    for (i=2; i<=NF; i++) {
                        sub(/#.*/, "", $i)
                        if ($i ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/ && $i != "127.0.0.1") exit 0
                    }
                }
                END { exit 1 }' && return 0
        fi
    done
    return 1
}

switch_to() { # agh | system
    [ -f "$TPL_DIR/$1.json" ] || return 1
    cp -f "$CONF_DIR/dns.json" /run/sb-dns.prev 2>/dev/null || true
    cp -f "$TPL_DIR/$1.json" "$CONF_DIR/dns.json"
    if "$WORK_DIR/sing-box" check -C "$CONF_DIR" >/dev/null 2>&1 && svc_restart sing-box && sleep 2 && svc_active sing-box; then
        echo "$1" >"$ACTIVE"
        log "sing-box DNS 已切换为: $1"
    else
        [ -f /run/sb-dns.prev ] && cp -f /run/sb-dns.prev "$CONF_DIR/dns.json" && svc_restart sing-box >/dev/null 2>&1 || true
        log "切换到 $1 后校验或重启失败, 已还原"
    fi
}

active=$(cat "$ACTIVE" 2>/dev/null || echo system)
[ -n "$active" ] || active=system
fail=$(cat "$FAILF" 2>/dev/null || echo 0)
[[ $fail =~ ^[0-9]+$ ]] || fail=0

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
    elif [ "$active" = system ] && [ $((fail % 15)) -eq 0 ]; then
        log "AdGuardHome 处于降级模式已持续 ${fail} 分钟, 尝试自动拉起恢复"
        "$AGH_DIR/AdGuardHome" -s restart >/dev/null 2>&1 || svc_restart AdGuardHome
        sleep 8
        if probe; then
            echo 0 >"$FAILF"; switch_to agh; log "AdGuardHome 自愈恢复成功"
        fi
    fi
fi
exit 0
HELPER_EOF
    chmod 755 "$tmp_wd" && mv -f "$tmp_wd" "$LIB_DIR/dns-watchdog.sh" || { rm -f "$tmp_wd"; return 1; }

    # ---- 3. systemd 定时器单元 (仅 systemd 系统写入; OpenRC 使用 cron) --------
    if [ "$INIT_SYS" = systemd ]; then
        local sched_time=${UPDATE_TIME:-07:30} sched_cal
        local tp_sched_time=${TP_UPDATE_TIME:-07:45} tp_sched_cal
        sched_cal=$(bj_oncalendar "*" "$sched_time")
        tp_sched_cal=$(bj_oncalendar "*" "$tp_sched_time")
        cat >/etc/systemd/system/sb-autoupdate.service <<EOF
[Unit]
Description=Q-PLUS / sing-box / AdGuardHome / Teleproxy auto update and vulnerability scan
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
Nice=10
ExecStart=$LIB_DIR/autoupdate.sh all
EOF
        cat >/etc/systemd/system/sb-autoupdate.timer <<EOF
[Unit]
Description=Daily Q-PLUS / sing-box / AdGuardHome / Teleproxy update and vulnerability scan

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
Description=Daily Teleproxy Docker image auto update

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
    [ -f "$TPL_DIR/$1.json" ] || { red "未找到 DNS 模板: $TPL_DIR/$1.json"; return 1; }
    cp -f "$CONF_DIR/dns.json" /run/sb-dns.prev 2>/dev/null || true
    cp -f "$TPL_DIR/$1.json" "$CONF_DIR/dns.json"
    if "$SB_BIN" check -C "$CONF_DIR" && svc_restart sing-box && sleep 2 && svc_is_active sing-box; then
        echo "$1" >"$WORK_DIR/dns.active"
        green "sing-box DNS 已切换为: $1"
    else
        red "DNS 切换校验或重启失败, 已还原"
        [ -f /run/sb-dns.prev ] && cp -f /run/sb-dns.prev "$CONF_DIR/dns.json" && svc_restart sing-box >/dev/null 2>&1 || true
        return 1
    fi
}

# 检测 Reality Target / SNI 是否命中大型共享公共 CDN 或高风险教程大厂域名
# 返回: 0 = 检测到共享 CDN / 高风险 (并输出原因); 1 = 未发现共享 CDN 特征 (低风险)
check_sni_cdn_risk() { # check_sni_cdn_risk DOMAIN [PREFETCHED_HDR_FILE]
    local host hdr_file=${2:-} reason="" cnames="" hdrs=""
    host=$(printf '%s' "${1:-}" | tr '[:upper:]' '[:lower:]')
    [ -n "$host" ] || return 1

    # 1. 已知高风险教程默认大厂 / 公共 CDN 域名
    case "$host" in
        www.microsoft.com|learn.microsoft.com|update.microsoft.com|www.bing.com|\
        www.apple.com|gateway.icloud.com|itunes.apple.com|swdist.apple.com|swcdn.apple.com|updates.cdn-apple.com|\
        www.amazon.com|aws.amazon.com|www.nvidia.com|www.cloudflare.com|speed.cloudflare.com|\
        addons.mozilla.org|dl.google.com|www.github.com|cdn.jsdelivr.net)
            echo "热门教程默认大厂/共享 CDN 域名 (易被第三方借用回落偷跑流量)"
            return 0
            ;;
    esac

    # 2. DNS CNAME 链检测共享公共 CDN 特征
    if command -v dig >/dev/null 2>&1; then
        cnames=$(dig +time=2 +tries=1 +short "$host" CNAME 2>/dev/null | tr '[:upper:]' '[:lower:]' | tr '\n' ' ')
    elif command -v host >/dev/null 2>&1; then
        cnames=$(host -W 2 -t CNAME "$host" 2>/dev/null | awk '/alias for/{print tolower($NF)}' | tr '\n' ' ')
    elif command -v nslookup >/dev/null 2>&1; then
        cnames=$(nslookup -type=CNAME "$host" 2>/dev/null | awk '/canonical name/{print tolower($NF)}' | tr '\n' ' ')
    fi
    if [ -n "$cnames" ]; then
        if grep -qE '(cloudflare|cdn\.cloudflare\.net)' <<<"$cnames"; then
            reason="CNAME 命中 Cloudflare 共享 CDN"
        elif grep -qE '(akamai|akamaiedge|akamaitechnologies|edgekey\.net|edgesuite\.net|srip\.net)' <<<"$cnames"; then
            reason="CNAME 命中 Akamai 共享 CDN"
        elif grep -qE '(fastly\.net|fastlylb\.net)' <<<"$cnames"; then
            reason="CNAME 命中 Fastly 共享 CDN"
        elif grep -qE '(cloudfront\.net)' <<<"$cnames"; then
            reason="CNAME 命中 AWS CloudFront 共享 CDN"
        elif grep -qE '(azureedge\.net|azurefd\.net|msecnd\.net|trafficmanager\.net)' <<<"$cnames"; then
            reason="CNAME 命中 Azure 共享 CDN"
        elif grep -qE '(edgecastcdn|impervadns|incapdns|b-cdn\.net|alicdn|kunlun|qcloudcdn|cdngslb|cdn77|stackpath|netlify|vercel|adobeaemcloud)' <<<"$cnames"; then
            reason="CNAME 命中第三方共享 CDN"
        fi
        if [ -n "$reason" ]; then
            echo "$reason"
            return 0
        fi
    fi

    # 3. HTTPS 响应头检测共享公共 CDN 特征 (优先复用已测速抓取的响应头, 避免二次握手)
    if [ -n "$hdr_file" ] && [ -s "$hdr_file" ]; then
        hdrs=$(tr -d '\r\0' <"$hdr_file" | tr '[:upper:]' '[:lower:]' || true)
    elif command -v curl >/dev/null 2>&1; then
        hdrs=$(LC_ALL=C curl -sSI --tlsv1.3 --connect-timeout 2 -m 3 "https://${host}" 2>/dev/null | tr -d '\r\0' | tr '[:upper:]' '[:lower:]' || true)
    fi
    if [ -n "$hdrs" ]; then
        if grep -qE '^(cf-ray:|cf-cache-status:|server:[[:space:]]*cloudflare)' <<<"$hdrs"; then
            reason="响应头命中 Cloudflare 共享 CDN"
        elif grep -qE '^(x-amz-cf-id:|x-amz-cf-pop:|via:.*cloudfront)' <<<"$hdrs"; then
            reason="响应头命中 AWS CloudFront 共享 CDN"
        elif grep -qE '^(x-fastly-request-id:|fastly-restarts:|x-served-by:[[:space:]]*cache-)' <<<"$hdrs"; then
            reason="响应头命中 Fastly 共享 CDN"
        elif grep -qE '^(x-akamai-|akamai-grn:|server:[[:space:]]*akamaighost)' <<<"$hdrs"; then
            reason="响应头命中 Akamai 共享 CDN"
        elif grep -qE '^(x-azure-ref:|x-msedge-ref:)' <<<"$hdrs"; then
            reason="响应头命中 Azure Front Door / CDN"
        elif grep -qE '^(x-cdn:[[:space:]]*imperva|x-iinfo:|server:[[:space:]]*bunnycdn)' <<<"$hdrs"; then
            reason="响应头命中第三方共享 CDN"
        fi
        if [ -n "$reason" ]; then
            echo "$reason"
            return 0
        fi
    fi

    return 1
}

# 探测目标域名是否支持 TLS 1.3 (Reality 要求) 并返回握手延迟(ms); 可选保存响应头供 CDN 筛查复用
probe_reality_sni() { # probe_reality_sni DOMAIN [HDR_OUT_FILE] -> 输出延迟(ms), 失败返回 1
    local host=$1 hdr_out=${2:-} out t_sec has_ssl=0 rc=0 ms
    if command -v openssl >/dev/null 2>&1; then
        has_ssl=1
        if command -v timeout >/dev/null 2>&1; then
            out=$(echo | timeout 3 openssl s_client -connect "${host}:443" -servername "$host" -tls1_3 -alpn h2,http/1.1 2>/dev/null | tr -d '\0' || true)
        else
            out=$(echo | openssl s_client -connect "${host}:443" -servername "$host" -tls1_3 -alpn h2,http/1.1 2>/dev/null | tr -d '\0' || true)
        fi
        grep -q 'TLSv1\.3' <<<"$out" || return 1
    fi
    if [ -n "$hdr_out" ]; then
        : >"$hdr_out" 2>/dev/null || true
        t_sec=$(LC_ALL=C curl -sS --tlsv1.3 -D "$hdr_out" -o /dev/null --connect-timeout 3 -m 4 -w '%{time_appconnect}' "https://${host}" 2>/dev/null) || rc=$?
    else
        t_sec=$(LC_ALL=C curl -sS --tlsv1.3 -o /dev/null --connect-timeout 3 -m 4 -w '%{time_appconnect}' "https://${host}" 2>/dev/null) || rc=$?
    fi
    if [ "$rc" -eq 0 ] && [[ $t_sec =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
        ms=$(LC_ALL=C awk -v t="$t_sec" 'BEGIN{printf "%d\n", t * 1000}')
        if [ "${ms:-0}" -gt 0 ]; then
            echo "$ms"
            return 0
        fi
    fi
    if [ "$has_ssl" -eq 1 ]; then
        echo 999
        return 0
    fi
    return 1
}

select_best_sni() { # select_best_sni [auto] -> 写入 REALITY_SNI
    local mode=${1:-interactive} d ms risk best_safe="" best_safe_ms=999999 best_any="" best_any_ms=999999 best="" best_ms=999999 idx=1 inp hdr_tmp=""
    local ok_domains=() ok_ms=()
    hdr_tmp=$(mktemp /tmp/.q-sni-hdr.XXXXXX 2>/dev/null || true)
    purple "正在测速、验证 TLS 1.3 并筛查共享 CDN 风险 (防范 Reality 未认证回落流量偷跑) ..."
    for d in "${REALITY_SNI_CANDIDATES[@]}"; do
        if ms=$(probe_reality_sni "$d" "$hdr_tmp"); then
            ok_domains+=("$d"); ok_ms+=("$ms")
            if [ "$ms" -lt "$best_any_ms" ]; then best_any=$d; best_any_ms=$ms; fi
            if risk=$(check_sni_cdn_risk "$d" "$hdr_tmp"); then
                [ "$mode" != auto ] && printf "  %d. %-22s ${C_YELLOW}TLS 1.3 可用${C_RST} (%4sms)  ${C_YELLOW}[⚠ %s]${C_RST}\n" "$idx" "$d" "$ms" "$risk"
            else
                if [ "$ms" -lt "$best_safe_ms" ]; then best_safe=$d; best_safe_ms=$ms; fi
                [ "$mode" != auto ] && printf "  %d. %-22s ${C_GREEN}TLS 1.3 可用${C_RST} (%4sms)  ${C_GREEN}[非共享CDN]${C_RST}\n" "$idx" "$d" "$ms"
            fi
            idx=$((idx + 1))
        fi
    done
    local all_failed=0
    if [ -n "$best_safe" ]; then
        best=$best_safe; best_ms=$best_safe_ms
    elif [ -n "$best_any" ]; then
        best=$best_any; best_ms=$best_any_ms
    else
        best=www.debian.org
        all_failed=1
    fi
    if [ "$mode" = auto ]; then
        [ -n "$hdr_tmp" ] && rm -f "$hdr_tmp"
        REALITY_SNI=$best
        if [ "$all_failed" -eq 1 ]; then
            yellow "未能测通候选 SNI, 使用默认非共享 CDN Reality SNI: ${REALITY_SNI}"
        else
            green "已自动选定低风险最优 Reality SNI: ${REALITY_SNI} (${best_ms}ms, 已规避大型共享公共 CDN)"
        fi
        return 0
    fi
    echo
    printf "  ${C_DIM}安全提示: 请勿照搬微软/苹果/英伟达/Cloudflare/Akamai/Fastly/CloudFront 等共享 CDN 域名作为 Target${C_RST}\n"
    read -rp "选择编号 (回车默认安全最优: ${best}) 或直接输入自定义 TLS 1.3 域名: " inp
    if [ -z "$inp" ]; then
        REALITY_SNI=$best
    elif [[ $inp =~ ^[0-9]+$ ]] && [ "$inp" -ge 1 ] && [ "$inp" -le "${#ok_domains[@]}" ]; then
        REALITY_SNI=${ok_domains[$((inp - 1))]}
    elif [[ $inp =~ ^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+$ ]]; then
        if ! probe_reality_sni "$inp" "$hdr_tmp" >/dev/null 2>&1; then
            yellow "警告: $inp 未通过 TLS 1.3 探测 (可能无法正常握手)"
        fi
        if risk=$(check_sni_cdn_risk "$inp" "$hdr_tmp"); then
            red "安全警告: $inp 检测到高风险特征 -> $risk"
            yellow "使用共享公共 CDN 作为 Reality Target 可能导致未认证回落连接被第三方滥用偷跑 VPS 流量!"
            if ask_yn "仍强制使用 $inp 作为 Reality 伪装域名? [y/N]" n; then
                REALITY_SNI=$inp
            else
                yellow "已取消高风险域名, 改用安全最优域名: $best"
                REALITY_SNI=$best
            fi
        else
            REALITY_SNI=$inp
        fi
    else
        yellow "输入无效, 使用安全最优域名: $best"
        REALITY_SNI=$best
    fi
    [ -n "$hdr_tmp" ] && rm -f "$hdr_tmp"
    green "当前选定 Reality SNI: $REALITY_SNI"
}

write_route_config() { # write_route_config [BLOCK_BT] [BLOCK_PRIVATE]
    local b_bt=${1:-${BLOCK_BT:-1}} b_priv=${2:-${BLOCK_PRIVATE:-1}}
    local rules=() rule_json=""
    if [ "$b_bt" = 1 ] || [ "$b_priv" = 1 ]; then
        rules+=('      { "action": "sniff" }')
    fi
    if [ "$b_bt" = 1 ]; then
        rules+=('      { "protocol": ["bittorrent"], "action": "reject" }')
    fi
    if [ "$b_priv" = 1 ]; then
        rules+=('      { "ip_is_private": true, "action": "reject" }')
    fi
    if [ "${#rules[@]}" -gt 0 ]; then
        local IFS=$'\n' i
        for ((i = 0; i < ${#rules[@]}; i++)); do
            if [ "$i" -lt $(( ${#rules[@]} - 1 )) ]; then
                rule_json+="${rules[$i]},"$'\n'
            else
                rule_json+="${rules[$i]}"$'\n'
            fi
        done
        cat >"$CONF_DIR/route.json" <<EOF
{
  "route": {
    "rules": [
${rule_json}    ],
    "default_domain_resolver": "resolver",
    "final": "direct"
  }
}
EOF
    else
        cat >"$CONF_DIR/route.json" <<'EOF'
{
  "route": {
    "default_domain_resolver": "resolver",
    "final": "direct"
  }
}
EOF
    fi
}

# 根据 inbounds.json 中的 X25519 Base64URL private_key 数学推导对应的 public_key (杜绝 state.env 缓存漂移)
derive_reality_pbk() { # derive_reality_pbk PRIVATE_KEY_B64URL -> 输出 PUBLIC_KEY_B64URL
    local priv=$1 pad b64 pub=""
    [ -n "$priv" ] || return 1
    command -v openssl >/dev/null 2>&1 && command -v base64 >/dev/null 2>&1 || return 1
    b64=$(printf '%s' "$priv" | tr '_-' '/+')
    pad=$(( (4 - ${#b64} % 4) % 4 ))
    while [ "$pad" -gt 0 ]; do b64+="="; pad=$((pad - 1)); done
    # X25519 PKCS#8 DER 固定 16 字节前缀 (302e020100300506032b656e04220420) + 32 字节原始私钥
    pub=$(
        {
            printf '\x30\x2e\x02\x01\x00\x30\x05\x06\x03\x2b\x65\x6e\x04\x22\x04\x20'
            printf '%s' "$b64" | base64 -d 2>/dev/null
        } | openssl pkey -inform DER -pubout -outform DER 2>/dev/null \
          | tail -c 32 | base64 2>/dev/null | tr -d '\r\n=' | tr '/+' '_-'
    )
    if [[ $pub =~ ^[A-Za-z0-9_-]{42,44}$ ]]; then
        printf '%s\n' "$pub"
        return 0
    fi
    return 1
}

# 根据当前 inbounds.json 生成节点链接 (url.txt)、Base64 订阅 (sub.b64) 与 Mihomo/Clash YAML (clash-meta.yaml)
build_node_artifacts() { # build_node_artifacts [--no-push]
    local opt=${1:-}
    local f=$CONF_DIR/inbounds.json
    [ -f "$f" ] || return 1
    command -v jq >/dev/null 2>&1 || { red "缺少 jq, 无法解析 $f" >&2; return 1; }
    load_state
    local ip ip_bare name fp fp_raw pbk v_priv derived_pbk
    local v_uuid v_port v_sni v_sid h_pass h_port t_uuid t_pass t_port
    ip=$(get_ip)
    if [ -z "$ip" ]; then ip='<服务器IP>'; fi
    ip_bare=${ip#[}; ip_bare=${ip_bare%]}
    name=$(get_hostname)
    if [ -f "$SYNC_ENV" ]; then
        local sync_node=""
        sync_node=$(env_get "$SYNC_ENV" NODE_NAME "")
        [ -n "$sync_node" ] && name=$sync_node
    fi
    name=$(tr -dc 'A-Za-z0-9._-' <<<"$name" | sed 's/^[^A-Za-z0-9]*//' | cut -c1-48)
    [ -n "$name" ] || name="vps"

    v_uuid=$(jq -r '.inbounds[] | select(.tag=="vless-reality") | .users[0].uuid // empty' "$f")
    v_port=$(jq -r '.inbounds[] | select(.tag=="vless-reality") | .listen_port // empty' "$f")
    v_sni=$(jq -r '.inbounds[] | select(.tag=="vless-reality") | .tls.server_name // empty' "$f")
    v_sid=$(jq -r '.inbounds[] | select(.tag=="vless-reality") | .tls.reality.short_id[0] // empty' "$f")
    v_priv=$(jq -r '.inbounds[] | select(.tag=="vless-reality") | .tls.reality.private_key // empty' "$f")
    h_pass=$(jq -r '.inbounds[] | select(.tag=="hysteria2") | .users[0].password // empty' "$f")
    h_port=$(jq -r '.inbounds[] | select(.tag=="hysteria2") | .listen_port // empty' "$f")
    t_uuid=$(jq -r '.inbounds[] | select(.tag=="tuic") | .users[0].uuid // empty' "$f")
    t_pass=$(jq -r '.inbounds[] | select(.tag=="tuic") | .users[0].password // empty' "$f")
    t_port=$(jq -r '.inbounds[] | select(.tag=="tuic") | .listen_port // empty' "$f")

    if [ -z "$v_uuid" ] || ! [[ $v_port =~ ^[0-9]+$ ]] || [ -z "$h_pass" ] || ! [[ $h_port =~ ^[0-9]+$ ]] \
        || [ -z "$t_uuid" ] || [ -z "$t_pass" ] || ! [[ $t_port =~ ^[0-9]+$ ]]; then
        red "解析 $f 节点字段不完整, 跳过覆盖产物" >&2
        return 1
    fi

    # 始终优先从 inbounds.json 的 private_key 直接推导真实 public_key, 自动修复旧缓存漂移
    pbk=""
    if [ -n "$v_priv" ] && derived_pbk=$(derive_reality_pbk "$v_priv"); then
        pbk=$derived_pbk
        if [ "${REALITY_PBK:-}" != "$pbk" ]; then
            if [ -n "${REALITY_PBK:-}" ]; then
                yellow "检测到 state.env 中的 REALITY_PBK 与 inbounds.json 私钥不一致, 已自动重新推导校准!" >&2
            fi
            set_state REALITY_PBK "$pbk"
        fi
    else
        pbk=${REALITY_PBK:-}
        if [ -z "$pbk" ] && [ -f "$URL_FILE" ]; then
            pbk=$(grep -o 'pbk=[^&]*' "$URL_FILE" 2>/dev/null | head -n 1 | cut -d= -f2)
            if [[ $pbk =~ ^[A-Za-z0-9_-]{16,128}$ ]]; then
                set_state REALITY_PBK "$pbk"
            else
                pbk=""
            fi
        fi
    fi
    fp_raw=$(openssl x509 -noout -fingerprint -sha256 -in "$WORK_DIR/cert.pem" 2>/dev/null | cut -d= -f2)
    if [ -z "$fp_raw" ]; then
        yellow "警告: 无法读取 $WORK_DIR/cert.pem SHA256 指纹, Hysteria2/TUIC 证书钉扎将为空" >&2
    fi
    fp=$(sed 's/:/%3A/g' <<<"$fp_raw")

    local uri_vless uri_hy2 uri_tuic hy2_pin=""
    [ -n "$fp" ] && hy2_pin="&pinSHA256=${fp}"
    uri_vless="vless://${v_uuid}@${ip}:${v_port}?encryption=none&flow=xtls-rprx-vision&security=reality&sni=${v_sni}&fp=chrome&pbk=${pbk}&sid=${v_sid}&type=tcp&headerType=none#${name}-reality"
    uri_hy2="hysteria2://${h_pass}@${ip}:${h_port}/?sni=www.bing.com&insecure=1${hy2_pin}&alpn=h3#${name}-hy2"
    uri_tuic="tuic://${t_uuid}:${t_pass}@${ip}:${t_port}?sni=www.bing.com&congestion_control=bbr&udp_relay_mode=native&alpn=h3&allow_insecure=1#${name}-tuic"

    (
        umask 077
        cat >"$URL_FILE" <<EOF
${uri_vless}

${uri_hy2}

${uri_tuic}
EOF
        chmod 600 "$URL_FILE"
        if command -v base64 >/dev/null 2>&1; then
            printf '%s\n%s\n%s\n' "$uri_vless" "$uri_hy2" "$uri_tuic" | base64 | tr -d '\r\n' >"$SUB_FILE"
            printf '\n' >>"$SUB_FILE"
            chmod 600 "$SUB_FILE"
        fi
        cat >"$CLASH_FILE" <<EOF
# Q-PLUS v${SCRIPT_VERSION} 本地生成的跨平台多设备通用 Mihomo / Clash Meta 配置 (可直接导入 Windows / macOS / iOS / Android 多设备共用)
mixed-port: 7890
allow-lan: false
bind-address: '*'
mode: rule
log-level: warning
ipv6: true
unified-delay: true
tcp-concurrent: true
find-process-mode: off
global-client-fingerprint: chrome
keep-alive-idle: 600
keep-alive-interval: 30

profile:
  store-selected: true
  store-fake-ip: true

sniffer:
  enable: true
  parse-pure-ip: true
  sniff:
    HTTP:
      ports: [80, 8080-8880]
      override-destination: true
    TLS:
      ports: [443, 8443]
    QUIC:
      ports: [443, 8443]

dns:
  enable: true
  ipv6: true
  enhanced-mode: fake-ip
  fake-ip-range: 198.18.0.1/16
  respect-rules: true
  default-nameserver:
    - 223.5.5.5
    - 119.29.29.29
  nameserver:
    - https://cloudflare-dns.com/dns-query
    - https://dns.google/dns-query
  proxy-server-nameserver:
    - https://doh.pub/dns-query
    - https://dns.alidns.com/dns-query
  direct-nameserver:
    - https://doh.pub/dns-query
    - https://dns.alidns.com/dns-query
  fake-ip-filter:
    - '+.lan'
    - '+.local'
    - '+.localdomain'
    - '+.home.arpa'
    - 'time.*.com'
    - 'time.*.gov'
    - 'time.*.edu.cn'
    - 'time.*.apple.com'
    - 'time.windows.com'
    - 'time.android.com'
    - 'time1.cloud.tencent.com'
    - 'ntp.*.com'
    - '+.ntp.org.cn'
    - '+.pool.ntp.org'
    - '+.msftconnecttest.com'
    - '+.msftncsi.com'
    - 'captive.apple.com'
    - '+.push.apple.com'
    - 'connectivitycheck.gstatic.com'
    - 'connectivitycheck.android.com'
    - '+.googleapis.cn'
    - 'localhost.ptlogin2.qq.com'
    - 'localhost.sec.qq.com'
    - '+.stun.*.*'
    - '+.stun.*.*.*'
    - '+.turn.*.*'

proxies:
  - name: "${name}-reality"
    type: vless
    server: "${ip_bare}"
    port: ${v_port}
    uuid: "${v_uuid}"
    network: tcp
    tls: true
    udp: true
    flow: xtls-rprx-vision
    servername: "${v_sni}"
    client-fingerprint: chrome
    reality-opts:
      public-key: "${pbk}"
      short-id: "${v_sid}"

  - name: "${name}-hy2"
    type: hysteria2
    server: "${ip_bare}"
    port: ${h_port}
    password: "${h_pass}"
    sni: "www.bing.com"
    alpn:
      - h3
    udp: true
    fingerprint: "${fp_raw}"
    skip-cert-verify: true

  - name: "${name}-tuic"
    type: tuic
    server: "${ip_bare}"
    port: ${t_port}
    uuid: "${t_uuid}"
    password: "${t_pass}"
    sni: "www.bing.com"
    alpn:
      - h3
    congestion-controller: bbr
    udp-relay-mode: native
    reduce-rtt: true
    fingerprint: "${fp_raw}"
    skip-cert-verify: true

proxy-groups:
  - name: "🚀 节点选择"
    type: select
    proxies:
      - "♻️ 自动选择"
      - "🔯 故障转移"
      - "⚖️ 负载均衡"
      - "${name}-reality"
      - "${name}-hy2"
      - "${name}-tuic"
      - "DIRECT"

  - name: "♻️ 自动选择"
    type: url-test
    url: "https://www.gstatic.com/generate_204"
    interval: 300
    timeout: 3000
    tolerance: 50
    max-failed-times: 2
    lazy: true
    proxies:
      - "${name}-reality"
      - "${name}-hy2"
      - "${name}-tuic"

  - name: "🔯 故障转移"
    type: fallback
    url: "https://www.gstatic.com/generate_204"
    interval: 300
    timeout: 3000
    max-failed-times: 2
    lazy: true
    proxies:
      - "${name}-reality"
      - "${name}-hy2"
      - "${name}-tuic"

  - name: "⚖️ 负载均衡"
    type: load-balance
    strategy: consistent-hashing
    url: "https://www.gstatic.com/generate_204"
    interval: 300
    timeout: 3000
    max-failed-times: 2
    lazy: false
    proxies:
      - "${name}-reality"
      - "${name}-hy2"
      - "${name}-tuic"

  - name: "🎯 全球直连"
    type: select
    proxies:
      - "DIRECT"
      - "🚀 节点选择"

  - name: "🐟 漏网之鱼"
    type: select
    proxies:
      - "🚀 节点选择"
      - "♻️ 自动选择"
      - "DIRECT"

rules:
  - GEOIP,LAN,🎯 全球直连,no-resolve
  - GEOIP,CN,🎯 全球直连,no-resolve
  - MATCH,🐟 漏网之鱼
EOF
        chmod 600 "$CLASH_FILE"
    )
    if [ "$opt" != "--no-push" ]; then
        if [ -f "$SYNC_ENV" ]; then
            local auto_p=""
            auto_p=$(env_get "$SYNC_ENV" HUB_AUTO_PUSH 1)
            if [ "${auto_p:-1}" = 1 ]; then
                push_node_yaml auto || true
            fi
        fi
        if [ -f "$HUB_ENV" ]; then
            hub_merge_now quiet || true
        fi
    fi
}

gen_config() {
    mkdir -p "$CONF_DIR" "$SB_LOG_DIR"
    chmod 700 "$CONF_DIR"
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

    (
        umask 077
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
          "short_id": ["$short_id"],
          "max_time_difference": "2m"
        }
      }
    },
    {
      "type": "hysteria2",
      "tag": "hysteria2",
      "listen": "::",
      "listen_port": $hy2_port,
      "users": [
        { "password": "${hy2_pass}" }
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
        { "uuid": "$uuid", "password": "${tuic_pass}" }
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
        chmod 600 "$CONF_DIR/inbounds.json"
    )

    cat >"$CONF_DIR/outbounds.json" <<EOF
{
  "outbounds": [
    { "type": "direct", "tag": "direct" }
  ]
}
EOF

    write_route_config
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
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=true
ProtectHome=true
ProtectKernelTunables=true
ProtectKernelModules=true
ProtectControlGroups=true
RestrictSUIDSGID=true
LockPersonality=true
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
        local hard_nofile rc_ulimit_line=""
        hard_nofile=$(ulimit -Hn 2>/dev/null || echo 0)
        if [[ $hard_nofile =~ ^[0-9]+$ ]] && [ "$hard_nofile" -ge 1048576 ]; then
            rc_ulimit_line='rc_ulimit="-n 1048576"'
        elif [[ $hard_nofile =~ ^[0-9]+$ ]] && [ "$hard_nofile" -ge 65536 ]; then
            rc_ulimit_line="rc_ulimit=\"-n ${hard_nofile}\""
        fi
        cat >/etc/init.d/sing-box <<EOF
#!/sbin/openrc-run
description="sing-box service"
command="$SB_BIN"
command_args="run -C $CONF_DIR"
command_background=true
directory="$WORK_DIR"
pidfile="/run/sing-box.pid"
${rc_ulimit_line}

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
    maxsize 5M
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

    local ip uuid hy2_pass tuic_pass keys private_key public_key short_id
    local vless_port hy2_port tuic_port
    ip=$(get_ip)
    if [ -z "$ip" ]; then yellow "无法获取公网 IP, 链接中使用占位符 <服务器IP>"; ip='<服务器IP>'; fi
    if [[ $ip == \[* ]]; then set_state DNS_STRATEGY prefer_ipv6; else set_state DNS_STRATEGY prefer_ipv4; fi

    select_best_sni "$mode"
    set_state REALITY_SNI "$REALITY_SNI"
    set_state BLOCK_BT "${BLOCK_BT:-1}"
    set_state BLOCK_PRIVATE "${BLOCK_PRIVATE:-1}"

    pick_port vless_port tcp
    pick_port hy2_port udp
    pick_port tuic_port udp

    uuid=$("$SB_BIN" generate uuid)
    hy2_pass=$(rand_alnum 24)
    tuic_pass=$(rand_alnum 24)
    keys=$("$SB_BIN" generate reality-keypair)
    private_key=$(awk '/PrivateKey:/ {print $2}' <<<"$keys")
    public_key=$(awk '/PublicKey:/ {print $2}' <<<"$keys")
    short_id=$(openssl rand -hex 4 2>/dev/null)
    [ -n "$short_id" ] || short_id=$(rand_hex16 | cut -c1-8)
    if [ -z "$uuid" ] || [ -z "$hy2_pass" ] || [ -z "$tuic_pass" ] || [ -z "$private_key" ] || [ -z "$public_key" ] || [ -z "$short_id" ]; then
        red "生成 sing-box 凭据或 Reality 密钥失败"; return 1
    fi
    set_state REALITY_PBK "$public_key"

    if ! (umask 077; openssl ecparam -genkey -name prime256v1 -out "$WORK_DIR/private.key" 2>/dev/null); then
        red "生成自签 TLS 私钥失败"; return 1
    fi
    chmod 600 "$WORK_DIR/private.key"
    if ! (openssl req -new -x509 -days 3650 -key "$WORK_DIR/private.key" -out "$WORK_DIR/cert.pem" \
            -subj "/CN=www.bing.com" -addext "subjectAltName=DNS:www.bing.com" 2>/dev/null \
        || openssl req -new -x509 -days 3650 -key "$WORK_DIR/private.key" -out "$WORK_DIR/cert.pem" \
            -subj "/CN=www.bing.com" 2>/dev/null); then
        red "生成自签 TLS 证书失败"; return 1
    fi

    load_state
    gen_config
    write_service
    optimize_network auto || true
    open_ports "$vless_port/tcp" "$hy2_port/udp" "$tuic_port/udp"

    svc_enable_now sing-box
    sleep 2
    if ! svc_is_active sing-box; then
        red "sing-box 启动失败, 日志如下:"
        [ "$INIT_SYS" = systemd ] && journalctl -u sing-box -n 20 --no-pager 2>/dev/null || true
        [ -s "$SB_LOG" ] && tail -n 20 "$SB_LOG"
        rm -f "$CONF_DIR/inbounds.json"
        close_ports "$vless_port/tcp" "$hy2_port/udp" "$tuic_port/udp"
        return 1
    fi

    build_node_artifacts
    green "sing-box 安装完成, 节点链接 (已保存到 $URL_FILE, 订阅: $SUB_FILE, Mihomo: $CLASH_FILE):"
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
    if ask_yn "是否开启每日自动更新脚本与已装代理软件 (Q-PLUS / sing-box / AdGuardHome / Teleproxy)? [Y/n]" y; then enable_sw_autoupdate; fi
    if ask_yn "是否安装 AdGuardHome 去广告 (adblockdns + anti-AD)? [Y/n]" y; then setup_agh; fi
}

show_nodes() {
    if [ ! -f "$URL_FILE" ] && [ -f "$CONF_DIR/inbounds.json" ]; then
        build_node_artifacts || true
    fi
    if [ -f "$URL_FILE" ]; then cat "$URL_FILE"; else yellow "未找到节点信息, 请先安装"; fi
}

export_subscription() { # export_subscription [b64|all]
    local fmt=${1:-interactive}
    [ -x "$SB_BIN" ] && [ -f "$CONF_DIR/inbounds.json" ] || { red "请先安装 sing-box" >&2; return 1; }
    build_node_artifacts --no-push || { red "生成本地订阅失败" >&2; return 1; }
    if [ "$fmt" = b64 ]; then
        if [ ! -s "$SUB_FILE" ]; then
            red "Base64 订阅文件不存在 (请确认系统已安装 base64)" >&2
            return 1
        fi
        cat "$SUB_FILE"
        return 0
    fi
    ui_banner "本地订阅与多客户端导出" "纯本地生成 · 零第三方转换泄露"
    echo
    green "=== 1. 通用节点链接 ($URL_FILE) ==="
    cat "$URL_FILE"
    echo
    if [ -s "$SUB_FILE" ]; then
        green "=== 2. Base64 聚合订阅 (可直接粘贴至 v2rayN / Shadowrocket / Karing) ==="
        cat "$SUB_FILE"
        echo
    fi
    green "=== 3. Mihomo / Clash Meta 本地配置 (跨平台多设备通用) ==="
    echo "  已生成: $CLASH_FILE (完整配置, 可直接拷贝至 Windows / macOS / iOS / Android 多设备共用)"
    echo
    if [ "$fmt" != all ] && ask_yn "是否在终端显示节点二维码 (需 qrencode)? [y/N]" n; then
        if ! command -v qrencode >/dev/null 2>&1; then
            pkg_install qrencode || { yellow "未能安装 qrencode, 跳过二维码显示"; return 0; }
        fi
        local line label
        while IFS= read -r line; do
            [ -n "$line" ] || continue
            label=${line##*#}
            echo
            skyblue "--- ${label} ---"
            qrencode -t ANSIUTF8 -m 1 "$line" 2>/dev/null || qrencode -t UTF8 "$line" 2>/dev/null || true
        done <"$URL_FILE"
    fi
}

change_reality_sni() {
    local f=$CONF_DIR/inbounds.json cur_sni tmp
    [ -x "$SB_BIN" ] && [ -f "$f" ] || { red "请先安装 sing-box"; return 1; }
    cur_sni=$(jq -r '.inbounds[] | select(.tag=="vless-reality") | .tls.server_name // empty' "$f")
    echo "当前 Reality 伪装域名: ${cur_sni:-未知}"
    select_best_sni interactive
    [ "$REALITY_SNI" = "$cur_sni" ] && { yellow "伪装域名未变化"; return 0; }
    (umask 077; cp -p "$f" "$f.bak") || { red "备份 $f 失败"; return 1; }
    tmp=$(umask 077; mktemp "$CONF_DIR/.inbounds.XXXXXX") || { rm -f "$f.bak"; return 1; }
    if ! jq --arg sni "$REALITY_SNI" '
        (.inbounds[] | select(.tag=="vless-reality")) |= (
            .tls.server_name = $sni
            | .tls.reality.handshake.server = $sni
            | .tls.reality.max_time_difference = (.tls.reality.max_time_difference // "2m")
        )' "$f" >"$tmp"; then
        rm -f "$tmp" "$f.bak"; red "修改 Reality SNI 失败"; return 1
    fi
    chmod 600 "$tmp"
    mv -f "$tmp" "$f" || { rm -f "$tmp" "$f.bak"; red "写入配置失败"; return 1; }
    if ! "$SB_BIN" check -C "$CONF_DIR"; then
        mv -f "$f.bak" "$f"; chmod 600 "$f"; red "配置校验失败, 已还原"; return 1
    fi
    svc_restart sing-box; sleep 2
    if ! svc_is_active sing-box; then
        mv -f "$f.bak" "$f"; chmod 600 "$f"; svc_restart sing-box >/dev/null 2>&1 || true
        red "sing-box 启动失败, 已回滚"; return 1
    fi
    rm -f "$f.bak"
    set_state REALITY_SNI "$REALITY_SNI"
    build_node_artifacts
    green "Reality 伪装域名已更新为: $REALITY_SNI (节点链接与订阅已同步更新)"
    echo
    cat "$URL_FILE"
}

manage_route_rules() {
    [ -x "$SB_BIN" ] && [ -d "$CONF_DIR" ] || { red "请先安装 sing-box"; return 1; }
    load_state
    local c
    ui_banner "sing-box 安全分流策略" "1.12+ 原生 Rule Actions"
    printf "  当前策略: 拦截 BitTorrent (防 DMCA 封机) = %s  │  拦截私网/元数据 IP (防 SSRF) = %s\n" \
        "$([ "${BLOCK_BT:-1}" = 1 ] && echo "${C_GREEN}开启${C_RST}" || echo "${C_YELLOW}关闭${C_RST}")" \
        "$([ "${BLOCK_PRIVATE:-1}" = 1 ] && echo "${C_GREEN}开启${C_RST}" || echo "${C_YELLOW}关闭${C_RST}")"
    ui_hr light
    ui_row1 1 "切换 BitTorrent 拦截" "避免 BT 下载触发云厂商 DMCA 投诉封禁 VPS" "" 22
    ui_row1 2 "切换私网/元数据拦截"  "禁止代理访问 127.0.0.1 / 169.254.169.254 等内网地址" "" 22
    ui_row1 3 "恢复推荐默认 (全开)"  "同时开启 BT 拦截与私网 SSRF 拦截" "accent" 22
    ui_row1 0 "返回主菜单" "" "muted"
    ui_hr light
    read -rp "$(printf " ${C_CYAN}▸${C_RST} 请选择 [0-3]: ")" c
    local new_bt=${BLOCK_BT:-1} new_priv=${BLOCK_PRIVATE:-1}
    case $c in
        1) new_bt=$([ "$new_bt" = 1 ] && echo 0 || echo 1) ;;
        2) new_priv=$([ "$new_priv" = 1 ] && echo 0 || echo 1) ;;
        3) new_bt=1; new_priv=1 ;;
        *) return 0 ;;
    esac
    cp -p "$CONF_DIR/route.json" "$CONF_DIR/route.json.bak" 2>/dev/null || true
    BLOCK_BT=$new_bt; BLOCK_PRIVATE=$new_priv
    write_route_config "$new_bt" "$new_priv"
    if "$SB_BIN" check -C "$CONF_DIR" && svc_restart sing-box && sleep 2 && svc_is_active sing-box; then
        set_state BLOCK_BT "$new_bt"
        set_state BLOCK_PRIVATE "$new_priv"
        rm -f "$CONF_DIR/route.json.bak"
        green "路由安全策略已生效: BT拦截=$([ "$new_bt" = 1 ] && echo 开启 || echo 关闭), 私网拦截=$([ "$new_priv" = 1 ] && echo 开启 || echo 关闭)"
    else
        [ -f "$CONF_DIR/route.json.bak" ] && mv -f "$CONF_DIR/route.json.bak" "$CONF_DIR/route.json"
        svc_restart sing-box >/dev/null 2>&1 || true
        load_state
        red "配置校验或重启失败, 已自动回滚 (请确认 sing-box 版本 >= 1.12)"
    fi
}

uninstall_singbox() {
    ask_yn "确认彻底卸载 sing-box (删除程序、配置、证书、logrotate 及全部日志)? [y/N]" n || return
    if [ -d "$AGH_DIR" ] && ask_yn "同时卸载 AdGuardHome (会删除其全部配置与日志)? [y/N]" n; then
        uninstall_agh
    fi
    if [ -f "$CONF_DIR/inbounds.json" ] && command -v jq >/dev/null 2>&1; then
        local close_list=() ptype pport
        while IFS=$'\t' read -r ptype pport; do
            [ -n "$pport" ] || continue
            case $ptype in
                hysteria2|tuic|hysteria) close_list+=("${pport}/udp") ;;
                *) close_list+=("${pport}/tcp") ;;
            esac
        done < <(jq -r '.inbounds[]? | [(.type // "tcp"), (.listen_port // empty | tostring)] | @tsv' "$CONF_DIR/inbounds.json" 2>/dev/null)
        [ "${#close_list[@]}" -gt 0 ] && close_ports "${close_list[@]}"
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
          /run/sb-dns.fail /run/sb-dns.prev "$DNS_LOG" "$DNS_LOG.tmp" "$SYNC_LOG"
    rm -rf "$WORK_DIR" "$SB_LOG_DIR" /var/lib/sing-box

    # 若不再保留 AdGuardHome / Teleproxy / 汇总中心, 则一并清理自动更新辅助脚本与日志
    if [ ! -d "$AGH_DIR" ] && [ ! -f "$TP_ENV" ] && [ ! -f "$HUB_ENV" ]; then
        if [ "$INIT_SYS" = systemd ]; then
            systemctl disable --now sb-autoupdate.timer sb-teleproxy-autoupdate.timer >/dev/null 2>&1 || true
            rm -f /etc/systemd/system/sb-autoupdate.service /etc/systemd/system/sb-autoupdate.timer \
                  /etc/systemd/system/sb-teleproxy-autoupdate.service /etc/systemd/system/sb-teleproxy-autoupdate.timer
        else
            cron_del autoupdate
            cron_del teleproxy-autoupdate
        fi
        rm -f "$UPD_LOG" "$UPD_LOG.tmp" "$VULN_LOG"
        rm -rf "$LIB_DIR"
    else
        yellow "检测到 AdGuardHome / Teleproxy / 汇总中心仍在系统中, 保留公共运行库与自动更新任务。"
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
            if [ "$INIT_SYS" = systemd ]; then
                set_bj_timer apt-daily.timer "*" 06:30 20m
                set_bj_timer apt-daily-upgrade.timer "*" 07:00 15m
                svc_enable_now apt-daily.timer
                svc_enable_now apt-daily-upgrade.timer
            fi
            green "系统安全补丁每日自动安装与自动重启已开启 (每日北京时间 07:00 前后, 先 06:30 刷新软件列表), 当前生效配置:"
            apt-config dump | grep -E 'APT::Periodic::(Update-Package-Lists|Unattended-Upgrade)|Unattended-Upgrade::(Remove-Unused|Automatic-Reboot)' | sed 's/^/  /'
            ;;
        dnf)
            purple "配置 RHEL/Rocky/Alma/Fedora 安全补丁自动安装 (dnf-automatic + 自动重启) ..."
            pkg_install_raw dnf-automatic || { red "dnf-automatic 安装失败"; return 1; }
            pkg_install_raw dnf-plugins-core 2>/dev/null || pkg_install_raw dnf5-plugins 2>/dev/null || true
            if [ -f /etc/dnf/automatic.conf ]; then
                sed -i 's/^upgrade_type.*/upgrade_type = security/' /etc/dnf/automatic.conf
                sed -i 's/^apply_updates.*/apply_updates = yes/' /etc/dnf/automatic.conf
            fi
            if [ "$INIT_SYS" = systemd ]; then
                mkdir -p /etc/systemd/system/dnf-automatic.service.d
                cat >/etc/systemd/system/dnf-automatic.service.d/sb-reboot.conf <<'EOF'
[Service]
ExecStartPost=/bin/sh -c 'if command -v needs-restarting >/dev/null 2>&1; then needs-restarting -r >/dev/null 2>&1; [ $? -eq 1 ] && systemctl reboot; elif dnf needs-restarting --help >/dev/null 2>&1; then dnf needs-restarting -r >/dev/null 2>&1; [ $? -eq 1 ] && systemctl reboot; fi; exit 0'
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
    if [ $? -eq 1 ]; then reboot; fi
fi
exit 0
EOF
                chmod 755 /etc/cron.daily/99-sb-reboot-check
            fi
            svc_enable_now yum-cron
            green "yum-cron 安全补丁自动安装与自动重启已开启"
            ;;
        apk)
            purple "配置 Alpine 每日自动更新与内核更新自动重启 (cron) ..."
            cron_set os-upgrade "$(bj_cron_fields '*' 07:00) /bin/sh -c 'had=0; [ -d \"/lib/modules/\$(uname -r)\" ] && had=1; apk update -q && apk upgrade >> $OS_UPD_LOG 2>&1 && { [ \"\$had\" -eq 1 ] && [ ! -d \"/lib/modules/\$(uname -r)\" ] && reboot || true; }'"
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
            if [ "$mode" = auto ]; then
                yellow "自动部署模式默认跳过 Arch 无人值守 pacman -Syu (如需开启请手动进入菜单 9 确认)。"
                return 0
            fi
            yellow "建议定期手动执行菜单第 10 项升级, 或确认要开启每周自动升级。"
            ask_yn "仍要开启每周日 07:00 (北京时间) 自动执行 pacman -Syu (内核更新后自动重启)? [y/N]" n || return 0
            if [ "$INIT_SYS" = systemd ]; then
                cat >/etc/systemd/system/sb-os-upgrade.service <<EOF
[Unit]
Description=Weekly Arch Linux upgrade with auto reboot
After=network-online.target
[Service]
Type=oneshot
ExecStart=/bin/sh -c 'had=0; [ -d "/usr/lib/modules/\$(uname -r)" ] && had=1; pacman -Syu --noconfirm >> $OS_UPD_LOG 2>&1 && { [ "\$had" -eq 1 ] && [ ! -d "/usr/lib/modules/\$(uname -r)" ] && systemctl reboot || true; }'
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
                systemctl enable --now sb-os-upgrade.timer >/dev/null 2>&1 || { red "启用 sb-os-upgrade.timer 失败"; return 1; }
            else
                cron_set os-upgrade "$(bj_cron_fields 0 07:00) /bin/sh -c 'had=0; [ -d \"/usr/lib/modules/\$(uname -r)\" ] && had=1; pacman -Syu --noconfirm >> $OS_UPD_LOG 2>&1 && { [ \"\$had\" -eq 1 ] && [ ! -d \"/usr/lib/modules/\$(uname -r)\" ] && reboot || true; }'" || { red "写入 cron 失败"; return 1; }
            fi
            green "Arch Linux 每周自动升级与自动重启已开启 (每周日北京时间 07:00, 日志: $OS_UPD_LOG)"
            ;;
    esac
    if [ -d /etc/logrotate.d ] && [[ $PKG_MGR == apk || $PKG_MGR == zypper || $PKG_MGR == pacman ]]; then
        cat >/etc/logrotate.d/sb-os-upgrade <<EOF
$OS_UPD_LOG {
    weekly
    maxsize 2M
    rotate 2
    missingok
    notifempty
    compress
    copytruncate
}
EOF
    fi
    green "已配置自动重启: 每日自动安全更新涉及内核或核心组件时, 将自动重启 (reboot) 使更新生效。"
}

# shellcheck disable=SC2120
upgrade_now() { # upgrade_now [auto]
    local mode=${1:-interactive} need_reboot=0 rc=0
    purple "立即升级系统软件包并应用补丁 ($PKG_MGR) ..."
    case $PKG_MGR in
        apt)
            apt-get -o DPkg::Lock::Timeout=120 update \
                && apt-get -o DPkg::Lock::Timeout=120 -y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold upgrade --with-new-pkgs \
                || { red "apt upgrade 失败"; return 1; }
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
            if command -v needs-restarting >/dev/null 2>&1; then
                rc=0; needs-restarting -r >/dev/null 2>&1 || rc=$?
                [ "$rc" -eq 1 ] && need_reboot=1
            elif dnf needs-restarting --help >/dev/null 2>&1; then
                rc=0; dnf needs-restarting -r >/dev/null 2>&1 || rc=$?
                [ "$rc" -eq 1 ] && need_reboot=1
            fi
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
            local had_mod=0; [ -d "/lib/modules/$(uname -r)" ] && had_mod=1
            apk update && apk upgrade || { red "apk upgrade 失败"; return 1; }
            PKG_UPDATED=1
            [ "$had_mod" -eq 1 ] && [ ! -d "/lib/modules/$(uname -r)" ] && need_reboot=1
            ;;
        pacman)
            local had_mod=0; [ -d "/usr/lib/modules/$(uname -r)" ] && had_mod=1
            pacman -Syu --noconfirm || { red "pacman -Syu 失败"; return 1; }
            PKG_UPDATED=1
            [ "$had_mod" -eq 1 ] && [ ! -d "/usr/lib/modules/$(uname -r)" ] && need_reboot=1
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
    yellow "修复方法: 执行主菜单第 10 项『立即升级系统软件』, 随后重新扫描。"
}

# ============================================================================
# 自动 Swap 交换空间 (根据物理内存自动计算, 上限 2048 MiB / 2G)
# ============================================================================
get_mem_mb() {
    awk '/^MemTotal:/{printf "%d\n", int($2/1024); f=1; exit} END{if(!f) print 0}' /proc/meminfo 2>/dev/null || echo 0
}

get_swap_mb() {
    awk '/^SwapTotal:/{printf "%d\n", int($2/1024); f=1; exit} END{if(!f) print 0}' /proc/meminfo 2>/dev/null || echo 0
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
    if grep -q '^/swapfile ' /proc/swaps 2>/dev/null; then
        if ! swapoff /swapfile 2>/dev/null; then
            red "无法关闭 /swapfile (可能可用物理内存不足以容纳已换出页面), 已中止以避免磁盘残留占满"
            return 1
        fi
    fi
    rm -f /swapfile /etc/sysctl.d/99-sb-swap.conf
    if [ -f /etc/fstab ]; then
        local tmp grc=0
        tmp=$(mktemp /etc/.fstab.XXXXXX) || { red "创建 /etc/fstab 临时文件失败"; return 1; }
        grep -v '^[[:space:]]*/swapfile[[:space:]]' /etc/fstab >"$tmp" 2>/dev/null || grc=$?
        if [ "$grc" -gt 1 ]; then
            rm -f "$tmp"; red "更新 /etc/fstab 失败"; return 1
        fi
        chmod 644 "$tmp"
        mv -f "$tmp" /etc/fstab || { rm -f "$tmp"; red "写入 /etc/fstab 失败"; return 1; }
        command -v restorecon >/dev/null 2>&1 && restorecon /etc/fstab 2>/dev/null || true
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

    avail_mb=$(df -Pk / 2>/dev/null | awk 'NR==2{printf "%d\n", int($4/1024)}')
    avail_mb=${avail_mb:-0}
    old_file_mb=0
    if [ -f /swapfile ]; then
        old_file_mb=$(du -k /swapfile 2>/dev/null | awk '{printf "%d\n", int($1/1024)}')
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
    if grep -q '^/swapfile ' /proc/swaps 2>/dev/null; then
        if ! swapoff /swapfile 2>/dev/null; then
            red "无法关闭现有 /swapfile (可能空闲内存不足), 请释放内存后再调整 Swap"
            return 1
        fi
    fi
    rm -f /swapfile

    fstype=""
    if command -v findmnt >/dev/null 2>&1; then
        fstype=$(findmnt -n -o FSTYPE / 2>/dev/null || true)
    fi
    if [ -z "$fstype" ] || [ "$fstype" = rootfs ]; then
        fstype=$(awk '$2=="/" && $3!="rootfs"{t=$3} END{print t}' /proc/mounts 2>/dev/null || true)
    fi
    if [ -z "$fstype" ]; then
        fstype=$(df -PT / 2>/dev/null | awk 'NR==2{print $2}')
    fi

    # 先以 0600 权限创建空文件再写入, 杜绝 dd 期间 0644 全局可读窗口 (TOCTOU)
    (umask 077; : >/swapfile) && chmod 600 /swapfile || { red "创建 /swapfile 失败"; return 1; }
    if [ "$fstype" = btrfs ]; then
        if ! command -v chattr >/dev/null 2>&1 || ! chattr +C /swapfile 2>/dev/null; then
            rm -f /swapfile
            red "Btrfs 分区设置 /swapfile NoCOW (chattr +C) 失败, 无法启用 Swap"
            return 1
        fi
    fi

    if ! dd if=/dev/zero of=/swapfile bs=1M count="$target_mb" conv=notrunc >/dev/null 2>&1; then
        rm -f /swapfile; red "写入 /swapfile 失败"; return 1
    fi
    chmod 600 /swapfile
    if ! mkswap /swapfile >/dev/null 2>&1 || ! swapon /swapfile 2>/dev/null; then
        rm -f /swapfile
        red "启用 Swap 失败 (OpenVZ / 非特权 LXC 容器通常不允许自行挂载 Swap)"
        return 1
    fi

    if [ -f /etc/fstab ]; then
        local tmp grc=0
        tmp=$(mktemp /etc/.fstab.XXXXXX) || { red "创建 /etc/fstab 临时文件失败 (Swap 已临时启用)"; return 1; }
        grep -v '^[[:space:]]*/swapfile[[:space:]]' /etc/fstab >"$tmp" 2>/dev/null || grc=$?
        if [ "$grc" -gt 1 ] || ! echo '/swapfile none swap sw 0 0' >>"$tmp"; then
            rm -f "$tmp"; red "写入 /etc/fstab 失败 (Swap 已临时启用)"; return 1
        fi
        chmod 644 "$tmp"
        mv -f "$tmp" /etc/fstab || { rm -f "$tmp"; red "替换 /etc/fstab 失败"; return 1; }
        command -v restorecon >/dev/null 2>&1 && restorecon /etc/fstab 2>/dev/null || true
    fi
    if [ -d /etc/sysctl.d ]; then
        echo 'vm.swappiness = 20' >/etc/sysctl.d/99-sb-swap.conf
    fi
    command -v sysctl >/dev/null 2>&1 && sysctl -w vm.swappiness=20 >/dev/null 2>&1 || true

    green "Swap 创建并启用成功 (当前总 Swap: $(get_swap_mb) MiB, swappiness=20, 已写入 /etc/fstab 开机自启)"
    [ -f /proc/swaps ] && cat /proc/swaps | sed 's/^/  /'
}

# ============================================================================
# 内核网络调优: TCP BBR + QUIC/UDP 缓冲区自适应优化 (参考 SagerNet / Hysteria / Linux-NetSpeed)
# ============================================================================
get_bbr_status() {
    local cc qdisc rmem
    cc=$(cat /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null || echo "?")
    qdisc=$(cat /proc/sys/net/core/default_qdisc 2>/dev/null || echo "?")
    rmem=$(cat /proc/sys/net/core/rmem_max 2>/dev/null || echo 0)
    echo "${cc}/${qdisc}/$((rmem / 1048576))MB"
}

# shellcheck disable=SC2120
optimize_network() { # optimize_network [auto]
    local mode=${1:-interactive} mem_mb buf_max buf_def tcp_max backlog cur_cc avail_cc bbr_ok=0
    if [ ! -w /proc/sys/net/core/rmem_max ] && [ ! -w /proc/sys/net/ipv4/tcp_congestion_control ]; then
        yellow "当前环境 (/proc/sys 只读, 常见于 OpenVZ / 非特权 LXC 容器) 不支持修改内核网络参数, 跳过 BBR/UDP 调优。"
        return 0
    fi

    mem_mb=$(get_mem_mb)
    # 按物理内存自适应设置 QUIC/UDP 缓冲区, 防止 Hysteria2/TUIC 丢包同时避免小内存 VPS OOM
    if [ "$mem_mb" -le 1024 ]; then
        buf_max=16777216; buf_def=262144; tcp_max=16777216; backlog=8192
    elif [ "$mem_mb" -le 2048 ]; then
        buf_max=26214400; buf_def=524288; tcp_max=26214400; backlog=16384
    else
        buf_max=67108864; buf_def=1048576; tcp_max=33554432; backlog=25000
    fi

    # 尝试加载并持久化 BBR 内核模块
    command -v modprobe >/dev/null 2>&1 && modprobe tcp_bbr 2>/dev/null || true
    avail_cc=$(cat /proc/sys/net/ipv4/tcp_available_congestion_control 2>/dev/null || true)
    if [[ " $avail_cc " == *" bbr "* ]]; then
        bbr_ok=1
        if [ -d /etc/modules-load.d ]; then
            echo "tcp_bbr" >/etc/modules-load.d/q-plus-bbr.conf
        elif [ -f /etc/modules ] && ! grep -qx 'tcp_bbr' /etc/modules 2>/dev/null; then
            echo "tcp_bbr" >>/etc/modules
        fi
    fi

    mkdir -p /etc/sysctl.d
    [ -f "$NET_SYSCTL_CONF_OLD" ] && rm -f "$NET_SYSCTL_CONF_OLD"
    {
        echo "# Generated by Q-PLUS: TCP BBR + QUIC/UDP buffer tuning + kernel security hardening (RAM=${mem_mb}MiB)"
        if [ "$bbr_ok" -eq 1 ]; then
            echo "net.core.default_qdisc = fq"
            echo "net.ipv4.tcp_congestion_control = bbr"
        fi
        echo "net.core.rmem_max = ${buf_max}"
        echo "net.core.wmem_max = ${buf_max}"
        echo "net.core.rmem_default = ${buf_def}"
        echo "net.core.wmem_default = ${buf_def}"
        echo "net.ipv4.tcp_rmem = 4096 87380 ${tcp_max}"
        echo "net.ipv4.tcp_wmem = 4096 65536 ${tcp_max}"
        echo "net.core.netdev_max_backlog = ${backlog}"
        echo "net.ipv4.tcp_fastopen = 3"
        echo "net.ipv4.tcp_slow_start_after_idle = 0"
        echo "net.ipv4.tcp_mtu_probing = 1"
        echo "# Kernel network security hardening (anti-SYN-flood / anti-spoof / anti-ICMP-redirect)"
        echo "net.ipv4.tcp_syncookies = 1"
        echo "net.ipv4.tcp_rfc1337 = 1"
        echo "net.ipv4.conf.all.rp_filter = 2"
        echo "net.ipv4.conf.default.rp_filter = 2"
        echo "net.ipv4.conf.all.accept_redirects = 0"
        echo "net.ipv4.conf.default.accept_redirects = 0"
        echo "net.ipv6.conf.all.accept_redirects = 0"
        echo "net.ipv6.conf.default.accept_redirects = 0"
        echo "net.ipv4.conf.all.send_redirects = 0"
        echo "net.ipv4.conf.default.send_redirects = 0"
        echo "net.ipv4.conf.all.accept_source_route = 0"
        echo "net.ipv4.conf.default.accept_source_route = 0"
        echo "net.ipv6.conf.all.accept_source_route = 0"
        echo "net.ipv6.conf.default.accept_source_route = 0"
        echo "net.ipv4.icmp_echo_ignore_broadcasts = 1"
        echo "net.ipv4.icmp_ignore_bogus_error_responses = 1"
    } >"$NET_SYSCTL_CONF"
    chmod 644 "$NET_SYSCTL_CONF"

    if command -v sysctl >/dev/null 2>&1; then
        sysctl -e -p "$NET_SYSCTL_CONF" >/dev/null 2>&1 || sysctl -p "$NET_SYSCTL_CONF" >/dev/null 2>&1 || true
    fi

    cur_cc=$(cat /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null || echo "?")
    local cur_qdisc cur_rmem
    cur_qdisc=$(cat /proc/sys/net/core/default_qdisc 2>/dev/null || echo "?")
    cur_rmem=$(cat /proc/sys/net/core/rmem_max 2>/dev/null || echo 0)

    if [ "$cur_cc" = bbr ]; then
        green "内核网络调优与安全加固完成: BBR=${cur_cc} (${cur_qdisc}) | UDP 缓冲区=$((cur_rmem / 1048576)) MiB | SYN Cookie/防重定向已启用 ($NET_SYSCTL_CONF)"
    else
        yellow "已优化 UDP/TCP 缓冲区 ($((cur_rmem / 1048576)) MiB) 并启用内核网络安全参数, 但当前内核未启用 BBR (拥塞控制: ${cur_cc}, 内核: $(uname -r))"
    fi
    return 0
}

# ============================================================================
# 一键安全加固: 敏感文件权限 / 内核防攻击参数 / Reality 防重放 / 沙箱服务单元 / SSH 防爆破
# ============================================================================
harden_file_perms() { # harden_file_perms [quiet]
    local mode=${1:-verbose} fixed=0 d p cur_m
    for d in "$CONF_DIR" "$HUB_DIR" "$HUB_NODES_DIR" "$BACKUP_DIR"; do
        [ -d "$d" ] || continue
        cur_m=$(stat -c '%a' "$d" 2>/dev/null || echo "")
        chown root:root "$d" 2>/dev/null || true
        if [ "$cur_m" != "700" ]; then
            chmod 700 "$d" 2>/dev/null && fixed=$((fixed + 1)) || true
        fi
    done

    local secret_files=(
        "$CONF_DIR/inbounds.json" "$WORK_DIR/private.key" "$STATE"
        "$URL_FILE" "$SUB_FILE" "$CLASH_FILE" "$SYNC_ENV"
        "$TP_ENV" "$TP_URL_FILE"
        "$AGH_CURLRC" "$AGH_ENV" "$AGH_DIR/AdGuardHome.yaml"
        "$HUB_ENV" "$HUB_MERGED_YAML" "$HUB_DIR/merged.b64" "$HUB_DIR/node-tokens.env"
        "$HUB_LOG" "$SYNC_LOG"
    )
    if [ -d "$HUB_NODES_DIR" ]; then
        for p in "$HUB_NODES_DIR"/*.yaml "$HUB_NODES_DIR"/*.meta; do
            [ -f "$p" ] && secret_files+=("$p")
        done
    fi
    for p in "${secret_files[@]}"; do
        [ -f "$p" ] || continue
        cur_m=$(stat -c '%a' "$p" 2>/dev/null || echo "")
        chown root:root "$p" 2>/dev/null || true
        if [ "$cur_m" != "600" ] && [ "$cur_m" != "400" ]; then
            chmod 600 "$p" 2>/dev/null && fixed=$((fixed + 1)) || true
        fi
    done

    if [ "$mode" != quiet ]; then
        if [ "$fixed" -gt 0 ]; then
            green "  ✓ 已收紧 ${fixed} 处敏感目录/凭据文件权限 (目录 700 / 密钥与配置 600)"
        else
            green "  ✓ 全部敏感目录与凭据文件权限均符合最小权限基线 (700/600)"
        fi
    fi
    return 0
}

install_fail2ban_sshd() {
    purple "正在安装并配置 Fail2ban SSH 防爆破保护 ..."
    if ! command -v fail2ban-client >/dev/null 2>&1; then
        pkg_install fail2ban || { red "安装 fail2ban 失败 (CentOS/Rocky/Alma 可先启用 EPEL 仓库后重试)"; return 1; }
    fi
    local f2b_backend="auto"
    if [ ! -f /var/log/auth.log ] && [ ! -f /var/log/secure ] && [ "$INIT_SYS" = systemd ]; then
        f2b_backend="systemd"
        if [ "$PKG_MGR" = apt ]; then
            pkg_install python3-systemd >/dev/null 2>&1 || true
        fi
    fi
    mkdir -p /etc/fail2ban/jail.d
    cat >/etc/fail2ban/jail.d/q-plus-sshd.local <<EOF
# Managed by Q-PLUS: SSH brute-force protection
[sshd]
enabled = true
backend = ${f2b_backend}
maxretry = 5
findtime = 10m
bantime = 1h
EOF
    chmod 644 /etc/fail2ban/jail.d/q-plus-sshd.local
    svc_enable_now fail2ban || true
    svc_restart fail2ban >/dev/null 2>&1 || true
    sleep 1
    if svc_is_active fail2ban; then
        green "  ✓ Fail2ban SSH 防爆破已启用 (backend=${f2b_backend}, 10分钟内失败5次自动封禁1小时)"
        return 0
    else
        rm -f /etc/fail2ban/jail.d/q-plus-sshd.local
        yellow "  ! Fail2ban 启动失败, 已回退临时配置 (请检查 journalctl -u fail2ban 或确认 rsyslog / python3-systemd 已安装)"
        return 1
    fi
}

harden_system() { # harden_system [--fail2ban|--auto]
    local arg=${1:-}
    ui_banner "Q-PLUS v${SCRIPT_VERSION}  ·  一键安全加固 (harden)" "权限基线 · 内核防攻击 · Reality防重放 · 服务沙箱 · SSH防爆破"

    echo
    purple "[1/5] 校验并收紧敏感目录、私钥与配置文件权限 ..."
    harden_file_perms verbose
    if [ -f "$AGH_DIR/AdGuardHome.yaml" ]; then
        agh_lock_local quiet && green "  ✓ AdGuardHome 已确认锁定仅监听本机回环 127.0.0.1" || yellow "  ! AdGuardHome 本地锁定检查未通过, 请手动运行 sudo q agh-lock"
    fi

    echo
    purple "[2/5] 应用内核网络安全参数 (SYN Cookie / 宽松反向路径 / 防路由重定向) 与 BBR/UDP 调优 ..."
    optimize_network auto

    echo
    purple "[3/5] 检查 Reality 防重放时间窗 (max_time_difference) ..."
    if [ -f "$CONF_DIR/inbounds.json" ] && command -v jq >/dev/null 2>&1; then
        local cur_mtd tmp_in
        cur_mtd=$(jq -r '.inbounds[] | select(.tag=="vless-reality") | .tls.reality.max_time_difference // empty' "$CONF_DIR/inbounds.json" 2>/dev/null)
        if [ -n "$cur_mtd" ]; then
            green "  ✓ Reality 防重放时间窗已启用 (max_time_difference=${cur_mtd})"
        else
            (umask 077; cp -p "$CONF_DIR/inbounds.json" "$CONF_DIR/inbounds.json.bak") || true
            tmp_in=$(umask 077; mktemp "$CONF_DIR/.inbounds.XXXXXX") || tmp_in=""
            if [ -n "$tmp_in" ] && jq '(.inbounds[] | select(.tag=="vless-reality")).tls.reality.max_time_difference = "2m"' "$CONF_DIR/inbounds.json" >"$tmp_in"; then
                chmod 600 "$tmp_in" && mv -f "$tmp_in" "$CONF_DIR/inbounds.json"
                if [ -x "$SB_BIN" ] && "$SB_BIN" check -C "$CONF_DIR" >/dev/null 2>&1; then
                    svc_restart sing-box >/dev/null 2>&1 && sleep 2
                    if svc_is_active sing-box; then
                        rm -f "$CONF_DIR/inbounds.json.bak"
                        green "  ✓ 已自动为 vless-reality 补齐 max_time_difference=\"2m\" 并平滑重载 sing-box"
                    else
                        mv -f "$CONF_DIR/inbounds.json.bak" "$CONF_DIR/inbounds.json"; chmod 600 "$CONF_DIR/inbounds.json"
                        svc_restart sing-box >/dev/null 2>&1 || true
                        yellow "  ! 重载 sing-box 失败, 已自动回滚 inbounds.json"
                    fi
                else
                    mv -f "$CONF_DIR/inbounds.json.bak" "$CONF_DIR/inbounds.json"; chmod 600 "$CONF_DIR/inbounds.json"
                    yellow "  ! sing-box 配置校验未通过, 已回滚 inbounds.json"
                fi
            else
                [ -n "$tmp_in" ] && rm -f "$tmp_in"
                rm -f "$CONF_DIR/inbounds.json.bak"
                yellow "  ! 补齐 max_time_difference 失败, 请稍后通过菜单 7 切换域名重新生成"
            fi
        fi
    else
        echo "  (未安装 sing-box, 跳过)"
    fi

    echo
    purple "[4/5] 刷新 systemd 沙箱化服务单元与 Hub 防爆破引擎 ..."
    local sb_old_h="" sb_new_h="" hub_old_h="" hub_new_h="" hub_u_old="" hub_u_new=""
    if [ -x "$SB_BIN" ] && [ "$INIT_SYS" = systemd ]; then
        [ -f /etc/systemd/system/sing-box.service ] && command -v sha256sum >/dev/null 2>&1 && sb_old_h=$(sha256sum /etc/systemd/system/sing-box.service | awk '{print $1}')
        write_service
        [ -f /etc/systemd/system/sing-box.service ] && command -v sha256sum >/dev/null 2>&1 && sb_new_h=$(sha256sum /etc/systemd/system/sing-box.service | awk '{print $1}')
        if [ -n "$sb_old_h" ] && [ "$sb_old_h" != "$sb_new_h" ] && svc_is_active sing-box; then
            svc_restart sing-box >/dev/null 2>&1 && green "  ✓ sing-box.service 沙箱隔离已升级并重启生效" || yellow "  ! sing-box 重启失败, 请检查日志"
        else
            green "  ✓ sing-box.service 沙箱隔离已处于最新状态"
        fi
    fi
    if [ -f "$HUB_ENV" ]; then
        [ -f "$HUB_SCRIPT" ] && command -v sha256sum >/dev/null 2>&1 && hub_old_h=$(sha256sum "$HUB_SCRIPT" | awk '{print $1}')
        [ -f /etc/systemd/system/q-plus-hub.service ] && command -v sha256sum >/dev/null 2>&1 && hub_u_old=$(sha256sum /etc/systemd/system/q-plus-hub.service | awk '{print $1}')
        ensure_hub_script
        write_hub_service
        [ -f "$HUB_SCRIPT" ] && command -v sha256sum >/dev/null 2>&1 && hub_new_h=$(sha256sum "$HUB_SCRIPT" | awk '{print $1}')
        [ -f /etc/systemd/system/q-plus-hub.service ] && command -v sha256sum >/dev/null 2>&1 && hub_u_new=$(sha256sum /etc/systemd/system/q-plus-hub.service | awk '{print $1}')
        if { [ "$hub_old_h" != "$hub_new_h" ] || [ "$hub_u_old" != "$hub_u_new" ]; } && svc_is_active q-plus-hub; then
            svc_restart q-plus-hub >/dev/null 2>&1 && green "  ✓ Q-PLUS Hub 防爆破速率限制、安全响应头与沙箱单元已升级并生效" || yellow "  ! q-plus-hub 重启失败, 请检查日志"
        else
            green "  ✓ Q-PLUS Hub 安全引擎与服务单元已处于最新状态"
        fi
    fi

    echo
    purple "[5/5] SSH 安全与防爆破保护检查 (绝不自动修改 sshd_config 以防锁死连接) ..."
    if svc_is_active fail2ban || svc_is_active sshguard; then
        green "  ✓ 已检测到运行中的 SSH 防爆破守护进程 (fail2ban/sshguard)"
    else
        if [ "$arg" = "--fail2ban" ]; then
            install_fail2ban_sshd
        elif [ "$arg" != "--auto" ] && [ -t 0 ]; then
            yellow "  ! 未检测到 Fail2ban / sshguard 正在运行。"
            if ask_yn "  是否立即安装并启用 Fail2ban SSH 防爆破保护 (不影响代理端口, 仅保护 SSH)? [Y/n]" y; then
                install_fail2ban_sshd
            fi
        else
            yellow "  ! 未检测到 Fail2ban / sshguard; 可运行 sudo q harden --fail2ban 一键启用 SSH 防爆破。"
        fi
    fi

    echo
    ui_hr light
    green "一键安全加固执行完毕! 建议运行 sudo q doctor 查看完整安全诊断报告。"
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

# 按当前 UPDATE_TIME (北京时间) 重新生成并启用每日更新定时任务
apply_sw_schedule() {
    ensure_helpers
    if [ "$INIT_SYS" = systemd ]; then
        systemctl enable --now sb-autoupdate.timer >/dev/null 2>&1
        systemctl restart sb-autoupdate.timer >/dev/null 2>&1
    else
        cron_set autoupdate "$(bj_cron_fields "*" "$UPDATE_TIME") /usr/bin/env bash $LIB_DIR/autoupdate.sh all >/dev/null 2>&1"
    fi
}

# 按当前 TP_UPDATE_TIME (北京时间) 重新生成并启用 Teleproxy 独立每日定时任务
apply_tp_schedule() {
    ensure_helpers
    if [ "$INIT_SYS" = systemd ]; then
        systemctl enable --now sb-teleproxy-autoupdate.timer >/dev/null 2>&1
        systemctl restart sb-teleproxy-autoupdate.timer >/dev/null 2>&1
    else
        cron_set teleproxy-autoupdate "$(bj_cron_fields "*" "$TP_UPDATE_TIME") /usr/bin/env bash $LIB_DIR/autoupdate.sh teleproxy >/dev/null 2>&1"
    fi
}

# 旧版本按服务器时区/每周或与 07:00 系统补丁同点的定时任务, 自动迁移为每日北京时间错峰调度 (07:30 / 07:45)
migrate_schedule() {
    if sw_autoupdate_enabled; then
        local cur_freq cur_stagger need_sw_mig=0
        cur_freq=$(env_get "$SCHED_ENV" UPDATE_FREQ "")
        cur_stagger=$(env_get "$SCHED_ENV" SCHED_STAGGER "")
        if [ "${SCHED_LEGACY:-0}" = 1 ]; then
            UPDATE_TIME=07:30; need_sw_mig=1
        fi
        if [ "$cur_freq" != "daily" ]; then
            need_sw_mig=1
        fi
        if [ "$cur_stagger" != "1" ]; then
            [ "${UPDATE_TIME:-07:00}" = "07:00" ] && UPDATE_TIME=07:30
            need_sw_mig=1
        fi
        if [ "$need_sw_mig" -eq 1 ]; then
            kv_set "$SCHED_ENV" UPDATE_TIME "${UPDATE_TIME:-07:30}"
            kv_set "$SCHED_ENV" UPDATE_TZ bj
            kv_set "$SCHED_ENV" UPDATE_FREQ daily
            kv_set "$SCHED_ENV" SCHED_STAGGER 1
            apply_sw_schedule
            yellow "已将软件与脚本自动更新迁移为错峰每日调度: 每日北京时间 ${UPDATE_TIME:-07:30} (避开 07:00 系统补丁重启)" >&2
        fi
    fi
    if tp_autoupdate_enabled; then
        local cur_tp_freq cur_tp_stagger need_tp_mig=0
        cur_tp_freq=$(env_get "$SCHED_ENV" TP_UPDATE_FREQ "")
        cur_tp_stagger=$(env_get "$SCHED_ENV" TP_SCHED_STAGGER "")
        if [ "${TP_SCHED_LEGACY:-0}" = 1 ]; then
            TP_UPDATE_TIME=07:45; need_tp_mig=1
        fi
        if [ "$cur_tp_freq" != "daily" ]; then
            need_tp_mig=1
        fi
        if [ "$cur_tp_stagger" != "1" ]; then
            [ "${TP_UPDATE_TIME:-07:00}" = "07:00" ] && TP_UPDATE_TIME=07:45
            need_tp_mig=1
        fi
        if [ "$need_tp_mig" -eq 1 ]; then
            kv_set "$SCHED_ENV" TP_UPDATE_TIME "${TP_UPDATE_TIME:-07:45}"
            kv_set "$SCHED_ENV" TP_UPDATE_TZ bj
            kv_set "$SCHED_ENV" TP_UPDATE_FREQ daily
            kv_set "$SCHED_ENV" TP_SCHED_STAGGER 1
            apply_tp_schedule
            yellow "已将 Teleproxy 独立自动更新迁移为错峰每日调度: 每日北京时间 ${TP_UPDATE_TIME:-07:45}" >&2
        fi
    fi
    if [ "$INIT_SYS" = systemd ] && [ "$PKG_MGR" = apt ] \
        && [ -f /etc/apt/apt.conf.d/52sb-unattended-upgrades ] \
        && [ ! -f /etc/systemd/system/apt-daily-upgrade.timer.d/q-plus.conf ]; then
        set_bj_timer apt-daily.timer "*" 06:30 20m
        set_bj_timer apt-daily-upgrade.timer "*" 07:00 15m
        yellow "已将系统自动安全补丁时间统一迁移为: 每日北京时间 07:00 前后" >&2
    fi
}

# shellcheck disable=SC2120
enable_sw_autoupdate() { # enable_sw_autoupdate [auto]
    local mode=${1:-interactive}
    load_state
    pkg_install curl jq ca-certificates || return 1
    local cur_t=${UPDATE_TIME:-07:30} inp parsed out d h m
    if [ "$mode" = auto ]; then
        parsed=$cur_t
        AUTO_SELF=${AUTO_SELF:-1}; AUTO_CORE=${AUTO_CORE:-1}; AUTO_AGH=${AUTO_AGH:-1}; AUTO_TP=${AUTO_TP:-1}
    else
        echo "更新时间按【北京时间 (UTC+8)】计算, 与服务器所在时区无关 (默认 07:30, 错开 07:00 系统补丁与内核重启)。"
        while true; do
            read -rp "请输入每日自动更新的时间 (0-23 表示整点, 或 HH:MM, 回车默认 ${cur_t}): " inp
            if parsed=$(parse_time "$inp" "$cur_t"); then
                break
            fi
            red "时间格式无效, 请输入 0-23 (例如 7) 或 HH:MM (例如 07:30)"
        done

        echo "选择需要每日自动更新的组件 (回车=是; 选否则只能在菜单里手动更新):"
        if ask_yn "  - Q-PLUS 脚本与汇总引擎 (跟随 GitHub 最新) [Y/n]" "$([ "${AUTO_SELF:-1}" = 1 ] && echo y || echo n)"; then AUTO_SELF=1; else AUTO_SELF=0; fi
        if ask_yn "  - sing-box 内核 [Y/n]" "$([ "${AUTO_CORE:-1}" = 1 ] && echo y || echo n)"; then AUTO_CORE=1; else AUTO_CORE=0; fi
        if ask_yn "  - AdGuardHome [Y/n]" "$([ "${AUTO_AGH:-1}" = 1 ] && echo y || echo n)"; then AUTO_AGH=1; else AUTO_AGH=0; fi
        if ask_yn "  - Teleproxy 镜像 (跟随 :latest) [Y/n]" "$([ "${AUTO_TP:-1}" = 1 ] && echo y || echo n)"; then AUTO_TP=1; else AUTO_TP=0; fi
    fi

    mkdir -p "$LIB_DIR"
    kv_set "$SCHED_ENV" UPDATE_TIME "$parsed"
    kv_set "$SCHED_ENV" UPDATE_TZ bj
    kv_set "$SCHED_ENV" UPDATE_FREQ daily
    kv_set "$SCHED_ENV" SCHED_STAGGER 1
    kv_set "$SCHED_ENV" AUTO_SELF "$AUTO_SELF"
    kv_set "$SCHED_ENV" AUTO_CORE "$AUTO_CORE"
    kv_set "$SCHED_ENV" AUTO_AGH "$AUTO_AGH"
    kv_set "$SCHED_ENV" AUTO_TP "$AUTO_TP"
    UPDATE_TIME=$parsed
    apply_sw_schedule

    out=$(bj_to_local "*" "${parsed%:*}" "${parsed#*:}")
    read -r d h m <<<"$out"
    green "已开启: 每日 ${parsed} (北京时间, 随机延迟 0~5 分钟) 自动更新, 并扫描一次系统漏洞"
    echo "  对应服务器本地时间: 每日 ${h}:${m} (时区 $(date +%Z))"
    echo "  自动更新组件: Q-PLUS=$([ "$AUTO_SELF" = 1 ] && echo 是 || echo 否)  sing-box=$([ "$AUTO_CORE" = 1 ] && echo 是 || echo 否)  AdGuardHome=$([ "$AUTO_AGH" = 1 ] && echo 是 || echo 否)  Teleproxy=$([ "$AUTO_TP" = 1 ] && echo 是 || echo 否)"
    if [ "$INIT_SYS" = systemd ]; then
        systemctl list-timers sb-autoupdate.timer --no-pager 2>/dev/null | sed 's/^/  /'
    fi
    echo "  说明: sing-box 与 Teleproxy 升级失败会自动回滚; 下载失败会自动重试并校验 SHA256。"
    echo "  日志: $UPD_LOG (主菜单选 31 查看)"
}

disable_sw_autoupdate() {
    if [ "$INIT_SYS" = systemd ]; then
        systemctl disable --now sb-autoupdate.timer >/dev/null 2>&1 || true
    else
        cron_del autoupdate
    fi
    yellow "已关闭每日软件与脚本自动更新定时任务 (不影响第 9 项的系统安全补丁自动安装)"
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
    local cur_t=${TP_UPDATE_TIME:-07:45} inp parsed out d h m
    if [ "$mode" = auto ]; then
        parsed=$cur_t
    else
        echo "更新时间按【北京时间 (UTC+8)】计算, 与服务器所在时区无关 (默认 07:45, 与系统补丁及主更新错峰)。"
        while true; do
            read -rp "请输入每日 Teleproxy 自动更新的时间 (0-23 表示整点, 或 HH:MM, 回车默认 ${cur_t}): " inp
            if parsed=$(parse_time "$inp" "$cur_t"); then
                break
            fi
            red "时间格式无效, 请输入 0-23 (例如 7) 或 HH:MM (例如 07:45)"
        done
    fi

    mkdir -p "$LIB_DIR"
    kv_set "$SCHED_ENV" TP_UPDATE_TIME "$parsed"
    kv_set "$SCHED_ENV" TP_UPDATE_TZ bj
    kv_set "$SCHED_ENV" TP_UPDATE_FREQ daily
    kv_set "$SCHED_ENV" TP_SCHED_STAGGER 1
    # 独立 Teleproxy 定时器负责错峰更新, 将主更新中的 AUTO_TP 置 0 避免每日重复更新两次
    kv_set "$SCHED_ENV" AUTO_TP 0
    AUTO_TP=0
    TP_UPDATE_TIME=$parsed
    apply_tp_schedule

    out=$(bj_to_local "*" "${parsed%:*}" "${parsed#*:}")
    read -r d h m <<<"$out"
    green "已开启 Teleproxy 独立自动更新: 每日 ${parsed} (北京时间, 随机延迟 0~5 分钟) 自动拉取最新镜像并安全重建 (失败自动回滚)"
    echo "  对应服务器本地时间: 每日 ${h}:${m} (时区 $(date +%Z))"
    if [ "$INIT_SYS" = systemd ]; then
        systemctl list-timers sb-teleproxy-autoupdate.timer --no-pager 2>/dev/null | sed 's/^/  /'
    fi
    echo "  日志: $UPD_LOG (主菜单选 31 查看)"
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
        green "当前 Teleproxy 自动更新已开启 (每日 ${TP_UPDATE_TIME:-07:45} 北京时间)"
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

# 从指定脚本文件提取新旧版本之间的内嵌更新日志 (纯 POSIX awk, 无需执行新版脚本)
extract_changelog_from_file() { # extract_changelog_from_file FILE [OLD_VER] [MAX_SECTIONS]
    local file=$1 old_v=${2:-} max_sec=${3:-5}
    [ -f "$file" ] || return 0
    awk -v old_v="$old_v" -v max_sec="$max_sec" '
        index($0, "SCRIPT_CHANGELOG") && index($0, "CHANGELOG_EOF") { in_blk=1; next }
        /^CHANGELOG_EOF$/ { in_blk=0; exit }
        !in_blk { next }
        /^=== v/ {
            sec_ver=$2; sub(/^v/, "", sec_ver)
            if (old_v != "" && old_v != "legacy" && old_v != "unknown" && sec_ver == old_v) exit
            sec_cnt++
            if (max_sec > 0 && sec_cnt > max_sec) exit
        }
        { print }
    ' "$file" 2>/dev/null || true
}

# 统计旧版与新版脚本之间的行数变化与涉及变更的函数列表
compute_script_diff_stats() { # compute_script_diff_stats OLD_FILE NEW_FILE
    local old_f=$1 new_f=$2 ol nl add_c=0 del_c=0 funcs=""
    [ -f "$old_f" ] && [ -f "$new_f" ] || return 0
    ol=$(wc -l <"$old_f" 2>/dev/null | tr -d ' ')
    nl=$(wc -l <"$new_f" 2>/dev/null | tr -d ' ')
    if command -v diff >/dev/null 2>&1; then
        read -r add_c del_c < <(diff -u "$old_f" "$new_f" 2>/dev/null | awk '
            /^\+\+\+|^---/ { next }
            /^\+/ { a++ }
            /^-/  { d++ }
            END { printf "%d %d\n", a+0, d+0 }
        ')
        funcs=$(diff -u "$old_f" "$new_f" 2>/dev/null | awk '
            /^[+-][A-Za-z_][A-Za-z0-9_]*\(\)/ {
                fn=$1; sub(/^[+-]/, "", fn); sub(/\(\).*/, "", fn)
                if (!seen[fn]++) out = (out ? out ", " : "") fn
            }
            END { print out }
        ')
        echo "代码变动: ${ol:-?} 行 -> ${nl:-?} 行 (+${add_c:-0} / -${del_c:-0} 行)"
        [ -n "$funcs" ] && echo "涉及新增/重构函数: ${funcs}"
    else
        echo "代码变动: ${ol:-?} 行 -> ${nl:-?} 行 (系统未安装 diff, 仅显示总行数)"
    fi
}

# 拉取 GitHub 最近提交记录 (尽力而为, 超时 5s / API 限流时静默跳过)
fetch_github_commits() { # fetch_github_commits [LIMIT]
    local limit=${1:-5}
    command -v curl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 || return 0
    curl -fsSL --connect-timeout 3 -m 5 -H 'Accept: application/vnd.github+json' "$SCRIPT_COMMITS_API" 2>/dev/null \
        | jq -r --argjson n "$limit" '
            if type == "array" then
                .[:$n][] | "  • " + (.sha[0:7]) + " (" + ((.commit.committer.date // "")[0:10]) + ") " + ((.commit.message // "") | split("\n")[0])
            else empty end
        ' 2>/dev/null || true
}

# 查看上一版本备份 (.bak) 与当前脚本之间的代码差异 (diff -u)
show_script_diff() {
    local old_f="$SHORTCUT_BIN.bak" new_f="$SHORTCUT_BIN"
    if [ ! -f "$old_f" ] || [ ! -f "$new_f" ]; then
        yellow "未找到旧版备份 ($old_f), 仅在发生过至少一次脚本更新后可对比本地代码差异。"
        return 0
    fi
    if cmp -s "$old_f" "$new_f"; then
        green "当前脚本与旧版备份内容完全一致, 无代码差异。"
        return 0
    fi
    ui_banner "Q-PLUS v${SCRIPT_VERSION}  ·  新旧脚本代码差异 (diff -u)" "$old_f -> $new_f"
    compute_script_diff_stats "$old_f" "$new_f" | sed 's/^/  /'
    echo
    if ! command -v diff >/dev/null 2>&1; then
        yellow "系统未安装 diffutils (diff 命令), 无法展开逐行代码差异。"
        return 0
    fi
    if [ -t 1 ] && command -v less >/dev/null 2>&1; then
        diff -u "$old_f" "$new_f" | less -FRX || true
    else
        diff -u "$old_f" "$new_f" || true
    fi
}

# 查看最近一次脚本更新变更报告与历史版本更新日志
show_script_changelog() {
    ui_banner "Q-PLUS v${SCRIPT_VERSION}  ·  版本更新日志与变更记录" "命令: q changelog / q diff"
    if [ -s "$LAST_UPDATE_REPORT" ]; then
        echo
        ui_sec "最近一次更新变更报告" "$LAST_UPDATE_REPORT"
        sed 's/^/  /' "$LAST_UPDATE_REPORT"
    fi
    echo
    ui_sec "历史版本更新日志" "内置于 q-plus.sh"
    if [ -n "${SCRIPT_CHANGELOG:-}" ]; then
        printf '%s\n' "$SCRIPT_CHANGELOG" | sed 's/^/  /'
    else
        yellow "  暂无内置版本日志"
    fi
    echo
    ui_hr light
    if [ -f "$SHORTCUT_BIN.bak" ] && [ -f "$SHORTCUT_BIN" ] && ! cmp -s "$SHORTCUT_BIN.bak" "$SHORTCUT_BIN"; then
        printf "  ${C_DIM}提示: 执行 ${C_CYAN}q diff${C_DIM} 可查看本次更新与上一版备份 (%s) 的逐行代码差异。${C_RST}\n" "$SHORTCUT_BIN.bak"
    fi
}

update_self() {
    command -v curl >/dev/null 2>&1 || pkg_install curl ca-certificates || { red "缺少 curl, 无法更新脚本"; return 1; }
    local tmp old_ver new_ver stop_ver max_sec=5 chg_notes diff_info commits_txt ans
    mkdir -p /usr/local/bin
    tmp=$(mktemp /usr/local/bin/.q-plus.XXXXXX) || return 1
    purple "正在从 GitHub 获取最新版 Q-PLUS 脚本 (当前: v${SCRIPT_VERSION}) ..."
    if ! curl -fsSL --retry 3 -m 30 -H 'Cache-Control: no-cache' "${SCRIPT_URL}?_=$(date +%s)" -o "$tmp"; then
        rm -f "$tmp"
        red "下载失败, 请检查服务器到 GitHub 的网络连接 ($SCRIPT_URL)"
        return 1
    fi
    sed -i 's/\r$//' "$tmp" 2>/dev/null || true
    if [ ! -s "$tmp" ] || ! head -n 1 "$tmp" | grep -qx '#!/usr/bin/env bash' || ! head -n 20 "$tmp" | grep -q 'q-plus.sh'; then
        rm -f "$tmp"
        red "下载内容校验失败 (非有效 Q-PLUS Bash 脚本), 已中止更新"
        return 1
    fi
    if ! bash -n "$tmp" 2>/dev/null; then
        rm -f "$tmp"
        red "新版脚本语法检查未通过, 已中止更新"
        return 1
    fi
    old_ver=${SCRIPT_VERSION:-legacy}
    new_ver=$(awk -F'"' '/^SCRIPT_VERSION=/{print $2; exit}' "$tmp" 2>/dev/null || true)
    if [ -f "$SHORTCUT_BIN" ] && cmp -s "$tmp" "$SHORTCUT_BIN"; then
        rm -f "$tmp"
        green "当前 Q-PLUS 脚本已是最新版本 (v${old_ver}), 无需更新。"
        printf "  ${C_DIM}提示: 运行 ${C_CYAN}q changelog${C_DIM} 可查看历史版本更新内容。${C_RST}\n"
        return 0
    fi
    [ -f "$SHORTCUT_BIN" ] && cp -p "$SHORTCUT_BIN" "$SHORTCUT_BIN.bak" 2>/dev/null || true
    if ! chmod 755 "$tmp" || ! mv -f "$tmp" "$SHORTCUT_BIN"; then
        rm -f "$tmp"
        red "写入 $SHORTCUT_BIN 失败"
        return 1
    fi
    # 严禁回退到 $0 (避免 curl | /bin/bash 时覆盖 /bin/bash 或 ./bash)
    local src=${BASH_SOURCE[0]:-} name link src_tmp
    if [ -n "$src" ] && [ -f "$src" ] && [ ! -L "$src" ] && [ -w "$src" ] \
        && [ ! "$src" -ef "$SHORTCUT_BIN" ] \
        && head -n 1 "$src" 2>/dev/null | grep -qx '#!/usr/bin/env bash'; then
        src_tmp=$(mktemp "$(dirname "$src")/.q-plus.XXXXXX" 2>/dev/null || true)
        if [ -n "$src_tmp" ] && cp "$SHORTCUT_BIN" "$src_tmp" 2>/dev/null && chmod 755 "$src_tmp" 2>/dev/null; then
            mv -f "$src_tmp" "$src" 2>/dev/null || rm -f "$src_tmp"
        else
            [ -n "$src_tmp" ] && rm -f "$src_tmp"
        fi
    fi
    for name in q Q; do
        link="/usr/local/bin/$name"
        if [ ! -e "$link" ] || [ -L "$link" ]; then
            ln -sf "$SHORTCUT_BIN" "$link" 2>/dev/null || true
        fi
    done
    bash "$SHORTCUT_BIN" refresh-helpers >/dev/null 2>&1 || yellow "警告: 刷新辅助脚本失败, 可稍后执行 sudo q refresh-helpers"
    if [ -f "$CONF_DIR/inbounds.json" ]; then
        bash "$SHORTCUT_BIN" sub >/dev/null 2>&1 || true
    fi
    if [ -f "$HUB_ENV" ]; then
        bash "$SHORTCUT_BIN" hub merge >/dev/null 2>&1 || yellow "警告: Hub 热重载合并失败, 可稍后执行 sudo q hub merge"
    fi
    if [ -f "$AGH_DIR/AdGuardHome.yaml" ]; then
        bash "$SHORTCUT_BIN" agh-lock >/dev/null 2>&1 || yellow "警告: AdGuardHome 本地锁定检查未通过, 请执行 sudo q agh-lock"
    fi

    # 汇总并展示本次更新改了什么 (版本更新说明 + 代码改动统计 + GitHub 最近提交)
    stop_ver="$old_ver"
    if [ -n "$old_ver" ] && [ "$old_ver" = "$new_ver" ]; then
        stop_ver=""; max_sec=1
    fi
    chg_notes=$(extract_changelog_from_file "$SHORTCUT_BIN" "$stop_ver" "$max_sec")
    diff_info=""
    [ -f "$SHORTCUT_BIN.bak" ] && diff_info=$(compute_script_diff_stats "$SHORTCUT_BIN.bak" "$SHORTCUT_BIN")
    commits_txt=$(fetch_github_commits 5)

    {
        echo "========================================================================"
        echo "Q-PLUS 脚本更新变更报告: v${old_ver} -> v${new_ver:-latest} ($(date '+%F %T %Z'))"
        echo "========================================================================"
        [ -n "$diff_info" ] && printf '%s\n' "$diff_info"
        if [ -n "$chg_notes" ]; then
            echo ""
            echo "[版本更新说明]"
            printf '%s\n' "$chg_notes"
        fi
        if [ -n "$commits_txt" ]; then
            echo ""
            echo "[GitHub 最近提交记录]"
            printf '%s\n' "$commits_txt"
        fi
    } >"$LAST_UPDATE_REPORT" 2>/dev/null && chmod 644 "$LAST_UPDATE_REPORT" 2>/dev/null || true

    echo
    ui_banner "Q-PLUS 更新完成: v${old_ver} → v${new_ver:-latest}" "旧版备份: $SHORTCUT_BIN.bak"
    if [ -n "$chg_notes" ]; then
        echo
        ui_sec "本次版本更新说明"
        printf '%s\n' "$chg_notes" | sed 's/^/  /'
    fi
    if [ -n "$diff_info" ]; then
        echo
        ui_sec "本地代码变动摘要"
        printf '%s\n' "$diff_info" | sed 's/^/  /'
    fi
    if [ -n "$commits_txt" ]; then
        echo
        ui_sec "GitHub 最近提交记录"
        printf '%s\n' "$commits_txt"
    fi
    echo
    ui_hr light
    if [ -t 0 ]; then
        if [ -f "$SHORTCUT_BIN.bak" ] && command -v diff >/dev/null 2>&1; then
            read -rp "$(printf " ${C_CYAN}▸${C_RST} 输入 ${C_YELLOW}d${C_RST} 查看完整代码差异 (diff -u)，直接回车重新加载新版面板: ")" ans || ans=""
            if [[ $ans == d || $ans == D ]]; then
                echo
                show_script_diff
                echo
                read -rp "$(printf " ${C_CYAN}▸${C_RST} 按回车重新加载新版面板 ...")" _ || true
            fi
        else
            read -rp "$(printf " ${C_CYAN}▸${C_RST} 按回车重新加载新版面板 ...")" _ || true
        fi
    fi
    cleanup_on_exit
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
    ensure_agh_tmp
    : >"$AGH_TMP"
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
    local domains=(github.com githubusercontent.com ghcr.io docker.io debian.org ubuntu.com alpinelinux.org fedoraproject.org rockylinux.org almalinux.org archlinux.org opensuse.org osaka-u.ac.jp washington.edu hetzner.com postgresql.org ethz.ch adguard.com adtidy.org cloudflare.com iij.ad.jp bing.com anti-ad.net)
    local add rules
    agh_call GET /filtering/status
    [ "$AGH_CODE" = 200 ] || return 1
    add=$(printf '%s\n' "${domains[@]}" | jq -R '"@@||" + . + "^$important"' | jq -sc .)
    rules=$(jq -c --argjson add "$add" '(.user_rules // []) as $u | $u + ($add - $u)' <<<"$AGH_BODY")
    agh_call POST /filtering/set_rules "$(jq -nc --argjson r "$rules" '{rules:$r}')"
    [ "$AGH_CODE" = 200 ]
}

# 调优 AdGuardHome: 并行加密 DoH 上游 + 乐观缓存 + 关闭本地限速(防单机 127.0.0.1 触发 20qps 限流) + 24h 日志保留
agh_tune() {
    local body mem_mb cache_bytes dns_payload
    mem_mb=$(get_mem_mb)
    if [ "$mem_mb" -le 1024 ]; then cache_bytes=4194304; else cache_bytes=16777216; fi

    dns_payload=$(jq -nc --argjson cs "$cache_bytes" '{
        upstream_dns: [
            "https://cloudflare-dns.com/dns-query",
            "https://dns.google/dns-query"
        ],
        bootstrap_dns: [
            "1.1.1.1",
            "8.8.8.8",
            "2606:4700:4700::1111",
            "2001:4860:4860::8888"
        ],
        fallback_dns: [
            "1.1.1.1",
            "8.8.8.8"
        ],
        upstream_mode: "parallel",
        ratelimit: 0,
        refuse_any: true,
        cache_size: $cs,
        cache_optimistic: true
    }')
    agh_call POST /dns_config "$dns_payload"
    if [ "$AGH_CODE" = 200 ]; then
        green "AdGuardHome DNS 性能与安全已调优: 并行 DoH + 乐观缓存 ($((cache_bytes / 1048576))MB) + ratelimit=0 (仅本地 127.0.0.1)"
    else
        yellow "AdGuardHome DNS 调优失败 (HTTP $AGH_CODE, 不影响基础解析)"
    fi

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
    [ -f "$(agh_curlrc_path)" ] || { red "未找到 AdGuardHome 凭据, 请先安装 AdGuardHome (菜单 20)"; return 1; }
    agh_choose_mode
    agh_subscribe
}

# 下载 AdGuardHome 官方安装/卸载脚本: 优先固定到最新发行版 tag (支持 API 限流重定向回退), 失败再回退 master
agh_fetch_installer() { # agh_fetch_installer OUTFILE
    local out=$1 tag="" redir tag_re='^v[0-9]+\.[0-9]+\.[0-9]+([.-][0-9A-Za-z]+)*$'
    tag=$(curl -fsS -m 15 -H 'Accept: application/vnd.github+json' \
        https://api.github.com/repos/AdguardTeam/AdGuardHome/releases/latest 2>/dev/null | jq -r '.tag_name // empty' 2>/dev/null || true)
    [[ $tag =~ $tag_re ]] || tag=""
    if [ -z "$tag" ]; then
        redir=$(curl -fsSLI -m 15 -o /dev/null -w '%{url_effective}' \
            https://github.com/AdguardTeam/AdGuardHome/releases/latest 2>/dev/null || true)
        tag=${redir##*/}
        [[ $tag =~ $tag_re ]] || tag=""
    fi
    if [ -n "$tag" ] && curl -fsSL -m 30 -o "$out" \
        "https://raw.githubusercontent.com/AdguardTeam/AdGuardHome/${tag}/scripts/install.sh" \
        && [ -s "$out" ] && sh -n "$out" 2>/dev/null; then
        return 0
    fi
    curl -fsSL -m 30 -o "$out" "$AGH_INSTALL_URL" && [ -s "$out" ] && sh -n "$out" 2>/dev/null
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
    local item name url lists=("${AGH_LISTS[@]}") ok_cnt=0
    [ "${AGH_RULE_MODE:-full}" = light ] && lists=("${AGH_LISTS[@]:1}")
    for item in "${lists[@]}"; do
        name=${item%%|*}; url=${item#*|}
        agh_call GET /filtering/status
        if jq -e --arg u "$url" '[.filters[]?.url] | index($u)' <<<"$AGH_BODY" >/dev/null 2>&1; then
            yellow "已订阅, 跳过: $name"
            ok_cnt=$((ok_cnt + 1))
            continue
        fi
        purple "订阅 $name ..."
        agh_call POST /filtering/add_url "$(jq -nc --arg n "$name" --arg u "$url" '{name:$n,url:$u,whitelist:false}')"
        if [ "$AGH_CODE" != 200 ]; then red "  订阅失败 (HTTP $AGH_CODE): $AGH_BODY"; continue; fi
        sleep 3
        if agh_sanity; then
            green "  ✓ $name 订阅成功"
            ok_cnt=$((ok_cnt + 1))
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
    [ "$ok_cnt" -gt 0 ] || { red "未能成功订阅任何去广告规则"; return 1; }
}

# 强制将 AdGuardHome Web 面板与 DNS 均锁定为仅本机 127.0.0.1 (杜绝 HTTP 明文面板与开放 DNS 暴露公网)
agh_lock_local() { # agh_lock_local [quiet]
    local mode=${1:-verbose} yaml="$AGH_DIR/AdGuardHome.yaml"
    [ -f "$yaml" ] || { [ "$mode" != quiet ] && yellow "未找到 $yaml"; return 0; }
    local web_port dns_port cur_addr legacy_host legacy_port dns_binds_ok=1 need_fix=0
    cur_addr=$(awk '
        /^http:/ { f=1; next }
        /^[^[:space:]]/ { f=0 }
        f && /^[[:space:]]+address:/ { gsub(/["'\''[:space:]]/, "", $2); print $2; exit }
    ' "$yaml")
    legacy_host=$(awk '/^bind_host:/{gsub(/["'\''[:space:]]/, "", $2); print $2; exit}' "$yaml")
    legacy_port=$(awk '/^bind_port:/{gsub(/["'\''[:space:]]/, "", $2); print $2; exit}' "$yaml")
    if [ -n "$cur_addr" ]; then
        web_port=${cur_addr##*:}
    else
        web_port=$legacy_port
    fi
    [[ $web_port =~ ^[0-9]+$ ]] || web_port=${AGH_WEB_PORT:-3000}
    dns_port=$(awk '
        /^dns:/ { f=1; next }
        /^[^[:space:]]/ { f=0 }
        f && /^[[:space:]]+port:/ { gsub(/["'\''[:space:]]/, "", $2); print $2; exit }
    ' "$yaml")
    [[ $dns_port =~ ^[0-9]+$ ]] || dns_port=${AGH_DNS_PORT:-5353}

    # 直接检查 YAML 中的 http.address / bind_host / dns.bind_hosts (即使服务当前已停止也能检出)
    if [ -n "$cur_addr" ]; then
        [[ $cur_addr == "127.0.0.1:${web_port}" ]] || need_fix=1
    elif [ -n "$legacy_host" ]; then
        [[ $legacy_host == "127.0.0.1" ]] || need_fix=1
    else
        need_fix=1
    fi
    dns_binds_ok=$(awk '
        /^dns:/ { in_dns=1; next }
        /^[^[:space:]]/ { in_dns=0; in_bind=0 }
        in_dns && /^[[:space:]]+bind_hosts:/ {
            seen=1
            sub(/^[[:space:]]+bind_hosts:[[:space:]]*/, "")
            if (length($0) > 0) {
                if ($0 != "[127.0.0.1]" && $0 != "[\"127.0.0.1\"]" && $0 != "[\x27127.0.0.1\x27]") bad=1
            } else {
                in_bind=1
            }
            next
        }
        in_bind {
            if (/^[[:space:]]+-[[:space:]]*/) {
                val=$0; sub(/^[[:space:]]+-[[:space:]]*/, "", val); gsub(/["'\''[:space:]]/, "", val)
                cnt++
                if (val != "127.0.0.1") bad=1
                next
            }
            in_bind=0
        }
        END { print (seen && !bad && (cnt > 0 || !in_bind)) ? 1 : 0 }
    ' "$yaml")
    [ "$dns_binds_ok" = 1 ] || need_fix=1

    if port_exposed_nonlocal "$web_port" || port_exposed_nonlocal "$dns_port"; then
        need_fix=1
    fi
    if [ "$need_fix" -eq 0 ]; then
        [ "$mode" != quiet ] && green "AdGuardHome Web (127.0.0.1:${web_port}) 与 DNS (127.0.0.1:${dns_port}) 均已仅限本机访问。"
        return 0
    fi

    # 先停止服务再改写 YAML, 防止 AdGuardHome 退出时将旧内存配置刷回磁盘覆盖修改
    local was_active=0 owner_ug=""
    svc_is_active AdGuardHome && was_active=1
    owner_ug=$(stat -c '%u:%g' "$yaml" 2>/dev/null || true)
    "$AGH_DIR/AdGuardHome" -s stop >/dev/null 2>&1 || svc_disable_now AdGuardHome >/dev/null 2>&1 || true
    sleep 1
    cp -p "$yaml" "$yaml.lock.bak" 2>/dev/null || true

    local ytmp
    ytmp=$(mktemp "$AGH_DIR/.agh-yaml.XXXXXX") || { red "创建 AdGuardHome 临时配置失败"; return 1; }
    if ! awk -v wp="$web_port" '
        BEGIN { seen_bind_hosts=0; in_http=0; in_dns=0; in_bind=0 }
        /^http:/ { in_http=1; in_dns=0; in_bind=0; print; next }
        /^dns:/  { in_dns=1; in_http=0; in_bind=0; print; next }
        /^[^[:space:]]/ {
            if (in_dns && !seen_bind_hosts) {
                print "  bind_hosts:"
                print "    - 127.0.0.1"
                seen_bind_hosts=1
            }
            in_http=0; in_dns=0; in_bind=0
        }
        /^bind_host:/ { print "bind_host: 127.0.0.1"; next }
        in_http && /^[[:space:]]+address:/ { print "  address: 127.0.0.1:" wp; next }
        in_dns && /^[[:space:]]+bind_hosts:/ {
            seen_bind_hosts=1
            print "  bind_hosts:"
            print "    - 127.0.0.1"
            # 若原行是块序列 (bind_hosts: 后无非空值), 跳过所有紧随的任意缩进列表项
            rest=$0; sub(/^[[:space:]]+bind_hosts:[[:space:]]*/, "", rest)
            if (length(rest) == 0 || rest ~ /^#/) in_bind=1
            next
        }
        in_bind {
            if (/^[[:space:]]+-[[:space:]]*/ || /^[[:space:]]*$/ || /^[[:space:]]*#/) next
            in_bind=0
        }
        { print }
        END {
            if (in_dns && !seen_bind_hosts) {
                print "  bind_hosts:"
                print "    - 127.0.0.1"
            }
        }
    ' "$yaml" >"$ytmp" || [ ! -s "$ytmp" ]; then
        rm -f "$ytmp"
        red "改写 $yaml 失败, 保持原配置"
        [ "$was_active" -eq 1 ] && { "$AGH_DIR/AdGuardHome" -s start >/dev/null 2>&1 || svc_enable_now AdGuardHome >/dev/null 2>&1 || true; }
        return 1
    fi
    chmod 600 "$ytmp"
    [ -n "$owner_ug" ] && chown "$owner_ug" "$ytmp" 2>/dev/null || true
    mv -f "$ytmp" "$yaml" || { rm -f "$ytmp"; return 1; }
    rm -f "$yaml.lock.bak"
    set_agh_env AGH_WEB_BIND 127.0.0.1
    set_agh_env AGH_WEB_PORT "$web_port"
    set_agh_env AGH_DNS_PORT "$dns_port"
    close_ports "${web_port}/tcp"
    "$AGH_DIR/AdGuardHome" -s start >/dev/null 2>&1 || svc_enable_now AdGuardHome >/dev/null 2>&1 || svc_restart AdGuardHome >/dev/null 2>&1 || true

    local i
    for i in $(seq 1 10); do
        if port_listening_local_only "$web_port" && port_listening_local_only "$dns_port"; then
            [ "$mode" != quiet ] && green "已将 AdGuardHome Web 面板锁定至 127.0.0.1:${web_port}、DNS 锁定至 127.0.0.1:${dns_port} (仅本机 / SSH 隧道可访问)"
            return 0
        fi
        sleep 1
    done
    if port_exposed_nonlocal "$web_port" || port_exposed_nonlocal "$dns_port"; then
        red "警告: AdGuardHome 重启后仍检测到非回环监听 (Web:${web_port} / DNS:${dns_port}), 请人工检查 $yaml"
        return 1
    fi
    [ "$mode" != quiet ] && green "已更新 $yaml 为仅监听 127.0.0.1 (Web:${web_port} / DNS:${dns_port})"
    return 0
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

    local u pw payload code i flags="" wrote_curlrc=0
    if [ -f "$AGH_DIR/AdGuardHome.yaml" ]; then
        yellow "检测到已有 AdGuardHome 配置, 跳过安装, 直接接入并执行本地安全锁定。"
        local yp yd
        yp=$(awk '/^http:/{f=1;next} /^[^[:space:]]/{f=0} f&&/^[[:space:]]+address:/{gsub(/["'\''[:space:]]/,"",$2); sub(/.*:/,"",$2); print $2; exit}' "$AGH_DIR/AdGuardHome.yaml")
        [ -z "$yp" ] && yp=$(awk '/^bind_port:/{gsub(/["'\''[:space:]]/,"",$2); print $2; exit}' "$AGH_DIR/AdGuardHome.yaml")
        yd=$(awk '/^dns:/{f=1;next} /^[^[:space:]]/{f=0} f&&/^[[:space:]]+port:/{gsub(/["'\''[:space:]]/,"",$2); print $2; exit}' "$AGH_DIR/AdGuardHome.yaml")
        [[ $yp =~ ^[0-9]+$ ]] && { AGH_WEB_PORT=$yp; set_agh_env AGH_WEB_PORT "$yp"; }
        [[ $yd =~ ^[0-9]+$ ]] && { AGH_DNS_PORT=$yd; set_agh_env AGH_DNS_PORT "$yd"; }
        agh_lock_local quiet || true
        if [ ! -f "$(agh_curlrc_path)" ]; then
            if [ "$mode" = auto ]; then
                red "已有 AdGuardHome 但缺少凭据 ($AGH_CURLRC), 请先手动运行菜单 20 输入管理员账号密码"
                return 1
            fi
            read -rp "AdGuardHome 管理员用户名: " u
            [[ $u =~ ^[A-Za-z0-9_.-]{3,32}$ ]] || { red "用户名格式不合法"; return 1; }
            read -rsp "AdGuardHome 管理员密码: " pw; echo
            if [ "${#pw}" -lt 8 ] || [ "${#pw}" -gt 64 ] || [[ $pw == *$'\n'* || $pw == *$'\r'* ]]; then
                red "密码长度须为 8-64 位且不能包含换行符"; return 1
            fi
            local pw_esc rc_tmp
            pw_esc=${pw//\\/\\\\}; pw_esc=${pw_esc//\"/\\\"}
            mkdir -p "$AGH_DIR"
            rc_tmp=$(mktemp "$AGH_DIR/.curlrc.XXXXXX") || return 1
            chmod 600 "$rc_tmp"
            printf 'user = "%s:%s"\n' "$u" "$pw_esc" >"$rc_tmp"
            mv -f "$rc_tmp" "$AGH_CURLRC"
            wrote_curlrc=1
        fi
        for i in 1 2 3 4 5; do
            agh_call GET /status
            [ "$AGH_CODE" = 200 ] && break
            sleep 1
        done
        if [ "$AGH_CODE" != 200 ]; then
            red "无法登录 AdGuardHome API (HTTP $AGH_CODE), 请检查凭据或服务状态"
            if [ "$wrote_curlrc" -eq 1 ] || [ "$AGH_CODE" = 401 ] || [ "$AGH_CODE" = 403 ]; then
                rm -f "$(agh_curlrc_path)"
            fi
            return 1
        fi
    else
        # 自动模式下若 5353 被 avahi/mDNS 占用则自动换同时避开 TCP/UDP 的空闲本地端口; 小内存自动选轻量规则防 OOM
        if port_in_use "$AGH_DNS_PORT" udp || port_in_use "$AGH_DNS_PORT" tcp; then
            if [ "$mode" = auto ]; then
                while :; do
                    pick_port AGH_DNS_PORT udp
                    port_in_use "$AGH_DNS_PORT" tcp || break
                done
                yellow "默认 DNS 端口 5353 已被占用, 自动改用本机端口 ${AGH_DNS_PORT}"
            else
                red "端口 $AGH_DNS_PORT 已被占用 (可能是 avahi/mDNS), 请先处理"; return 1
            fi
        fi
        if port_in_use "$AGH_WEB_PORT" tcp; then red "tcp/$AGH_WEB_PORT 已被占用, 请先处理"; return 1; fi
        if [ "$AGH_WEB_PORT" != "3000" ] && port_in_use 3000 tcp; then
            red "tcp/3000 已被占用 (AdGuardHome 安装向导初始化需临时使用 3000), 请先处理"; return 1
        fi

        # 强制仅监听本机 127.0.0.1 (禁止 HTTP 明文管理面板暴露至公网, 仅允许本机或 SSH 隧道访问)
        local web_bind="127.0.0.1"
        if [ "$mode" = auto ]; then
            u="admin"
            pw=$(rand_alnum 20)
            if [ "$(get_mem_mb)" -le 768 ]; then
                AGH_RULE_MODE=light
                set_agh_env AGH_RULE_MODE light
                yellow "检测到小内存机器 ($(get_mem_mb) MiB), 自动启用轻量去广告模式 (仅 anti-AD, 更省内存)"
            fi
        else
            read -rp "管理员用户名 [admin]: " u; u=${u:-admin}
            [[ $u =~ ^[A-Za-z0-9_.-]{3,32}$ ]] || { red "用户名只能含字母数字 _ . -, 3-32 位"; return 1; }
            read -rsp "管理员密码 (8位以上, 留空自动生成): " pw; echo
            [ -z "$pw" ] && pw=$(rand_alnum 20)
            [[ $pw =~ ^[A-Za-z0-9._@#%+=-]{8,64}$ ]] || { red "密码仅允许字母数字及 ._@#%+=- , 8-64 位"; return 1; }
        fi

        [ -d "$AGH_DIR" ] && flags="-r"
        local inst; inst=$(mktemp) || { red "创建临时文件失败"; return 1; }
        trap 'rm -f "$inst" 2>/dev/null || true; "$AGH_DIR/AdGuardHome" -s stop >/dev/null 2>&1 || true; trap - INT TERM' INT TERM
        agh_fetch_installer "$inst" || { red "下载 AdGuardHome 安装脚本失败"; rm -f "$inst"; trap - INT TERM; return 1; }
        purple "安装 AdGuardHome ..."
        # shellcheck disable=SC2086
        if ! sh "$inst" -v $flags; then
            red "AdGuardHome 安装失败"
            rm -f "$inst"
            "$AGH_DIR/AdGuardHome" -s stop >/dev/null 2>&1 || true
            trap - INT TERM
            return 1
        fi
        rm -f "$inst"

        for i in $(seq 1 60); do
            curl -fsS -m 2 "http://127.0.0.1:3000/control/install/get_addresses" >/dev/null 2>&1 && break
            sleep 0.5 2>/dev/null || sleep 1
        done
        ensure_agh_tmp
        payload=$(jq -nc --arg u "$u" --arg p "$pw" --arg wb "$web_bind" --argjson wp "$AGH_WEB_PORT" --argjson dp "$AGH_DNS_PORT" \
            '{web:{ip:$wb,port:$wp},dns:{ip:"127.0.0.1",port:$dp},username:$u,password:$p}')
        code=$(curl -sS -m 60 -o "$AGH_TMP" -w '%{http_code}' -H 'Content-Type: application/json' \
            --data-binary @- "http://127.0.0.1:3000/control/install/configure" <<<"$payload") || code=000
        trap - INT TERM
        if [ "$code" != 200 ]; then
            red "AdGuardHome 初始化失败 (HTTP $code): $(cat "$AGH_TMP")"
            # 停止未完成初始化的向导进程, 防止公网未授权接管
            "$AGH_DIR/AdGuardHome" -s stop >/dev/null 2>&1 || svc_disable_now AdGuardHome || true
            return 1
        fi

        local rc_tmp pw_esc
        pw_esc=${pw//\\/\\\\}; pw_esc=${pw_esc//\"/\\\"}
        rc_tmp=$(mktemp "$AGH_DIR/.curlrc.XXXXXX") || return 1
        chmod 600 "$rc_tmp"
        printf 'user = "%s:%s"\n' "$u" "$pw_esc" >"$rc_tmp"
        mv -f "$rc_tmp" "$AGH_CURLRC"
        set_agh_env AGH_WEB_PORT "$AGH_WEB_PORT"
        set_agh_env AGH_DNS_PORT "$AGH_DNS_PORT"
        set_agh_env AGH_WEB_BIND "$web_bind"
        for i in $(seq 1 30); do
            agh_call GET /status
            [ "$AGH_CODE" = 200 ] && break
            sleep 1
        done
        [ "$AGH_CODE" = 200 ] || { red "AdGuardHome 初始化后未能就绪, 请检查 AdGuardHome 服务状态"; return 1; }
        local ip_bare_ssh; ip_bare_ssh=$(get_ip); ip_bare_ssh=${ip_bare_ssh#[}; ip_bare_ssh=${ip_bare_ssh%]}
        if [ -t 1 ] && [ "$mode" != auto ]; then
            green "AdGuardHome 已初始化 (Web 与 DNS 均仅监听 127.0.0.1)。管理员: $u  密码: $pw  (凭据保存在 $AGH_CURLRC)"
        else
            green "AdGuardHome 已初始化 (Web 与 DNS 均仅监听 127.0.0.1)。管理员: $u  (凭据已加密权限 600 保存在 $AGH_CURLRC, 可用 sudo cat $AGH_CURLRC 查看)"
        fi
        yellow "访问管理面板 (仅允许 SSH 隧道): ssh -L ${AGH_WEB_PORT}:127.0.0.1:${AGH_WEB_PORT} root@${ip_bare_ssh:-<VPS_IP>}  然后本地打开 http://127.0.0.1:${AGH_WEB_PORT}"
    fi

    agh_lock_local quiet || true
    for i in $(seq 1 20); do dns_probe_agh "$AGH_DNS_PORT" && break; sleep 1; done
    dns_probe_agh "$AGH_DNS_PORT" || { red "AdGuardHome DNS 无响应 (127.0.0.1:$AGH_DNS_PORT)"; return 1; }
    green "AdGuardHome 本地服务正常监听:"
    list_listening "[:.]($AGH_DNS_PORT|$AGH_WEB_PORT)([^0-9]|$)" | sed 's/^/  /'

    agh_tune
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
    [ "${AGH_RULE_MODE:-full}" = full ] && yellow "提示: 标准模式两份规则合计约 34 万条, AdGuardHome 约占 90MB 内存; 小内存机器可用菜单 21 切换为轻量模式。"
}

uninstall_agh() {
    load_state
    if [ -x "$SB_BIN" ] && [ -f "$CONF_DIR/dns.json" ]; then apply_dns system || true; fi
    if [ "$INIT_SYS" = systemd ]; then
        systemctl disable --now sb-dns-watchdog.timer >/dev/null 2>&1 || true
        rm -f /etc/systemd/system/sing-box.service.d/adguard.conf
        systemctl daemon-reload
    else
        cron_del dns-watchdog
    fi
    local uninst_ok=0
    if [ -x "$AGH_DIR/AdGuardHome" ]; then
        if "$AGH_DIR/AdGuardHome" -s stop >/dev/null 2>&1 || true; then
            if "$AGH_DIR/AdGuardHome" -s uninstall >/dev/null 2>&1; then
                rm -rf "$AGH_DIR"
                uninst_ok=1
            fi
        fi
    fi
    if [ "$uninst_ok" -eq 0 ]; then
        local inst; inst=$(mktemp) || { red "创建临时文件失败"; return 1; }
        if agh_fetch_installer "$inst" && sh "$inst" -u -v; then
            uninst_ok=1
        fi
        rm -f "$inst"
    fi
    if [ "$uninst_ok" -eq 1 ]; then
        rm -f "$AGH_CURLRC" "$AGH_ENV" "$WORK_DIR/agh.curlrc"
        green "AdGuardHome 已卸载, sing-box DNS 已切回系统 DNS"
        return 0
    fi
    red "AdGuardHome 卸载未完成, 已保留凭据与配置以便重试"
    return 1
}

# ============================================================================
# Teleproxy (Telegram MTProto Docker 容器部署, Direct-to-DC + Fake-TLS)
# ============================================================================
install_docker_script() {
    local tmp; tmp=$(mktemp) || return 1
    if ! curl -fsSL -m 60 https://get.docker.com -o "$tmp" || [ ! -s "$tmp" ] || ! sh -n "$tmp" 2>/dev/null; then
        rm -f "$tmp"
        return 1
    fi
    sh "$tmp"
    local rc=$?
    rm -f "$tmp"
    return "$rc"
}

ensure_docker() {
    if ! command -v docker >/dev/null 2>&1; then
        purple "未检测到 Docker, 安装中 ..."
        case $PKG_MGR in
            apt)
                pkg_install_raw docker.io || install_docker_script
                command -v docker >/dev/null 2>&1 || pkg_install_raw docker-cli 2>/dev/null || true
                ;;
            apk)     pkg_install_raw docker docker-cli 2>/dev/null || pkg_install_raw docker ;;
            pacman)  pkg_install_raw docker ;;
            zypper)  pkg_install_raw docker ;;
            dnf|yum) pkg_install_raw docker 2>/dev/null || install_docker_script ;;
        esac
        command -v docker >/dev/null 2>&1 || { red "Docker 安装失败"; return 1; }
    fi
    svc_enable_now docker
    local i
    for i in $(seq 1 15); do
        docker info >/dev/null 2>&1 && return 0
        sleep 1
    done
    red "Docker 服务未就绪, 请检查 docker 服务状态"
    return 1
}

# shellcheck disable=SC2120
install_teleproxy() { # install_teleproxy [auto]
    local mode=${1:-interactive}
    if [ -f "$TP_ENV" ] && command -v docker >/dev/null 2>&1 && docker inspect "$TP_NAME" >/dev/null 2>&1; then
        yellow "检测到已部署 Teleproxy (Docker), 跳过安装。(如需升级请选菜单 26)"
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

    USED_PORTS+=" $tp_port "
    if [ "$tp_stats" = "$tp_port" ] || port_in_use "$tp_stats" tcp; then pick_port tp_stats tcp; fi

    purple "拉取 Teleproxy 官方镜像 ($tp_image) ..."
    if ! docker pull "$tp_image"; then
        yellow "从 ghcr.io 拉取失败, 尝试 Docker Hub 备用镜像 rkline0x/teleproxy:latest ..."
        tp_image=rkline0x/teleproxy:latest
        docker pull "$tp_image" || { red "镜像拉取失败, 请检查网络"; return 1; }
    fi

    secret=$(rand_hex16)
    [[ $secret =~ ^[0-9a-f]{32}$ ]] || { red "生成 Teleproxy 32 位十六进制密钥失败"; return 1; }
    ip=$(get_ip)
    ip_bare=${ip#[}; ip_bare=${ip_bare%]}
    ext_ipv4=""
    if [[ $ip_bare =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then ext_ipv4=$ip_bare; fi

    mkdir -p "$TP_DATA_DIR"
    docker rm -f "$TP_NAME" "${TP_NAME}-old" >/dev/null 2>&1 || true

    local args=(
        -d --name "$TP_NAME"
        --restart unless-stopped
        --security-opt no-new-privileges:true
        --cap-drop=ALL --cap-add=NET_BIND_SERVICE
        --pids-limit 128
        --memory 128m
        --log-opt max-size=5m --log-opt max-file=2
        -p "${tp_port}:443"
        -p "127.0.0.1:${tp_stats}:8888"
        -v "${TP_DATA_DIR}:/opt/teleproxy/data"
        -e "PORT=443"
        -e "EXTERNAL_PORT=${tp_port}"
        -e "STATS_PORT=8888"
        -e "DIRECT_MODE=true"
        -e "RANDOM_PADDING=true"
        -e "WORKERS=1"
        -e "SECRET=${secret}"
    )
    [ -n "$ee_domain" ] && args+=(-e "EE_DOMAIN=${ee_domain}")
    [ -n "$ext_ipv4" ]  && args+=(-e "EXTERNAL_IP=${ext_ipv4}")

    purple "启动 Teleproxy 容器 ..."
    docker run "${args[@]}" "$tp_image" >/dev/null || { docker rm -f "$TP_NAME" >/dev/null 2>&1 || true; red "容器启动失败"; return 1; }
    sleep 4
    if [ "$(docker inspect -f '{{.State.Running}}' "$TP_NAME" 2>/dev/null)" != "true" ] \
        || [ "$(docker inspect -f '{{.RestartCount}}' "$TP_NAME" 2>/dev/null || echo 1)" != "0" ]; then
        red "Teleproxy 容器启动异常, 日志如下:"
        docker logs --tail 30 "$TP_NAME" 2>&1
        docker rm -f "$TP_NAME" >/dev/null 2>&1 || true
        return 1
    fi

    (
        umask 077
        cat >"$TP_ENV" <<EOF
TP_IMAGE=$tp_image
TP_PORT=$tp_port
TP_STATS_PORT=$tp_stats
TP_SECRET=$secret
TP_EE_DOMAIN=$ee_domain
TP_EXT_IP=$ext_ipv4
TP_RANDOM_PADDING=true
EOF
        chmod 600 "$TP_ENV"
    )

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

    (
        umask 077
        {
            echo "# Teleproxy (Docker: $tp_image) — 端口: $tp_port  伪装域名: ${ee_domain:-无}"
            echo "$link_out"
            echo ""
            echo "# 本地统计与二维码 (仅限本机访问, 远程可用 SSH 隧道: ssh -L ${tp_stats}:127.0.0.1:${tp_stats} root@${ip_bare})"
            echo "# 统计: http://127.0.0.1:${tp_stats}/stats   二维码: http://127.0.0.1:${tp_stats}/link"
        } >"$TP_URL_FILE"
        chmod 600 "$TP_URL_FILE"
    )

    green "Teleproxy (Docker) 部署完成, 连接链接 (已保存到 $TP_URL_FILE):"
    echo
    cat "$TP_URL_FILE"
    echo

    [ "$mode" = auto ] && return 0
    if ! tp_autoupdate_enabled; then
        if ask_yn "是否开启 Teleproxy 独立每日自动更新 (拉取最新镜像并安全重建)? [Y/n]" y; then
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
    local img="" tp_old_p=""
    if [ -f "$TP_ENV" ]; then
        img=$(env_get "$TP_ENV" TP_IMAGE)
        tp_old_p=$(env_get "$TP_ENV" TP_PORT)
        [ -n "$tp_old_p" ] && close_ports "${tp_old_p}/tcp"
    fi
    if [ "$INIT_SYS" = systemd ]; then
        systemctl disable --now sb-teleproxy-autoupdate.timer >/dev/null 2>&1 || true
        rm -f /etc/systemd/system/sb-teleproxy-autoupdate.service /etc/systemd/system/sb-teleproxy-autoupdate.timer
    else
        cron_del teleproxy-autoupdate
    fi
    if command -v docker >/dev/null 2>&1; then
        if ! docker info >/dev/null 2>&1; then
            red "Docker 服务未运行, 无法移除容器 $TP_NAME (否则 Docker 启动后容器会通过 unless-stopped 自动复活)。请先启动 docker 服务后再卸载。"
            return 1
        fi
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
    if [ ! -x "$SB_BIN" ] && [ ! -d "$AGH_DIR" ] && [ ! -f "$HUB_ENV" ]; then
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

# 自动探测本机 GeoIP 国家/城市并生成不冲突的节点标识名 (如 jp-tokyo-42 / us-la-18), 供汇总中心自动按地区分组
detect_geo_node_name() {
    local ip ip_bare suffix="" json cc="" city="" base=""
    ip=$(get_ip)
    ip_bare=${ip#[}; ip_bare=${ip_bare%]}
    if [[ $ip_bare =~ ^([0-9]+\.){3}([0-9]+)$ ]]; then
        suffix=${BASH_REMATCH[2]}
    else
        suffix=$(get_hostname | tr -dc 'A-Za-z0-9' | tail -c 4)
        [ -n "$suffix" ] || suffix=$(rand_alnum 4)
    fi

    if command -v curl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
        json=$(curl -fsS -m 3 https://ipinfo.io/json 2>/dev/null || true)
        if [ -n "$json" ]; then
            cc=$(jq -r '.country // empty' <<<"$json" 2>/dev/null)
            city=$(jq -r '.city // empty' <<<"$json" 2>/dev/null)
        fi
        if [ -z "$cc" ]; then
            json=$(curl -fsS -m 3 https://ipwho.is/ 2>/dev/null || true)
            if [ -n "$json" ]; then
                cc=$(jq -r '.country_code // empty' <<<"$json" 2>/dev/null)
                city=$(jq -r '.city // empty' <<<"$json" 2>/dev/null)
            fi
        fi
    fi

    cc=$(tr '[:upper:]' '[:lower:]' <<<"$cc" | tr -dc 'a-z')
    city=$(tr '[:upper:]' '[:lower:]' <<<"$city" | tr -dc 'a-z0-9' | cut -c1-14)

    if [ -n "$cc" ] && [ -n "$city" ]; then
        base="${cc}-${city}-${suffix}"
    elif [ -n "$cc" ]; then
        base="${cc}-${suffix}"
    else
        base=$(get_hostname | tr -dc 'A-Za-z0-9._-' | sed 's/^[^A-Za-z0-9]*//' | cut -c1-32)
        [ -n "$base" ] || base="vps-${suffix}"
    fi
    echo "$base"
}

# ============================================================================
# 一键全套部署 (支持交互 / 零交互单机 auto / 零交互汇总主机 hub)
# ============================================================================
quick_deploy_all() { # quick_deploy_all [interactive|auto|hub]
    local deploy_mode=${1:-interactive} is_interactive=0 role_choice=1 join_url="" join_tok="" join_name=""
    AUTO_NEED_REBOOT=0

    if [ "$deploy_mode" = interactive ]; then
        is_interactive=1
        clear
        ui_banner "Q-PLUS  ·  傻瓜式一键全套部署" "零复杂配置 · 回车即完成"
        echo
        echo " 请选择本台 VPS 的部署角色:"
        ui_row1 1 "单机一键全套部署"              "系统升级 + sing-box + BBR + Swap + 补丁 + AGH去广告 + Teleproxy" "accent" 26
        ui_row1 2 "全套部署 + 设为多机汇总中心"   "全套部署 + 自动开启 Hub 汇总中心 (生成一键订阅 & 其他 VPS 加入命令)" "accent" 26
        ui_row1 3 "全套部署 + 自动加入汇总中心"   "全套部署 + 自动按地区命名并推送 YAML 至已有的汇总中心" "" 26
        ui_row1 0 "返回主菜单" "" "muted"
        ui_hr light
        read -rp "$(printf " ${C_CYAN}▸${C_RST} 请选择 [1-3, 回车默认 1]: ")" role_choice || return 0
        role_choice=${role_choice:-1}
        case $role_choice in
            1) ;;
            2) deploy_mode=hub ;;
            3)
                echo
                read -rp "请输入汇总中心地址 (如 http://1.2.3.4:18888): " join_url || return 0
                join_url=${join_url%/}
                [[ $join_url =~ ^https?:// ]] || { red "地址必须以 http:// 或 https:// 开头"; return 1; }
                read -rsp "请输入汇总中心推送密钥 (HUB_PUSH_TOKEN, 隐藏输入): " join_tok || return 0; echo
                [ -n "$join_tok" ] || { red "推送密钥不能为空"; return 1; }
                read -rp "本机节点名 (直接回车将自动按 GeoIP 地区命名, 如 jp-tokyo-42): " join_name || true
                join_hub_auto "$join_url" "$join_tok" "$join_name"
                return $?
                ;;
            *) return 0 ;;
        esac
    fi

    [ "$is_interactive" -eq 1 ] && clear
    local total_steps=8
    [ "$deploy_mode" = hub ] && total_steps=9
    ui_banner "Q-PLUS  ·  一键全套部署 (${deploy_mode})" "全程免交互 · 自动优选 SNI / BBR / Swap"

    local steps=() status=() fail_cnt=0 last_step_ok=0 step_agh_ok=0 step_tp_ok=0
    run_deploy_step() {
        local label=$1; shift
        echo
        skyblue "================ ${label} ================"
        if "$@"; then
            steps+=("$label"); status+=("OK"); last_step_ok=1
        else
            steps+=("$label"); status+=("FAIL"); last_step_ok=0; fail_cnt=$((fail_cnt + 1))
            red "步骤执行失败: $label (继续执行后续步骤)"
        fi
    }
    skip_deploy_step() {
        local label=$1 reason=$2
        steps+=("$label"); status+=("SKIP"); fail_cnt=$((fail_cnt + 1))
        yellow "跳过步骤: $label ($reason)"
    }

    # 小内存机器先建 Swap 再升级系统, 避免 apt/dnf upgrade 阶段 OOM
    if [ "$(get_swap_mb)" -eq 0 ] && [ "$(get_mem_mb)" -le 1024 ]; then
        purple "检测到小内存机器 ($(get_mem_mb) MiB) 且无 Swap, 优先创建 Swap 防升级 OOM ..."
        setup_swap auto || true
    fi
    run_deploy_step "[1/${total_steps}] 立即升级系统软件与安全补丁"         upgrade_now auto
    run_deploy_step "[2/${total_steps}] 安装 sing-box + BBR加速 + 自动Swap"  install_singbox auto
    run_deploy_step "[3/${total_steps}] 开启系统每日自动打补丁与自动重启"    enable_os_autoupdate auto
    run_deploy_step "[4/${total_steps}] 开启每日软件与脚本自动更新"          enable_sw_autoupdate auto
    run_deploy_step "[5/${total_steps}] 安装并调优 AdGuardHome (去广告DNS)"  setup_agh auto
    step_agh_ok=$last_step_ok
    if [ "$step_agh_ok" -eq 1 ]; then
        run_deploy_step "[6/${total_steps}] 订阅并校验去广告规则"            agh_subscribe
    else
        skip_deploy_step "[6/${total_steps}] 订阅并校验去广告规则" "前置 AdGuardHome 安装未成功"
    fi
    run_deploy_step "[7/${total_steps}] 部署 Teleproxy Telegram 代理"        install_teleproxy auto
    step_tp_ok=$last_step_ok
    if [ "$step_tp_ok" -eq 1 ]; then
        run_deploy_step "[8/${total_steps}] 开启 Teleproxy 独立自动更新"     enable_teleproxy_autoupdate auto
    else
        skip_deploy_step "[8/${total_steps}] 开启 Teleproxy 独立自动更新" "前置 Teleproxy 部署未成功"
    fi
    if [ "$deploy_mode" = hub ]; then
        run_deploy_step "[9/${total_steps}] 部署多 VPS 汇总中心 (Hub + >1k★分流)" init_hub auto
    fi

    echo
    ui_banner "一键全套部署结果汇总"
    local idx
    for ((idx = 0; idx < ${#steps[@]}; idx++)); do
        if [ "${status[$idx]}" = "OK" ]; then
            printf "  ${C_GREEN}✓${C_RST} %s\n" "${steps[$idx]}"
        elif [ "${status[$idx]}" = "SKIP" ]; then
            printf "  ${C_YELLOW}-${C_RST} %s (已跳过)\n" "${steps[$idx]}"
        else
            printf "  ${C_RED}✗${C_RST} %s\n" "${steps[$idx]}"
        fi
    done

    if [ "$deploy_mode" = hub ] && [ -f "$HUB_ENV" ]; then
        echo
        hub_show_info
    elif [ -f "$URL_FILE" ]; then
        echo
        green "=== sing-box 节点链接 ($URL_FILE) ==="
        cat "$URL_FILE"
        if [ -s "$SUB_FILE" ]; then
            echo
            green "=== Base64 一键订阅 (复制导入 v2rayN / Shadowrocket / Karing) ==="
            cat "$SUB_FILE"
        fi
    fi
    if [ -f "$(agh_curlrc_path)" ]; then
        local agh_cred ip_bare_ssh
        agh_cred=$(sed -n 's/^user = "\(.*\)"/\1/p' "$(agh_curlrc_path)" 2>/dev/null)
        ip_bare_ssh=$(get_ip); ip_bare_ssh=${ip_bare_ssh#[}; ip_bare_ssh=${ip_bare_ssh%]}
        echo
        green "=== AdGuardHome 管理面板 (仅本机 127.0.0.1:${AGH_WEB_PORT}, 禁止公网暴露) ==="
        echo "  SSH 隧道: ssh -L ${AGH_WEB_PORT}:127.0.0.1:${AGH_WEB_PORT} root@${ip_bare_ssh:-<VPS_IP>}  然后打开 http://127.0.0.1:${AGH_WEB_PORT}"
        if [ -t 1 ] && [ "$is_interactive" -eq 1 ]; then
            [ -n "$agh_cred" ] && echo "  账号密码: $agh_cred  (保存在 $(agh_curlrc_path))"
        else
            echo "  账号密码: 已加密权限 600 保存在 $(agh_curlrc_path) (执行 sudo cat $(agh_curlrc_path) 查看)"
        fi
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
        yellow "提示: 本次系统升级包含内核或核心组件更新, 请先保存上方链接与密码, 随后执行 reboot 使新内核生效。"
        if [ "$is_interactive" -eq 1 ] && [ -t 0 ]; then
            if ask_yn "是否现在重启服务器 (reboot) 使新内核生效? [y/N]" n; then
                reboot
            fi
        fi
    fi
    [ "$fail_cnt" -eq 0 ]
}

# ============================================================================
# 多 VPS 节点 YAML 自动同步与统一汇总中心 (Hub & Spoke)
# 规则源 (GitHub >= 1k Stars):
#   * 默认 meta-mrs    : MetaCubeX/meta-rules-dat (5.8k+★) 官方 .mrs 二进制规则集
#   * 可选 loyalsoldier: Loyalsoldier/clash-rules (29.6k+★) + blackmatrix7/ios_rule_script (28.8k+★)
# ============================================================================
ensure_hub_script() {
    mkdir -p "$LIB_DIR"
    local tmp_hub
    tmp_hub=$(mktemp "$LIB_DIR/.q-plus-hub.XXXXXX") || return 1
    cat >"$tmp_hub" <<'HUB_PY_EOF'
#!/usr/bin/env python3
"""
Q-PLUS Multi-VPS YAML Hub (Zero external dependencies, Python 3 stdlib only)
- Subcommand `merge`: collect all node YAMLs -> deduplicate -> build unified Mihomo/Clash Meta YAML
  with high-star (>1k stars) GitHub routing rule-providers & smart regional proxy groups.
- Subcommand `serve`: lightweight token-authenticated HTTP push receiver + Mihomo subscription server.
"""
from contextlib import contextmanager
import base64
import datetime
try:
    import fcntl
except ImportError:
    fcntl = None
import hashlib
import hmac
import html
import http.server
import json
import os
import re
import signal
import socket
import socketserver
import ssl
import sys
import tempfile
import threading
import time
from pathlib import Path
from urllib.parse import parse_qs, quote, urlparse

HUB_DIR = Path(os.environ.get("HUB_DIR", "/etc/q-plus-hub"))
HUB_ENV = HUB_DIR / "hub.env"
NODE_TOKENS_ENV = HUB_DIR / "node-tokens.env"
MERGE_LOCK_FILE = HUB_DIR / ".merge.lock"
NODES_DIR = HUB_DIR / "nodes"
MERGED_YAML = HUB_DIR / "merged.yaml"
MERGED_B64 = HUB_DIR / "merged.b64"
LOCAL_CLASH_FILE = Path(os.environ.get("CLASH_FILE", "/etc/sing-box/clash-meta.yaml"))
HUB_LOG = Path(os.environ.get("HUB_LOG", "/var/log/q-plus-hub.log"))

MAX_BODY_BYTES = 256 * 1024
MAX_LOG_BYTES = 512 * 1024
MAX_REQ_SECONDS = 15.0
AUTH_FAIL_WINDOW = 300.0
AUTH_FAIL_MAX = 10
AUTH_BAN_SECONDS = 600.0
AUTH_MAX_TRACKED_IPS = 4096
LOOPBACK_PEERS = ("127.0.0.1", "::1", "::ffff:127.0.0.1")
NODE_NAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,47}$")
PROXY_TYPE_RE = re.compile(r"^[A-Za-z0-9_-]{1,32}$")
YAML_DISALLOWED_RE = re.compile(r"[\x00-\x08\x0b-\x1f\x7f]")
MERGE_LOCK = threading.Lock()
LOG_LOCK = threading.Lock()
AUTH_FAIL_LOCK = threading.Lock()
AUTH_FAIL_MAP = {}  # ip -> {"fails": [mono_ts, ...], "ban_until": float}
CONN_SEM = threading.BoundedSemaphore(32)
SUB_TOKEN_LOG_RE = re.compile(r"(/(?:sub|import)/)[^/\s?]+")
HOST_HEADER_RE = re.compile(r"^[A-Za-z0-9.\[\]:-]+$")
CLASH_UA_RE = re.compile(r"clash|mihomo|flclash|verge|stash|meta", re.I)
V2RAY_UA_RE = re.compile(r"v2rayng|v2rayn|v2ray|shadowrocket|nekobox|nekoray|v2box|foxray|streisand|karing|hiddify|happ|dalvik|okhttp", re.I)
V2RAYNG_SUPPORTED_SCHEMES = ("vless://", "hysteria2://", "hy2://", "trojan://", "ss://", "vmess://", "wireguard://")
RESERVED_NAMES = {
    "DIRECT", "REJECT", "PASS",
    "🚀 节点选择", "♻️ 自动选择", "🔯 故障转移", "⚖️ 负载均衡", "🤖 AI 服务", "📺 海外流媒体",
    "📲 电报消息", "🌐 谷歌与GitHub", "🪟 微软服务", "🍎 苹果服务", "🎯 全球直连",
    "🛑 广告拦截", "🐟 漏网之鱼",
    "🇭🇰 香港节点", "🇯🇵 日本节点", "🇸🇬 狮城节点", "🇺🇸 美国节点", "🇹🇼 台湾节点", "🇪🇺 欧洲节点",
}
LOCAL_SYNC_ENV = Path(os.environ.get("SYNC_ENV", "/etc/sing-box/sync.env"))

REGION_DEFS = [
    ("🇭🇰 香港节点", re.compile(r"(^|[^a-z])(hk|hkg)([^a-z]|$)|hong\s*kong|香港", re.I)),
    ("🇯🇵 日本节点", re.compile(r"(^|[^a-z])(jp|jpn)([^a-z]|$)|japan|tokyo|osaka|日本|东京|大阪", re.I)),
    ("🇸🇬 狮城节点", re.compile(r"(^|[^a-z])(sg|sgp)([^a-z]|$)|singapore|新加坡|狮城", re.I)),
    ("🇺🇸 美国节点", re.compile(r"(^|[^a-z])(us|usa)([^a-z]|$)|united\s*states|los\s*angeles|san\s*jose|seattle|new\s*york|美国|洛杉矶|硅谷", re.I)),
    ("🇹🇼 台湾节点", re.compile(r"(^|[^a-z])(tw|twn)([^a-z]|$)|taiwan|taipei|台湾|台北", re.I)),
    ("🇪🇺 欧洲节点", re.compile(r"(^|[^a-z])(de|uk|gb|fr|nl|eu)([^a-z]|$)|germany|london|frankfurt|france|netherlands|europe|德国|英国|法国|荷兰|欧洲", re.I)),
]


def sanitize_str(s: str, max_len: int = 64) -> str:
    return re.sub(r"[\x00-\x1f\x7f]", "", str(s or ""))[:max_len]


def _prune_auth_map(now: float) -> None:
    if len(AUTH_FAIL_MAP) < AUTH_MAX_TRACKED_IPS:
        return
    expired = [
        ip for ip, rec in AUTH_FAIL_MAP.items()
        if rec["ban_until"] <= now and (not rec["fails"] or (now - rec["fails"][-1]) > AUTH_FAIL_WINDOW)
    ]
    for ip in expired:
        AUTH_FAIL_MAP.pop(ip, None)
    if len(AUTH_FAIL_MAP) >= AUTH_MAX_TRACKED_IPS:
        # Evict oldest unbanned entries first to keep memory strictly bounded
        oldest = sorted(AUTH_FAIL_MAP.items(), key=lambda kv: (kv[1]["ban_until"] > now, kv[1]["fails"][-1] if kv[1]["fails"] else 0.0))
        for ip, _ in oldest[: max(1, len(AUTH_FAIL_MAP) // 4)]:
            AUTH_FAIL_MAP.pop(ip, None)


def check_auth_ban(ip: str) -> int:
    now = time.monotonic()
    with AUTH_FAIL_LOCK:
        rec = AUTH_FAIL_MAP.get(ip)
        if not rec:
            return 0
        if rec["ban_until"] > now:
            return max(1, int(rec["ban_until"] - now) + 1)
        if rec["ban_until"] > 0 and rec["ban_until"] <= now:
            rec["ban_until"] = 0.0
        return 0


def record_auth_fail(ip: str) -> bool:
    now = time.monotonic()
    cutoff = now - AUTH_FAIL_WINDOW
    with AUTH_FAIL_LOCK:
        _prune_auth_map(now)
        rec = AUTH_FAIL_MAP.get(ip)
        if rec is None:
            rec = {"fails": [], "ban_until": 0.0}
            AUTH_FAIL_MAP[ip] = rec
        fails = [t for t in rec["fails"] if t >= cutoff]
        fails.append(now)
        rec["fails"] = fails
        if len(fails) >= AUTH_FAIL_MAX:
            rec["ban_until"] = now + AUTH_BAN_SECONDS
            rec["fails"] = []
            return True
        return False


def clear_auth_fail(ip: str) -> None:
    with AUTH_FAIL_LOCK:
        AUTH_FAIL_MAP.pop(ip, None)


def log_msg(msg: str) -> None:
    safe_msg = SUB_TOKEN_LOG_RE.sub(r"\1***", sanitize_str(msg, 512))
    ts = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    line = f"[{ts}] {safe_msg}"
    with LOG_LOCK:
        print(line, flush=True)
        try:
            if HUB_LOG.is_file() and HUB_LOG.stat().st_size > MAX_LOG_BYTES:
                tail_bytes = HUB_LOG.read_bytes()[-131072:]
                fd, tmp = tempfile.mkstemp(dir=str(HUB_LOG.parent), prefix=".hublog-", suffix=".tmp")
                with os.fdopen(fd, "wb") as tfh:
                    tfh.write(tail_bytes)
                os.chmod(tmp, 0o600)
                os.replace(tmp, HUB_LOG)
            fd = os.open(str(HUB_LOG), os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
            with os.fdopen(fd, "a", encoding="utf-8") as fh:
                fh.write(line + "\n")
        except OSError:
            pass


def load_env(path: Path) -> dict:
    cfg = {
        "HUB_BIND": "0.0.0.0",
        "HUB_PORT": "18888",
        "HUB_PUSH_TOKEN": "",
        "HUB_SUB_TOKEN": "",
        "HUB_RULE_PROFILE": "meta-mrs",
        "HUB_RULE_CDN": "",
        "HUB_INCLUDE_LOCAL": "1",
        "HUB_SUB_NAME": "Q-PLUS.yaml",
        "HUB_SUB_INTERVAL": "1",
        "HUB_TLS_CERT": "",
        "HUB_TLS_KEY": "",
    }
    if not path.is_file():
        return cfg
    for raw in path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        k = k.strip()
        v = v.strip().strip('"').strip("'")
        cfg[k] = v
    return cfg


def yaml_quote(s: str) -> str:
    return json.dumps(s, ensure_ascii=False)


def _extract_field_from_block(block_lines: list, key: str) -> str:
    pat_block = re.compile(rf"^\s*(?:-\s+)?{re.escape(key)}\s*:\s*(.+?)\s*$")
    pat_inline = re.compile(rf"\b{re.escape(key)}\s*:\s*(\"[^\"]*\"|'[^']*'|[^,\}}]+)")
    for ln in block_lines:
        s = ln.strip()
        if not s or s.startswith("#"):
            continue
        if s.startswith("- {") or s.startswith("{"):
            m = pat_inline.search(s)
            if m:
                return m.group(1).strip().strip('"').strip("'")
        m = pat_block.match(ln)
        if m:
            val = m.group(1).strip()
            if val and val[0] not in ('"', "'") and " #" in val:
                val = val.split(" #", 1)[0].strip()
            return val.strip('"').strip("'")
    return ""


def _replace_name_in_block(block_lines: list, new_name: str) -> list:
    out = []
    replaced = False
    for ln in block_lines:
        if not replaced:
            s = ln.strip()
            if s.startswith("- {") or s.startswith("{"):
                ln2, n = re.subn(
                    r'(\bname\s*:\s*)("[^"]*"|\'[^\']*\'|[^,}]+)',
                    lambda m: m.group(1) + yaml_quote(new_name),
                    ln,
                    count=1,
                )
                if n:
                    out.append(ln2)
                    replaced = True
                    continue
            m = re.match(r"^(\s*(?:-\s+)?name\s*:\s*).+$", ln)
            if m:
                out.append(f"{m.group(1)}{yaml_quote(new_name)}")
                replaced = True
                continue
        out.append(ln)
    return out


@contextmanager
def acquire_merge_lock():
    """Cross-thread AND cross-process exclusive lock for NODES_DIR / merged.yaml."""
    HUB_DIR.mkdir(parents=True, exist_ok=True)
    with MERGE_LOCK:
        lf = None
        try:
            if fcntl is not None:
                fd = os.open(str(MERGE_LOCK_FILE), os.O_CREAT | os.O_RDWR, 0o600)
                lf = os.fdopen(fd, "r+")
                fcntl.flock(lf.fileno(), fcntl.LOCK_EX)
            yield
        finally:
            if lf is not None:
                try:
                    fcntl.flock(lf.fileno(), fcntl.LOCK_UN)
                except OSError:
                    pass
                try:
                    lf.close()
                except OSError:
                    pass


def validate_proxy_block(block: list, name: str, ptype: str, server: str, port: str) -> bool:
    """Reject malformed or potentially YAML-breaking proxy blocks before merging."""
    if not name or not ptype or not server or not port:
        return False
    if not PROXY_TYPE_RE.match(ptype):
        return False
    if any(ch.isspace() or ch in ("'", '"', "#", "\r", "\n") for ch in server):
        return False
    try:
        port_i = int(port)
    except ValueError:
        return False
    if port_i < 1 or port_i > 65535:
        return False

    brace_depth = 0
    bracket_depth = 0
    for ln in block:
        if YAML_DISALLOWED_RE.search(ln):
            return False
        stripped = ln.strip()
        if stripped in ("---", "..."):
            return False
        if "\t" in ln[: len(ln) - len(ln.lstrip(" \t"))]:
            return False
        in_sq = False
        in_dq = False
        escaped = False
        i = 0
        n = len(ln)
        while i < n:
            ch = ln[i]
            if in_dq:
                if escaped:
                    escaped = False
                elif ch == "\\":
                    escaped = True
                elif ch == '"':
                    in_dq = False
            elif in_sq:
                if ch == "'":
                    if i + 1 < n and ln[i + 1] == "'":
                        i += 1
                    else:
                        in_sq = False
            else:
                if ch == "#":
                    if i == 0 or ln[i - 1].isspace():
                        break
                elif ch == '"':
                    in_dq = True
                elif ch == "'":
                    in_sq = True
                elif ch == "{":
                    brace_depth += 1
                elif ch == "}":
                    brace_depth -= 1
                    if brace_depth < 0:
                        return False
                elif ch == "[":
                    bracket_depth += 1
                elif ch == "]":
                    bracket_depth -= 1
                    if bracket_depth < 0:
                        return False
                elif ch in ("&", "*") and (i == 0 or ln[i - 1].isspace()):
                    return False
                elif ch == "!" and i + 1 < n and ln[i + 1] in ("!", "<") and (i == 0 or ln[i - 1].isspace()):
                    return False
            i += 1
        if in_sq or in_dq:
            return False
    return brace_depth == 0 and bracket_depth == 0


def extract_proxies(yaml_text: str, strict: bool = False) -> list:
    """Parse `proxies:` list from a Clash/Mihomo YAML without external libraries.
    Returns list of (name, normalized_lines). When strict=True, raises ValueError on invalid blocks.
    """
    lines = yaml_text.replace("\r\n", "\n").replace("\r", "\n").split("\n")
    in_proxies = False
    item_indent = None
    raw_items = []
    cur = []

    for ln in lines:
        stripped = ln.strip()
        if not in_proxies:
            if re.match(r"^proxies\s*:\s*(#.*)?$", ln):
                in_proxies = True
            continue

        if not stripped or stripped.startswith("#"):
            continue

        indent = len(ln) - len(ln.lstrip(" "))
        # New top-level key ends `proxies:` section
        if indent == 0 and not stripped.startswith("-"):
            break

        if stripped.startswith("- ") or stripped == "-":
            if item_indent is None:
                item_indent = indent
            if indent == item_indent:
                if cur:
                    raw_items.append(cur)
                cur = [ln]
                continue

        if cur:
            cur.append(ln)

    if cur:
        raw_items.append(cur)

    result = []
    for block in raw_items:
        base_indent = len(block[0]) - len(block[0].lstrip(" "))
        norm = []
        for idx, b_ln in enumerate(block):
            if idx == 0:
                norm.append("  " + b_ln[base_indent:].rstrip())
            else:
                cur_ind = len(b_ln) - len(b_ln.lstrip(" "))
                rel = max(2, cur_ind - base_indent)
                norm.append("  " + (" " * rel) + b_ln.lstrip(" ").rstrip())

        name = _extract_field_from_block(norm, "name")
        ptype = _extract_field_from_block(norm, "type")
        server = _extract_field_from_block(norm, "server")
        port = _extract_field_from_block(norm, "port")
        if validate_proxy_block(norm, name, ptype, server, port):
            result.append((name, norm))
        elif strict:
            raise ValueError(f"invalid or unsafe proxy block: {name or 'unnamed'}")
    return result


def rule_url(raw_url: str, cdn: str) -> str:
    cdn = (cdn or "").strip().rstrip("/")
    if not cdn:
        return raw_url
    if cdn.startswith("http://") or cdn.startswith("https://"):
        if "raw.githubusercontent.com" in cdn:
            return raw_url
        return f"{cdn}/{raw_url}"
    return raw_url


def build_rule_providers_and_rules(profile: str, cdn: str) -> str:
    """Generate rule-providers and rules from >=1k star GitHub repositories."""
    if profile == "loyalsoldier":
        # Loyalsoldier/clash-rules (29.6k+ stars) + blackmatrix7/ios_rule_script (28.8k+ stars)
        ls = "https://raw.githubusercontent.com/Loyalsoldier/clash-rules/release"
        bm = "https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/master/rule/Clash"
        providers = [
            ("reject", "domain", "yaml", f"{ls}/reject.txt"),
            ("private", "domain", "yaml", f"{ls}/private.txt"),
            ("openai", "classical", "yaml", f"{bm}/OpenAI/OpenAI.yaml"),
            ("claude", "classical", "yaml", f"{bm}/Claude/Claude.yaml"),
            ("gemini", "classical", "yaml", f"{bm}/Gemini/Gemini.yaml"),
            ("youtube", "classical", "yaml", f"{bm}/YouTube/YouTube.yaml"),
            ("netflix", "classical", "yaml", f"{bm}/Netflix/Netflix.yaml"),
            ("disney", "classical", "yaml", f"{bm}/Disney/Disney.yaml"),
            ("tiktok", "classical", "yaml", f"{bm}/TikTok/TikTok.yaml"),
            ("telegramcidr", "ipcidr", "yaml", f"{ls}/telegramcidr.txt"),
            ("github", "classical", "yaml", f"{bm}/GitHub/GitHub.yaml"),
            ("google", "domain", "yaml", f"{ls}/google.txt"),
            ("microsoft", "classical", "yaml", f"{bm}/Microsoft/Microsoft.yaml"),
            ("icloud", "domain", "yaml", f"{ls}/icloud.txt"),
            ("apple", "domain", "yaml", f"{ls}/apple.txt"),
            ("direct", "domain", "yaml", f"{ls}/direct.txt"),
            ("cncidr", "ipcidr", "yaml", f"{ls}/cncidr.txt"),
            ("lancidr", "ipcidr", "yaml", f"{ls}/lancidr.txt"),
            ("proxy", "domain", "yaml", f"{ls}/proxy.txt"),
        ]
        lines = [
            "# 分流规则源: Loyalsoldier/clash-rules (29.6k+★) + blackmatrix7/ios_rule_script (28.8k+★)",
            "rule-providers:",
        ]
        for pname, behav, fmt, url in providers:
            ext = "yaml"
            lines.extend([
                f"  {pname}:",
                "    type: http",
                f"    behavior: {behav}",
                f"    format: {fmt}",
                f"    url: {yaml_quote(rule_url(url, cdn))}",
                f"    path: ./ruleset/{pname}.{ext}",
                "    interval: 86400",
            ])
        lines.extend([
            "",
            "rules:",
            "  - RULE-SET,reject,🛑 广告拦截",
            "  - RULE-SET,private,🎯 全球直连",
            "  - RULE-SET,lancidr,🎯 全球直连,no-resolve",
            "  - RULE-SET,openai,🤖 AI 服务",
            "  - RULE-SET,claude,🤖 AI 服务",
            "  - RULE-SET,gemini,🤖 AI 服务",
            "  - RULE-SET,youtube,📺 海外流媒体",
            "  - RULE-SET,netflix,📺 海外流媒体",
            "  - RULE-SET,disney,📺 海外流媒体",
            "  - RULE-SET,tiktok,📺 海外流媒体",
            "  - RULE-SET,telegramcidr,📲 电报消息,no-resolve",
            "  - RULE-SET,github,🌐 谷歌与GitHub",
            "  - RULE-SET,google,🌐 谷歌与GitHub",
            "  - RULE-SET,microsoft,🪟 微软服务",
            "  - RULE-SET,icloud,🍎 苹果服务",
            "  - RULE-SET,apple,🍎 苹果服务",
            "  - RULE-SET,direct,🎯 全球直连",
            "  - RULE-SET,cncidr,🎯 全球直连,no-resolve",
            "  - RULE-SET,proxy,🚀 节点选择",
            "  - GEOIP,LAN,🎯 全球直连,no-resolve",
            "  - GEOIP,CN,🎯 全球直连,no-resolve",
            "  - MATCH,🐟 漏网之鱼",
        ])
        return "\n".join(lines) + "\n"

    # Default: MetaCubeX/meta-rules-dat (5.8k+ stars) official high-performance .mrs binary rule-sets
    base = "https://raw.githubusercontent.com/MetaCubeX/meta-rules-dat/meta/geo"
    providers = [
        ("ads_domain", "domain", f"{base}/geosite/category-ads-all.mrs"),
        ("private_domain", "domain", f"{base}/geosite/private.mrs"),
        ("private_ip", "ipcidr", f"{base}/geoip/private.mrs"),
        ("ai_domain", "domain", f"{base}/geosite/category-ai-!cn.mrs"),
        ("youtube_domain", "domain", f"{base}/geosite/youtube.mrs"),
        ("netflix_domain", "domain", f"{base}/geosite/netflix.mrs"),
        ("disney_domain", "domain", f"{base}/geosite/disney.mrs"),
        ("tiktok_domain", "domain", f"{base}/geosite/tiktok.mrs"),
        ("telegram_domain", "domain", f"{base}/geosite/telegram.mrs"),
        ("telegram_ip", "ipcidr", f"{base}/geoip/telegram.mrs"),
        ("github_domain", "domain", f"{base}/geosite/github.mrs"),
        ("google_domain", "domain", f"{base}/geosite/google.mrs"),
        ("google_ip", "ipcidr", f"{base}/geoip/google.mrs"),
        ("microsoft_domain", "domain", f"{base}/geosite/microsoft.mrs"),
        ("apple_cn_domain", "domain", f"{base}/geosite/apple-cn.mrs"),
        ("apple_domain", "domain", f"{base}/geosite/apple.mrs"),
        ("cn_domain", "domain", f"{base}/geosite/cn.mrs"),
        ("cn_ip", "ipcidr", f"{base}/geoip/cn.mrs"),
        ("proxy_domain", "domain", f"{base}/geosite/geolocation-!cn.mrs"),
    ]
    lines = [
        "# 分流规则源: MetaCubeX/meta-rules-dat (5.8k+★) 官方 .mrs 高性能二进制规则集",
        "rule-providers:",
    ]
    for pname, behav, url in providers:
        lines.extend([
            f"  {pname}:",
            "    type: http",
            f"    behavior: {behav}",
            "    format: mrs",
            f"    url: {yaml_quote(rule_url(url, cdn))}",
            f"    path: ./ruleset/{pname}.mrs",
            "    interval: 86400",
        ])
    lines.extend([
        "",
        "rules:",
        "  - RULE-SET,ads_domain,🛑 广告拦截",
        "  - RULE-SET,private_domain,🎯 全球直连",
        "  - RULE-SET,private_ip,🎯 全球直连,no-resolve",
        "  - RULE-SET,ai_domain,🤖 AI 服务",
        "  - RULE-SET,youtube_domain,📺 海外流媒体",
        "  - RULE-SET,netflix_domain,📺 海外流媒体",
        "  - RULE-SET,disney_domain,📺 海外流媒体",
        "  - RULE-SET,tiktok_domain,📺 海外流媒体",
        "  - RULE-SET,telegram_domain,📲 电报消息",
        "  - RULE-SET,telegram_ip,📲 电报消息,no-resolve",
        "  - RULE-SET,github_domain,🌐 谷歌与GitHub",
        "  - RULE-SET,google_domain,🌐 谷歌与GitHub",
        "  - RULE-SET,google_ip,🌐 谷歌与GitHub,no-resolve",
        "  - RULE-SET,microsoft_domain,🪟 微软服务",
        "  - RULE-SET,apple_cn_domain,🎯 全球直连",
        "  - RULE-SET,apple_domain,🍎 苹果服务",
        "  - RULE-SET,cn_domain,🎯 全球直连",
        "  - RULE-SET,cn_ip,🎯 全球直连,no-resolve",
        "  - RULE-SET,proxy_domain,🚀 节点选择",
        "  - MATCH,🐟 漏网之鱼",
    ])
    return "\n".join(lines) + "\n"


def _extract_alpn(block_lines: list, default: str = "") -> str:
    in_alpn = False
    alpn_indent = 0
    vals = []
    for ln in block_lines:
        s = ln.strip()
        if not s or s.startswith("#"):
            continue
        m_inline = re.match(r"^\s*alpn\s*:\s*\[([^\]]*)\]", ln)
        if m_inline:
            items = [x.strip().strip('"').strip("'") for x in m_inline.group(1).split(",") if x.strip()]
            return ",".join(items) if items else default
        m_start = re.match(r"^(\s*)alpn\s*:\s*$", ln)
        if m_start:
            in_alpn = True
            alpn_indent = len(m_start.group(1))
            continue
        if in_alpn:
            ind = len(ln) - len(ln.lstrip(" "))
            if ind > alpn_indent and s.startswith("- "):
                v = s[2:].strip().strip('"').strip("'")
                if v:
                    vals.append(v)
            else:
                in_alpn = False
    return ",".join(vals) if vals else default


def _fmt_host(server: str) -> str:
    s = server.strip().strip("[]")
    return f"[{s}]" if ":" in s else s


def proxy_block_to_uri(name: str, block: list) -> str:
    """Convert a Mihomo/Clash proxy block into a standard share URI compatible with v2rayNG / v2rayN / Shadowrocket."""
    ptype = _extract_field_from_block(block, "type").lower()
    server = _extract_field_from_block(block, "server")
    port = _extract_field_from_block(block, "port")
    if not ptype or not server or not port:
        return ""
    host = _fmt_host(server)
    frag = quote(name, safe="-_.~")

    if ptype == "vless":
        uuid = _extract_field_from_block(block, "uuid")
        if not uuid:
            return ""
        flow = _extract_field_from_block(block, "flow")
        net = _extract_field_from_block(block, "network") or "tcp"
        sni = _extract_field_from_block(block, "servername") or _extract_field_from_block(block, "sni")
        fp = _extract_field_from_block(block, "client-fingerprint") or "chrome"
        pbk = _extract_field_from_block(block, "public-key")
        sid = _extract_field_from_block(block, "short-id")
        tls_on = _extract_field_from_block(block, "tls").lower() in ("true", "1", "yes")
        params = ["encryption=none"]
        if flow:
            params.append(f"flow={quote(flow, safe='')}")
        if pbk:
            params.append("security=reality")
            if sni:
                params.append(f"sni={quote(sni, safe='')}")
            params.append(f"fp={quote(fp, safe='')}")
            params.append(f"pbk={quote(pbk, safe='')}")
            if sid:
                params.append(f"sid={quote(sid, safe='')}")
        elif tls_on:
            params.append("security=tls")
            if sni:
                params.append(f"sni={quote(sni, safe='')}")
            if fp:
                params.append(f"fp={quote(fp, safe='')}")
        else:
            params.append("security=none")
        params.append(f"type={quote(net, safe='')}")
        if net == "tcp":
            params.append("headerType=none")
        return f"vless://{quote(uuid, safe='-')}@{host}:{port}?{'&'.join(params)}#{frag}"

    if ptype == "hysteria2":
        pwd = _extract_field_from_block(block, "password")
        if not pwd:
            return ""
        sni = _extract_field_from_block(block, "sni") or "www.bing.com"
        fp = _extract_field_from_block(block, "fingerprint")
        alpn = _extract_alpn(block, "h3")
        skip = _extract_field_from_block(block, "skip-cert-verify").lower() in ("true", "1", "yes")
        obfs = _extract_field_from_block(block, "obfs")
        obfs_pwd = _extract_field_from_block(block, "obfs-password")
        params = [f"sni={quote(sni, safe='')}"]
        if skip or fp:
            params.append("insecure=1")
        if fp:
            params.append(f"pinSHA256={quote(fp, safe='')}")
        if alpn:
            params.append(f"alpn={quote(alpn, safe=',')}")
        if obfs:
            params.append(f"obfs={quote(obfs, safe='')}")
            if obfs_pwd:
                params.append(f"obfs-password={quote(obfs_pwd, safe='')}")
        return f"hysteria2://{quote(pwd, safe='')}@{host}:{port}/?{'&'.join(params)}#{frag}"

    if ptype == "tuic":
        uuid = _extract_field_from_block(block, "uuid")
        pwd = _extract_field_from_block(block, "password")
        if not uuid or not pwd:
            return ""
        sni = _extract_field_from_block(block, "sni") or "www.bing.com"
        cc = _extract_field_from_block(block, "congestion-controller") or "bbr"
        urm = _extract_field_from_block(block, "udp-relay-mode") or "native"
        alpn = _extract_alpn(block, "h3")
        skip = _extract_field_from_block(block, "skip-cert-verify").lower() in ("true", "1", "yes")
        params = [
            f"sni={quote(sni, safe='')}",
            f"congestion_control={quote(cc, safe='')}",
            f"udp_relay_mode={quote(urm, safe='')}",
        ]
        if alpn:
            params.append(f"alpn={quote(alpn, safe=',')}")
        if skip:
            params.append("allow_insecure=1")
        return f"tuic://{quote(uuid, safe='-')}:{quote(pwd, safe='')}@{host}:{port}?{'&'.join(params)}#{frag}"

    if ptype == "trojan":
        pwd = _extract_field_from_block(block, "password")
        if not pwd:
            return ""
        sni = _extract_field_from_block(block, "sni") or _extract_field_from_block(block, "servername")
        params = ["security=tls", "type=tcp"]
        if sni:
            params.append(f"sni={quote(sni, safe='')}")
        return f"trojan://{quote(pwd, safe='')}@{host}:{port}?{'&'.join(params)}#{frag}"

    if ptype == "ss":
        cipher = _extract_field_from_block(block, "cipher")
        pwd = _extract_field_from_block(block, "password")
        if not cipher or not pwd:
            return ""
        userinfo = base64.urlsafe_b64encode(f"{cipher}:{pwd}".encode("utf-8")).decode("ascii").rstrip("=")
        return f"ss://{userinfo}@{host}:{port}#{frag}"

    return ""


def _emit_group(name: str, gtype: str, members: list, extra: list = None) -> list:
    out = [f"  - name: {yaml_quote(name)}", f"    type: {gtype}"]
    if extra:
        out.extend(extra)
    out.append("    proxies:")
    for m in members:
        out.append(f"      - {yaml_quote(m)}")
    return out


def merge_all(cfg: dict, _locked: bool = False) -> dict:
    if not _locked:
        with acquire_merge_lock():
            return merge_all(cfg, _locked=True)
    NODES_DIR.mkdir(parents=True, exist_ok=True)
    sources = []
    local_stem = None
    include_local = cfg.get("HUB_INCLUDE_LOCAL", "1") == "1" and LOCAL_CLASH_FILE.is_file()
    if include_local:
        local_stem = os.uname().nodename if hasattr(os, "uname") else "local"
        if LOCAL_SYNC_ENV.is_file():
            sync_cfg = load_env(LOCAL_SYNC_ENV)
            if sync_cfg.get("NODE_NAME"):
                local_stem = sync_cfg["NODE_NAME"]

    # 本机收录开启时, 始终优先采用本机最新 clash-meta.yaml, 避免 nodes/<local_stem>.yaml 旧副本覆盖最新 SNI/凭据
    node_files = sorted(NODES_DIR.glob("*.yaml"))
    if include_local:
        sources.append((local_stem, LOCAL_CLASH_FILE))
    for nf in node_files:
        if include_local and nf.stem == local_stem:
            continue
        sources.append((nf.stem, nf))

    all_proxies = []
    seen_names = set()
    node_summary = []

    for stem, path in sources:
        try:
            text = path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        items = extract_proxies(text)
        added = 0
        for pname, block in items:
            clean_name = sanitize_str(pname, 64).strip()
            if not clean_name:
                continue
            final_name = clean_name
            if final_name in seen_names or final_name in RESERVED_NAMES:
                final_name = f"{stem}-{clean_name}"
                suffix = 2
                while final_name in seen_names or final_name in RESERVED_NAMES:
                    final_name = f"{stem}-{clean_name}-{suffix}"
                    suffix += 1
            block = _replace_name_in_block(block, final_name)
            seen_names.add(final_name)
            all_proxies.append((final_name, block))
            added += 1
        node_summary.append({"node": stem, "proxies": added, "file": str(path)})

    proxy_names = [p[0] for p in all_proxies]
    now_bj = (datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(hours=8)).strftime("%Y-%m-%d %H:%M:%S UTC+8")
    profile = cfg.get("HUB_RULE_PROFILE", "meta-mrs")
    cdn = cfg.get("HUB_RULE_CDN", "")

    region_groups = []
    for rname, regex in REGION_DEFS:
        matched = [n for n in proxy_names if regex.search(n)]
        if matched:
            region_groups.append((rname, matched))
    region_names = [r[0] for r in region_groups]
    ai_region_names = [r for r in region_names if "香港" not in r]

    out = [
        "# ============================================================================",
        f"# Q-PLUS Multi-VPS 统一汇总配置 (Mihomo / Clash Meta · 跨平台多设备通用)",
        f"# 生成时间: {now_bj}",
        f"# 汇总节点源: {len(node_summary)} 台 VPS | 代理条目: {len(proxy_names)} 条 | 规则集: {profile}",
        "# ============================================================================",
        "mixed-port: 7890",
        "allow-lan: false",
        "bind-address: '*'",
        "mode: rule",
        "log-level: warning",
        "ipv6: true",
        "unified-delay: true",
        "tcp-concurrent: true",
        "find-process-mode: off",
        "global-client-fingerprint: chrome",
        "keep-alive-idle: 600",
        "keep-alive-interval: 30",
        "",
        "profile:",
        "  store-selected: true",
        "  store-fake-ip: true",
        "",
        "sniffer:",
        "  enable: true",
        "  parse-pure-ip: true",
        "  sniff:",
        "    HTTP:",
        "      ports: [80, 8080-8880]",
        "      override-destination: true",
        "    TLS:",
        "      ports: [443, 8443]",
        "    QUIC:",
        "      ports: [443, 8443]",
        "",
        "dns:",
        "  enable: true",
        "  ipv6: true",
        "  enhanced-mode: fake-ip",
        "  fake-ip-range: 198.18.0.1/16",
        "  respect-rules: true",
        "  default-nameserver:",
        "    - 223.5.5.5",
        "    - 119.29.29.29",
        "  nameserver:",
        "    - https://cloudflare-dns.com/dns-query",
        "    - https://dns.google/dns-query",
        "  proxy-server-nameserver:",
        "    - https://doh.pub/dns-query",
        "    - https://dns.alidns.com/dns-query",
        "  direct-nameserver:",
        "    - https://doh.pub/dns-query",
        "    - https://dns.alidns.com/dns-query",
        "  fake-ip-filter:",
        "    - '+.lan'",
        "    - '+.local'",
        "    - '+.localdomain'",
        "    - '+.home.arpa'",
        "    - 'time.*.com'",
        "    - 'time.*.gov'",
        "    - 'time.*.edu.cn'",
        "    - 'time.*.apple.com'",
        "    - 'time.windows.com'",
        "    - 'time.android.com'",
        "    - 'time1.cloud.tencent.com'",
        "    - 'ntp.*.com'",
        "    - '+.ntp.org.cn'",
        "    - '+.pool.ntp.org'",
        "    - '+.msftconnecttest.com'",
        "    - '+.msftncsi.com'",
        "    - 'captive.apple.com'",
        "    - '+.push.apple.com'",
        "    - 'connectivitycheck.gstatic.com'",
        "    - 'connectivitycheck.android.com'",
        "    - '+.googleapis.cn'",
        "    - 'localhost.ptlogin2.qq.com'",
        "    - 'localhost.sec.qq.com'",
        "    - '+.stun.*.*'",
        "    - '+.stun.*.*.*'",
        "    - '+.turn.*.*'",
        "",
    ]

    if all_proxies:
        out.append("proxies:")
        for _, block in all_proxies:
            out.extend(block)
    else:
        out.append("proxies: []")

    out.append("")
    out.append("proxy-groups:")

    test_extra = [
        "    url: \"https://www.gstatic.com/generate_204\"",
        "    interval: 300",
        "    timeout: 3000",
        "    tolerance: 50",
        "    max-failed-times: 2",
        "    lazy: true",
    ]
    fb_extra = [
        "    url: \"https://www.gstatic.com/generate_204\"",
        "    interval: 300",
        "    timeout: 3000",
        "    max-failed-times: 2",
        "    lazy: true",
    ]
    lb_extra = [
        "    strategy: consistent-hashing",
        "    url: \"https://www.gstatic.com/generate_204\"",
        "    interval: 300",
        "    timeout: 3000",
        "    max-failed-times: 2",
        "    lazy: false",
    ]

    if proxy_names:
        main_select = ["♻️ 自动选择", "🔯 故障转移", "⚖️ 负载均衡"] + region_names + proxy_names + ["DIRECT"]
        out.extend(_emit_group("🚀 节点选择", "select", main_select))
        out.extend(_emit_group("♻️ 自动选择", "url-test", proxy_names, test_extra))
        out.extend(_emit_group("🔯 故障转移", "fallback", proxy_names, fb_extra))
        out.extend(_emit_group("⚖️ 负载均衡", "load-balance", proxy_names, lb_extra))
        out.extend(_emit_group("🤖 AI 服务", "select", ai_region_names + ["🚀 节点选择", "♻️ 自动选择"] + proxy_names))
        out.extend(_emit_group("📺 海外流媒体", "select", ["🚀 节点选择", "♻️ 自动选择"] + region_names + proxy_names))
        out.extend(_emit_group("📲 电报消息", "select", ["🚀 节点选择", "♻️ 自动选择"] + region_names))
        out.extend(_emit_group("🌐 谷歌与GitHub", "select", ["🚀 节点选择", "♻️ 自动选择"] + region_names))
        out.extend(_emit_group("🪟 微软服务", "select", ["DIRECT", "🚀 节点选择", "♻️ 自动选择"]))
        out.extend(_emit_group("🍎 苹果服务", "select", ["DIRECT", "🚀 节点选择"]))
        out.extend(_emit_group("🎯 全球直连", "select", ["DIRECT", "🚀 节点选择"]))
        out.extend(_emit_group("🛑 广告拦截", "select", ["REJECT", "DIRECT"]))
        out.extend(_emit_group("🐟 漏网之鱼", "select", ["🚀 节点选择", "♻️ 自动选择", "DIRECT"]))
        for rname, matched in region_groups:
            out.extend(_emit_group(rname, "url-test", matched, test_extra))
    else:
        for gname in ["🚀 节点选择", "🤖 AI 服务", "📺 海外流媒体", "📲 电报消息", "🌐 谷歌与GitHub", "🪟 微软服务", "🍎 苹果服务", "🎯 全球直连", "🐟 漏网之鱼"]:
            out.extend(_emit_group(gname, "select", ["DIRECT"]))
        out.extend(_emit_group("🛑 广告拦截", "select", ["REJECT", "DIRECT"]))

    out.append("")
    out.append(build_rule_providers_and_rules(profile, cdn))

    content = "\n".join(out)
    HUB_DIR.mkdir(parents=True, exist_ok=True)
    fd, tmp_path = tempfile.mkstemp(dir=str(HUB_DIR), prefix=".merged-", suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as fh:
            fh.write(content)
        os.chmod(tmp_path, 0o600)
        os.replace(tmp_path, MERGED_YAML)
    except Exception:
        try:
            os.unlink(tmp_path)
        except OSError:
            pass
        raise

    # 同步生成 v2rayNG / v2rayN / Shadowrocket 通用 Base64 聚合订阅 (merged.b64)
    uris = []
    for pname, block in all_proxies:
        uri = proxy_block_to_uri(pname, block)
        if uri:
            uris.append(uri)
    raw_uris = ("\n".join(uris) + ("\n" if uris else "")).encode("utf-8")
    b64_text = base64.b64encode(raw_uris).decode("ascii") + "\n"
    bfd, btmp_path = tempfile.mkstemp(dir=str(HUB_DIR), prefix=".merged-b64-", suffix=".tmp")
    try:
        with os.fdopen(bfd, "w", encoding="utf-8", newline="\n") as bfh:
            bfh.write(b64_text)
        os.chmod(btmp_path, 0o600)
        os.replace(btmp_path, MERGED_B64)
    except Exception:
        try:
            os.unlink(btmp_path)
        except OSError:
            pass
        raise

    return {
        "ok": True,
        "total_nodes": len(node_summary),
        "total_proxies": len(proxy_names),
        "v2ray_uris": len(uris),
        "regions": region_names,
        "rule_profile": profile,
        "merged_file": str(MERGED_YAML),
        "merged_b64": str(MERGED_B64),
        "nodes": node_summary,
    }


class ThreadingHTTPServer(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    allow_reuse_address = True
    tls_context = None

    def process_request(self, request, client_address):
        if not CONN_SEM.acquire(blocking=False):
            try:
                request.close()
            except OSError:
                pass
            return
        try:
            super().process_request(request, client_address)
        except Exception:
            CONN_SEM.release()
            raise

    def process_request_thread(self, request, client_address):
        try:
            super().process_request_thread(request, client_address)
        finally:
            CONN_SEM.release()


class ThreadingHTTPServerV6(ThreadingHTTPServer):
    address_family = socket.AF_INET6

    def server_bind(self):
        if self.server_address[0] in ("::", ""):
            try:
                self.socket.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 0)
            except OSError:
                pass
        super().server_bind()


def make_handler(cfg_ref: dict):
    class HubHandler(http.server.BaseHTTPRequestHandler):
        server_version = "httpd"
        sys_version = ""
        timeout = 10

        def version_string(self):
            return "httpd"

        def setup(self):
            self.request.settimeout(self.timeout)
            tls_ctx = getattr(self.server, "tls_context", None)
            if tls_ctx is not None:
                self.request = tls_ctx.wrap_socket(self.request, server_side=True)
            super().setup()

        def log_message(self, fmt, *args):
            log_msg(f"{self.client_address[0]} {fmt % args}")

        def _client_ip(self) -> str:
            peer_ip = self.client_address[0]
            if peer_ip in LOOPBACK_PEERS and self.headers.get("X-Real-IP"):
                return sanitize_str(self.headers.get("X-Real-IP"), 64)
            return sanitize_str(peer_ip, 64)

        def _send_json(self, code: int, obj: dict, extra_headers: dict = None):
            body = json.dumps(obj, ensure_ascii=False).encode("utf-8")
            self.send_response(code)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Referrer-Policy", "no-referrer")
            self.send_header("Cache-Control", "no-store")
            if extra_headers:
                for hk, hv in extra_headers.items():
                    self.send_header(hk, hv)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def _guard_rate_limit(self) -> bool:
            retry_after = check_auth_ban(self._client_ip())
            if retry_after > 0:
                self._send_json(
                    429,
                    {"ok": False, "error": "too many failed attempts, try again later"},
                    {"Retry-After": str(retry_after)},
                )
                return False
            return True

        def _on_auth_fail(self) -> None:
            cip = self._client_ip()
            if record_auth_fail(cip):
                log_msg(f"Auth rate-limit triggered for {cip} (locked {int(AUTH_BAN_SECONDS)}s after {AUTH_FAIL_MAX} failed attempts)")

        def _extract_auth_token(self) -> str:
            auth = self.headers.get("Authorization", "")
            return auth[7:].strip() if auth.startswith("Bearer ") else self.headers.get("X-Hub-Token", "").strip()

        def _check_push_auth(self, cfg: dict, node_name: str = "") -> bool:
            token = self._extract_auth_token()
            if not token:
                return False
            expected = cfg.get("HUB_PUSH_TOKEN", "")
            if expected and hmac.compare_digest(token, expected):
                clear_auth_fail(self._client_ip())
                return True
            # 可选每节点独立密钥 (/etc/q-plus-hub/node-tokens.env: <node_name>=<token>), 仅限写入该节点自身
            if node_name and NODE_TOKENS_ENV.is_file():
                nt = load_env(NODE_TOKENS_ENV).get(node_name, "")
                if nt and hmac.compare_digest(token, nt):
                    clear_auth_fail(self._client_ip())
                    return True
            return False

        def _detect_sub_format(self, query: str) -> str:
            qs = parse_qs(query, keep_blank_values=False)
            fmt = (qs.get("format") or qs.get("target") or qs.get("client") or qs.get("flag") or [""])[0].strip().lower()
            if fmt in ("v2ray", "v2rayng", "v2rayn", "b64", "base64", "uri"):
                return "v2ray"
            if fmt in ("raw", "plain", "txt"):
                return "raw"
            if fmt in ("clash", "mihomo", "meta", "yaml"):
                return "clash"
            ua = self.headers.get("User-Agent", "")
            if CLASH_UA_RE.search(ua):
                return "clash"
            if V2RAY_UA_RE.search(ua):
                return "v2ray"
            return "clash"

        def _serve_sub(self, cfg: dict, head_only: bool = False):
            if not self._guard_rate_limit():
                return
            parsed = urlparse(self.path)
            req_token = parsed.path[len("/sub/"):].strip("/")
            expected = cfg.get("HUB_SUB_TOKEN", "")
            if not expected or not hmac.compare_digest(req_token, expected):
                self._on_auth_fail()
                self._send_json(403, {"ok": False, "error": "forbidden"})
                return
            clear_auth_fail(self._client_ip())
            fmt = self._detect_sub_format(parsed.query)
            if not MERGED_YAML.is_file() or (fmt in ("v2ray", "raw") and not MERGED_B64.is_file()):
                merge_all(cfg)
            sub_name = re.sub(r"[^A-Za-z0-9._-]", "", cfg.get("HUB_SUB_NAME", "Q-PLUS.yaml")) or "Q-PLUS.yaml"
            sub_title = sub_name[:-5] if sub_name.lower().endswith(".yaml") else sub_name
            sub_title_b64 = base64.b64encode(sub_title.encode("utf-8")).decode("ascii")
            interval = re.sub(r"[^0-9]", "", cfg.get("HUB_SUB_INTERVAL", "1")) or "1"

            if fmt == "v2ray":
                data = MERGED_B64.read_bytes()
                ctype = "text/plain; charset=utf-8"
                fname = f"{sub_title}-v2ray.txt"
            elif fmt == "raw":
                b64_raw = MERGED_B64.read_text(encoding="utf-8", errors="replace").strip()
                data = base64.b64decode(b64_raw) if b64_raw else b""
                ctype = "text/plain; charset=utf-8"
                fname = f"{sub_title}-uris.txt"
            else:
                data = MERGED_YAML.read_bytes()
                ctype = "text/yaml; charset=utf-8"
                fname = sub_name

            etag = f'"{hashlib.sha256(data).hexdigest()[:16]}"'
            inm = self.headers.get("If-None-Match", "").strip()
            if inm and inm == etag:
                self.send_response(304)
                self.send_header("ETag", etag)
                self.send_header("Profile-Title", f"base64:{sub_title_b64}")
                self.send_header("Profile-Update-Interval", interval)
                self.send_header("X-Content-Type-Options", "nosniff")
                self.send_header("Referrer-Policy", "no-referrer")
                self.send_header("X-Robots-Tag", "noindex, nofollow")
                self.send_header("Cache-Control", "no-cache, must-revalidate")
                self.end_headers()
                return
            self.send_response(200)
            self.send_header("Content-Type", ctype)
            self.send_header("Content-Disposition", f"attachment; filename={fname}")
            self.send_header("Profile-Title", f"base64:{sub_title_b64}")
            self.send_header("Profile-Update-Interval", interval)
            self.send_header("ETag", etag)
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Referrer-Policy", "no-referrer")
            self.send_header("X-Robots-Tag", "noindex, nofollow")
            self.send_header("Cache-Control", "no-cache, must-revalidate")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            if not head_only:
                self.wfile.write(data)

        def _serve_import_page(self, cfg: dict, head_only: bool = False):
            if not self._guard_rate_limit():
                return
            parsed = urlparse(self.path)
            req_token = parsed.path[len("/import/"):].strip("/")
            expected = cfg.get("HUB_SUB_TOKEN", "")
            if not expected or not hmac.compare_digest(req_token, expected):
                self._on_auth_fail()
                self._send_json(403, {"ok": False, "error": "forbidden"})
                return
            clear_auth_fail(self._client_ip())
            if not MERGED_YAML.is_file() or not MERGED_B64.is_file():
                merge_all(cfg)

            raw_host = (self.headers.get("Host") or "").strip()
            if not raw_host or not HOST_HEADER_RE.match(raw_host):
                port = cfg.get("HUB_PORT", "18888")
                raw_host = f"127.0.0.1:{port}"
            peer_ip = self.client_address[0]
            xfp = (self.headers.get("X-Forwarded-Proto") or "").split(",")[0].strip().lower() if peer_ip in LOOPBACK_PEERS else ""
            if xfp in ("http", "https"):
                scheme = xfp
            else:
                scheme = "https" if getattr(self.server, "tls_context", None) is not None else "http"

            sub_name = re.sub(r"[^A-Za-z0-9._-]", "", cfg.get("HUB_SUB_NAME", "Q-PLUS.yaml")) or "Q-PLUS.yaml"
            sub_title = sub_name[:-5] if sub_name.lower().endswith(".yaml") else sub_name
            sub_clash = f"{scheme}://{raw_host}/sub/{req_token}"
            sub_v2ray = f"{scheme}://{raw_host}/sub/{req_token}?format=v2ray"

            q_title = quote(sub_title, safe="")
            v2rayng_sub = f"v2rayng://install-sub?url={quote(sub_v2ray, safe='')}#{q_title}"
            clash_deep = f"clash://install-config?url={quote(sub_clash, safe='')}&name={q_title}"
            sr_b64 = base64.urlsafe_b64encode(sub_v2ray.encode("utf-8")).decode("ascii").rstrip("=")
            sr_deep = f"shadowrocket://add/sub://{sr_b64}?remark={q_title}"

            b64_raw = MERGED_B64.read_text(encoding="utf-8", errors="replace").strip()
            all_uris = [u.strip() for u in base64.b64decode(b64_raw).decode("utf-8", errors="replace").splitlines() if u.strip()] if b64_raw else []
            v2ng_uris = [u for u in all_uris if u.lower().startswith(V2RAYNG_SUPPORTED_SCHEMES)]
            uri_cnt = len(all_uris)
            v2ng_cnt = len(v2ng_uris)
            v2ng_raw_text = "\n".join(v2ng_uris)
            # v2rayNG UrlSchemeActivity 会依次执行 getQueryParameter("url") + URLDecoder.decode() 两轮解码,
            # 因此对标准 Base64 做双重 URL 编码且不附加 #fragment, 兼容新旧全部 v2rayNG 版本且绕过公网 http:// 拦截
            v2ng_std_b64 = base64.b64encode(v2ng_raw_text.encode("utf-8")).decode("ascii") if v2ng_raw_text else ""
            v2rayng_direct = f"v2rayng://install-config?url={quote(quote(v2ng_std_b64, safe=''), safe='')}" if v2ng_std_b64 else ""
            e = lambda s: html.escape(s, quote=True)

            if scheme == "https":
                v2ng_buttons_html = (
                    f'<a class="btn btn-green" href="{e(v2rayng_sub)}">⚡ 一键导入到 v2rayNG（自动更新订阅，推荐）</a>\n'
                    + (f'    <a class="btn btn-sm" href="{e(v2rayng_direct)}">直接导入当前全部 {v2ng_cnt} 条节点到 v2rayNG（无需拉取订阅）</a>' if v2rayng_direct else "")
                )
                http_tip_html = ""
            else:
                v2ng_buttons_html = (
                    (f'<a class="btn btn-green" href="{e(v2rayng_direct)}">⚡ 一键导入全部 {v2ng_cnt} 条节点到 v2rayNG（HTTP 可用，推荐）</a>\n' if v2rayng_direct else "")
                    + '    <button class="btn" type="button" onclick="cp(\'u_nodes\')">📋 一键复制全部节点链接（v2rayNG 点 + → 从剪贴板导入）</button>'
                )
                http_tip_html = (
                    '<div class="tip">'
                    '<strong>提示：</strong>当前汇总中心为 HTTP 协议，v2rayNG 默认拦截公网 HTTP 订阅一键导入。'
                    '请直接点上方<strong>绿色按钮</strong>一键导入全部 VLESS / Hysteria2 节点（若在微信/QQ 内打开请点右上角用系统浏览器打开，或点「一键复制全部节点链接」回 v2rayNG 点 + → 从剪贴板导入）。'
                    '如需在 v2rayNG 中自动更新 HTTP 订阅，请在 v2rayNG 左上角菜单 → <strong>订阅分组</strong> → + → 粘贴下方订阅地址 → 打开<strong>「允许不安全的 HTTP 地址」</strong>→ 保存后点右上角更新订阅。'
                    '</div>'
                )

            page = f"""<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex,nofollow">
<title>{e(sub_title)} 一键订阅导入</title>
<style>
  :root {{ color-scheme: light dark; --bg:#0f172a; --card:#1e293b; --fg:#f8fafc; --muted:#94a3b8; --bdr:#334155; --acc:#38bdf8; --ok:#22c55e; --warnbg:rgba(245,158,11,.12); --warnbdr:rgba(245,158,11,.4); }}
  @media (prefers-color-scheme: light) {{ :root {{ --bg:#f8fafc; --card:#ffffff; --fg:#0f172a; --muted:#64748b; --bdr:#e2e8f0; --acc:#0284c7; --ok:#16a34a; --warnbg:#fffbeb; --warnbdr:#fcd34d; }} }}
  * {{ box-sizing:border-box; }}
  body {{ margin:0; padding:20px 14px; font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif; background:var(--bg); color:var(--fg); }}
  .wrap {{ max-width:520px; margin:0 auto; }}
  .card {{ background:var(--card); border:1px solid var(--bdr); border-radius:16px; padding:20px; box-shadow:0 8px 24px rgba(0,0,0,.12); }}
  h1 {{ margin:0 0 6px; font-size:20px; }}
  .sub {{ margin:0 0 18px; color:var(--muted); font-size:13px; }}
  .btn {{ display:block; width:100%; text-align:center; text-decoration:none; padding:13px 16px; border-radius:11px; font-weight:600; font-size:15px; margin-bottom:10px; border:1px solid var(--bdr); color:var(--fg); background:transparent; cursor:pointer; }}
  .btn-primary {{ background:var(--acc); color:#fff; border-color:transparent; }}
  .btn-green {{ background:var(--ok); color:#fff; border-color:transparent; }}
  .btn-sm {{ font-size:13px; padding:9px 12px; color:var(--muted); }}
  .tip {{ font-size:12px; line-height:1.6; padding:10px 12px; border-radius:10px; background:var(--warnbg); border:1px solid var(--warnbdr); margin:10px 0 14px; color:var(--fg); }}
  .sec {{ margin-top:16px; padding-top:14px; border-top:1px solid var(--bdr); }}
  .lbl {{ font-size:12px; color:var(--muted); margin-bottom:6px; }}
  .box {{ font-family:ui-monospace,SFMono-Regular,Consolas,monospace; font-size:12px; word-break:break-all; padding:10px; border-radius:8px; border:1px solid var(--bdr); margin-bottom:8px; }}
  .hidden {{ display:none; }}
  .toast {{ position:fixed; left:50%; bottom:24px; transform:translateX(-50%); background:#0f172a; color:#fff; padding:8px 16px; border-radius:999px; font-size:13px; opacity:0; transition:opacity .2s; pointer-events:none; }}
  .toast.show {{ opacity:1; }}
</style>
</head>
<body>
<div class="wrap">
  <div class="card">
    <h1>{e(sub_title)} 一键导入订阅</h1>
    <p class="sub">当前已聚合 {uri_cnt} 条节点（v2rayNG 兼容 {v2ng_cnt} 条）· 自动每 {e(cfg.get("HUB_SUB_INTERVAL", "1"))} 小时同步更新</p>

    {v2ng_buttons_html}
    <a class="btn btn-primary" href="{e(clash_deep)}">🚀 一键导入到 Clash Verge / FlClash / Mihomo</a>
    <a class="btn" href="{e(sr_deep)}">🛰️ 一键导入到 Shadowrocket (iOS)</a>
    {http_tip_html}

    <div class="sec">
      <div class="lbl">v2rayNG / v2rayN 专用订阅地址（Base64）</div>
      <div class="box" id="u_v2">{e(sub_v2ray)}</div>
      <button class="btn btn-sm" type="button" onclick="cp('u_v2')">复制 v2rayNG 订阅地址</button>

      <div class="lbl" style="margin-top:10px;">Clash / Mihomo 通用订阅地址（亦支持 v2rayNG 自动识别）</div>
      <div class="box" id="u_cl">{e(sub_clash)}</div>
      <button class="btn btn-sm" type="button" onclick="cp('u_cl')">复制通用订阅地址</button>
    </div>
    <pre class="hidden" id="u_nodes">{e(v2ng_raw_text)}</pre>
  </div>
</div>
<div class="toast" id="toast">已复制到剪贴板</div>
<script>
function cp(id) {{
  var t = document.getElementById(id).textContent.trim();
  if (navigator.clipboard && navigator.clipboard.writeText) {{
    navigator.clipboard.writeText(t).then(ok, function() {{ fb(t); }});
  }} else {{ fb(t); }}
}}
function fb(t) {{
  var ta = document.createElement('textarea'); ta.value = t; document.body.appendChild(ta);
  ta.select(); try {{ document.execCommand('copy'); ok(); }} catch(e) {{}}
  document.body.removeChild(ta);
}}
function ok() {{
  var el = document.getElementById('toast'); el.classList.add('show');
  setTimeout(function() {{ el.classList.remove('show'); }}, 1600);
}}
</script>
</body>
</html>
""".encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'")
            self.send_header("X-Frame-Options", "DENY")
            self.send_header("X-Robots-Tag", "noindex, nofollow")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Referrer-Policy", "no-referrer")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(page)))
            self.end_headers()
            if not head_only:
                self.wfile.write(page)

        def do_HEAD(self):
            cfg = load_env(HUB_ENV)
            path = urlparse(self.path).path
            if path == "/health":
                self.send_response(200)
                self.send_header("Content-Type", "application/json; charset=utf-8")
                self.send_header("X-Content-Type-Options", "nosniff")
                self.end_headers()
                return
            if path.startswith("/sub/"):
                self._serve_sub(cfg, head_only=True)
                return
            if path.startswith("/import/"):
                self._serve_import_page(cfg, head_only=True)
                return
            self.send_response(404)
            self.end_headers()

        def do_GET(self):
            cfg = load_env(HUB_ENV)
            parsed = urlparse(self.path)
            path = parsed.path

            if path == "/health":
                self._send_json(200, {"status": "ok"})
                return

            if path.startswith("/sub/"):
                self._serve_sub(cfg, head_only=False)
                return

            if path.startswith("/import/"):
                self._serve_import_page(cfg, head_only=False)
                return

            if path == "/api/nodes":
                if not self._guard_rate_limit():
                    return
                if not self._check_push_auth(cfg):
                    self._on_auth_fail()
                    self._send_json(401, {"ok": False, "error": "unauthorized"})
                    return
                nodes = []
                for nf in sorted(NODES_DIR.glob("*.yaml")):
                    meta_p = nf.with_suffix(".meta")
                    meta = {}
                    if meta_p.is_file():
                        try:
                            meta = json.loads(meta_p.read_text(encoding="utf-8"))
                        except Exception:
                            meta = {}
                    nodes.append({
                        "node": nf.stem,
                        "proxies": meta.get("proxies", len(extract_proxies(nf.read_text(encoding="utf-8", errors="replace")))),
                        "updated_at": meta.get("updated_at", ""),
                        "source_ip": meta.get("source_ip", ""),
                    })
                self._send_json(200, {"ok": True, "nodes": nodes})
                return

            self._send_json(404, {"ok": False, "error": "not found"})

        def do_POST(self):
            cfg = load_env(HUB_ENV)
            parsed = urlparse(self.path)
            path = parsed.path
            if not path.startswith("/api/push/"):
                self._send_json(404, {"ok": False, "error": "not found"})
                return
            if not self._guard_rate_limit():
                return
            node_name = path[len("/api/push/"):].strip("/")
            if not NODE_NAME_RE.match(node_name):
                self._send_json(400, {"ok": False, "error": "invalid node name"})
                return
            if not self._check_push_auth(cfg, node_name=node_name):
                self._on_auth_fail()
                self._send_json(401, {"ok": False, "error": "unauthorized"})
                return

            try:
                clen = int(self.headers.get("Content-Length", "0"))
            except ValueError:
                self._send_json(400, {"ok": False, "error": "invalid content-length"})
                return
            if clen <= 0 or clen > MAX_BODY_BYTES:
                self._send_json(413, {"ok": False, "error": f"payload must be 1..{MAX_BODY_BYTES} bytes"})
                return

            # 分块读取并强制整体请求截止时间, 防止慢速滴灌 (Slowloris) 长期占用并发槽位
            deadline = time.monotonic() + MAX_REQ_SECONDS
            chunks = []
            remaining = clen
            while remaining > 0:
                if time.monotonic() > deadline:
                    self._send_json(408, {"ok": False, "error": "request body timeout"})
                    return
                chunk = self.rfile.read(min(remaining, 16384))
                if not chunk:
                    self._send_json(400, {"ok": False, "error": "incomplete request body"})
                    return
                chunks.append(chunk)
                remaining -= len(chunk)
            raw = b"".join(chunks)
            try:
                text = raw.decode("utf-8")
            except UnicodeDecodeError:
                self._send_json(400, {"ok": False, "error": "payload must be UTF-8 YAML"})
                return

            try:
                parsed_proxies = extract_proxies(text, strict=True)
            except ValueError as exc:
                self._send_json(400, {"ok": False, "error": str(exc)})
                return
            if not parsed_proxies:
                self._send_json(400, {"ok": False, "error": "no valid proxies found in YAML"})
                return

            with acquire_merge_lock():
                NODES_DIR.mkdir(parents=True, exist_ok=True)
                target = NODES_DIR / f"{node_name}.yaml"
                fd, tmp = tempfile.mkstemp(dir=str(NODES_DIR), prefix=f".{node_name}-", suffix=".tmp")
                try:
                    with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as fh:
                        fh.write(text)
                    os.chmod(tmp, 0o600)
                    os.replace(tmp, target)
                except Exception as exc:
                    try:
                        os.unlink(tmp)
                    except OSError:
                        pass
                    log_msg(f"Failed to persist node '{node_name}': {exc}")
                    self._send_json(500, {"ok": False, "error": "internal server error"})
                    return

                now_bj = (datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(hours=8)).strftime("%Y-%m-%d %H:%M:%S UTC+8")
                src_ip = self._client_ip()
                meta = {
                    "node": node_name,
                    "proxies": len(parsed_proxies),
                    "updated_at": now_bj,
                    "source_ip": src_ip,
                }
                mfd, mtmp = tempfile.mkstemp(dir=str(NODES_DIR), prefix=f".{node_name}-m-", suffix=".tmp")
                try:
                    with os.fdopen(mfd, "w", encoding="utf-8", newline="\n") as mfh:
                        mfh.write(json.dumps(meta, ensure_ascii=False, indent=2))
                    os.chmod(mtmp, 0o600)
                    os.replace(mtmp, NODES_DIR / f"{node_name}.meta")
                except Exception as exc:
                    try:
                        os.unlink(mtmp)
                    except OSError:
                        pass
                    log_msg(f"Failed to persist metadata for '{node_name}': {exc}")
                    self._send_json(500, {"ok": False, "error": "internal server error"})
                    return

                summary = merge_all(cfg, _locked=True)
            log_msg(f"Received node '{node_name}' ({len(parsed_proxies)} proxies) -> merged total {summary['total_proxies']} proxies from {summary['total_nodes']} nodes")
            self._send_json(200, {
                "ok": True,
                "node": node_name,
                "proxies_in_node": len(parsed_proxies),
                "total_nodes": summary["total_nodes"],
                "total_proxies": summary["total_proxies"],
            })

        def do_PUT(self):
            self.do_POST()

        def do_DELETE(self):
            cfg = load_env(HUB_ENV)
            parsed = urlparse(self.path)
            path = parsed.path
            if not path.startswith("/api/node/"):
                self._send_json(404, {"ok": False, "error": "not found"})
                return
            if not self._guard_rate_limit():
                return
            if not self._check_push_auth(cfg):
                self._on_auth_fail()
                self._send_json(401, {"ok": False, "error": "unauthorized"})
                return
            node_name = path[len("/api/node/"):].strip("/")
            if not NODE_NAME_RE.match(node_name):
                self._send_json(400, {"ok": False, "error": "invalid node name"})
                return
            with acquire_merge_lock():
                removed = False
                for ext in (".yaml", ".meta"):
                    p = NODES_DIR / f"{node_name}{ext}"
                    if p.is_file():
                        p.unlink()
                        removed = True
                summary = merge_all(cfg, _locked=True)
            self._send_json(200, {"ok": True, "removed": removed, "total_nodes": summary["total_nodes"], "total_proxies": summary["total_proxies"]})

    return HubHandler


def cmd_serve() -> int:
    cfg = load_env(HUB_ENV)
    bind = cfg.get("HUB_BIND", "0.0.0.0")
    port = int(cfg.get("HUB_PORT", "18888"))
    merge_all(cfg)
    srv_cls = ThreadingHTTPServerV6 if ":" in bind else ThreadingHTTPServer
    httpd = srv_cls((bind, port), make_handler(cfg))

    cert = cfg.get("HUB_TLS_CERT", "")
    key = cfg.get("HUB_TLS_KEY", "")
    scheme = "http"
    if cert and key and os.path.isfile(cert) and os.path.isfile(key):
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        if hasattr(ssl, "TLSVersion"):
            ctx.minimum_version = ssl.TLSVersion.TLSv1_2
        ctx.load_cert_chain(certfile=cert, keyfile=key)
        httpd.tls_context = ctx
        scheme = "https"

    def _stop(_sig, _frame):
        threading.Thread(target=httpd.shutdown, daemon=True).start()

    signal.signal(signal.SIGTERM, _stop)
    signal.signal(signal.SIGINT, _stop)
    log_msg(f"Q-PLUS Hub listening on {scheme}://{bind}:{port} (rule_profile={cfg.get('HUB_RULE_PROFILE', 'meta-mrs')})")
    httpd.serve_forever()
    return 0


def main() -> int:
    cmd = sys.argv[1] if len(sys.argv) > 1 else "merge"
    cfg = load_env(HUB_ENV)
    if cmd == "merge":
        res = merge_all(cfg)
        print(json.dumps(res, ensure_ascii=False))
        return 0
    if cmd == "serve":
        return cmd_serve()
    print(f"Usage: {sys.argv[0]} {{merge|serve}}", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
HUB_PY_EOF
    chmod 755 "$tmp_hub" && mv -f "$tmp_hub" "$HUB_SCRIPT" || { rm -f "$tmp_hub"; return 1; }
}

write_hub_service() {
    local py_bin
    py_bin=$(command -v python3 2>/dev/null || echo /usr/bin/python3)
    if [ "$INIT_SYS" = systemd ]; then
        cat >/etc/systemd/system/q-plus-hub.service <<EOF
[Unit]
Description=Q-PLUS Multi-VPS YAML Hub & Subscription Server
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=root
WorkingDirectory=$HUB_DIR
ExecStart=$py_bin $HUB_SCRIPT serve
Restart=on-failure
RestartSec=3
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
AmbientCapabilities=CAP_NET_BIND_SERVICE
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=true
ProtectHome=read-only
ProtectKernelTunables=true
ProtectKernelModules=true
ProtectControlGroups=true
RestrictSUIDSGID=true
LockPersonality=true
RestrictAddressFamilies=AF_INET AF_INET6 AF_UNIX
TasksMax=64
MemoryMax=128M

[Install]
WantedBy=multi-user.target
EOF
        systemctl daemon-reload
    else
        cat >/etc/init.d/q-plus-hub <<EOF
#!/sbin/openrc-run
description="Q-PLUS Multi-VPS YAML Hub & Subscription Server"
command="$py_bin"
command_args="$HUB_SCRIPT serve"
command_background=true
pidfile="/run/q-plus-hub.pid"

depend() {
    need net
}
EOF
        chmod 755 /etc/init.d/q-plus-hub
    fi
}

# 节点端: 将当前 VPS 的 clash-meta.yaml 推送到汇总中心 VPS (支持 HTTP Token API 与 SSH/SCP 双模式)
push_node_yaml() { # push_node_yaml [auto|manual]
    local mode=${1:-manual}
    if [ ! -f "$SYNC_ENV" ]; then
        [ "$mode" = manual ] && yellow "尚未配置多节点同步目标, 请先通过菜单 33 或 q sync setup 绑定汇总中心 VPS"
        return 1
    fi
    # 安全读取 sync.env, 绝不 source 执行
    local SYNC_MODE HUB_URL HUB_TOKEN NODE_NAME HUB_AUTO_PUSH HUB_TLS_INSECURE SSH_TARGET SSH_PORT SSH_KEY
    SYNC_MODE=$(env_get "$SYNC_ENV" SYNC_MODE http)
    HUB_URL=$(env_get "$SYNC_ENV" HUB_URL "")
    HUB_TOKEN=$(env_get "$SYNC_ENV" HUB_TOKEN "")
    NODE_NAME=$(env_get "$SYNC_ENV" NODE_NAME "")
    HUB_AUTO_PUSH=$(env_get "$SYNC_ENV" HUB_AUTO_PUSH 1)
    HUB_TLS_INSECURE=$(env_get "$SYNC_ENV" HUB_TLS_INSECURE 0)
    SSH_TARGET=$(env_get "$SYNC_ENV" SSH_TARGET "")
    SSH_PORT=$(env_get "$SYNC_ENV" SSH_PORT 22)
    SSH_KEY=$(env_get "$SYNC_ENV" SSH_KEY "")
    [ -n "$NODE_NAME" ] || NODE_NAME=$(get_hostname)

    if ! [[ $NODE_NAME =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,47}$ ]]; then
        [ "$mode" = manual ] && red "无效的节点名配置: $NODE_NAME"
        return 1
    fi

    if [ ! -s "$CLASH_FILE" ]; then
        if [ -f "$CONF_DIR/inbounds.json" ]; then
            build_node_artifacts --no-push || { [ "$mode" = manual ] && red "生成本地节点 YAML 失败"; return 1; }
        else
            [ "$mode" = manual ] && red "未找到本地节点 YAML ($CLASH_FILE), 请先安装 sing-box"
            return 1
        fi
    fi

    local ts; ts=$(date '+%F %T')
    if [ "$SYNC_MODE" = local ]; then
        if [ -f "$HUB_ENV" ]; then
            hub_merge_now "$([ "$mode" = manual ] && echo verbose || echo quiet)"
            return $?
        fi
        return 0
    fi
    if [ "$SYNC_MODE" = ssh ]; then
        if ! [[ $SSH_TARGET =~ ^[A-Za-z0-9._@-]+$ ]] || ! [[ $SSH_PORT =~ ^[0-9]{1,5}$ ]]; then
            [ "$mode" = manual ] && red "SSH 同步目标或端口格式不合法"
            return 1
        fi
        local ssh_opts=(-o BatchMode=yes -o ConnectTimeout=10 -p "$SSH_PORT")
        local scp_opts=(-o BatchMode=yes -o ConnectTimeout=10 -P "$SSH_PORT")
        [ -n "$SSH_KEY" ] && { ssh_opts+=(-i "$SSH_KEY"); scp_opts+=(-i "$SSH_KEY"); }
        if scp -q "${scp_opts[@]}" "$CLASH_FILE" "${SSH_TARGET}:${HUB_NODES_DIR}/${NODE_NAME}.yaml" 2>/dev/null \
            && ssh "${ssh_opts[@]}" "$SSH_TARGET" "python3 $HUB_SCRIPT merge >/dev/null 2>&1 || q hub merge >/dev/null 2>&1" 2>/dev/null; then
            echo "[$ts] [OK] SSH 推送节点 $NODE_NAME 至 $SSH_TARGET 并触发合并" >>"$SYNC_LOG" 2>/dev/null || true
            [ "$mode" = manual ] && green "已通过 SSH 推送节点 [$NODE_NAME] YAML 至 $SSH_TARGET 并完成汇总合并"
            return 0
        else
            echo "[$ts] [FAIL] SSH 推送节点 $NODE_NAME 至 $SSH_TARGET 失败" >>"$SYNC_LOG" 2>/dev/null || true
            [ "$mode" = manual ] && red "SSH 推送失败, 请检查密钥免密登录及远端目录 $HUB_NODES_DIR"
            return 1
        fi
    fi

    if [ -z "$HUB_URL" ] || [ -z "$HUB_TOKEN" ]; then
        [ "$mode" = manual ] && red "汇总中心地址或 Token 未配置"
        return 1
    fi
    local curl_extra=() resp code body n hdr_rc
    [ "${HUB_TLS_INSECURE:-0}" = 1 ] && curl_extra+=(-k)
    local endpoint="${HUB_URL%/}/api/push/${NODE_NAME}"
    # 通过 600 权限临时 curlrc 传递 Bearer Token, 防止令牌暴露在 ps 进程列表中
    hdr_rc=$(umask 077; mktemp)
    chmod 600 "$hdr_rc"
    printf 'header = "Authorization: Bearer %s"\nheader = "Content-Type: text/yaml; charset=utf-8"\n' "$HUB_TOKEN" >"$hdr_rc"
    for n in 1 2 3; do
        resp=$(curl -sS -m 15 -K "$hdr_rc" "${curl_extra[@]}" -w $'\n%{http_code}' -X POST \
            --data-binary "@$CLASH_FILE" \
            "$endpoint" 2>/dev/null || printf '\n000')
        code=${resp##*$'\n'}
        body=${resp%$'\n'*}
        if [ "$code" = 200 ]; then
            rm -f "$hdr_rc"
            echo "[$ts] [OK] 推送节点 $NODE_NAME -> $endpoint ($body)" >>"$SYNC_LOG" 2>/dev/null || true
            if [ "$mode" = manual ]; then
                green "已推送节点 [$NODE_NAME] YAML 至汇总中心并完成自动合并!"
                [ -n "$body" ] && echo "  返回: $body"
            else
                green "已自动同步更新节点 [$NODE_NAME] YAML 至汇总中心 ($HUB_URL)"
            fi
            return 0
        fi
        sleep 2
    done
    rm -f "$hdr_rc"
    echo "[$ts] [FAIL] 推送节点 $NODE_NAME -> $endpoint 失败 (HTTP $code): $body" >>"$SYNC_LOG" 2>/dev/null || true
    yellow "同步节点 [$NODE_NAME] YAML 到汇总中心失败 (HTTP $code, 不影响本地节点运行, 可稍后执行 q push 重试)"
    return 1
}

setup_node_sync() {
    [ -x "$SB_BIN" ] && [ -f "$CONF_DIR/inbounds.json" ] || { red "请先在本机安装 sing-box (菜单 2)"; return 1; }
    local cur_mode cur_url cur_tok cur_node cur_ssh cur_sp cur_key
    cur_mode=$(env_get "$SYNC_ENV" SYNC_MODE http)
    cur_url=$(env_get "$SYNC_ENV" HUB_URL "")
    cur_tok=$(env_get "$SYNC_ENV" HUB_TOKEN "")
    cur_node=$(env_get "$SYNC_ENV" NODE_NAME "")
    cur_ssh=$(env_get "$SYNC_ENV" SSH_TARGET "")
    cur_sp=$(env_get "$SYNC_ENV" SSH_PORT 22)
    cur_key=$(env_get "$SYNC_ENV" SSH_KEY "")
    [ -n "$cur_node" ] || cur_node=$(detect_geo_node_name)

    ui_banner "配置节点自动同步 (节点端 -> 汇总中心 VPS)" "节点变更时自动更新并推送 YAML"
    echo "提示: 已自动根据本机 GeoIP 推荐地区前缀节点名 (${cur_node}), 汇总中心将自动按地区分组!"
    echo
    local node_name mode_sel hub_url hub_tok ssh_target ssh_port ssh_key
    read -rp "本机节点标识名 (字母数字开头, 仅含字母数字 . _ -, 回车默认 ${cur_node}): " node_name
    node_name=${node_name:-$cur_node}
    if ! [[ $node_name =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,47}$ ]]; then
        red "节点标识名无效: $node_name"; return 1
    fi

    echo "推送方式:"
    echo "  1. HTTP(S) Token API (推荐, 一键对接汇总中心, 无需配置 SSH 密钥)"
    echo "  2. SSH / SCP 密钥推送 (零额外开放端口, 需提前配置免密登录)"
    read -rp "请选择 [1/2, 回车默认 1]: " mode_sel
    mode_sel=${mode_sel:-1}

    mkdir -p "$WORK_DIR"
    if [ "$mode_sel" = 2 ]; then
        read -rp "汇总中心 SSH 目标 (如 root@1.2.3.4) [${cur_ssh}]: " ssh_target
        ssh_target=${ssh_target:-$cur_ssh}
        if ! [[ $ssh_target =~ ^[A-Za-z0-9._@-]+$ ]]; then red "SSH 目标格式无效"; return 1; fi
        read -rp "SSH 端口 [${cur_sp:-22}]: " ssh_port; ssh_port=${ssh_port:-${cur_sp:-22}}
        if ! [[ $ssh_port =~ ^[0-9]{1,5}$ ]] || [ "$ssh_port" -lt 1 ] || [ "$ssh_port" -gt 65535 ]; then red "SSH 端口无效"; return 1; fi
        read -rp "私钥路径 (留空使用默认 ~/.ssh/id_ed25519 或 id_rsa) [${cur_key}]: " ssh_key
        ssh_key=${ssh_key:-$cur_key}
        if [ -n "$ssh_key" ] && ! [[ $ssh_key =~ ^[A-Za-z0-9/_.-]+$ ]]; then red "私钥路径包含非法字符"; return 1; fi
        (
            umask 077
            cat >"$SYNC_ENV" <<EOF
SYNC_MODE=ssh
NODE_NAME=$node_name
SSH_TARGET=$ssh_target
SSH_PORT=$ssh_port
SSH_KEY=$ssh_key
HUB_AUTO_PUSH=1
EOF
            chmod 600 "$SYNC_ENV"
        )
    else
        read -rp "汇总中心地址 (如 http://1.2.3.4:18888 或 https://hub.example.com) [${cur_url}]: " hub_url
        hub_url=${hub_url:-$cur_url}
        hub_url=${hub_url%/}
        if ! [[ $hub_url =~ ^https?://[A-Za-z0-9._:\[\]-]+(/[A-Za-z0-9._~/-]*)?$ ]]; then
            red "地址格式无效, 必须为合法 http(s):// URL"; return 1
        fi
        read -rp "汇总中心推送密钥 (HUB_PUSH_TOKEN) [${cur_tok:+已配置, 回车保留}]: " hub_tok
        hub_tok=${hub_tok:-$cur_tok}
        if ! [[ $hub_tok =~ ^[A-Za-z0-9._-]{8,128}$ ]]; then red "推送密钥格式无效 (仅允许字母数字及 . _ -, 长度 8-128)"; return 1; fi
        (
            umask 077
            cat >"$SYNC_ENV" <<EOF
SYNC_MODE=http
NODE_NAME=$node_name
HUB_URL=$hub_url
HUB_TOKEN=$hub_tok
HUB_AUTO_PUSH=1
HUB_TLS_INSECURE=0
EOF
            chmod 600 "$SYNC_ENV"
        )
    fi

    green "节点自动同步已启用! 以后每次安装、重置凭据、切换 SNI 或定时更新时将自动刷新并推送 YAML。"
    purple "正在生成最新本地 YAML 并立即执行首次推送 ..."
    CACHED_IP=""
    build_node_artifacts --no-push
    push_node_yaml manual
}

disable_node_sync() {
    if [ ! -f "$SYNC_ENV" ]; then
        yellow "本机未配置节点自动同步"; return 0
    fi
    rm -f "$SYNC_ENV"
    green "已取消本机节点自动同步配置"
}

# 傻瓜式一键加入汇总中心: 前置 2 秒连通与密钥预检 -> 新机自动全套部署 / 已装机 2 秒绑定推送
join_hub_auto() { # join_hub_auto HUB_URL HUB_TOKEN [NODE_NAME]
    local hub_url=${1:-} hub_tok=${2:-${HUB_TOKEN:-}} node_name=${3:-}
    hub_url=${hub_url%/}
    if [ -z "$hub_url" ] || [ -z "$hub_tok" ]; then
        red "用法: q join <汇总中心地址> <推送密钥> [可选节点名]"
        echo "示例: q join http://1.2.3.4:18888 YourPushToken"
        return 1
    fi
    if ! [[ $hub_url =~ ^https?://[A-Za-z0-9._:\[\]-]+(/[A-Za-z0-9._~/-]*)?$ ]]; then
        red "汇总中心地址格式无效: $hub_url"; return 1
    fi
    if ! [[ $hub_tok =~ ^[A-Za-z0-9._-]{8,128}$ ]]; then
        red "推送密钥格式无效 (仅允许字母数字及 . _ -)"; return 1
    fi

    pkg_install curl jq ca-certificates >/dev/null 2>&1 || true

    # 前置 2 秒连通性与密钥预检 (避免部署 5 分钟后才发现端口未开或 Token 填错)
    purple "正在预检汇总中心连通性与推送密钥 ($hub_url) ..."
    local pre_rc pre_code
    if ! curl -fsS -m 5 "${hub_url}/health" >/dev/null 2>&1; then
        red "无法连接汇总中心 ${hub_url}/health ! 请先确认汇总中心云安全组已放行对应端口且 q-plus-hub 服务运行正常。"
        return 1
    fi
    pre_rc=$(umask 077; mktemp); chmod 600 "$pre_rc"
    printf 'header = "Authorization: Bearer %s"\n' "$hub_tok" >"$pre_rc"
    pre_code=$(curl -sS -m 5 -K "$pre_rc" -o /dev/null -w '%{http_code}' "${hub_url}/api/nodes" 2>/dev/null || echo 000)
    rm -f "$pre_rc"
    if [ "$pre_code" != 200 ]; then
        red "汇总中心推送密钥校验失败 (HTTP $pre_code), 请检查 HUB_PUSH_TOKEN 是否复制完整!"
        return 1
    fi
    green "预检通过! 汇总中心在线且推送密钥有效。"

    if [ -z "$node_name" ]; then
        node_name=$(detect_geo_node_name)
    fi
    if ! [[ $node_name =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,47}$ ]]; then
        node_name=$(tr -dc 'A-Za-z0-9._-' <<<"$node_name" | sed 's/^[^A-Za-z0-9]*//' | cut -c1-48)
        [ -n "$node_name" ] || node_name="vps-$(rand_alnum 6)"
    fi

    ui_banner "Q-PLUS  ·  傻瓜式一键加入多机汇总中心" "节点名: ${node_name}"
    mkdir -p "$WORK_DIR"
    (
        umask 077
        cat >"$SYNC_ENV" <<EOF
SYNC_MODE=http
NODE_NAME=$node_name
HUB_URL=$hub_url
HUB_TOKEN=$hub_tok
HUB_AUTO_PUSH=1
HUB_TLS_INSECURE=0
EOF
        chmod 600 "$SYNC_ENV"
    )
    green "已写入同步配置 ($SYNC_ENV): 节点名=[${node_name}] -> ${hub_url}"

    if [ ! -x "$SB_BIN" ] || [ ! -f "$CONF_DIR/inbounds.json" ]; then
        purple "检测到本机尚未安装代理节点, 正在执行全自动全套部署 (免交互) ..."
        quick_deploy_all auto
    else
        green "检测到本机已安装 sing-box, 跳过重装, 直接刷新 YAML 并推送 ..."
    fi

    if [ -f "$CONF_DIR/inbounds.json" ]; then
        CACHED_IP=""
        build_node_artifacts --no-push
        if push_node_yaml manual; then
            echo
            green "==================== 一键加入汇总中心完成 ===================="
            echo "  本机节点标识: ${node_name} (已自动按地区归类合并)"
            echo "  以后本机每次重置凭据 / 换端口 / 换 SNI / 自动更新, 都会自动推送最新 YAML 至汇总中心!"
            echo "  客户端直接刷新原订阅链接即可看到本机新节点, 无需重新导入。"
            return 0
        else
            red "本地节点已就绪, 但推送到汇总中心失败, 请稍后执行 sudo q push 重试"
            return 1
        fi
    else
        red "未能找到 $CONF_DIR/inbounds.json, 请检查上方安装日志"
        return 1
    fi
}

# 汇总中心端: 初始化 / 合并 / 查看订阅 / 管理节点 / 卸载
init_hub() { # init_hub [interactive|auto]
    local mode=${1:-interactive}
    purple "检查并安装 Python 3 (标准库零第三方依赖) ..."
    pkg_install python3 curl ca-certificates || { red "安装 python3 失败"; return 1; }
    if ! command -v python3 >/dev/null 2>&1; then
        red "未检测到 python3, 无法运行汇总中心"; return 1
    fi

    ensure_hub_script
    mkdir -p "$HUB_DIR" "$HUB_NODES_DIR"
    chmod 700 "$HUB_DIR" "$HUB_NODES_DIR"

    local hub_port=18888 hub_bind=0.0.0.0 push_tok="" sub_tok="" sub_name="Q-PLUS.yaml" sub_interval="1"
    local rule_prof=meta-mrs rule_cdn="" inc_local=1 tls_cert="" tls_key="" inp rc_sel
    if [ -f "$HUB_ENV" ]; then
        hub_port=$(env_get "$HUB_ENV" HUB_PORT 18888)
        hub_bind=$(env_get "$HUB_ENV" HUB_BIND 0.0.0.0)
        push_tok=$(env_get "$HUB_ENV" HUB_PUSH_TOKEN "")
        sub_tok=$(env_get "$HUB_ENV" HUB_SUB_TOKEN "")
        sub_name=$(env_get "$HUB_ENV" HUB_SUB_NAME Q-PLUS.yaml)
        sub_interval=$(env_get "$HUB_ENV" HUB_SUB_INTERVAL 1)
        rule_prof=$(env_get "$HUB_ENV" HUB_RULE_PROFILE meta-mrs)
        rule_cdn=$(env_get "$HUB_ENV" HUB_RULE_CDN "")
        inc_local=$(env_get "$HUB_ENV" HUB_INCLUDE_LOCAL 1)
        tls_cert=$(env_get "$HUB_ENV" HUB_TLS_CERT "")
        tls_key=$(env_get "$HUB_ENV" HUB_TLS_KEY "")
    fi

    if [ "$mode" = auto ]; then
        if [ ! -f "$HUB_ENV" ] && port_in_use "$hub_port" tcp; then
            pick_port hub_port tcp
        fi
        [ -f "$HUB_ENV" ] || inc_local=1
    else
        ui_banner "初始化多 VPS 节点汇总中心 (Hub VPS)" "自动合并多机 YAML + >1k★ GitHub 主流分流规则"
        read -rp "汇总服务监听端口 [${hub_port}]: " inp
        hub_port=${inp:-$hub_port}
        if ! [[ $hub_port =~ ^[0-9]+$ ]] || [ "$hub_port" -lt 1 ] || [ "$hub_port" -gt 65535 ]; then
            red "无效端口: $hub_port"; return 1
        fi
        if [ ! -f "$HUB_ENV" ] && port_in_use "$hub_port" tcp; then
            red "tcp/$hub_port 已被占用, 请更换端口"; return 1
        fi

        echo
        echo "选择 GitHub 高星 (>1k★) 主流分流规则集:"
        echo "  1. MetaCubeX/meta-rules-dat (5.8k+★) 官方 .mrs 二进制规则集 [推荐: Mihomo 内存最低/速度最快]"
        echo "  2. Loyalsoldier/clash-rules (29.6k+★) + blackmatrix7/ios_rule_script (28.8k+★) 经典 YAML 规则集"
        read -rp "请选择 [1/2, 回车默认 1]: " rc_sel
        case ${rc_sel:-1} in
            2) rule_prof=loyalsoldier ;;
            *) rule_prof=meta-mrs ;;
        esac

        if ask_yn "若本机也安装了 sing-box, 是否自动将本机节点合并进统一 YAML? [Y/n]" y; then
            inc_local=1
        else
            inc_local=0
        fi
    fi

    [ -n "${push_tok:-}" ] || push_tok=$(rand_alnum 32)
    [ -n "${sub_tok:-}" ]  || sub_tok=$(rand_alnum 32)

    local hub_tmp
    hub_tmp=$(umask 077; mktemp "$HUB_DIR/.hub-env.XXXXXX") || return 1
    chmod 600 "$hub_tmp"
    cat >"$hub_tmp" <<EOF
HUB_BIND=$hub_bind
HUB_PORT=$hub_port
HUB_PUSH_TOKEN=$push_tok
HUB_SUB_TOKEN=$sub_tok
HUB_SUB_NAME=$sub_name
HUB_SUB_INTERVAL=$sub_interval
HUB_RULE_PROFILE=$rule_prof
HUB_RULE_CDN=$rule_cdn
HUB_INCLUDE_LOCAL=$inc_local
HUB_TLS_CERT=$tls_cert
HUB_TLS_KEY=$tls_key
EOF
    mv -f "$hub_tmp" "$HUB_ENV"

    # 若本机已安装 sing-box 且尚未按地区命名, 自动生成带 GeoIP 地区的本机 YAML 便于地区分组
    if [ "$inc_local" = 1 ] && [ -f "$CONF_DIR/inbounds.json" ] && [ ! -f "$SYNC_ENV" ]; then
        local local_geo; local_geo=$(detect_geo_node_name)
        mkdir -p "$WORK_DIR"
        (umask 077; printf 'SYNC_MODE=local\nNODE_NAME=%s\nHUB_AUTO_PUSH=0\n' "$local_geo" >"$SYNC_ENV")
        build_node_artifacts --no-push || true
    fi

    write_hub_service
    open_ports "${hub_port}/tcp"
    svc_enable_now q-plus-hub
    svc_restart q-plus-hub || true
    sleep 2

    if ! svc_is_active q-plus-hub; then
        red "q-plus-hub 服务启动失败, 请查看日志: $HUB_LOG"
        [ "$INIT_SYS" = systemd ] && journalctl -u q-plus-hub -n 20 --no-pager 2>/dev/null || true
        return 1
    fi

    hub_merge_now quiet || true
    green "多 VPS 汇总中心 (q-plus-hub) 部署并启动成功!"
    if [ "$mode" != auto ]; then
        echo
        hub_show_info
    fi
}

hub_merge_now() { # hub_merge_now [quiet]
    local mode=${1:-verbose} old_hash="" new_hash=""
    [ -f "$HUB_ENV" ] || { [ "$mode" != quiet ] && red "本机尚未初始化汇总中心"; return 1; }
    [ -f "$HUB_SCRIPT" ] && command -v sha256sum >/dev/null 2>&1 && old_hash=$(sha256sum "$HUB_SCRIPT" | awk '{print $1}')
    ensure_hub_script
    command -v sha256sum >/dev/null 2>&1 && new_hash=$(sha256sum "$HUB_SCRIPT" | awk '{print $1}')
    if [ -n "$old_hash" ] && [ "$old_hash" != "$new_hash" ] && svc_is_active q-plus-hub; then
        svc_restart q-plus-hub >/dev/null 2>&1 || true
    fi
    local out
    out=$(python3 "$HUB_SCRIPT" merge 2>&1) || {
        [ "$mode" != quiet ] && red "合并 YAML 失败: $out"
        return 1
    }
    if [ "$mode" != quiet ]; then
        local tn tp rp
        tn=$(jq -r '.total_nodes // 0' <<<"$out" 2>/dev/null || echo "?")
        tp=$(jq -r '.total_proxies // 0' <<<"$out" 2>/dev/null || echo "?")
        rp=$(jq -r '.rule_profile // "meta-mrs"' <<<"$out" 2>/dev/null || echo "meta-mrs")
        green "合并完成: 已聚合 ${tn} 台 VPS 共 ${tp} 条代理 (规则集: ${rp})"
        echo "  输出文件: $HUB_MERGED_YAML"
    fi
}

# 一键汇总所有 YAML 并更新订阅: 刷新本机 YAML -> 清理本机重复旧副本 -> 更新引擎并合并全部 YAML -> 重启服务 -> 节点连通性探活
hub_sync_and_update_all() {
    [ -f "$HUB_ENV" ] || { red "本机尚未初始化汇总中心 (请先选 1 部署)"; return 1; }
    ui_banner "Q-PLUS Hub  ·  一键汇总所有 YAML 并更新订阅" "刷新本机 · 聚合全部节点 · 探活校验 · 重载服务"

    local inc_local local_stem=""
    inc_local=$(env_get "$HUB_ENV" HUB_INCLUDE_LOCAL 1)
    if [ "$inc_local" = 1 ] && [ -f "$CONF_DIR/inbounds.json" ]; then
        purple "[1/4] 正在刷新本机最新 clash-meta.yaml (检测最新公网 IP / SNI / 凭据) ..."
        CACHED_IP=""
        if build_node_artifacts --no-push; then
            green "  ✓ 本机节点 YAML 已刷新: $CLASH_FILE"
        else
            yellow "  ! 本机节点 YAML 刷新失败, 将继续汇总已有文件"
        fi
        local_stem=$(get_hostname)
        if [ -f "$SYNC_ENV" ]; then
            local sn; sn=$(env_get "$SYNC_ENV" NODE_NAME "")
            [ -n "$sn" ] && local_stem=$sn
        fi
        if [ -n "$local_stem" ] && [ -f "$HUB_NODES_DIR/${local_stem}.yaml" ]; then
            rm -f "$HUB_NODES_DIR/${local_stem}.yaml" "$HUB_NODES_DIR/${local_stem}.meta" 2>/dev/null || true
            yellow "  已清理 $HUB_NODES_DIR/${local_stem}.yaml 旧副本 (已改为始终优先合并最新 $CLASH_FILE)"
        fi
    else
        purple "[1/4] 本机未启用本机节点收录或未安装 sing-box, 直接汇总 $HUB_NODES_DIR/*.yaml ..."
    fi

    purple "[2/4] 正在更新汇总引擎并聚合全部 YAML 文件 ..."
    ensure_hub_script
    local out tn tp rp
    out=$(python3 "$HUB_SCRIPT" merge 2>&1) || {
        red "汇总合并 YAML 失败: $out"
        return 1
    }
    tn=$(jq -r '.total_nodes // 0' <<<"$out" 2>/dev/null || echo "?")
    tp=$(jq -r '.total_proxies // 0' <<<"$out" 2>/dev/null || echo "?")
    rp=$(jq -r '.rule_profile // "meta-mrs"' <<<"$out" 2>/dev/null || echo "meta-mrs")
    green "  ✓ 汇总完成: 共聚合 ${tn} 个 YAML 源、${tp} 条代理 (规则集: ${rp}, 负载均衡已启用主动健康检查)"

    purple "[3/4] 正在重启 q-plus-hub 订阅服务并刷新 ETag ..."
    svc_restart q-plus-hub >/dev/null 2>&1 || true
    sleep 1
    if svc_is_active q-plus-hub; then
        green "  ✓ q-plus-hub 服务运行正常"
    else
        red "  ✗ q-plus-hub 服务重启失败, 请查看日志: $HUB_LOG"
    fi

    purple "[4/4] 正在汇总节点明细并快速探活各源 TCP (Reality) 端口 (超时 2s) ..."
    python3 - "$out" <<'PY_PROBE' || true
import concurrent.futures, json, pathlib, re, socket, sys, time

data = json.loads(sys.argv[1])
nodes = data.get("nodes") or []
if not nodes:
    print("  (当前未发现任何可汇总的节点 YAML)")
    sys.exit(0)

def parse_tcp_target(path_str):
    p = pathlib.Path(path_str)
    if not p.is_file():
        return None, None
    txt = p.read_text(encoding="utf-8", errors="replace")
    # 优先提取 vless (TCP) 的 server 和 port 进行快速 TCP 连通性探活
    blocks = re.split(r"\n(?=\s*-\s+name:)", txt)
    for b in blocks:
        if re.search(r"type\s*:\s*[\"']?vless[\"']?", b):
            ms = re.search(r"server\s*:\s*[\"']?([^\s\"'#]+)[\"']?", b)
            mp = re.search(r"port\s*:\s*([0-9]+)", b)
            if ms and mp:
                return ms.group(1), int(mp.group(1))
    ms = re.search(r"server\s*:\s*[\"']?([^\s\"'#]+)[\"']?", txt)
    mp = re.search(r"port\s*:\s*([0-9]+)", txt)
    if ms and mp:
        return ms.group(1), int(mp.group(1))
    return None, None

def probe(item):
    host, port = parse_tcp_target(item.get("file", ""))
    if not host or not port:
        return item, "SKIP", None, None, None
    t0 = time.monotonic()
    try:
        with socket.create_connection((host, port), timeout=2.0):
            ms = int((time.monotonic() - t0) * 1000)
            return item, "OK", ms, host, port
    except Exception:
        return item, "FAIL", None, host, port

dead = []
with concurrent.futures.ThreadPoolExecutor(max_workers=8) as ex:
    results = list(ex.map(probe, nodes))

for item, st, ms, host, port in results:
    name = item.get("node", "?")
    cnt = item.get("proxies", 0)
    src = "本机" if item.get("file", "") == "/etc/sing-box/clash-meta.yaml" else "nodes"
    if st == "OK":
        print(f"  \033[1;32m●\033[0m {name:<22} 代理:{cnt:<2}  来源:{src:<5}  TCP({host}:{port}) \033[1;32m正常 {ms}ms\033[0m")
    elif st == "FAIL":
        dead.append(name)
        print(f"  \033[1;31m●\033[0m {name:<22} 代理:{cnt:<2}  来源:{src:<5}  TCP({host}:{port}) \033[1;31m超时/不可达\033[0m")
    else:
        print(f"  \033[1;33m●\033[0m {name:<22} 代理:{cnt:<2}  来源:{src:<5}  (无 TCP 探活目标)")

if dead:
    print("")
    print(f"  \033[1;33m⚠ 检测到 {len(dead)} 台节点 TCP 探活超时 ({', '.join(dead)}): 若为已下线/换 IP 残留的僵尸节点,\033[0m")
    print("  \033[1;33m  请进入菜单 33 -> 3 移除失效节点 (或检查对应 VPS 安全组 TCP 端口是否放行)!\033[0m")
PY_PROBE

    local hub_port sub_tok tls_cert tls_key scheme=http ip
    hub_port=$(env_get "$HUB_ENV" HUB_PORT 18888)
    sub_tok=$(env_get "$HUB_ENV" HUB_SUB_TOKEN "")
    tls_cert=$(env_get "$HUB_ENV" HUB_TLS_CERT "")
    tls_key=$(env_get "$HUB_ENV" HUB_TLS_KEY "")
    [ -n "$tls_cert" ] && [ -n "$tls_key" ] && [ -f "$tls_cert" ] && [ -f "$tls_key" ] && scheme=https
    ip=$(get_ip); [ -n "$ip" ] || ip='<汇总VPS_IP>'
    echo
    ui_hr light
    green "最新订阅已生效! 请在 Clash Verge Rev / FlClash / Mihomo / v2rayNG 中点击「更新订阅」:"
    echo "  通用订阅 (自动识别 Clash/v2rayNG): ${scheme}://${ip}:${hub_port}/sub/${sub_tok}"
    echo "  v2rayNG 专用 Base64 订阅:          ${scheme}://${ip}:${hub_port}/sub/${sub_tok}?format=v2ray"
    echo "  手机浏览器一键导入页 (v2rayNG):    ${scheme}://${ip}:${hub_port}/import/${sub_tok}"
}

hub_show_v2ray() {
    [ -f "$HUB_ENV" ] || { yellow "本机尚未初始化汇总中心 (可在菜单 33 中选 1 初始化)"; return 1; }
    [ -f "$HUB_DIR/merged.b64" ] || hub_merge_now quiet || true
    local v2_uris v2_cnt
    v2_uris=$(python3 -c '
import base64, pathlib, sys
p = pathlib.Path(sys.argv[1])
if not p.is_file():
    sys.exit(0)
raw = base64.b64decode(p.read_text(encoding="utf-8", errors="replace").strip() or b"").decode("utf-8", errors="replace")
ok = ("vless://", "hysteria2://", "hy2://", "trojan://", "ss://", "vmess://", "wireguard://")
lines = [l.strip() for l in raw.splitlines() if l.strip().lower().startswith(ok)]
print("\n".join(lines))
' "$HUB_DIR/merged.b64" 2>/dev/null || true)
    v2_cnt=$(printf '%s\n' "$v2_uris" | awk 'NF{c++} END{print c+0}')
    if [ -z "$v2_uris" ] || [ "$v2_cnt" -eq 0 ]; then
        yellow "当前未检测到可导出的 v2rayNG 兼容节点, 请先执行 sudo q hub update"
        return 1
    fi
    ui_banner "Q-PLUS Hub  ·  v2rayNG 全部兼容节点链接 (${v2_cnt} 条)" "整段复制 -> v2rayNG 点 + -> 从剪贴板导入"
    echo
    printf '%s\n' "$v2_uris"
    echo
    printf "  ${C_DIM}提示: 整段复制上方 ${v2_cnt} 行链接 -> 打开 v2rayNG -> 右上角 + -> 「从剪贴板导入」即可一次性导入全部节点 (免 HTTPS)。${C_RST}\n"
}

hub_show_qr() {
    [ -f "$HUB_ENV" ] || { yellow "本机尚未初始化汇总中心 (可在菜单 33 中选 1 初始化)"; return 1; }
    if ! command -v qrencode >/dev/null 2>&1; then
        pkg_install qrencode || { yellow "未能安装 qrencode, 请直接在手机浏览器打开导入页链接"; return 1; }
    fi
    [ -f "$HUB_DIR/merged.b64" ] || hub_merge_now quiet || true
    local hub_port sub_tok tls_cert tls_key scheme=http ip import_url v2_url v2_uris v2_cnt line label
    hub_port=$(env_get "$HUB_ENV" HUB_PORT 18888)
    sub_tok=$(env_get "$HUB_ENV" HUB_SUB_TOKEN "")
    tls_cert=$(env_get "$HUB_ENV" HUB_TLS_CERT "")
    tls_key=$(env_get "$HUB_ENV" HUB_TLS_KEY "")
    [ -n "$tls_cert" ] && [ -n "$tls_key" ] && [ -f "$tls_cert" ] && [ -f "$tls_key" ] && scheme=https
    ip=$(get_ip); [ -n "$ip" ] || { red "未能获取公网 IP, 无法生成二维码"; return 1; }
    import_url="${scheme}://${ip}:${hub_port}/import/${sub_tok}"
    v2_url="${scheme}://${ip}:${hub_port}/sub/${sub_tok}?format=v2ray"

    ui_banner "Q-PLUS Hub  ·  手机扫码一键导入 (v2rayNG / Clash)" "支持系统相机扫码与 v2rayNG 直接扫码"
    echo
    green "=== 1. 手机【系统相机 / 浏览器】扫码 -> 打开页面点绿色按钮一键导入全部节点 ==="
    yellow "  ⚠ 注意: 第 1 个码请用手机系统相机或浏览器扫 (不要用 v2rayNG 直接扫此码!)"
    echo "  ${import_url}"
    qrencode -t ANSIUTF8 -m 1 "$import_url" 2>/dev/null || qrencode -t UTF8 "$import_url" 2>/dev/null || true
    echo
    if [ "$scheme" = https ]; then
        green "=== 2. v2rayNG App 内「+ → 扫描二维码」直接导入 HTTPS 订阅 ==="
        echo "  ${v2_url}"
        qrencode -t ANSIUTF8 -m 1 "$v2_url" 2>/dev/null || qrencode -t UTF8 "$v2_url" 2>/dev/null || true
    else
        v2_uris=$(python3 -c '
import base64, pathlib, sys
p = pathlib.Path(sys.argv[1])
if not p.is_file():
    sys.exit(0)
raw = base64.b64decode(p.read_text(encoding="utf-8", errors="replace").strip() or b"").decode("utf-8", errors="replace")
ok = ("vless://", "hysteria2://", "hy2://", "trojan://", "ss://", "vmess://", "wireguard://")
lines = [l.strip() for l in raw.splitlines() if l.strip().lower().startswith(ok)]
print("\n".join(lines))
' "$HUB_DIR/merged.b64" 2>/dev/null || true)
        v2_cnt=$(printf '%s\n' "$v2_uris" | awk 'NF{c++} END{print c+0}')
        if [ -n "$v2_uris" ] && [ "${#v2_uris}" -le 700 ]; then
            green "=== 2. v2rayNG App 内「+ → 扫描二维码」直接导入全部 ${v2_cnt} 条节点 (HTTP 专用, 免 HTTPS) ==="
            qrencode -t ANSIUTF8 -m 1 "$v2_uris" 2>/dev/null || qrencode -t UTF8 "$v2_uris" 2>/dev/null || true
        elif [ -n "$v2_uris" ]; then
            green "=== 2. v2rayNG App 内「+ → 扫描二维码」逐节点高清直扫 (共 ${v2_cnt} 条, 免 HTTPS) ==="
            printf "  ${C_DIM}(如需一次性导入全部 ${v2_cnt} 条节点, 可用系统浏览器扫第 1 个码点绿色按钮, 或运行 sudo q hub v2ray 复制全部链接从剪贴板导入)${C_RST}\n"
            while IFS= read -r line; do
                [ -n "$line" ] || continue
                label=${line##*#}
                echo
                skyblue "--- ${label} ---"
                qrencode -t ANSIUTF8 -m 1 "$line" 2>/dev/null || qrencode -t UTF8 "$line" 2>/dev/null || true
            done <<<"$v2_uris"
        else
            yellow "当前未找到可生成二维码的 v2rayNG 节点, 请先执行 sudo q hub update"
        fi
    fi
}

hub_show_info() {
    [ -f "$HUB_ENV" ] || { yellow "本机尚未初始化汇总中心 (可在菜单 33 中选 1 初始化)"; return 1; }
    local hub_port push_tok sub_tok rule_prof tls_cert tls_key scheme=http ip sub_name sub_title v2_url v2_url_enc v2_deep
    hub_port=$(env_get "$HUB_ENV" HUB_PORT 18888)
    push_tok=$(env_get "$HUB_ENV" HUB_PUSH_TOKEN "")
    sub_tok=$(env_get "$HUB_ENV" HUB_SUB_TOKEN "")
    rule_prof=$(env_get "$HUB_ENV" HUB_RULE_PROFILE meta-mrs)
    sub_name=$(env_get "$HUB_ENV" HUB_SUB_NAME Q-PLUS.yaml)
    sub_title=${sub_name%.yaml}
    tls_cert=$(env_get "$HUB_ENV" HUB_TLS_CERT "")
    tls_key=$(env_get "$HUB_ENV" HUB_TLS_KEY "")
    if [ -n "$tls_cert" ] && [ -n "$tls_key" ] && [ -f "$tls_cert" ] && [ -f "$tls_key" ]; then
        scheme=https
    fi
    ip=$(get_ip); [ -n "$ip" ] || ip='<汇总VPS_IP>'
    v2_url="${scheme}://${ip}:${hub_port}/sub/${sub_tok}?format=v2ray"
    v2_url_enc=$(python3 -c 'import sys,urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$v2_url" 2>/dev/null || true)
    v2_deep=""
    if [ "$scheme" = https ] && [ -n "$v2_url_enc" ]; then
        v2_deep="v2rayng://install-sub?url=${v2_url_enc}#${sub_title}"
    fi

    ui_banner "Q-PLUS 多 VPS 汇总中心接入信息" "规则集: ${rule_prof:-meta-mrs}"
    printf "  ${C_DIM}服务状态${C_RST}    %s  (协议: %s, 端口: tcp/%s)\n" "$(svc_is_active q-plus-hub && echo "${C_GREEN}运行中${C_RST}" || echo "${C_RED}未运行${C_RST}")" "$scheme" "$hub_port"
    printf "  ${C_DIM}合并文件${C_RST}    %s (Clash YAML) / %s (v2rayNG Base64)\n" "$HUB_MERGED_YAML" "$HUB_DIR/merged.b64"
    printf "  ${C_DIM}节点目录${C_RST}    %s\n" "$HUB_NODES_DIR"
    ui_hr light
    green "=== 1. 📱 客户端一键订阅地址 (Clash Verge Rev / FlClash / Mihomo / v2rayNG / Shadowrocket) ==="
    echo "  [手机浏览器一键导入页 (最推荐: 支持 v2rayNG / Clash / Shadowrocket 一键导入, HTTP/HTTPS 通用)]:"
    echo "  ${scheme}://${ip}:${hub_port}/import/${sub_tok}"
    echo
    echo "  [通用订阅 (Clash/Mihomo 返回 YAML, v2rayNG 自动返回 Base64)]:"
    echo "  ${scheme}://${ip}:${hub_port}/sub/${sub_tok}"
    echo
    echo "  [v2rayNG / v2rayN 专用 Base64 订阅地址]:"
    echo "  ${v2_url}"
    if [ "$scheme" = http ]; then
        printf "  ${C_YELLOW}v2rayNG 提示: HTTP 协议下 v2rayNG 默认拦截公网 HTTP 订阅; 推荐手机浏览器打开上方 /import/ 页点绿色按钮一键导入，或运行 sudo q hub v2ray 复制节点回 v2rayNG「从剪贴板导入」; 如需 HTTP 自动更新订阅请在 v2rayNG 左上角「订阅分组 -> +」打开「允许不安全的 HTTP 地址」。${C_RST}\n"
    elif [ -n "$v2_deep" ]; then
        echo
        echo "  [v2rayNG HTTPS 订阅一键导入深链]:"
        echo "  ${v2_deep}"
    fi
    printf "  ${C_DIM}提示: 运行 ${C_CYAN}sudo q hub qr${C_DIM} 可在终端展示手机相机与 v2rayNG 直扫二维码。${C_RST}\n"
    echo
    green "=== 2. 🖥️ 其他 VPS 傻瓜式一键加入命令 (直接整行复制粘贴到任意其他 VPS 回车即可!) ==="
    echo "  [新 VPS 全自动部署并自动按地区命名加入]:"
    echo "  curl -fsSL ${SCRIPT_URL} | sudo bash -s -- join \"${scheme}://${ip}:${hub_port}\" \"${push_tok}\""
    echo
    echo "  [已装好 Q-PLUS 的 VPS 2 秒绑定并立即推送 (亦可通过 HUB_TOKEN=... sudo -E q join 避免命令行历史记录)]:"
    echo "  sudo q join \"${scheme}://${ip}:${hub_port}\" \"${push_tok}\""
    echo
    yellow "安全提示: 请放行云安全组 tcp/${hub_port}; 如需 HTTPS 加密订阅, 建议配置 Caddy / Nginx 反代本机 127.0.0.1:${hub_port} 或在 hub.env 配置 HUB_TLS_CERT/HUB_TLS_KEY。"
}

hub_manage_nodes() {
    [ -f "$HUB_ENV" ] || { red "本机尚未初始化汇总中心"; return 1; }
    local files=() f idx=1 c target
    while IFS= read -r f; do
        [ -n "$f" ] && files+=("$f")
    done < <(find "$HUB_NODES_DIR" -maxdepth 1 -name '*.yaml' 2>/dev/null | sort)

    ui_banner "汇总中心已收录 VPS 节点列表" "共 ${#files[@]} 台远端 VPS"
    if [ "${#files[@]}" -eq 0 ]; then
        yellow "  暂无远端 VPS 推送记录 (若本机已安装 sing-box 且开启本机收录, 本机节点已包含在 merged.yaml 中)"
        return 0
    fi
    for f in "${files[@]}"; do
        local stem meta_f cnt ts src_ip
        stem=$(basename "$f" .yaml)
        meta_f="${f%.yaml}.meta"
        cnt=$(awk '/^proxies:/{f=1;next} /^[^[:space:]]/{f=0} f&&/^[[:space:]]+-[[:space:]]+(\{.*name:|name:)/{c++} END{print c+0}' "$f" 2>/dev/null || echo 0)
        cnt=${cnt:-0}
        ts="未知"; src_ip="-"
        if [ -f "$meta_f" ] && command -v jq >/dev/null 2>&1; then
            ts=$(jq -r '.updated_at // "未知"' "$meta_f" 2>/dev/null)
            src_ip=$(jq -r '.source_ip // "-"' "$meta_f" 2>/dev/null)
        fi
        printf "  %2d. %-18s  代理数: %-2s  来源: %-16s  更新时间: %s\n" "$idx" "$stem" "$cnt" "$src_ip" "$ts"
        idx=$((idx + 1))
    done
    echo
    read -rp "输入编号删除已下线 VPS 节点并重新合并 (直接回车返回): " c
    if [[ $c =~ ^[0-9]+$ ]] && [ "$c" -ge 1 ] && [ "$c" -le "${#files[@]}" ]; then
        target=${files[$((c - 1))]}
        local del_name; del_name=$(basename "$target" .yaml)
        if ask_yn "确认移除节点 [$del_name] 并立即重新合并 merged.yaml? [y/N]" n; then
            rm -f "$target" "${target%.yaml}.meta"
            hub_merge_now
        fi
    fi
}

hub_switch_rules() {
    [ -f "$HUB_ENV" ] || { red "本机尚未初始化汇总中心"; return 1; }
    local cur c new_p
    cur=$(env_get "$HUB_ENV" HUB_RULE_PROFILE meta-mrs)
    echo "当前分流规则集: $cur"
    echo "  1. meta-mrs     — MetaCubeX/meta-rules-dat (5.8k+★) 官方 .mrs 二进制规则集 [推荐]"
    echo "  2. loyalsoldier — Loyalsoldier/clash-rules (29.6k+★) + blackmatrix7/ios_rule_script (28.8k+★)"
    read -rp "请选择 [1/2, 回车取消]: " c
    case $c in
        1) new_p=meta-mrs ;;
        2) new_p=loyalsoldier ;;
        *) return 0 ;;
    esac
    kv_set "$HUB_ENV" HUB_RULE_PROFILE "$new_p" 600
    hub_merge_now
    green "已切换分流规则集为: $new_p, 客户端刷新订阅即可生效!"
}

uninstall_hub() {
    ask_yn "确认卸载多 VPS 汇总中心 (删除服务、收录的节点文件与 merged.yaml)? [y/N]" n || return 0
    local old_hp=""
    [ -f "$HUB_ENV" ] && old_hp=$(env_get "$HUB_ENV" HUB_PORT "")
    [ -n "$old_hp" ] && close_ports "${old_hp}/tcp"
    svc_disable_now q-plus-hub
    if [ "$INIT_SYS" = systemd ]; then
        rm -f /etc/systemd/system/q-plus-hub.service
        systemctl daemon-reload
    else
        rm -f /etc/init.d/q-plus-hub
    fi
    rm -rf "$HUB_DIR" "$HUB_SCRIPT" "$HUB_LOG"
    green "多 VPS 汇总中心已彻底卸载"
}

hub_rotate_tokens() {
    [ -f "$HUB_ENV" ] || { red "本机尚未初始化汇总中心"; return 1; }
    ask_yn "将重新生成订阅密钥 (HUB_SUB_TOKEN) 与推送密钥 (HUB_PUSH_TOKEN), 旧链接立即失效。继续? [y/N]" n || return 0
    kv_set "$HUB_ENV" HUB_SUB_TOKEN "$(rand_alnum 32)" 600
    kv_set "$HUB_ENV" HUB_PUSH_TOKEN "$(rand_alnum 32)" 600
    svc_restart q-plus-hub >/dev/null 2>&1 || true
    green "汇总中心订阅密钥与推送密钥已全部轮换!"
    hub_show_info
}

hub_sync_menu() {
    while true; do
        clear
        local role_hint="未配置"
        [ -f "$HUB_ENV" ] && role_hint="汇总中心 (Hub)"
        [ -f "$SYNC_ENV" ] && { [ "$role_hint" = "未配置" ] && role_hint="节点端 (Spoke)" || role_hint="Hub + 节点端"; }
        ui_banner "Q-PLUS  ·  多 VPS 节点自动同步与 YAML 汇总中心" "本机角色: ${role_hint}"
        echo
        ui_sec "汇总中心端 (在一台主 VPS 上启用)" "合并多机 YAML + >1k★ GitHub 主流分流 + 订阅服务"
        ui_row1 1 "部署 / 配置汇总中心 (Hub)"     "开启推送接收与统一 Mihomo YAML 订阅服务" "accent" 30
        ui_row1 2 "查看订阅链接、v2rayNG 导入页"  "获取 Clash/v2rayNG 订阅 URL、手机一键导入页与二维码" "" 30
        ui_row1 3 "管理已汇总的 VPS 节点"         "查看各台 VPS 上报状态、移除下线节点" "" 30
        ui_row1 4 "一键汇总所有 YAML 并更新订阅"  "刷新本机 YAML + 聚合全部节点 + 探活校验 + 重启订阅服务" "accent" 30
        ui_row1 5 "切换 GitHub 高星分流规则集"    "MetaCubeX .mrs (5.8k★) / Loyalsoldier+blackmatrix7 (29k★)" "" 30
        ui_row1 6 "轮换订阅与推送密钥 (rotate)"   "重新生成 HUB_SUB_TOKEN 与 HUB_PUSH_TOKEN, 旧链接立即失效" "" 30
        ui_row1 7 "卸载汇总中心 (Hub)"            "停止并删除汇总服务与 merged.yaml" "danger" 30
        echo
        ui_sec "节点端 (在每台代理 VPS 上启用)" "安装/改端口/重置密钥/换 SNI 时自动推送 YAML"
        ui_row1 8 "绑定汇总中心 (开启自动同步)"   "支持 HTTP Token 推送或 SSH/SCP 免密推送" "accent" 30
        ui_row1 9 "立即刷新并推送本机 YAML"       "重新检测 IP、更新 clash-meta.yaml 并推送" "" 30
        ui_row1 10 "取消本机自动同步"             "移除 sync.env, 停止向汇总中心推送" "danger" 30
        echo
        ui_row1 0 "返回主菜单" "" "muted"
        ui_hr light
        read -rp "$(printf " ${C_CYAN}▸${C_RST} 请选择 [0-10]: ")" hc || return 0
        echo
        case $hc in
            1)  init_hub; pause ;;
            2)  hub_show_info; echo; ask_yn "是否在终端显示手机扫码一键导入二维码 (v2rayNG / Clash)? [y/N]" n && hub_show_qr; pause ;;
            3)  hub_manage_nodes; pause ;;
            4)  hub_sync_and_update_all; pause ;;
            5)  hub_switch_rules; pause ;;
            6)  hub_rotate_tokens; pause ;;
            7)  uninstall_hub; pause ;;
            8)  setup_node_sync; pause ;;
            9)  CACHED_IP=""; build_node_artifacts --no-push && push_node_yaml manual; pause ;;
            10) disable_node_sync; pause ;;
            0)  return ;;
            *)  red "无效选择"; sleep 1 ;;
        esac
    done
}

# ============================================================================
# 查看当前需要开放的端口与协议 (实时检测监听状态 + 可一键放行本机防火墙)
# ============================================================================
show_required_ports() { # show_required_ports [brief]
    local mode=${1:-full}
    load_state
    local req_rules=() rows=0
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
        tp_p=$(env_get "$TP_ENV" TP_PORT "")
        tp_sp=$(env_get "$TP_ENV" TP_STATS_PORT "")
        if [ -n "$tp_p" ]; then
            req_rules+=("${tp_p}/tcp")
            port_row "$tp_p" "TCP" "Teleproxy (MTProto)" "tcp" "$C_GREEN" "[必须放行]" 0
            rows=$((rows + 1))
        fi
        if [ -n "$tp_sp" ]; then
            if port_exposed_nonlocal "$tp_sp"; then
                port_row "$tp_sp" "TCP" "Teleproxy (本地统计)" "tcp" "$C_RED" "[风险: 检测到非回环监听]" 0
            else
                port_row "$tp_sp" "TCP" "Teleproxy (本地统计)" "tcp" "$C_DIM" "[仅本机, 勿开放公网]" 1
            fi
            rows=$((rows + 1))
        fi
    fi

    # 3. AdGuardHome
    if [ -d "$AGH_DIR" ] || [ -f "$AGH_DIR/AdGuardHome.yaml" ]; then
        local agh_wp=${AGH_WEB_PORT:-3000} agh_dp=${AGH_DNS_PORT:-5353} agh_waddr="" agh_lhost=""
        if [ -f "$AGH_DIR/AdGuardHome.yaml" ]; then
            local yp yd
            agh_waddr=$(awk '/^http:/{f=1;next} /^[^[:space:]]/{f=0} f&&/^[[:space:]]+address:/{gsub(/["'\''[:space:]]/,"",$2); print $2; exit}' "$AGH_DIR/AdGuardHome.yaml")
            agh_lhost=$(awk '/^bind_host:/{gsub(/["'\''[:space:]]/,"",$2); print $2; exit}' "$AGH_DIR/AdGuardHome.yaml")
            yp=${agh_waddr##*:}
            [ -z "$yp" ] && yp=$(awk '/^bind_port:/{gsub(/["'\''[:space:]]/,"",$2); print $2; exit}' "$AGH_DIR/AdGuardHome.yaml")
            yd=$(awk '/^dns:/{f=1;next} /^[^[:space:]]/{f=0} f&&/^[[:space:]]+port:/{gsub(/["'\''[:space:]]/,"",$2); print $2; exit}' "$AGH_DIR/AdGuardHome.yaml")
            [[ $yp =~ ^[0-9]+$ ]] && agh_wp=$yp
            [[ $yd =~ ^[0-9]+$ ]] && agh_dp=$yd
        fi
        if ! port_exposed_nonlocal "$agh_wp" && { [[ $agh_waddr == 127.* || $agh_waddr == "[::1]:"* || $agh_waddr == localhost:* ]] || [[ -z $agh_waddr && $agh_lhost == 127.* ]]; }; then
            port_row "$agh_wp" "TCP" "AdGuardHome (Web 面板)" "tcp" "$C_DIM" "[仅本机, 仅限SSH隧道]" 1
        else
            port_row "$agh_wp" "TCP" "AdGuardHome (Web 面板)" "tcp" "$C_RED" "[风险: 请运行 q agh-lock]" 0
        fi
        if port_exposed_nonlocal "$agh_dp"; then
            port_row "$agh_dp" "TCP/UDP" "AdGuardHome (本地 DNS)" "tcp/udp" "$C_RED" "[风险: 请运行 q agh-lock]" 0
        else
            port_row "$agh_dp" "TCP/UDP" "AdGuardHome (本地 DNS)" "tcp/udp" "$C_DIM" "[仅本机, 勿开放公网]" 1
        fi
        rows=$((rows + 1))
    fi

    # 4. 多 VPS 汇总中心 (q-plus-hub)
    if [ -f "$HUB_ENV" ]; then
        local hub_p hub_b
        hub_p=$(env_get "$HUB_ENV" HUB_PORT "")
        hub_b=$(env_get "$HUB_ENV" HUB_BIND 0.0.0.0)
        if [ -n "$hub_p" ]; then
            case $hub_b in
                127.*|"::1"|"[::1]"|"localhost")
                    port_row "$hub_p" "TCP" "Q-PLUS Hub (多机汇总)" "tcp" "$C_DIM" "[仅本机, 由反代暴露HTTPS]" 1
                    ;;
                *)
                    req_rules+=("${hub_p}/tcp")
                    port_row "$hub_p" "TCP" "Q-PLUS Hub (多机汇总)" "tcp" "$C_GREEN" "[必须放行, 接收同步与订阅]" 0
                    ;;
            esac
            rows=$((rows + 1))
        fi
    fi

    if [ "$rows" -eq 0 ]; then
        yellow "当前未检测到已安装的代理或管理服务, 暂无需要开放的端口。"
        return 0
    fi

    echo
    if [ "${#req_rules[@]}" -gt 0 ]; then
        green "云安全组 / 防火墙【必须放行】汇总: ${req_rules[*]}"
    fi

    local fw_state="未启用 (系统内无 ufw/firewalld 拦截)"
    if command -v ufw >/dev/null 2>&1 && LC_ALL=C ufw status 2>/dev/null | grep -q '^Status: active'; then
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
# 一键健康与安全自检诊断 (参考 9seconds/mtg doctor & kejilion/sh)
# ============================================================================
run_doctor() {
    load_state
    local pass=0 warn=0 fail=0
    doc_ok()   { printf "  ${C_GREEN}[PASS]${C_RST} %s\n" "$*"; pass=$((pass + 1)); }
    doc_warn() { printf "  ${C_YELLOW}[WARN]${C_RST} %s\n" "$*"; warn=$((warn + 1)); }
    doc_fail() { printf "  ${C_RED}[FAIL]${C_RST} %s\n" "$*"; fail=$((fail + 1)); }

    ui_banner "Q-PLUS v${SCRIPT_VERSION}  ·  端到端健康与安全诊断 (doctor)" "自动检测服务 / 安全 / DNS / BBR / 流量"

    # 1. 核心服务与配置校验
    echo
    ui_sec "1. 核心服务与配置校验"
    if [ -x "$SB_BIN" ]; then
        if "$SB_BIN" check -C "$CONF_DIR" >/dev/null 2>&1; then
            doc_ok "sing-box 配置语法校验通过 ($("$SB_BIN" version 2>/dev/null | awk 'NR==1{print $3}'))"
        else
            doc_fail "sing-box 配置语法校验失败 ($SB_BIN check -C $CONF_DIR)"
        fi
        if svc_is_active sing-box; then
            doc_ok "sing-box 服务运行中 (DNS 模式: $(cat "$WORK_DIR/dns.active" 2>/dev/null || echo system))"
        else
            doc_fail "sing-box 服务未运行"
        fi
    else
        doc_warn "sing-box 尚未安装"
    fi

    if [ -d "$AGH_DIR" ]; then
        if svc_is_active AdGuardHome; then
            doc_ok "AdGuardHome 服务运行中"
        else
            doc_fail "AdGuardHome 服务未运行"
        fi
    else
        doc_warn "AdGuardHome 尚未安装"
    fi

    if [ -f "$TP_ENV" ] && command -v docker >/dev/null 2>&1; then
        local tp_st
        tp_st=$(docker inspect -f '{{.State.Status}}' "$TP_NAME" 2>/dev/null || echo missing)
        if [ "$tp_st" = running ]; then
            doc_ok "Teleproxy 容器运行中"
        else
            doc_fail "Teleproxy 容器状态异常: $tp_st"
        fi
    fi

    # 2. 网络暴露安全审计
    echo
    ui_sec "2. 网络端口暴露与安全审计"
    if [ -d "$AGH_DIR" ]; then
        if [ -f "$AGH_DIR/AdGuardHome.yaml" ]; then
            local doc_wp doc_dp
            doc_wp=$(awk '/^http:/{f=1;next} /^[^[:space:]]/{f=0} f&&/^[[:space:]]+address:/{gsub(/["'\''[:space:]]/,"",$2); sub(/.*:/,"",$2); print $2; exit}' "$AGH_DIR/AdGuardHome.yaml")
            [ -z "$doc_wp" ] && doc_wp=$(awk '/^bind_port:/{gsub(/["'\''[:space:]]/,"",$2); print $2; exit}' "$AGH_DIR/AdGuardHome.yaml")
            doc_dp=$(awk '/^dns:/{f=1;next} /^[^[:space:]]/{f=0} f&&/^[[:space:]]+port:/{gsub(/["'\''[:space:]]/,"",$2); print $2; exit}' "$AGH_DIR/AdGuardHome.yaml")
            [[ $doc_wp =~ ^[0-9]+$ ]] && AGH_WEB_PORT=$doc_wp
            [[ $doc_dp =~ ^[0-9]+$ ]] && AGH_DNS_PORT=$doc_dp
        fi
        if port_exposed_nonlocal "$AGH_DNS_PORT"; then
            doc_fail "安全风险: AdGuardHome DNS 端口 $AGH_DNS_PORT 暴露在非回环接口 (请立即运行 sudo q agh-lock)"
        elif port_listening_local_only "$AGH_DNS_PORT"; then
            doc_ok "AdGuardHome DNS 仅监听回环地址 :$AGH_DNS_PORT (无开放 DNS 风险)"
        else
            doc_warn "未检测到 AdGuardHome DNS 监听端口 $AGH_DNS_PORT"
        fi
        if port_exposed_nonlocal "$AGH_WEB_PORT"; then
            doc_fail "安全风险: AdGuardHome Web 面板 ($AGH_WEB_PORT) 暴露在非回环接口 (HTTP 明文, 请运行 sudo q agh-lock 锁定至 127.0.0.1)"
        elif port_listening_local_only "$AGH_WEB_PORT"; then
            doc_ok "AdGuardHome Web 面板仅监听本机回环 :$AGH_WEB_PORT (仅允许本地 / SSH 隧道访问)"
        else
            doc_warn "未检测到 AdGuardHome Web 面板监听端口 $AGH_WEB_PORT"
        fi
    fi
    if [ -f "$TP_ENV" ]; then
        local tp_sp
        tp_sp=$(env_get "$TP_ENV" TP_STATS_PORT "")
        if [ -n "$tp_sp" ]; then
            if port_exposed_nonlocal "$tp_sp"; then
                doc_warn "Teleproxy 统计端口 $tp_sp 暴露在非回环接口, 建议仅绑定 127.0.0.1"
            elif port_listening_local_only "$tp_sp"; then
                doc_ok "Teleproxy 统计端口 $tp_sp 仅本机可访问"
            else
                doc_warn "未检测到 Teleproxy 统计端口 $tp_sp 监听 (容器可能未运行)"
            fi
        fi
    fi

    # 3. 端到端 DNS 解析、拦截与调优核查
    echo
    ui_sec "3. AdGuardHome 端到端解析与去广告检测"
    if [ -d "$AGH_DIR" ] && svc_is_active AdGuardHome; then
        local ok_ip ad_ip
        if ! command -v dig >/dev/null 2>&1 && ! command -v nslookup >/dev/null 2>&1; then
            doc_warn "未安装 dig 或 nslookup, 跳过 DNS 解析与去广告测试"
        else
            ok_ip=$(dns_query_a "www.cloudflare.com" "$AGH_DNS_PORT")
            if [ -n "$ok_ip" ] && [ "$ok_ip" != "0.0.0.0" ]; then
                doc_ok "正常域名解析通过: www.cloudflare.com -> $ok_ip"
                ad_ip=$(dns_query_a "doubleclick.net" "$AGH_DNS_PORT")
                if [ -z "$ad_ip" ] || [ "$ad_ip" = "0.0.0.0" ]; then
                    doc_ok "去广告拦截生效: doubleclick.net -> ${ad_ip:-NXDOMAIN/空}"
                else
                    doc_warn "去广告测试域名 doubleclick.net 返回 $ad_ip (可能规则尚未订阅或仍在加载)"
                fi
            else
                doc_fail "正常域名解析异常: www.cloudflare.com -> ${ok_ip:-无响应} (已跳过广告拦截判定)"
            fi
        fi
        if [ -f "$(agh_curlrc_path)" ]; then
            agh_call GET /dns_info
            if [ "$AGH_CODE" = 200 ] && command -v jq >/dev/null 2>&1; then
                local rl opt um
                rl=$(jq -r '.ratelimit // -1' <<<"$AGH_BODY")
                opt=$(jq -r '.cache_optimistic // false' <<<"$AGH_BODY")
                um=$(jq -r '.upstream_mode // "load_balance"' <<<"$AGH_BODY")
                if [ "$rl" = "0" ] && [ "$opt" = "true" ]; then
                    doc_ok "AdGuardHome DNS 已优化 (ratelimit=0, optimistic_cache=true, mode=$um)"
                else
                    doc_warn "AdGuardHome DNS 未充分优化 (ratelimit=$rl, optimistic=$opt, mode=$um; 运行菜单 21 可自动应用调优)"
                fi
            elif [ "$AGH_CODE" != 200 ]; then
                doc_warn "AdGuardHome API /dns_info 查询失败 (HTTP $AGH_CODE, 请检查 $(agh_curlrc_path))"
            fi
        fi
    else
        doc_warn "AdGuardHome 未运行, 跳过 DNS 检测"
    fi

    # 4. Reality SNI 防回落偷跑审计与内核网络 (BBR + UDP 缓冲区)
    echo
    ui_sec "4. Reality 伪装安全审计 (防回落偷跑) 与内核加速"
    if [ -f "$CONF_DIR/inbounds.json" ] && command -v jq >/dev/null 2>&1; then
        local sni target mtd empty_sid ms cdn_risk doc_hdr_tmp=""
        sni=$(jq -r '.inbounds[] | select(.tag=="vless-reality") | .tls.server_name // empty' "$CONF_DIR/inbounds.json")
        target=$(jq -r '.inbounds[] | select(.tag=="vless-reality") | .tls.reality.handshake.server // empty' "$CONF_DIR/inbounds.json")
        mtd=$(jq -r '.inbounds[] | select(.tag=="vless-reality") | .tls.reality.max_time_difference // empty' "$CONF_DIR/inbounds.json")
        empty_sid=$(jq -r '[.inbounds[] | select(.tag=="vless-reality") | .tls.reality.short_id[]? | select(.=="")] | length' "$CONF_DIR/inbounds.json" 2>/dev/null || echo 0)
        if [ -n "$sni" ]; then
            doc_hdr_tmp=$(mktemp /tmp/.q-doc-hdr.XXXXXX 2>/dev/null || true)
            if ms=$(probe_reality_sni "$sni" "$doc_hdr_tmp"); then
                doc_ok "Reality SNI ($sni) 支持 TLS 1.3 且连通正常 (延迟 ${ms}ms)"
            else
                doc_fail "Reality SNI ($sni) TLS 1.3 探测失败, 建议通过菜单 7 或 q sni 切换伪装域名"
            fi
            if [ -n "$target" ] && [ "$target" != "$sni" ]; then
                doc_warn "Reality server_name ($sni) 与 handshake.server ($target) 不一致, 建议通过菜单 7 统一"
                [ -n "$doc_hdr_tmp" ] && : >"$doc_hdr_tmp"
            fi
            local check_host=${target:-$sni}
            if cdn_risk=$(check_sni_cdn_risk "$check_host" "$doc_hdr_tmp"); then
                doc_warn "安全风险: Reality Target ($check_host) 命中 ${cdn_risk}; 存在未认证回落流量被第三方偷跑风险, 请运行 sudo q sni 或菜单 7 更换非共享 CDN 域名"
            else
                doc_ok "Reality Target ($check_host) 未命中大型共享公共 CDN (降低未认证回落被滥用风险)"
            fi
            [ -n "$doc_hdr_tmp" ] && rm -f "$doc_hdr_tmp"
            if [ "${empty_sid:-0}" -gt 0 ]; then
                doc_warn "Reality short_id 包含空字符串 \"\", 建议通过菜单 5 重置凭据仅保留随机 short_id"
            fi
            if [ -n "$mtd" ]; then
                doc_ok "Reality 防重放时间窗已启用 (max_time_difference=${mtd})"
            else
                doc_warn "Reality 未启用 max_time_difference 防重放校验 (运行 sudo q harden 或菜单 7 即可自动补齐)"
            fi
            local doc_priv doc_pub_real doc_pub_yml
            doc_priv=$(jq -r '.inbounds[] | select(.tag=="vless-reality") | .tls.reality.private_key // empty' "$CONF_DIR/inbounds.json")
            if [ -n "$doc_priv" ] && doc_pub_real=$(derive_reality_pbk "$doc_priv"); then
                if [ -f "$CLASH_FILE" ]; then
                    doc_pub_yml=$(awk '/public-key:/{gsub(/["'\''[:space:]]/,"",$2); print $2; exit}' "$CLASH_FILE")
                    if [ "$doc_pub_real" = "$doc_pub_yml" ]; then
                        doc_ok "Reality 公私钥校验一致 (inbounds.json 私钥与 clash-meta.yaml 公钥严格匹配)"
                    else
                        doc_fail "Reality 公私钥不匹配! clash-meta.yaml 中的公钥已过时, 请运行 sudo q push 或 sudo q sub 自动校准修复"
                    fi
                fi
            fi
        fi
    fi

    local cc qdisc rmem_mb
    cc=$(cat /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null || echo "?")
    qdisc=$(cat /proc/sys/net/core/default_qdisc 2>/dev/null || echo "?")
    rmem_mb=$(( $(cat /proc/sys/net/core/rmem_max 2>/dev/null || echo 0) / 1048576 ))
    if [ "$cc" = bbr ] && [ "$rmem_mb" -ge 8 ]; then
        doc_ok "内核网络加速已生效: BBR (${qdisc}) | UDP rmem_max=${rmem_mb} MiB"
    else
        doc_warn "内核网络尚未充分调优 (cc=${cc}, qdisc=${qdisc}, rmem_max=${rmem_mb} MiB; 运行菜单 13 或 q bbr 优化)"
    fi

    # 5. 系统时钟同步 (对 Reality / Fake-TLS 至关重要) 与资源状态
    echo
    ui_sec "5. 时钟同步与系统资源"
    if command -v timedatectl >/dev/null 2>&1; then
        if timedatectl show -p NTPSynchronized --value 2>/dev/null | grep -qx yes \
            || timedatectl status 2>/dev/null | grep -qiE 'System clock synchronized: yes|NTP synchronized: yes'; then
            doc_ok "系统时钟已通过 NTP 同步 (避免 Reality / MTProto 握手因时间偏差失败)"
        else
            doc_warn "系统时钟未检测到 NTP 同步 (若偏差 >30秒 将导致 Reality / Teleproxy 连接失败)"
        fi
    else
        doc_warn "未安装 timedatectl, 无法自动检查 NTP 状态 (当前时间: $(date '+%F %T %Z'))"
    fi
    local mem_mb sw_mb
    mem_mb=$(get_mem_mb); sw_mb=$(get_swap_mb)
    if [ "$mem_mb" -le 1024 ] && [ "$sw_mb" -eq 0 ]; then
        doc_warn "小内存机器 (${mem_mb} MiB) 未开启 Swap, 建议运行菜单 12 防止 OOM"
    else
        doc_ok "内存 ${mem_mb} MiB / Swap ${sw_mb} MiB / 根分区剩余 $(get_disk_avail)"
    fi

    # 网卡累计流量与独立流量监控检查 (防范 Reality 回落偷跑流量不易察觉)
    local d_iface d_rx d_tx d_tot d_up_s d_avg_gb
    d_iface=$(get_primary_iface)
    if [ -n "$d_iface" ] && [ -r "/sys/class/net/${d_iface}/statistics/rx_bytes" ]; then
        d_rx=$(cat "/sys/class/net/${d_iface}/statistics/rx_bytes" 2>/dev/null || echo 0)
        d_tx=$(cat "/sys/class/net/${d_iface}/statistics/tx_bytes" 2>/dev/null || echo 0)
        d_tot=$(LC_ALL=C awk -v r="$d_rx" -v t="$d_tx" 'BEGIN{printf "%.0f", r + t}')
        d_up_s=$(awk '{print int($1)}' /proc/uptime 2>/dev/null || echo 0)
        d_avg_gb=$(LC_ALL=C awk -v t="$d_tot" -v s="$d_up_s" 'BEGIN{ if(s<3600) s=3600; printf "%.1f", (t/1073741824.0)/(s/86400.0) }')
        if LC_ALL=C awk -v a="$d_avg_gb" 'BEGIN{exit !(a >= 50.0)}'; then
            doc_warn "网卡 ${d_iface} 开机累计流量 $(fmt_bytes "$d_tot") (折合日均 ${d_avg_gb} GiB/天, 偏高! 请运行 sudo q traffic 排查异常连接)"
        else
            doc_ok "网卡 ${d_iface} 开机累计流量: RX $(fmt_bytes "$d_rx") / TX $(fmt_bytes "$d_tx") (合计 $(fmt_bytes "$d_tot"), 详情: q traffic)"
        fi
    fi
    if command -v vnstat >/dev/null 2>&1; then
        doc_ok "已安装 vnStat 独立网卡流量监控 (运行 sudo q traffic 或 vnstat -d 查看日/月统计)"
    else
        doc_warn "未安装 vnStat 独立网卡流量监控 (建议通过菜单 34 安装, 并开启 VPS 厂商 50%/70%/90% 流量告警)"
    fi

    if [ -f "$HUB_ENV" ]; then
        if svc_is_active q-plus-hub; then
            local hc_n hc_p hp_test hb_test h_cert h_key h_scheme=http h_host=127.0.0.1 h_curl_extra=()
            hc_n=$(find "$HUB_NODES_DIR" -maxdepth 1 -name '*.yaml' 2>/dev/null | wc -l)
            hc_p=$(awk '/^proxies:/{f=1;next} /^[^[:space:]]/{f=0} f&&/^[[:space:]]+-[[:space:]]+(\{.*name:|name:)/{c++} END{print c+0}' "$HUB_MERGED_YAML" 2>/dev/null || echo 0)
            hc_p=${hc_p:-0}
            hp_test=$(env_get "$HUB_ENV" HUB_PORT 18888)
            hb_test=$(env_get "$HUB_ENV" HUB_BIND 0.0.0.0)
            h_cert=$(env_get "$HUB_ENV" HUB_TLS_CERT "")
            h_key=$(env_get "$HUB_ENV" HUB_TLS_KEY "")
            if [ -n "$h_cert" ] && [ -n "$h_key" ] && [ -f "$h_cert" ] && [ -f "$h_key" ]; then
                h_scheme=https; h_curl_extra+=(-k)
            fi
            case $hb_test in
                ""|"0.0.0.0"|"::") h_host="127.0.0.1" ;;
                "::1"|"[::1]")     h_host="[::1]" ;;
                *:*)               h_host="[${hb_test#[}"; h_host="${h_host%]}]" ;;
                *)                 h_host="$hb_test" ;;
            esac
            if curl -fsS -m 3 "${h_curl_extra[@]}" "${h_scheme}://${h_host}:${hp_test}/health" >/dev/null 2>&1; then
                doc_ok "Q-PLUS Hub 汇总中心运行正常 (${h_scheme}://${h_host}:${hp_test}, 远端 ${hc_n} 台 VPS, merged.yaml 共 ${hc_p} 条代理)"
            else
                doc_warn "Q-PLUS Hub 进程运行中但本地 /health 未响应 (${h_scheme}://${h_host}:${hp_test})"
            fi
        else
            doc_fail "Q-PLUS Hub 汇总中心未运行"
        fi
    fi
    if [ -f "$SYNC_ENV" ]; then
        local sn sm
        sn=$(env_get "$SYNC_ENV" NODE_NAME "$(get_hostname)")
        sm=$(env_get "$SYNC_ENV" SYNC_MODE http)
        if [ "$sm" != local ]; then
            doc_ok "已开启节点自动同步 (模式: ${sm}, 标识: ${sn}, 变更时自动推送 YAML)"
        fi
    fi

    # 6. 主机与凭据安全基线审计
    echo
    ui_sec "6. 主机与凭据安全基线审计"
    local loose_items=() _d _p _m
    for _d in "$CONF_DIR" "$HUB_DIR" "$HUB_NODES_DIR" "$BACKUP_DIR"; do
        [ -d "$_d" ] || continue
        _m=$(stat -c '%a' "$_d" 2>/dev/null || echo "")
        [ "$_m" = "700" ] || loose_items+=("${_d}(${_m:-?})")
    done
    for _p in "$CONF_DIR/inbounds.json" "$WORK_DIR/private.key" "$STATE" \
              "$URL_FILE" "$SUB_FILE" "$CLASH_FILE" "$SYNC_ENV" \
              "$TP_ENV" "$TP_URL_FILE" "$AGH_CURLRC" "$AGH_ENV" "$AGH_DIR/AdGuardHome.yaml" \
              "$HUB_ENV" "$HUB_MERGED_YAML" "$HUB_DIR/merged.b64" "$HUB_DIR/node-tokens.env"; do
        [ -f "$_p" ] || continue
        _m=$(stat -c '%a' "$_p" 2>/dev/null || echo "")
        if [ "$_m" != "600" ] && [ "$_m" != "400" ]; then
            loose_items+=("${_p}(${_m:-?})")
        fi
    done
    if [ "${#loose_items[@]}" -eq 0 ]; then
        doc_ok "敏感目录与凭据文件权限合规 (目录 700 / 私钥与凭据 600)"
    else
        doc_warn "检测到 ${#loose_items[@]} 处敏感路径权限过宽: ${loose_items[*]:0:4} (运行 sudo q harden 一键收紧)"
    fi

    local syn_c redir_c rpf_c
    syn_c=$(cat /proc/sys/net/ipv4/tcp_syncookies 2>/dev/null || echo 0)
    redir_c=$(cat /proc/sys/net/ipv4/conf/all/accept_redirects 2>/dev/null || echo 1)
    rpf_c=$(cat /proc/sys/net/ipv4/conf/all/rp_filter 2>/dev/null || echo 0)
    if [ "$syn_c" = "1" ] && [ "$redir_c" = "0" ] && [ "${rpf_c:-0}" -ge 1 ]; then
        doc_ok "内核网络安全加固已生效 (tcp_syncookies=1, accept_redirects=0, rp_filter=${rpf_c})"
    else
        doc_warn "内核网络安全参数未加固 (syncookies=${syn_c}, accept_redirects=${redir_c}, rp_filter=${rpf_c}; 运行 sudo q harden 或 q bbr 应用)"
    fi

    local ssh_pw="" ssh_root="" f2b_on=0 sshd_dump=""
    if svc_is_active fail2ban || svc_is_active sshguard; then
        f2b_on=1
    fi
    if command -v sshd >/dev/null 2>&1; then
        sshd_dump=$(sshd -T 2>/dev/null || true)
    fi
    if [ -n "$sshd_dump" ]; then
        ssh_pw=$(awk '/^passwordauthentication[[:space:]]+/{print tolower($2); exit}' <<<"$sshd_dump")
        ssh_root=$(awk '/^permitrootlogin[[:space:]]+/{print tolower($2); exit}' <<<"$sshd_dump")
    elif [ -r /etc/ssh/sshd_config ]; then
        ssh_pw=$(awk 'BEGIN{IGNORECASE=1} /^[[:space:]]*PasswordAuthentication[[:space:]]+/{print tolower($2); exit}' \
            /etc/ssh/sshd_config.d/*.conf /etc/ssh/sshd_config 2>/dev/null || true)
        ssh_root=$(awk 'BEGIN{IGNORECASE=1} /^[[:space:]]*PermitRootLogin[[:space:]]+/{print tolower($2); exit}' \
            /etc/ssh/sshd_config.d/*.conf /etc/ssh/sshd_config 2>/dev/null || true)
    fi
    if [ "$ssh_pw" = "no" ]; then
        if [ "$f2b_on" -eq 1 ]; then
            doc_ok "SSH 已禁用密码登录 (仅密钥认证 + Fail2ban/sshguard 运行中)"
        else
            doc_ok "SSH 已禁用密码登录 (仅密钥认证)"
        fi
    elif [ "$f2b_on" -eq 1 ]; then
        doc_ok "SSH 防爆破保护已启用 (fail2ban/sshguard 运行中, PermitRootLogin=${ssh_root:-默认})"
    else
        doc_warn "SSH 允许密码登录且未运行 fail2ban/sshguard (建议运行 sudo q harden 安装 Fail2ban 或改用 SSH 密钥)"
    fi

    if [ -f "$HUB_ENV" ]; then
        local _hb _hc _hk
        _hb=$(env_get "$HUB_ENV" HUB_BIND 0.0.0.0)
        _hc=$(env_get "$HUB_ENV" HUB_TLS_CERT "")
        _hk=$(env_get "$HUB_ENV" HUB_TLS_KEY "")
        case $_hb in
            127.*|"::1"|"[::1]"|"localhost")
                doc_ok "Q-PLUS Hub 仅监听本机回环 (${_hb}), 由反代提供 HTTPS 加密"
                ;;
            *)
                if [ -n "$_hc" ] && [ -n "$_hk" ] && [ -f "$_hc" ] && [ -f "$_hk" ]; then
                    doc_ok "Q-PLUS Hub 已启用内置 TLS 加密传输 (TLSv1.2+)"
                else
                    doc_warn "Q-PLUS Hub 公网监听明文 HTTP (${_hb}), 建议配置 Caddy/Nginx 反代 HTTPS 或在 hub.env 填写 HUB_TLS_CERT/HUB_TLS_KEY"
                fi
                ;;
        esac
    fi

    echo
    ui_hr light
    printf "  诊断汇总: ${C_GREEN}PASS %d${C_RST}  │  ${C_YELLOW}WARN %d${C_RST}  │  ${C_RED}FAIL %d${C_RST}\n" "$pass" "$warn" "$fail"
    [ "$fail" -eq 0 ]
}

# ============================================================================
# 网卡流量与 Reality 连接异常审计 (防范未认证回落流量偷跑)
# ============================================================================
fmt_bytes() {
    LC_ALL=C awk -v b="${1:-0}" 'BEGIN{
        if (b >= 1099511627776) printf "%.2f TiB", b/1099511627776;
        else if (b >= 1073741824) printf "%.2f GiB", b/1073741824;
        else if (b >= 1048576) printf "%.2f MiB", b/1048576;
        else if (b >= 1024) printf "%.1f KiB", b/1024;
        else printf "%d B", b;
    }'
}

get_primary_iface() {
    local iface=""
    if command -v ip >/dev/null 2>&1; then
        iface=$(ip -o route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}')
    fi
    if [ -z "$iface" ] && [ -d /sys/class/net ]; then
        local d n
        for d in /sys/class/net/*; do
            n=$(basename "$d")
            case "$n" in lo|docker*|br-*|veth*|virbr*|tun*|tap*|wg*|tailscale*) continue ;; esac
            iface=$n; break
        done
    fi
    echo "$iface"
}

install_vnstat() {
    if command -v vnstat >/dev/null 2>&1; then
        green "vnStat 已安装 ($(vnstat --version 2>/dev/null | head -n 1))"
    else
        purple "正在安装 vnStat 独立网卡流量监控 ..."
        pkg_install vnstat || { red "安装 vnstat 失败 (CentOS/Rocky/Alma 可先启用 EPEL 仓库后重试)"; return 1; }
    fi
    local iface
    iface=$(get_primary_iface)
    if [ "$INIT_SYS" = systemd ]; then
        systemctl enable --now vnstat >/dev/null 2>&1 || systemctl enable --now vnstatd >/dev/null 2>&1 || true
    elif [ "$INIT_SYS" = openrc ]; then
        rc-update add vnstatd default >/dev/null 2>&1 || rc-update add vnstat default >/dev/null 2>&1 || true
        rc-service vnstatd start >/dev/null 2>&1 || rc-service vnstat start >/dev/null 2>&1 || true
    fi
    if [ -n "$iface" ]; then
        vnstat --add -i "$iface" >/dev/null 2>&1 || vnstat -u -i "$iface" >/dev/null 2>&1 || true
    fi
    green "vnStat 独立网卡流量监控已就绪! 采集几分钟后可执行 vnstat -d (按日) / vnstat -m (按月) 或 sudo q traffic 查看。"
}

show_traffic_audit() {
    load_state
    local iface rx=0 tx=0 tot=0 up_sec=0 up_str avg_gb
    iface=$(get_primary_iface)
    ui_banner "Q-PLUS v${SCRIPT_VERSION}  ·  网卡流量与 Reality 连接审计" "防范未认证回落流量偷跑"

    echo
    ui_sec "1. 主网卡累计流量 (内核级真实统计, 不依赖代理面板)"
    if [ -n "$iface" ] && [ -r "/sys/class/net/${iface}/statistics/rx_bytes" ]; then
        rx=$(cat "/sys/class/net/${iface}/statistics/rx_bytes" 2>/dev/null || echo 0)
        tx=$(cat "/sys/class/net/${iface}/statistics/tx_bytes" 2>/dev/null || echo 0)
        tot=$(LC_ALL=C awk -v r="$rx" -v t="$tx" 'BEGIN{printf "%.0f", r + t}')
        up_sec=$(awk '{print int($1)}' /proc/uptime 2>/dev/null || echo 0)
        up_str=$(LC_ALL=C awk -v s="$up_sec" 'BEGIN{ d=int(s/86400); h=int((s%86400)/3600); m=int((s%3600)/60); printf "%d天%d小时%d分", d, h, m }')
        avg_gb=$(LC_ALL=C awk -v t="$tot" -v s="$up_sec" 'BEGIN{ if(s<3600) s=3600; printf "%.2f", (t/1073741824.0)/(s/86400.0) }')
        printf "  主网卡: ${C_CYAN}%s${C_RST}  │  开机时长: %s\n" "$iface" "$up_str"
        printf "  接收 (RX): ${C_GREEN}%s${C_RST}  │  发送 (TX): ${C_GREEN}%s${C_RST}  │  合计: ${C_BOLD}%s${C_RST} (折合日均 ${C_YELLOW}%s GiB/天${C_RST})\n" \
            "$(fmt_bytes "$rx")" "$(fmt_bytes "$tx")" "$(fmt_bytes "$tot")" "$avg_gb"
        if LC_ALL=C awk -v a="$avg_gb" 'BEGIN{exit !(a >= 50.0)}'; then
            yellow "  ⚠ 警告: 折合日均流量 >= 50 GiB/天! 若个人未高强度使用, 请立即检查下方活跃连接与 Reality Target!"
        fi
    else
        yellow "  未能识别主网卡流量统计文件"
    fi

    echo
    ui_sec "2. Reality 回落 Target 安全核查与活跃连接审计"
    local v_port="" v_sni="" v_target="" v_mtd="" cdn_risk=""
    if [ -f "$CONF_DIR/inbounds.json" ] && command -v jq >/dev/null 2>&1; then
        v_port=$(jq -r '.inbounds[] | select(.tag=="vless-reality") | .listen_port // empty' "$CONF_DIR/inbounds.json")
        v_sni=$(jq -r '.inbounds[] | select(.tag=="vless-reality") | .tls.server_name // empty' "$CONF_DIR/inbounds.json")
        v_target=$(jq -r '.inbounds[] | select(.tag=="vless-reality") | .tls.reality.handshake.server // empty' "$CONF_DIR/inbounds.json")
        v_mtd=$(jq -r '.inbounds[] | select(.tag=="vless-reality") | .tls.reality.max_time_difference // empty' "$CONF_DIR/inbounds.json")
        printf "  监听端口: ${C_CYAN}%s/tcp${C_RST}  │  SNI: %s  │  Target: %s  │  防重放: %s\n" \
            "${v_port:-未知}" "${v_sni:-未知}" "${v_target:-未知}" "${v_mtd:-未启用}"
        local chk=${v_target:-$v_sni}
        if [ -n "$chk" ]; then
            if cdn_risk=$(check_sni_cdn_risk "$chk"); then
                printf "  Target 风险: ${C_RED}[高风险]${C_RST} %s\n" "$cdn_risk"
                yellow "  -> 请立即运行 sudo q sni (或菜单 7) 更换为非大型共享公共 CDN 域名!"
            else
                printf "  Target 风险: ${C_GREEN}[低风险]${C_RST} 未命中大型共享公共 CDN 特征\n"
            fi
        fi
    else
        yellow "  尚未安装 sing-box ($CONF_DIR/inbounds.json 不存在)"
    fi

    if command -v ss >/dev/null 2>&1; then
        local sb_cnt=0 v_cnt=0 top_ips=""
        sb_cnt=$(ss -Htnp state established 2>/dev/null | grep -c 'sing-box' || true)
        printf "  sing-box 当前已建立 TCP 连接总数: ${C_CYAN}%s${C_RST}\n" "${sb_cnt:-0}"
        if [[ ${v_port:-} =~ ^[0-9]+$ ]]; then
            v_cnt=$(ss -Htn state established "( sport = :${v_port} )" 2>/dev/null | wc -l | tr -d ' ')
            printf "  Reality 端口 (:%s) 当前已建立入站连接数: ${C_CYAN}%s${C_RST}\n" "$v_port" "${v_cnt:-0}"
            top_ips=$(ss -Htn state established "( sport = :${v_port} )" 2>/dev/null | awk '{
                p=$NF; sub(/:[^:]+$/, "", p); gsub(/^\[|\]$/, "", p); sub(/^::ffff:/, "", p);
                if (p != "") c[p]++
            } END { for (ip in c) printf "%6d  %s\n", c[ip], ip }' | sort -rn | head -n 8)
            if [ -n "$top_ips" ]; then
                printf "  ${C_DIM}Reality 入站来源 IP 排行 (连接数 / 来源 IP, 排查陌生异常 IP):${C_RST}\n"
                while IFS= read -r line; do
                    printf "    %s\n" "$line"
                done <<<"$top_ips"
            else
                printf "  ${C_DIM}(当前无活跃 Reality 入站连接)${C_RST}\n"
            fi
        fi
    else
        yellow "  系统未安装 ss (iproute2), 跳过活跃连接排查"
    fi

    echo
    ui_sec "3. vnStat 独立日/月网卡流量统计"
    if command -v vnstat >/dev/null 2>&1; then
        local vn_d vn_m
        vn_d=$(vnstat -d 5 2>/dev/null || vnstat -d 2>/dev/null || true)
        vn_m=$(vnstat -m 3 2>/dev/null || vnstat -m 2>/dev/null || true)
        if [ -n "$vn_d" ]; then
            printf '%s\n' "$vn_d" | sed 's/^/  /'
        else
            yellow "  vnStat 数据库正在初始化中, 请稍后几分钟再查看"
        fi
        if [ -n "$vn_m" ]; then
            echo
            printf '%s\n' "$vn_m" | sed 's/^/  /'
        fi
    else
        yellow "  未安装 vnStat (可在菜单 34 中一键安装, 实现独立于代理软件的日/月网卡流量监控)"
    fi

    echo
    ui_hr light
    printf "  ${C_DIM}安全说明: sing-box 暂未内置 Xray 的 limitFallbackUpload/Download 参数;${C_RST}\n"
    printf "  ${C_DIM}完整防护 = 非共享CDN Target + max_time_difference + vnStat 独立监控 + 云厂商 50%%/70%%/90%% 流量告警。${C_RST}\n"
}

traffic_audit_menu() {
    while true; do
        clear
        show_traffic_audit
        echo
        ui_row1 1 "安装 / 启用 vnStat 独立流量监控" "自动采集每日/每月网卡流量, 不依赖代理面板统计" "accent" 28
        ui_row1 2 "更换 Reality 伪装域名 (安全测速)" "规避大型共享公共 CDN, 降低未认证回落被滥用风险" "" 28
        ui_row1 3 "实时查看网卡连接速率 (iftop)"    "按需安装并运行 iftop -nNP (按 q 退出实时界面)" "" 28
        ui_row1 4 "运行一键健康与安全诊断 (doctor)" "完整检查服务 / 暴露端口 / Reality Target / BBR / 时钟" "" 28
        ui_row1 0 "返回主菜单" "" "muted"
        ui_hr light
        local c iface
        read -rp "$(printf " ${C_CYAN}▸${C_RST} 请选择 [0-4]: ")" c
        echo
        case $c in
            1) install_vnstat; pause ;;
            2) change_reality_sni; pause ;;
            3)
                if ! command -v iftop >/dev/null 2>&1; then
                    if ask_yn "尚未安装 iftop, 是否立即安装以查看实时流量? [Y/n]" y; then
                        pkg_install iftop || { red "安装 iftop 失败"; pause; continue; }
                    else
                        continue
                    fi
                fi
                iface=$(get_primary_iface)
                yellow "正在启动 iftop 实时网卡监控 (按 q 退出返回) ..."
                if [ -n "$iface" ]; then
                    iftop -nNP -i "$iface" || true
                else
                    iftop -nNP || true
                fi
                ;;
            4) run_doctor; pause ;;
            0) return 0 ;;
            *) red "无效选择"; sleep 1 ;;
        esac
    done
}

restart_all_services() {
    purple "正在重启已安装的代理与 DNS 服务 ..."
    if [ -d "$AGH_DIR" ]; then
        if "$AGH_DIR/AdGuardHome" -s restart >/dev/null 2>&1 || svc_restart AdGuardHome >/dev/null 2>&1; then
            green "  ✓ AdGuardHome 已重启"
        else
            red "  ✗ AdGuardHome 重启失败"
        fi
    fi
    if [ -x "$SB_BIN" ]; then
        if "$SB_BIN" check -C "$CONF_DIR" >/dev/null 2>&1; then
            svc_restart sing-box && green "  ✓ sing-box 已重启" || red "  ✗ sing-box 重启失败"
        else
            red "  ✗ sing-box 配置校验失败, 已跳过重启"
        fi
    fi
    if [ -f "$TP_ENV" ] && command -v docker >/dev/null 2>&1 && docker inspect "$TP_NAME" >/dev/null 2>&1; then
        docker restart "$TP_NAME" >/dev/null 2>&1 && green "  ✓ Teleproxy 容器已重启" || red "  ✗ Teleproxy 重启失败"
    fi
    if [ -f "$HUB_ENV" ]; then
        svc_restart q-plus-hub && green "  ✓ Q-PLUS Hub 汇总中心已重启" || red "  ✗ Q-PLUS Hub 重启失败"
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
        ui_row2 5 "软件与脚本每日自动更新日志" ""      6 "DNS 看门狗切换日志" ""
        ui_row2 7 "系统安全补丁自动安装日志" ""      8 "系统漏洞 / 安全更新报告" ""
        ui_row2 9 "多 VPS 同步与汇总中心日志" ""      10 "脚本版本日志与最近更新变更" "accent"
        echo
        ui_row1 0 "返回主菜单" "" "muted"
        ui_hr light
        read -rp "$(printf " ${C_CYAN}▸${C_RST} 请选择日志 [0-10]: ")" lc || return 0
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
                    yellow "暂无扫描报告, 请先执行主菜单第 11 项"
                fi
                pause
                ;;
            9)
                if [ -s "$HUB_LOG" ]; then
                    purple "=== 汇总中心日志 ($HUB_LOG, 最近 60 行) ==="
                    tail -n 60 "$HUB_LOG"
                fi
                if [ -s "$SYNC_LOG" ]; then
                    echo
                    purple "=== 节点同步推送日志 ($SYNC_LOG, 最近 60 行) ==="
                    tail -n 60 "$SYNC_LOG"
                fi
                if [ ! -s "$HUB_LOG" ] && [ ! -s "$SYNC_LOG" ]; then
                    yellow "暂无多 VPS 同步或汇总中心日志"
                fi
                pause
                ;;
            10)
                show_script_changelog
                if [ -f "$SHORTCUT_BIN.bak" ] && [ -f "$SHORTCUT_BIN" ] && ! cmp -s "$SHORTCUT_BIN.bak" "$SHORTCUT_BIN" && command -v diff >/dev/null 2>&1; then
                    local _da=""
                    read -rp "$(printf " ${C_CYAN}▸${C_RST} 输入 ${C_YELLOW}d${C_RST} 查看新旧脚本代码差异 (diff -u)，直接回车返回: ")" _da || _da=""
                    if [[ $_da == d || $_da == D ]]; then
                        echo
                        show_script_diff
                        pause
                    fi
                else
                    pause
                fi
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
    local f items=() p old tar_err
    mkdir -p "$BACKUP_DIR" && chmod 700 "$BACKUP_DIR"
    f="$BACKUP_DIR/q-plus-$(date +%Y%m%d-%H%M%S).tar.gz"
    for p in etc/sing-box etc/teleproxy etc/q-plus-hub opt/AdGuardHome/AdGuardHome.yaml opt/AdGuardHome/.agh.env \
        opt/AdGuardHome/.agh.curlrc usr/local/lib/sb/schedule.env; do
        [ -e "/$p" ] && items+=("$p")
    done
    if [ "${#items[@]}" -eq 0 ]; then yellow "没有可备份的配置 (尚未安装任何组件)"; return 1; fi
    tar_err=$( ( umask 077; tar -C / -czf "$f" \
        --exclude='etc/sing-box/sing-box' \
        --exclude='etc/sing-box/sing-box.bak' \
        --exclude='etc/sing-box/sing-box.new' \
        "${items[@]}" ) 2>&1 ) || { red "备份失败: $tar_err"; rm -f "$f"; return 1; }
    green "已备份到: $f ($(du -h "$f" | awk '{print $1}'))"
    yellow "备份包含私钥与密码 (目录权限 700), 请勿上传到公开位置; 内核二进制不备份, 恢复前请先安装。"
    ls -1t "$BACKUP_DIR"/q-plus-*.tar.gz 2>/dev/null | tail -n +6 | while IFS= read -r old; do rm -f "$old"; done
}

do_restore() {
    local files=() f n c
    while IFS= read -r f; do
        [ -n "$f" ] && files+=("$f")
    done < <(ls -1t "$BACKUP_DIR"/q-plus-*.tar.gz 2>/dev/null || true)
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

    # 恢复前安全预检: 拒绝符号链接/硬链接/设备文件/路径穿越及白名单外的任意路径
    local bad_entry
    bad_entry=$(tar -tvzf "$f" 2>/dev/null | awk '
        {
            mode = $1
            if (substr(mode, 1, 1) ~ /[lhbcps]/) { print "非普通文件/目录: " $0; exit }
            path = $NF
            sub(/^\.\//, "", path)
            if (path ~ /^\// || path ~ /(^|\/)\.\.(\/|$)/) { print "非法路径穿越: " path; exit }
            if (path !~ /^(etc\/sing-box(\/|$)|etc\/teleproxy(\/|$)|etc\/q-plus-hub(\/|$)|opt\/AdGuardHome(\/|$)|usr\/local\/lib\/sb\/schedule\.env$)/) {
                print "超出白名单路径: " path; exit
            }
        }
    ')
    if [ -n "$bad_entry" ]; then
        red "备份归档安全校验未通过, 已中止恢复 ($bad_entry)"
        return 1
    fi

    ask_yn "将用 $(basename "$f") 覆盖当前配置并重启相关服务 (恢复前会自动创建回滚快照), 继续? [y/N]" n || return 0
    do_backup >/dev/null 2>&1 || true

    if ! (tar -C / --no-same-owner -xzf "$f" 2>/dev/null || tar -C / -xzf "$f"); then
        red "恢复失败"; return 1
    fi

    # 恢复后重新加固属主与敏感文件权限
    [ -d "$CONF_DIR" ] && { chown -R root:root "$WORK_DIR" 2>/dev/null || true; }
    [ -d "$HUB_DIR" ] && { chown -R root:root "$HUB_DIR" 2>/dev/null || true; }
    harden_file_perms quiet

    local open_list=()
    if [ -x "$SB_BIN" ]; then
        if ! "$SB_BIN" check -C "$CONF_DIR" >/dev/null 2>&1; then
            red "sing-box 配置语法校验失败, 请检查 $CONF_DIR"
        else
            if [ -f "$CONF_DIR/inbounds.json" ] && command -v jq >/dev/null 2>&1; then
                local pt pp
                while IFS=$'\t' read -r pt pp; do
                    [ -n "$pp" ] || continue
                    case $pt in
                        hysteria2|tuic|hysteria) open_list+=("${pp}/udp") ;;
                        *) open_list+=("${pp}/tcp") ;;
                    esac
                done < <(jq -r '.inbounds[]? | [(.type // "tcp"), (.listen_port // empty | tostring)] | @tsv' "$CONF_DIR/inbounds.json" 2>/dev/null)
            fi
            if svc_restart sing-box && sleep 2 && svc_is_active sing-box; then
                green "sing-box 配置已恢复并重启"
            else
                red "sing-box 配置校验通过但重启失败, 请检查端口占用或日志"
            fi
        fi
    fi
    if [ -x "$AGH_DIR/AdGuardHome" ]; then
        agh_lock_local quiet || true
        if "$AGH_DIR/AdGuardHome" -s restart >/dev/null 2>&1 || svc_restart AdGuardHome >/dev/null 2>&1; then
            green "AdGuardHome 配置已恢复、锁定至 127.0.0.1 并重启"
        else
            red "AdGuardHome 重启失败, 请检查 $AGH_DIR/AdGuardHome.yaml"
        fi
    fi
    if [ -f "$HUB_ENV" ]; then
        if command -v python3 >/dev/null 2>&1; then
            local r_hb r_hp
            r_hb=$(env_get "$HUB_ENV" HUB_BIND 0.0.0.0)
            r_hp=$(env_get "$HUB_ENV" HUB_PORT "")
            case $r_hb in
                127.*|"::1"|"[::1]"|"localhost") ;;
                *) [ -n "$r_hp" ] && open_list+=("${r_hp}/tcp") ;;
            esac
            ensure_hub_script
            write_hub_service
            svc_enable_now q-plus-hub
            svc_restart q-plus-hub >/dev/null 2>&1 && green "Q-PLUS Hub 汇总中心配置已恢复并重启" || red "Q-PLUS Hub 启动失败"
        else
            yellow "已恢复 Hub 配置, 但系统未安装 python3, 请安装后启动 q-plus-hub"
        fi
    fi
    if [ -f "$TP_ENV" ]; then
        local r_tp_img r_tp_port r_tp_stats r_tp_sec r_tp_ee r_tp_ip r_tp_pad
        r_tp_img=$(env_get "$TP_ENV" TP_IMAGE "$TP_IMAGE_DEFAULT")
        r_tp_port=$(env_get "$TP_ENV" TP_PORT "")
        r_tp_stats=$(env_get "$TP_ENV" TP_STATS_PORT 8888)
        r_tp_sec=$(env_get "$TP_ENV" TP_SECRET "")
        r_tp_ee=$(env_get "$TP_ENV" TP_EE_DOMAIN "")
        r_tp_ip=$(env_get "$TP_ENV" TP_EXT_IP "")
        r_tp_pad=$(env_get "$TP_ENV" TP_RANDOM_PADDING true)
        [ -n "$r_tp_port" ] && open_list+=("${r_tp_port}/tcp")
        if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1 && [ -n "$r_tp_port" ] && [ -n "$r_tp_sec" ]; then
            mkdir -p "$TP_DATA_DIR"
            docker rm -f "$TP_NAME" >/dev/null 2>&1 || true
            local tp_args=(
                -d --name "$TP_NAME" --restart unless-stopped
                --security-opt no-new-privileges:true
                --cap-drop=ALL --cap-add=NET_BIND_SERVICE
                --pids-limit 128 --memory 128m
                --log-opt max-size=5m --log-opt max-file=2
                -p "${r_tp_port}:443" -p "127.0.0.1:${r_tp_stats}:8888"
                -v "${TP_DATA_DIR}:/opt/teleproxy/data"
                -e "PORT=443" -e "EXTERNAL_PORT=${r_tp_port}" -e "STATS_PORT=8888"
                -e "DIRECT_MODE=true" -e "RANDOM_PADDING=${r_tp_pad}" -e "WORKERS=1"
                -e "SECRET=${r_tp_sec}"
            )
            [ -n "$r_tp_ee" ] && tp_args+=(-e "EE_DOMAIN=${r_tp_ee}")
            [ -n "$r_tp_ip" ] && tp_args+=(-e "EXTERNAL_IP=${r_tp_ip}")
            if docker run "${tp_args[@]}" "$r_tp_img" >/dev/null 2>&1; then
                green "Teleproxy 容器已按恢复的密钥与端口重建并启动"
            else
                yellow "Teleproxy 配置文件已恢复, 但容器自动重建失败, 请检查镜像 $r_tp_img 与端口 $r_tp_port"
            fi
        else
            yellow "Teleproxy 配置文件已恢复 ($TP_ENV); 请确保 Docker 运行后按该配置重建容器 (切勿卸载, 以免清空密钥)。"
        fi
    fi
    [ "${#open_list[@]}" -gt 0 ] && open_ports "${open_list[@]}"
    load_state
    sw_autoupdate_enabled && apply_sw_schedule
    tp_autoupdate_enabled && apply_tp_schedule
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
    while IFS= read -r f; do
        [ -n "$f" ] && files+=("$f")
    done < <(ls -1t "$BACKUP_DIR"/q-plus-*.tar.gz 2>/dev/null || true)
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
                ls -1t "$BACKUP_DIR"/q-plus-*.tar.gz 2>/dev/null | tail -n +2 | while IFS= read -r f; do rm -f "$f"; done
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
                    ls -1t "$BACKUP_DIR"/q-plus-*.tar.gz 2>/dev/null | tail -n +2 | while IFS= read -r f; do rm -f "$f"; done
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

    # 2. 组件升级遗留的 .bak 与临时文件 (确认服务正常且避免与后台维护任务竞态)
    if [ -f "$SB_BIN.bak" ]; then
        if [ -x "$SB_BIN" ] && svc_is_active sing-box; then
            rm -f "$SB_BIN.bak"; removed_bak=$((removed_bak + 1))
        else
            yellow "sing-box 当前未运行或缺失主程序, 保留 $SB_BIN.bak 以便回滚"
        fi
    fi
    for f in "$AGH_DIR/AdGuardHome.yaml.bak" "$SHORTCUT_BIN.bak" "$CONF_DIR/inbounds.json.bak"; do
        if [ -f "$f" ]; then rm -f "$f"; removed_bak=$((removed_bak + 1)); fi
    done
    local maint_busy=0
    if command -v flock >/dev/null 2>&1; then
        (exec 9>/run/sb-maint.lock && flock -n 9) 2>/dev/null || maint_busy=1
    elif [ -d /run/sb-maint.lock.d ]; then
        maint_busy=1
    fi
    if [ "$maint_busy" -eq 0 ]; then
        for f in "$UPD_LOG.tmp" "$DNS_LOG.tmp"; do
            if [ -f "$f" ]; then rm -f "$f"; removed_bak=$((removed_bak + 1)); fi
        done
    fi
    [ "$removed_bak" -gt 0 ] && green "已清理升级遗留 .bak / 临时文件 (${removed_bak} 项)"

    # 3. 系统包管理器缓存 (仅清缓存, 不自动卸载用户可能依赖的软件包)
    purple "清理系统包缓存 ($PKG_MGR) ..."
    local pkg_clean_ok=1
    case $PKG_MGR in
        apt)
            apt-get -o DPkg::Lock::Timeout=120 autoclean -qq >/dev/null 2>&1 || pkg_clean_ok=0
            apt-get -o DPkg::Lock::Timeout=120 clean >/dev/null 2>&1 || pkg_clean_ok=0
            ;;
        dnf)    dnf clean all >/dev/null 2>&1 || pkg_clean_ok=0 ;;
        yum)    yum clean all >/dev/null 2>&1 || pkg_clean_ok=0 ;;
        apk)    rm -rf /var/cache/apk/* 2>/dev/null || pkg_clean_ok=0 ;;
        pacman) pacman -Sc --noconfirm >/dev/null 2>&1 || pkg_clean_ok=0 ;;
        zypper) zypper --non-interactive clean --all >/dev/null 2>&1 || pkg_clean_ok=0 ;;
    esac
    if [ "$pkg_clean_ok" -eq 1 ]; then
        green "系统包缓存已清理"
    else
        yellow "系统包缓存清理部分失败 (可能包管理器正被占用)"
    fi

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
    if command -v ufw >/dev/null 2>&1 && LC_ALL=C ufw status 2>/dev/null | grep -q '^Status: active'; then
        for r in "$@"; do
            [[ $r =~ ^[0-9]+/(tcp|udp)$ ]] || continue
            ufw --force delete allow "$r" >/dev/null 2>&1 || true
        done
    elif command -v firewall-cmd >/dev/null 2>&1 && svc_is_active firewalld; then
        for r in "$@"; do
            [[ $r =~ ^[0-9]+/(tcp|udp)$ ]] || continue
            firewall-cmd --remove-port="$r" >/dev/null 2>&1 || true
            firewall-cmd --permanent --remove-port="$r" >/dev/null 2>&1 || true
        done
    fi
}

reset_credentials() {
    local f=$CONF_DIR/inbounds.json uuid hy2_pass tuic_pass short_id keys private_key public_key rotate_keys=0 tmp
    [ -x "$SB_BIN" ] && [ -f "$f" ] || { red "请先安装 sing-box"; return 1; }
    command -v jq >/dev/null 2>&1 || { red "缺少 jq, 无法修改配置"; return 1; }
    load_state
    ask_yn "将重新生成 UUID、独立密码与 short_id (保留现有监听端口不变, 无需修改云安全组), 旧节点链接立即失效。继续? [y/N]" n || return 0
    if ask_yn "是否同时轮换 Reality 公私钥对 (推荐, 更彻底)? [Y/n]" y; then
        rotate_keys=1
    fi

    uuid=$("$SB_BIN" generate uuid)
    hy2_pass=$(rand_alnum 24)
    tuic_pass=$(rand_alnum 24)
    short_id=$(openssl rand -hex 4 2>/dev/null)
    [ -n "$short_id" ] || short_id=$(rand_hex16 | cut -c1-8)
    if [ -z "$uuid" ] || [ -z "$hy2_pass" ] || [ -z "$tuic_pass" ] || [ -z "$short_id" ]; then
        red "生成新凭据失败"; return 1
    fi

    if [ "$rotate_keys" -eq 1 ]; then
        keys=$("$SB_BIN" generate reality-keypair)
        private_key=$(awk '/PrivateKey:/ {print $2}' <<<"$keys")
        public_key=$(awk '/PublicKey:/ {print $2}' <<<"$keys")
        [ -n "$private_key" ] && [ -n "$public_key" ] || { red "生成 Reality 密钥失败"; return 1; }
    else
        private_key=$(jq -r '.inbounds[] | select(.tag=="vless-reality") | .tls.reality.private_key // empty' "$f")
        public_key=$(derive_reality_pbk "$private_key" 2>/dev/null || true)
        [ -n "$public_key" ] || public_key=${REALITY_PBK:-$(grep -o 'pbk=[^&]*' "$URL_FILE" 2>/dev/null | head -n 1 | cut -d= -f2)}
        [ -n "$private_key" ] && [ -n "$public_key" ] || { red "未能读取现有 Reality 密钥对, 请选择轮换 Reality 公私钥对"; return 1; }
    fi

    (umask 077; cp -p "$f" "$f.bak") || { red "备份 $f 失败"; return 1; }
    tmp=$(umask 077; mktemp "$CONF_DIR/.inbounds.XXXXXX") || { rm -f "$f.bak"; return 1; }
    if ! jq --arg u "$uuid" --arg hp2 "$hy2_pass" --arg tp2 "$tuic_pass" --arg sid "$short_id" --arg pk "$private_key" '
        (.inbounds[] | select(.tag=="vless-reality")) |= (.users[0].uuid = $u | .tls.reality.private_key = $pk | .tls.reality.short_id = [$sid]) |
        (.inbounds[] | select(.tag=="hysteria2"))     |= (.users[0].password = $hp2) |
        (.inbounds[] | select(.tag=="tuic"))          |= (.users[0].uuid = $u | .users[0].password = $tp2)
        ' "$f" >"$tmp"; then
        rm -f "$tmp" "$f.bak"; red "修改配置失败, 已保持原配置"; return 1
    fi
    chmod 600 "$tmp"
    mv -f "$tmp" "$f" || { rm -f "$tmp" "$f.bak"; red "写入配置失败"; return 1; }
    if ! "$SB_BIN" check -C "$CONF_DIR"; then
        mv -f "$f.bak" "$f"; chmod 600 "$f"; red "配置校验失败, 已还原"; return 1
    fi
    svc_restart sing-box; sleep 2
    if ! svc_is_active sing-box; then
        mv -f "$f.bak" "$f"; chmod 600 "$f"; svc_restart sing-box >/dev/null 2>&1 || true
        red "新配置启动失败, 已回滚到原配置"; return 1
    fi
    rm -f "$f.bak"

    set_state REALITY_PBK "$public_key"
    CACHED_IP=""
    if build_node_artifacts; then
        green "已重置所有节点凭据与密钥 (监听端口保持不变), 新节点链接与订阅已更新 ($URL_FILE):"
        echo
        cat "$URL_FILE"
        echo
    else
        yellow "凭据与密钥已生效, 但刷新节点链接或推送失败, 请稍后执行 sudo q push"
    fi
}

reset_ports() {
    local f=$CONF_DIR/inbounds.json ov oh ot vp hp tp mode_c inp tmp
    [ -x "$SB_BIN" ] && [ -f "$f" ] || { red "请先安装 sing-box"; return 1; }
    command -v jq >/dev/null 2>&1 || { red "缺少 jq, 无法修改配置"; return 1; }
    load_state

    ov=$(jq -r '.inbounds[] | select(.tag=="vless-reality") | .listen_port // empty' "$f")
    oh=$(jq -r '.inbounds[] | select(.tag=="hysteria2") | .listen_port // empty' "$f")
    ot=$(jq -r '.inbounds[] | select(.tag=="tuic") | .listen_port // empty' "$f")
    if ! [[ $ov =~ ^[0-9]+$ ]] || ! [[ $oh =~ ^[0-9]+$ ]] || ! [[ $ot =~ ^[0-9]+$ ]]; then
        red "未能读取当前 sing-box 端口配置 ($f)"; return 1
    fi

    ui_banner "修改 / 重置 sing-box 代理端口" "保留现有 UUID、密码与 Reality 密钥不变"
    printf "  当前端口: VLESS-Reality ${C_CYAN}%s/tcp${C_RST}  │  Hysteria2 ${C_CYAN}%s/udp${C_RST}  │  TUIC ${C_CYAN}%s/udp${C_RST}\n" "$ov" "$oh" "$ot"
    ui_hr light
    ui_row1 1 "自定义 / 还原指定端口" "手动输入目标端口 (直接回车保持当前端口, 可用于还原原端口)" "accent" 24
    ui_row1 2 "随机重置三个空闲端口"  "自动避开已占用端口生成新端口 (修改后需在云安全组放行新端口)" "" 24
    ui_row1 0 "返回主菜单" "" "muted"
    ui_hr light
    read -rp "$(printf " ${C_CYAN}▸${C_RST} 请选择 [0-2]: ")" mode_c || return 0
    echo

    case $mode_c in
        1)
            read -rp "  VLESS-Reality TCP 端口 [${ov}]: " inp
            vp=${inp:-$ov}
            read -rp "  Hysteria2     UDP 端口 [${oh}]: " inp
            hp=${inp:-$oh}
            read -rp "  TUIC v5       UDP 端口 [${ot}]: " inp
            tp=${inp:-$ot}
            for p_chk in "$vp" "$hp" "$tp"; do
                if ! [[ $p_chk =~ ^[0-9]+$ ]] || [ "$p_chk" -lt 1 ] || [ "$p_chk" -gt 65535 ]; then
                    red "无效端口: $p_chk (范围 1-65535)"; return 1
                fi
            done
            if [ "$hp" = "$tp" ]; then
                red "Hysteria2 与 TUIC 均为 UDP 协议, 不能使用相同端口 ($hp)"; return 1
            fi
            if [ "$vp" != "$ov" ] && port_in_use "$vp" tcp; then
                red "TCP 端口 $vp 已被其他服务占用, 请更换"; return 1
            fi
            if [ "$hp" != "$oh" ] && [ "$hp" != "$ot" ] && port_in_use "$hp" udp; then
                red "UDP 端口 $hp 已被其他服务占用, 请更换"; return 1
            fi
            if [ "$tp" != "$ot" ] && [ "$tp" != "$oh" ] && port_in_use "$tp" udp; then
                red "UDP 端口 $tp 已被其他服务占用, 请更换"; return 1
            fi
            if [ "$vp" = "$ov" ] && [ "$hp" = "$oh" ] && [ "$tp" = "$ot" ]; then
                yellow "端口未变化, 已取消操作"; return 0
            fi
            ;;
        2)
            ask_yn "将随机生成三个新端口 (保留 UUID 与密钥不变; 云服务器需在控制台放行新端口)。继续? [y/N]" n || return 0
            USED_PORTS=" ${ov:-} ${oh:-} ${ot:-} ${AGH_WEB_PORT:-} ${AGH_DNS_PORT:-} "
            [ -f "$TP_ENV" ] && USED_PORTS+=" $(env_get "$TP_ENV" TP_PORT "") $(env_get "$TP_ENV" TP_STATS_PORT "") "
            [ -f "$HUB_ENV" ] && USED_PORTS+=" $(env_get "$HUB_ENV" HUB_PORT "") "
            pick_port vp tcp; pick_port hp udp; pick_port tp udp
            ;;
        *)
            return 0
            ;;
    esac

    (umask 077; cp -p "$f" "$f.bak") || { red "备份 $f 失败"; return 1; }
    tmp=$(umask 077; mktemp "$CONF_DIR/.inbounds.XXXXXX") || { rm -f "$f.bak"; return 1; }
    if ! jq --argjson v "$vp" --argjson h "$hp" --argjson t "$tp" '
        (.inbounds[] | select(.tag=="vless-reality")) |= (.listen_port = $v) |
        (.inbounds[] | select(.tag=="hysteria2"))     |= (.listen_port = $h) |
        (.inbounds[] | select(.tag=="tuic"))          |= (.listen_port = $t)
        ' "$f" >"$tmp"; then
        rm -f "$tmp" "$f.bak"; red "修改端口配置失败, 已保持原配置"; return 1
    fi
    chmod 600 "$tmp"
    mv -f "$tmp" "$f" || { rm -f "$tmp" "$f.bak"; red "写入配置失败"; return 1; }
    if ! "$SB_BIN" check -C "$CONF_DIR"; then
        mv -f "$f.bak" "$f"; chmod 600 "$f"; red "配置校验失败, 已还原"; return 1
    fi

    open_ports "$vp/tcp" "$hp/udp" "$tp/udp"
    svc_restart sing-box; sleep 2
    if ! svc_is_active sing-box; then
        mv -f "$f.bak" "$f"; chmod 600 "$f"; svc_restart sing-box >/dev/null 2>&1 || true
        [ "$vp" != "$ov" ] && close_ports "$vp/tcp"
        [ "$hp" != "$oh" ] && [ "$hp" != "$ot" ] && close_ports "$hp/udp"
        [ "$tp" != "$ot" ] && [ "$tp" != "$oh" ] && close_ports "$tp/udp"
        red "新端口启动失败, 已回滚到原端口"; return 1
    fi
    rm -f "$f.bak"

    local to_close=()
    [ "$ov" != "$vp" ] && to_close+=("$ov/tcp")
    [ "$oh" != "$hp" ] && [ "$oh" != "$tp" ] && to_close+=("$oh/udp")
    [ "$ot" != "$tp" ] && [ "$ot" != "$hp" ] && to_close+=("$ot/udp")
    [ "${#to_close[@]}" -gt 0 ] && close_ports "${to_close[@]}"

    CACHED_IP=""
    if build_node_artifacts; then
        green "代理端口已更新: Reality ${vp}/tcp | Hysteria2 ${hp}/udp | TUIC ${tp}/udp (凭据与密钥未变)"
        yellow "提醒: 若服务器带外层云安全组 (GCP / AWS / Oracle / 阿里云), 请确认已放行 tcp/${vp}、udp/${hp}、udp/${tp}!"
        echo
        cat "$URL_FILE"
        echo
    else
        yellow "端口已生效, 但刷新节点链接或推送失败, 请稍后执行 sudo q push"
    fi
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
    local d
    d=$(df -Ph / 2>/dev/null | awk 'NR==2{print $4}')
    echo "${d:-?}"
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
        tp_p=$(env_get "$TP_ENV" TP_PORT "")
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
        upd_s="$(ui_dot_on) 日更 ${C_DIM}每日${UPDATE_TIME:-07:30}${C_RST}"
    else
        upd_s="$(ui_dot_dim) ${C_DIM}日更 未启${C_RST}"
    fi

    if tp_autoupdate_enabled; then
        tp_upd_s="$(ui_dot_on) TP自更 ${C_DIM}每日${TP_UPDATE_TIME:-07:45}${C_RST}"
    else
        tp_upd_s="$(ui_dot_dim) ${C_DIM}TP自更 未启${C_RST}"
    fi

    local hub_s=""
    if [ -f "$HUB_ENV" ]; then
        local hp hn
        hp=$(env_get "$HUB_ENV" HUB_PORT "")
        hn=$(find "$HUB_NODES_DIR" -maxdepth 1 -name '*.yaml' 2>/dev/null | wc -l)
        hub_s="$(svc_is_active q-plus-hub && ui_dot_on || ui_dot_off) Hub汇总 ${C_DIM}:${hp:-?} (${hn}机)${C_RST}"
    fi
    if [ -f "$SYNC_ENV" ]; then
        local sn sm
        sm=$(env_get "$SYNC_ENV" SYNC_MODE "")
        if [ "$sm" != local ]; then
            sn=$(env_get "$SYNC_ENV" NODE_NAME "")
            local sync_s="$(ui_dot_on) 自动推送 ${C_DIM}${sn:-$(get_hostname)}${C_RST}"
            [ -n "$hub_s" ] && hub_s="${hub_s} ${C_DIM}│${C_RST} ${sync_s}" || hub_s="$sync_s"
        fi
    fi

    ui_banner "Q-PLUS v${SCRIPT_VERSION}  ·  VPS 代理与安全运维面板" "快捷键: q / Q" "${C_DIM}快捷键: ${C_CYAN}q${C_DIM} / ${C_CYAN}Q${C_RST}"
    printf "  ${C_DIM}系统环境${C_RST}  %s ${C_DIM}(%s · %s · %s · 网络:%s)${C_RST}\n" "$OS_PRETTY" "$PKG_MGR" "$INIT_SYS" "$tz" "$(get_bbr_status)"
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
    [ -n "$hub_s" ] && printf "  ${C_DIM}多机汇总${C_RST}  %b\n" "$hub_s"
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
            printf " ${C_DIM}(升级系统 → sing-box → 补丁 → 日更 → AGH → Teleproxy)${C_RST}\n"
        else
            printf "\n             ${C_DIM}(升级系统 → sing-box → 补丁 → AGH → Teleproxy)${C_RST}\n"
        fi
        echo
        ui_sec "代理节点" "sing-box · VLESS-Reality / Hysteria2 / TUIC"
        ui_row2 2  "安装 sing-box" ""                  3  "彻底卸载 sing-box (含日志)" "danger"
        ui_row2 4  "节点链接 / 本地订阅 / 二维码" ""   5  "重置凭据与密钥 (保留端口)" ""
        ui_row2 6  "修改 / 重置代理端口" ""            7  "切换 Reality 伪装域名 (测速)" ""
        ui_row2 8  "安全分流策略 (防 BT / 防 SSRF)" ""

        echo
        ui_sec "系统安全与网络优化" "${PKG_MGR} · BBR / UDP / 安全加固 / 补丁"
        ui_row2 9  "开启系统自动打补丁 (自动重启)" ""  10 "立即升级系统软件" ""
        ui_row2 11 "扫描系统漏洞 / 安全更新" ""        12 "自动配置 Swap 交换空间 (≤2G)" ""
        ui_row2 13 "开启 BBR + QUIC/UDP 缓冲区加速" "" 14 "一键安全加固 (权限/内核/SSH防爆破)" "accent"

        echo
        ui_sec "软件与脚本更新" "每日北京时间 07:30 (与补丁错峰)"
        ui_row2 15 "开启/修改每日自动更新 (按组件)" "" 16 "关闭每日自动更新" ""
        ui_row2 17 "立即更新 sing-box 内核" ""         18 "立即更新 AdGuardHome" ""
        ui_row2 19 "更新 Q-PLUS 脚本 (GitHub 最新)" ""

        echo
        ui_sec "去广告 DNS" "AdGuardHome · 并行 DoH / 乐观缓存"
        ui_row2 20 "安装并接入 sing-box" ""            21 "订阅 / 校验规则 (切换模式)" ""
        ui_row2 22 "卸载 AdGuardHome" "danger"

        echo
        ui_sec "Telegram 代理" "Teleproxy Docker · Fake-TLS + 随机填充"
        ui_row2 23 "部署 Teleproxy" ""                 24 "开启/管理 Teleproxy 自动更新" ""
        ui_row2 25 "查看连接链接与二维码" ""           26 "立即更新 Teleproxy 镜像" ""
        ui_row2 27 "卸载 Teleproxy" "danger"

        echo
        ui_sec "诊断、多机汇总与退出"
        ui_row2 28 "查看需开放的端口与协议" ""           29 "配置备份与恢复" ""
        ui_row2 30 "删除备份与清理缓存" ""               31 "查看运行与更新日志" ""
        ui_row2 32 "一键健康与安全诊断 (doctor)" "accent" 33 "多 VPS 节点同步与 YAML 汇总" "accent"
        ui_row2 34 "网卡流量与 Reality 防偷跑审计" "accent" 0  "退出面板" "muted"

        ui_hr light
        printf " ${C_DIM}快捷命令: q auto │ q doctor │ q harden │ q traffic │ q sni │ q hub │ q version${C_RST}\n"
        read -rp "$(printf " ${C_CYAN}▸${C_RST} 请输入编号 [0-34]: ")" choice || exit 0
        echo
        case $choice in
            1)  quick_deploy_all; pause ;;
            2)  install_singbox; pause ;;
            3)  uninstall_singbox; pause ;;
            4)  export_subscription; pause ;;
            5)  reset_credentials; pause ;;
            6)  reset_ports; pause ;;
            7)  change_reality_sni; pause ;;
            8)  manage_route_rules; pause ;;
            9)  enable_os_autoupdate; pause ;;
            10) upgrade_now; pause ;;
            11) scan_vuln; pause ;;
            12) setup_swap; pause ;;
            13) optimize_network; pause ;;
            14) harden_system; pause ;;
            15) enable_sw_autoupdate; pause ;;
            16) disable_sw_autoupdate; pause ;;
            17) update_singbox_now; pause ;;
            18) update_agh_now; pause ;;
            19) update_self; pause ;;
            20) setup_agh; pause ;;
            21) agh_rules_menu; pause ;;
            22) ask_yn "确认卸载 AdGuardHome (删除其全部配置)? [y/N]" n && uninstall_agh; pause ;;
            23) install_teleproxy; pause ;;
            24) manage_teleproxy_autoupdate; pause ;;
            25) show_teleproxy_link; pause ;;
            26) update_teleproxy_now; pause ;;
            27) uninstall_teleproxy; pause ;;
            28) show_required_ports; pause ;;
            29) backup_menu; pause ;;
            30) cleanup_menu; pause ;;
            31) view_logs ;;
            32) run_doctor; pause ;;
            33) hub_sync_menu ;;
            34) traffic_audit_menu ;;
            0)  exit 0 ;;
            *)  red "无效选择"; sleep 1 ;;
        esac
    done
}

# 创建快捷命令 q / Q -> /usr/local/bin/q-plus.sh (支持本地文件原子复制与 curl|bash 管道自动落地)
setup_shortcut() {
    # 严禁回退到 $0 (避免 curl | sudo /bin/bash 时将 /bin/bash 或 ./bash 覆盖到 /usr/local/bin/q-plus.sh)
    local src=${BASH_SOURCE[0]:-} name link tmp
    mkdir -p /usr/local/bin
    if [ -n "$src" ] && [ -f "$src" ] && [ -r "$src" ] && [ ! "$src" -ef "$SHORTCUT_BIN" ] \
        && head -n 1 "$src" 2>/dev/null | grep -qx '#!/usr/bin/env bash' \
        && head -n 20 "$src" 2>/dev/null | grep -q 'q-plus.sh'; then
        if [ ! -x "$SHORTCUT_BIN" ] || ! cmp -s "$src" "$SHORTCUT_BIN"; then
            tmp=$(mktemp /usr/local/bin/.q-plus.XXXXXX) || tmp=""
            if [ -n "$tmp" ] && cp "$src" "$tmp" 2>/dev/null && chmod 755 "$tmp" 2>/dev/null; then
                mv -f "$tmp" "$SHORTCUT_BIN" 2>/dev/null || rm -f "$tmp"
            else
                [ -n "$tmp" ] && rm -f "$tmp"
            fi
        fi
    elif [ -z "$src" ] && [ ! -x "$SHORTCUT_BIN" ] && command -v curl >/dev/null 2>&1; then
        tmp=$(mktemp /usr/local/bin/.q-plus.XXXXXX) || tmp=""
        if [ -n "$tmp" ]; then
            if curl -fsSL -m 20 "$SCRIPT_URL" -o "$tmp" 2>/dev/null; then
                sed -i 's/\r$//' "$tmp" 2>/dev/null || true
                if [ -s "$tmp" ] && head -n 1 "$tmp" | grep -qx '#!/usr/bin/env bash' \
                    && head -n 20 "$tmp" | grep -q 'q-plus.sh' && bash -n "$tmp" 2>/dev/null; then
                    chmod 755 "$tmp" && mv -f "$tmp" "$SHORTCUT_BIN" || rm -f "$tmp"
                else
                    rm -f "$tmp"
                fi
            else
                rm -f "$tmp"
            fi
        fi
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

print_cli_usage() {
    echo "Q-PLUS v${SCRIPT_VERSION}"
    echo "用法: q [menu|version|changelog|diff|auto|hub-auto|join <URL> <TOKEN> [NAME]|status|doctor|harden|traffic|sni|hub|sync|push|agh-lock|update|restart|ports|links|sub|bbr|backup|clean|refresh-helpers]"
}

# 参数预检: --help / --version / changelog / diff 或非法子命令直接返回, 不触发 sudo 提权 / 快捷命令覆盖 / 定时器迁移
case "${1:-menu}" in
    -h|--help|help)
        print_cli_usage
        exit 0
        ;;
    -v|--version|version)
        echo "Q-PLUS v${SCRIPT_VERSION}"
        exit 0
        ;;
    changelog|changes)
        show_script_changelog
        exit 0
        ;;
    diff)
        show_script_diff
        exit 0
        ;;
    menu|""|auto|hub-auto|join|agh-lock|refresh-helpers|status|doctor|harden|traffic|sni|restart|ports|bbr|sub|push|sync|hub|update|backup|clean|links)
        ;;
    *)
        print_cli_usage >&2
        exit 2
        ;;
esac

check_env "$@"
setup_shortcut
load_state
migrate_schedule

case "${1:-menu}" in
    menu|"")
        if [ ! -t 0 ] && [ -r /dev/tty ]; then
            exec </dev/tty
        fi
        main_menu
        ;;
    auto)     quick_deploy_all auto ;;
    hub-auto) quick_deploy_all hub ;;
    join)     join_hub_auto "${2:-}" "${3:-}" "${4:-}" ;;
    agh-lock) agh_lock_local ;;
    refresh-helpers) ensure_helpers; harden_file_perms quiet ;;
    status)   show_status ;;
    doctor)   run_doctor ;;
    harden)   harden_system "${2:-}" ;;
    traffic)  show_traffic_audit ;;
    sni)      change_reality_sni ;;
    restart)  restart_all_services ;;
    ports)
        case "${2:-show}" in
            show|"") show_required_ports ;;
            reset)   reset_ports ;;
            *)       echo "用法: q ports [show|reset]" >&2; exit 2 ;;
        esac
        ;;
    bbr)      optimize_network ;;
    sub)      export_subscription b64 ;;
    push)
        [ -f "$CONF_DIR/inbounds.json" ] || { red "尚未安装 sing-box ($CONF_DIR/inbounds.json 不存在), 无法生成并推送节点 YAML"; exit 1; }
        CACHED_IP=""
        build_node_artifacts --no-push && push_node_yaml manual
        ;;
    sync)
        case "${2:-menu}" in
            menu|"") hub_sync_menu ;;
            setup)   setup_node_sync ;;
            push)
                [ -f "$CONF_DIR/inbounds.json" ] || { red "尚未安装 sing-box ($CONF_DIR/inbounds.json 不存在), 无法生成并推送节点 YAML"; exit 1; }
                CACHED_IP=""
                build_node_artifacts --no-push && push_node_yaml manual
                ;;
            off)     disable_node_sync ;;
            *)       echo "用法: q sync [menu|setup|push|off]" >&2; exit 2 ;;
        esac
        ;;
    hub)
        case "${2:-menu}" in
            menu|"")   hub_sync_menu ;;
            init)
                if [ "${3:-}" = auto ] || [ "${3:-}" = --auto ]; then init_hub auto; else init_hub; fi
                ;;
            auto)      init_hub auto ;;
            merge)     hub_merge_now ;;
            update|refresh) hub_sync_and_update_all ;;
            info)      hub_show_info ;;
            qr)        hub_show_qr ;;
            v2ray)     hub_show_v2ray ;;
            nodes)     hub_manage_nodes ;;
            rules)     hub_switch_rules ;;
            rotate)    hub_rotate_tokens ;;
            uninstall) uninstall_hub ;;
            *)         echo "用法: q hub [menu|auto|init|info|qr|v2ray|merge|update|nodes|rules|rotate|uninstall]" >&2; exit 2 ;;
        esac
        ;;
    update)
        if ! command -v curl >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1 || ! command -v tar >/dev/null 2>&1; then
            pkg_install curl jq ca-certificates tar >/dev/null 2>&1
        fi
        ensure_helpers
        bash "$LIB_DIR/autoupdate.sh" all-force
        ;;
    backup)  do_backup ;;
    clean)   clean_caches_and_baks keep1 ;;
    links)   show_nodes; echo; show_teleproxy_link ;;
esac
