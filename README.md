# Q-PLUS (`v1.0.9`)

> 跨发行版 Linux VPS 一键代理、多机节点 YAML 自动汇总与安全运维管理脚本（`sing-box` / `AdGuardHome` / `Teleproxy` / `Multi-VPS Hub`）

Q-PLUS 提供响应式交互终端面板，自动适配主流 Linux 发行版的包管理器与服务管理器（`systemd` / `OpenRC`），集成多协议代理部署、**多 VPS 节点变更自动推送与统一 YAML 汇总分流**、BBR + QUIC/UDP 内核调优、去广告 DNS（Web/DNS 强制仅本机访问）与看门狗、Telegram MTProto 代理、系统安全补丁、漏洞扫描、一键健康诊断（`q doctor`）及全链路自动更新。

---

## 🚀 一键下载脚本与快速部署

### 1. 下载脚本并打开交互式面板（`curl` / `wget`）
```bash
# curl 版（推荐）
curl -fsSL https://raw.githubusercontent.com/corestudy/Q-PLUS/main/q-plus.sh -o q-plus.sh && sudo bash q-plus.sh

# wget 版
wget -qO q-plus.sh https://raw.githubusercontent.com/corestudy/Q-PLUS/main/q-plus.sh && sudo bash q-plus.sh
```

> 首次运行后会自动安装快捷命令，后续在终端直接输入 `q` 或 `Q` 即可再次唤起管理面板。

### 2. 单台 VPS 零交互一键全套部署
```bash
curl -fsSL https://raw.githubusercontent.com/corestudy/Q-PLUS/main/q-plus.sh | sudo bash -s -- auto
```

### 3. 多台 VPS 一键部署汇总订阅（最推荐）

**第 1 台主 VPS（全套部署 + 汇总中心 Hub 主机，全程零交互）**：
```bash
# 新机直接一行部署
curl -fsSL https://raw.githubusercontent.com/corestudy/Q-PLUS/main/q-plus.sh | sudo bash -s -- hub-auto

# 若本机已安装 Q-PLUS，直接启用汇总中心
sudo q hub auto
```

> 执行完成后会自动打印：
> - **📱 客户端一键订阅地址**：`http://<主VPS_IP>:18888/sub/<SUB_TOKEN>`（直接粘贴进 Clash Verge Rev / FlClash / Mihomo Party / **v2rayNG** / Shadowrocket，自动按客户端返回 Clash YAML 或 v2rayNG Base64，亦可用 `?format=v2ray` 显式指定，默认每 1 小时自动刷新）
> - **⚡ 手机浏览器一键导入页**：`http://<主VPS_IP>:18888/import/<SUB_TOKEN>`（手机打开或跑 `sudo q hub qr` 扫码，HTTP 模式下直接点绿色按钮即可免 HTTPS 一键导入全部 VLESS / Hysteria2 节点到 **v2rayNG**，亦支持 Clash / Shadowrocket，并附「一键复制全部节点链接」按钮兜底）
> - **🖥️ 其他 VPS 一键加入命令**

**第 2 ~ N 台 VPS（直接粘贴主 VPS 输出的加入命令，自动 GeoIP 地区命名防冲突）**：
```bash
# 全自动命名（如 jp-tokyo-42 / us-losangeles-18，新机自动全套部署，已装机 2 秒完成绑定推送）
curl -fsSL https://raw.githubusercontent.com/corestudy/Q-PLUS/main/q-plus.sh | sudo bash -s -- join "http://<主VPS_IP>:18888" "<HUB_PUSH_TOKEN>"

# 已安装 Q-PLUS 的机器直接加入
sudo q join "http://<主VPS_IP>:18888" "<HUB_PUSH_TOKEN>"

# 可选：指定自定义节点名（建议带地区前缀，如 jp-01 / us-la / sg-01 / hk-01）
sudo q join "http://<主VPS_IP>:18888" "<HUB_PUSH_TOKEN>" "jp-tokyo"
```

### 4. Alpine Linux 全新机器前置安装命令
全新 Alpine 镜像默认不含 `bash` 与 `curl`，先执行一行安装前置工具后再运行上面的任意命令（以 `root` 运行可省略 `sudo`）：
```sh
apk add --no-cache bash curl ca-certificates
curl -fsSL https://raw.githubusercontent.com/corestudy/Q-PLUS/main/q-plus.sh -o q-plus.sh && bash q-plus.sh
```

### 5. 已有 VPS 一键升级到最新版本并应用全部安全加固
```bash
# 已安装最新版（支持自动更新、一键安全加固与端到端诊断）
sudo q update && sudo q harden && sudo q doctor

# 老版本手动强制覆盖升级
sudo curl -fsSL https://raw.githubusercontent.com/corestudy/Q-PLUS/main/q-plus.sh -o /usr/local/bin/q-plus.sh && sudo chmod 755 /usr/local/bin/q-plus.sh && sudo q refresh-helpers && sudo q harden && sudo q hub merge 2>/dev/null || true
```

---

## ⌨️ 所有快捷命令（`q` / `Q` CLI 完整速查）

首次运行（包括 `curl | bash` 管道模式）后，脚本会自动安装 `/usr/local/bin/q` 与 `/usr/local/bin/Q` 快捷命令（非 root 执行本地脚本时会自动通过 `sudo` 提权）。

### 1. 部署与多机加入命令
| 命令 | 说明 |
| :--- | :--- |
| `sudo q` / `sudo Q` / `sudo q menu` | 打开交互式运维管理面板 |
| `sudo q auto` | **单机零交互一键全套部署**（小内存优先建 Swap → 升级系统 → sing-box + BBR → 补丁 → 每日自动更新 → AGH → Teleproxy） |
| `sudo q hub-auto` | **主 VPS 零交互一键全套部署 + 开启多机汇总中心（Hub）**，输出订阅链接与一键加入命令 |
| `sudo q join <URL> <TOKEN> [节点名]` | **节点 VPS 傻瓜式一键加入汇总中心**（先做 2 秒连通与密钥预检，未装机自动部署，已装机 2 秒绑定并推送） |

### 2. 多机汇总中心（Hub 端）命令
| 命令 | 说明 |
| :--- | :--- |
| `sudo q hub` | 打开「多 VPS 节点同步与 YAML 汇总中心」交互子菜单 |
| `sudo q hub auto` / `sudo q hub init --auto` | 零交互在本机快速部署并启动 `q-plus-hub` 汇总中心（默认端口 `18888`，规则集 `meta-mrs`） |
| `sudo q hub init` | 交互式配置汇总中心（自定义端口、规则集、是否合并本机节点） |
| `sudo q hub info` | 查看客户端一键订阅 URL（含 v2rayNG 专用地址、手机一键导入页与深链）、其他 VPS 一键加入命令及服务状态 |
| `sudo q hub qr` | 在终端生成手机扫码一键导入二维码（第 1 码供手机相机/浏览器打开导入页；第 2 码供 v2rayNG 内「+ → 扫描二维码」直扫，HTTP 模式下自动按单节点输出高清二维码免 HTTPS 拦截） |
| `sudo q hub v2ray` | 直接输出汇总中心全部 v2rayNG 兼容节点链接（VLESS / Hysteria2），整段复制回 v2rayNG「+ → 从剪贴板导入」即可一键导入全部节点 |
| `sudo q hub update` | **一键汇总所有 YAML 并更新订阅**（刷新本机最新 YAML + 清理旧副本 + 热更新引擎并合并全部 `nodes/*.yaml` + 探活标出超时僵尸节点 + 重启服务刷新 ETag；对应菜单 `33 -> 4`） |
| `sudo q hub merge` | 立即重新合并所有节点 YAML 生成 `/etc/q-plus-hub/merged.yaml`（若引擎更新会自动热重启服务） |
| `sudo q hub nodes` | 查看已收录的远端 VPS 节点列表、来源 IP、更新时间，并支持删除下线节点 |
| `sudo q hub rules` | 切换 GitHub 高星分流规则集（`meta-mrs` 5.8k+★ / `loyalsoldier` 29.6k+★ + `blackmatrix7` 28.8k+★） |
| `sudo q hub rotate` | **一键轮换**汇总中心订阅密钥（`HUB_SUB_TOKEN`）与推送密钥（`HUB_PUSH_TOKEN`） |
| `sudo q hub uninstall` | 停止并彻底卸载汇总中心（同时清理防火墙放行端口） |

### 3. 节点自动同步（Spoke 节点端）命令
| 命令 | 说明 |
| :--- | :--- |
| `sudo q sync` | 打开「多 VPS 节点同步与 YAML 汇总中心」交互子菜单 |
| `sudo q sync setup` | 交互式绑定汇总中心（支持 HTTP Token API 与 SSH/SCP 免密推送两种模式，自动推荐 GeoIP 地区节点名） |
| `sudo q push` / `sudo q sync push` | 清除缓存 IP、重新生成本机最新 `clash-meta.yaml` 并立即推送至汇总中心触发合并 |
| `sudo q sync off` | 取消本机节点自动同步配置（删除 `/etc/sing-box/sync.env`） |

### 4. 节点链接、订阅与端口命令
| 命令 | 说明 |
| :--- | :--- |
| `sudo q links` | 输出本机 `sing-box` 三协议节点链接与 `Teleproxy` Telegram 代理链接 |
| `sudo q sub` | 直接输出纯本地生成的 Base64 聚合订阅字符串（可直接复制导入 v2rayN / Shadowrocket / Karing） |
| `sudo q ports` / `sudo q ports reset` | 查看所有已装服务的端口、协议、实时监听状态及一键放行 `ufw`/`firewalld`；加 `reset` 可手动修改/还原或随机重置代理端口 |

### 5. 诊断、安全加固与系统运维命令
| 命令 | 说明 |
| :--- | :--- |
| `q version` / `q -v` | 查看当前 Q-PLUS 脚本版本号（按语义化版本递增） |
| `q changelog` | 查看最近一次脚本更新变更报告（`/var/log/sb-last-update.log`）与内置历史版本更新日志（无需 `sudo`） |
| `q diff` | 对比上一版备份（`q-plus.sh.bak`）与当前脚本的代码变动统计与逐行 `diff -u` 差异（无需 `sudo`） |
| `sudo q status` | 显示系统资源、BBR/UDP 状态、核心服务、定时任务与多机汇总状态卡片 |
| `sudo q doctor` | **一键端到端健康与安全诊断**（校验配置语法、端口暴露审计、DNS 解析与去广告拦截、**Reality Target 共享 CDN 偷跑风险与防重放审计**、敏感文件权限基线、内核安全参数、SSH 防爆破状态、网卡累计流量、BBR、NTP 时钟、Hub `/health`） |
| `sudo q harden` / `sudo q harden --fail2ban` | **一键安全加固**（收紧全部敏感目录/密钥文件至 `700`/`600`、锁定 AGH 仅监听本机、启用内核 SYN Cookie/宽松反向路径/防路由重定向参数、自动补齐旧节点 Reality `max_time_difference` 防重放、升级 `sing-box`/`q-plus-hub` systemd 沙箱单元、可选一键启用 Fail2ban SSH 防爆破） |
| `sudo q traffic` | **网卡流量与 Reality 连接异常审计**（内核级主网卡 RX/TX 流量与日均预警、Reality 端口活跃来源 IP 排行、Target 共享 CDN 检测、`vnstat` 日/月独立统计） |
| `sudo q sni` | 交互式测速并安全切换 Reality 伪装域名（自动识别并拦截/警告大型共享公共 CDN 域名） |
| `sudo q agh-lock` | **强制将 AdGuardHome Web 面板与 DNS 锁定至仅本机 `127.0.0.1`**（修复公网 3000/5353 暴露） |
| `sudo q bbr` | 一键应用按内存自适应的 TCP BBR + QUIC/UDP 缓冲区内核调优 |
| `sudo q restart` | 一键重启所有已安装服务（`AdGuardHome` / `sing-box` / `Teleproxy` / `q-plus-hub`） |
| `sudo q update` | 立即执行全量更新（Q-PLUS 脚本 + 自动展示本次更新变更摘要 + Hub 引擎热更新 + `sing-box` + `AdGuardHome` + `Teleproxy` + 节点同步 + 漏洞扫描） |
| `sudo q backup` | 一键打包备份全部核心配置与密钥至 `/root/q-plus-backups/`（权限 `700`，自动保留最近 5 份） |
| `sudo q clean` | 一键安全清理（保留最新 1 份备份，清理旧备份、升级 `.bak`、包缓存、Docker 悬空镜像、压缩 systemd 日志至 50MB） |
| `sudo q refresh-helpers` | 强制重新生成 `/usr/local/lib/sb/` 下的辅助脚本与 systemd 定时器配置 |

---

## 🛠️ 后台辅助脚本、SSH 隧道与常用排障命令

### 1. 后台辅助脚本直接调用
```bash
# 按组件单独执行更新或漏洞扫描
sudo /usr/local/lib/sb/autoupdate.sh self        # 仅更新 Q-PLUS 脚本（含 Hub 热重载与 AGH 本地锁定）
sudo /usr/local/lib/sb/autoupdate.sh core        # 仅更新 sing-box 内核（失败自动回滚）
sudo /usr/local/lib/sb/autoupdate.sh agh         # 仅更新 AdGuardHome
sudo /usr/local/lib/sb/autoupdate.sh teleproxy   # 仅更新 Teleproxy Docker 镜像（失败自动回滚）
sudo /usr/local/lib/sb/autoupdate.sh scan        # 仅执行系统漏洞 / 安全更新扫描
sudo /usr/local/lib/sb/autoupdate.sh all         # 执行全部已启用组件的自动更新与漏洞扫描

# 手动触发一次 DNS 看门狗巡检
sudo /usr/local/lib/sb/dns-watchdog.sh

# 手动运行多机汇总引擎（合并 / 启动服务）
sudo python3 /usr/local/lib/sb/q-plus-hub.py merge
sudo python3 /usr/local/lib/sb/q-plus-hub.py serve
```

### 2. 安全访问本地面板（SSH 隧道命令，在本地电脑执行）
```bash
# 访问 AdGuardHome Web 管理面板（已强制仅监听 127.0.0.1:3000）
ssh -L 3000:127.0.0.1:3000 root@<VPS_IP>
# 建立隧道后在本地浏览器打开: http://127.0.0.1:3000
# 查看自动生成的管理员账号密码（在 VPS 上执行）:
sudo cat /opt/AdGuardHome/.agh.curlrc

# 访问 Teleproxy 本地统计与二维码页（仅监听 127.0.0.1:8888）
ssh -L 8888:127.0.0.1:8888 root@<VPS_IP>
# 本地浏览器打开: http://127.0.0.1:8888/stats 或 http://127.0.0.1:8888/link
```

### 3. 汇总中心 HTTP API 与连通性验证命令
```bash
# 1. 验证汇总中心公网端口是否放行（返回 {"status": "ok"} 即畅通）
curl -fsS http://<HUB_IP>:18888/health

# 2. 检查订阅响应头（验证文件名 Q-PLUS.yaml 与 1 小时自动更新间隔；加 ?format=v2ray 可验证 v2rayNG Base64 订阅）
curl -fsSI http://<HUB_IP>:18888/sub/<HUB_SUB_TOKEN>
curl -fsSI "http://<HUB_IP>:18888/sub/<HUB_SUB_TOKEN>?format=v2ray"

# 3. 查询当前已同步的所有 VPS 节点（JSON）
curl -fsS -H "Authorization: Bearer <HUB_PUSH_TOKEN>" http://<HUB_IP>:18888/api/nodes

# 4. 手动推送单个 YAML 文件到汇总中心
curl -fsS -X POST -H "Authorization: Bearer <HUB_PUSH_TOKEN>" --data-binary @/etc/sing-box/clash-meta.yaml http://<HUB_IP>:18888/api/push/<节点名>

# 5. 通过 API 移除已下线的 VPS 节点并自动重新合并
curl -fsS -X DELETE -H "Authorization: Bearer <HUB_PUSH_TOKEN>" http://<HUB_IP>:18888/api/node/<节点名>
```

### 4. DNS 去广告与服务日志常用检查命令
```bash
# 测试 AdGuardHome 正常解析与广告拦截（广告域名应返回 0.0.0.0 或空）
dig +short @127.0.0.1 -p 5353 www.cloudflare.com
dig +short @127.0.0.1 -p 5353 doubleclick.net

# 查看各核心服务状态（systemd）
sudo systemctl status sing-box AdGuardHome q-plus-hub --no-pager

# 查看定时任务下次触发时间（systemd）
sudo systemctl list-timers 'sb-*' 'apt-daily*' --no-pager

# 实时查看日志
sudo tail -f /var/log/sing-box/sing-box.log
sudo tail -f /var/log/q-plus-hub.log
sudo tail -f /var/log/sb-autoupdate.log
```

### 5. 汇总中心高级配置项（`/etc/q-plus-hub/hub.env`）
修改后执行 `sudo q hub merge && sudo systemctl restart q-plus-hub` 生效：

| 配置项 | 默认值 | 说明 |
| :--- | :--- | :--- |
| `HUB_BIND` | `0.0.0.0` | 监听地址（配合 Nginx/Caddy 反代 HTTPS 可改为 `127.0.0.1`；IPv6 双栈可设为 `::`） |
| `HUB_PORT` | `18888` | 汇总与订阅监听端口 |
| `HUB_SUB_NAME` | `Q-PLUS.yaml` | 客户端导入显示的订阅文件名（无引号，兼容 Clash Verge Rev） |
| `HUB_SUB_INTERVAL` | `1` | 下发给客户端的自动更新间隔（单位：小时，写入 `Profile-Update-Interval` 响应头） |
| `HUB_RULE_PROFILE` | `meta-mrs` | 分流规则集：`meta-mrs`（MetaCubeX `.mrs`）或 `loyalsoldier`（Loyalsoldier + blackmatrix7） |
| `HUB_RULE_CDN` | 空 | 可选 GitHub 加速前缀（如 `https://ghfast.top`），加速国内客户端拉取规则集 |
| `HUB_INCLUDE_LOCAL` | `1` | 是否将汇总中心本机的 `sing-box` 节点自动合并入 `merged.yaml`（`1` 是 / `0` 否） |
| `HUB_TLS_CERT` / `HUB_TLS_KEY` | 空 | 可选原生 HTTPS 证书与私钥绝对路径（填妥重启后自动启用 HTTPS） |

---

## 系统兼容性

| 类别 | 支持范围 |
| :--- | :--- |
| **发行版** | Debian / Ubuntu / CentOS / Rocky / Alma / Fedora / Alpine / Arch / openSUSE |
| **包管理器** | `apt` / `dnf` / `yum` / `apk` / `pacman` / `zypper` |
| **服务管理** | `systemd` / `OpenRC` |
| **CPU 架构** | `amd64` (`x86_64`) / `arm64` (`aarch64`) / `armv7` / `386` / `s390x` |

---

## 核心功能架构

### 1. sing-box 多协议代理（官方 SagerNet 内核）
- 自动拉取 [SagerNet/sing-box](https://github.com/SagerNet/sing-box) 最新稳定版，内置重试、HTTP/1.1 回退、**GitHub API 限流重定向回退**与官方 **SHA256** 校验。
- 一键生成三协议入站（三协议独立强密码、`/etc/sing-box/conf` 目录 `700` 与 `inbounds.json` 权限 `600` 加固、systemd `NoNewPrivileges` / `PrivateTmp`、OpenRC `rc_ulimit="-n 1048576"`）：
  - **VLESS-Reality**（TCP，`xtls-rprx-vision`，`fp=chrome`，**内置非大型共享公共 CDN、支持 TLS 1.3 + HTTP/2 且覆盖亚太/美西/欧洲的独立基础设施域名池 + DNS CNAME/响应头共享 CDN 风险自动识别**、启用 `max_time_difference: "2m"` 防重放与单一随机 `short_id`，支持 `q sni` / 菜单 `7` 安全热切换，避免未认证回落流量被第三方偷跑）
  - **Hysteria2**（UDP，带 SAN 的自签 P-256 证书 + `pinSHA256` / Mihomo `fingerprint` 证书钉扎，伪装 `https://bing.com`）
  - **TUIC v5**（UDP，BBR 拥塞控制，ALPN `h3`，Mihomo YAML 启用 `fingerprint` 证书钉扎）
- **原生安全分流策略（菜单 `8`）**：sing-box 1.12+ Rule Actions（`sniff` + 默认拦截 `bittorrent` 防 DMCA 封机 + 默认拦截 `ip_is_private` 防 SSRF）。
- **纯本地多端订阅与二维码（菜单 `4` / `q sub`）**：本地生成 `url.txt`、Base64 订阅 `sub.b64` 与完整可独立导入的跨平台多设备 Mihomo 配置 `clash-meta.yaml`（Windows / macOS / iOS / Android 多设备共用同一份 YAML），支持终端二维码展示。

### 2. 多 VPS 节点自动同步与 YAML 统一汇总中心（菜单 `33`）
```text
[节点 VPS A (jp-tokyo-42)] ─(节点变更自动推送 YAML)─┐
[节点 VPS B (us-la-18)]    ─(节点变更自动推送 YAML)─┼─▶ [汇总中心 Hub VPS (q-plus-hub)]
[节点 VPS C (sg-01-9)]     ─(节点变更自动推送 YAML)─┘        │
                                                             ├─ 鉴权校验 + 原子写入 /etc/q-plus-hub/nodes/<node>.yaml
                                                             ├─ 自动去重合并 + 保留名防冲突 + 按地区正则动态分组
                                                             ├─ 套用 GitHub 高星 (>1k★) 主流分流规则
                                                             └─ 输出 /etc/q-plus-hub/merged.yaml
                                                                提供 Token 订阅接口: http://<HUB>:<PORT>/sub/<SUB_TOKEN>
```
- **高星分流规则源（>= 1k Stars）**：
  - 默认 `meta-mrs`：[MetaCubeX/meta-rules-dat](https://github.com/MetaCubeX/meta-rules-dat)（**5.8k+ Stars**）官方 `.mrs` 二进制规则集。
  - 可选 `loyalsoldier`：[Loyalsoldier/clash-rules](https://github.com/Loyalsoldier/clash-rules)（**29.6k+ Stars**）+ [blackmatrix7/ios_rule_script](https://github.com/blackmatrix7/ios_rule_script)（**28.8k+ Stars**）。
- **跨平台多设备共用优化（同一份 YAML 支持 3+ 台设备同时使用）**：`find-process-mode: off`（兼容 PC / iOS / Android / 路由器且省电）、完整三端 `fake-ip-filter`（防 Android Wi-Fi 感叹号、iOS 门户/推送异常与 STUN 断连）、`keep-alive-idle: 600`、`lazy: true` 按需测速（避免多设备同时空转测速）、`⚖️ 负载均衡`（`consistent-hashing` 一致性哈希分流不掉登录态）、TUIC `reduce-rtt: true` 移动网络秒切，以及订阅接口 `ETag` / `304 Not Modified` 缓存。
- **安全与高可用加固**：**单 IP 防爆破速率限制（5 分钟内认证失败 ≥10 次自动封禁 10 分钟并返回 `429` + `Retry-After`）**、仅对本机回环反代信任 `X-Forwarded-Proto`/`X-Real-IP`、严格 `Content-Security-Policy` / `X-Frame-Options: DENY` / `X-Content-Type-Options: nosniff` / `Referrer-Policy: no-referrer` 安全响应头、隐藏 `Server` 版本指纹与脱敏 `500` 内部异常、原生 TLS 强制 `TLSv1.2+`、10s Socket 超时与 15s 请求体截止防 Slowloris、32 并发连接限流、跨进程 `flock` 合并锁、YAML 语法与防注入严格校验、支持每节点独立推送密钥（`/etc/q-plus-hub/node-tokens.env`）、systemd 沙箱隔离（`ProtectSystem`/`ProtectHome`/`ProtectKernel*`/`RestrictSUIDSGID`/`LockPersonality`/`TasksMax=64`/`MemoryMax=128M`）、非阻塞工作线程 TLS 握手、日志 `/sub/***` 与 `/import/***` 令牌脱敏及 512KB 自动截断、IPv6 双栈支持。

### 3. 内核网络加速与安全加固（TCP BBR + QUIC/UDP 缓冲 + 抗攻击参数）
- 按 VPS 物理内存自适应配置 `rmem_max`/`wmem_max`（16 / 25 / 64 MiB）与 `rmem_default`/`wmem_default`、`fq + bbr`（持久化 `tcp_bbr` 模块）、`tcp_fastopen`、`tcp_mtu_probing`，并同步启用 `tcp_syncookies=1`、`tcp_rfc1337=1`、`rp_filter=2`（宽松反向路径校验，兼容云多网卡与 Docker）、禁用 IPv4/IPv6 ICMP 路由重定向与源路由（持久化至 `/etc/sysctl.d/99-z-q-plus-net.conf`），大幅提升 Hysteria2 / TUIC 吞吐与内核抗扫描/抗欺骗能力，并自动兼容只读容器跳过。

### 4. AdGuardHome 去广告 DNS + 本地安全锁定 + 看门狗
- **强制仅监听本机 `127.0.0.1`**：Web 面板（`3000`）与 DNS（`5353`）均禁止暴露公网，已有旧部署可通过 `sudo q agh-lock` 一键锁定。
- **自动性能调优**：`ratelimit: 0`（消除单机 `127.0.0.1` 触发默认 20 QPS 限流）、并行加密 DoH 上游（Cloudflare + Google）、乐观缓存（`cache_optimistic: true`）、`refuse_any: true`、24 小时日志保留；≤768MB 小内存自动选轻量规则模式，端口冲突自动避让。
- **DNS 自愈看门狗**：连续 3 次无响应先重启、仍失败自动降级回系统 DNS，降级期间每 15 分钟自动尝试拉起恢复。

### 5. Teleproxy（Telegram MTProto，Docker 部署）
- 官方轻量镜像（`ghcr.io/teleproxy/teleproxy:latest`），启用 Direct-to-DC、Fake-TLS 与 `RANDOM_PADDING=true`，容器限制 `--security-opt no-new-privileges:true`、`--cap-drop=ALL --cap-add=NET_BIND_SERVICE`、`--pids-limit 128`、`--memory 128m`，独立每日自动更新并校验 `RestartCount == 0` 失败自动回滚。

---

## 交互式菜单功能一览（主菜单 `0`–`34`）

| 编号 | 功能 |
| :--- | :--- |
| `1` | **傻瓜式一键全套部署**（可选：`1` 单机全套 / `2` 全套 + 汇总中心主机 / `3` 全套 + 自动加入汇总中心） |
| `2` – `8` | 安装 / 彻底卸载 `sing-box`（`2`/`3`）、查看节点链接/本地订阅/二维码（`4`）、**重置凭据与密钥（保留端口，`5`）**、**修改 / 重置代理端口（支持还原原端口或随机重置，`6`）**、切换 Reality 伪装域名（`7`）、安全分流策略（`8`） |
| `9` – `14` | 开启系统每日自动打补丁与内核自动重启（`9`）、立即升级系统（`10`）、漏洞扫描（`11`）、自动配置 Swap（`12`）、开启 BBR + UDP 加速（`13`）、**一键安全加固（权限/内核/Reality 防重放/沙箱/Fail2ban，`14`）** |
| `15` – `19` | 开启/修改/关闭每日自动更新（`15`/`16`，默认北京时间 `07:30` 与 `07:00` 系统补丁错峰，按组件开关）、立即更新 sing-box / AdGuardHome / Q-PLUS 脚本（`17`/`18`/`19`） |
| `20` – `22` | 安装并接入 `AdGuardHome`（`20`，自动锁定 `127.0.0.1` + 并行 DoH + 乐观缓存）、订阅/校验规则与切换模式（`21`）、卸载（`22`） |
| `23` – `27` | 部署 `Teleproxy`（`23`）、开启/管理自动更新（`24`）、查看链接与二维码（`25`）、立即更新镜像（`26`）、卸载（`27`） |
| `28` – `31` | 查看需开放端口与协议（`28`）、配置备份与恢复（`29`）、删除备份与清理缓存（`30`）、日志中心（`31`，含 10 类日志，第 `10` 项可查看脚本版本日志与最近更新变更） |
| `32` – `34` | **一键健康与安全诊断 `doctor`**（`32`）、**多 VPS 节点自动同步与 YAML 汇总中心**（`33`，含 10 项 Hub/节点管理、一键汇总更新与密钥轮换）、**网卡流量与 Reality 防偷跑审计**（`34`，含 `vnStat` 一键安装、`iftop` 实时流量与活跃连接来源审计） |
| `0` | 退出面板 |

---

## 主要文件与日志路径

| 路径 | 说明 |
| :--- | :--- |
| `/usr/local/bin/q-plus.sh`（软链 `q` / `Q`） | 脚本本体与快捷命令 |
| `/etc/sing-box/` | `sing-box` 程序、分文件配置（`conf/` 权限 `700`，`inbounds.json` 权限 `600`）、节点链接（`url.txt`）、本地订阅（`sub.b64` / `clash-meta.yaml`）、同步配置（`sync.env`） |
| `/etc/q-plus-hub/` | 多 VPS 汇总中心配置（`hub.env`）、各机节点目录（`nodes/`）与统一合并输出（`merged.yaml` / `merged.b64`，权限 `600`） |
| `/opt/AdGuardHome/` | AdGuardHome 程序、配置及 API 凭据（`.agh.curlrc`，权限 `600`） |
| `/etc/teleproxy/` | Teleproxy Docker 环境配置（`docker.env`）与连接链接（`url.txt`） |
| `/usr/local/lib/sb/` | 自动更新脚本（`autoupdate.sh`）、DNS 看门狗（`dns-watchdog.sh`）与汇总中心引擎（`q-plus-hub.py`） |
| `/etc/sysctl.d/99-z-q-plus-net.conf` | TCP BBR 与 QUIC/UDP 缓冲区内核调优配置（优先于 `99-sysctl.conf`） |
| `/root/q-plus-backups/` | 配置备份归档目录（权限 `700`，自动保留最近 5 份） |
| `/var/log/sing-box/sing-box.log` | `sing-box` 运行日志 |
| `/var/log/q-plus-hub.log` / `/var/log/sb-sync.log` | 汇总中心日志（`600` 权限，自动脱敏 `/sub/***` 且超 512KB 截断）与节点同步日志 |
| `/var/log/sb-autoupdate.log` / `/var/log/sb-last-update.log` | 软件自动更新日志与最近一次脚本更新变更报告（`q changelog` 查看） |
| `/var/log/sb-dns.log` | DNS 看门狗切换日志 |
| `/var/log/sb-vuln-scan.log` | 系统漏洞 / 安全更新扫描报告 |

---

## 使用注意事项

1. **云厂商安全组**：脚本会自动放行系统内的 `ufw` / `firewalld`，若服务器位于 GCP / AWS / 阿里云 / Oracle Cloud 等带外层安全组的平台，请新建来源为 `0.0.0.0/0` 的入站规则，放行 `sudo q ports` 列出的全部【必须放行】TCP/UDP 端口（汇总中心需放行 `tcp/18888` 或反代 443 端口）。
2. **AdGuardHome 安全说明**：Web 面板（`3000`）与 DNS（`5353`）均已强制仅绑定 `127.0.0.1`，禁止开放至公网，管理面板请始终通过上方 SSH 隧道命令访问。
3. **多机汇总隐私与传输安全**：`merged.yaml` 包含全部节点凭据，切勿上传至公开仓库；如令牌疑似泄露可随时运行 `sudo q hub rotate`（或菜单 `33 -> 6`）轮换密钥；可在 `/etc/q-plus-hub/node-tokens.env` 为单台节点配置隔离推送密钥（`<节点名>=<密钥>`），加入时亦可用 `HUB_TOKEN='<密钥>' sudo -E q join ...` 避免命令行历史记录，建议在汇总中心前配置 Caddy / Nginx 反代 HTTPS 或在 `hub.env` 启用原生 TLS。
4. **错峰自动更新与重启说明**：定时任务默认按北京时间错峰运行——**`07:00`** 系统安全补丁（含内核更新自动 `reboot`）→ **`07:30`** 软件/脚本每日更新与漏洞扫描（含 `DPkg::Lock::Timeout=120` 锁等待兜底）→ **`07:45`** Teleproxy 独立镜像更新，避免系统重启打断升级或包管理抢锁。
5. **VLESS-Reality 防回落偷跑说明**：`sing-box` 目前未内置 Xray 的 `limitFallbackUpload` / `limitFallbackDownload` 参数，因此避免使用 Cloudflare / Akamai / Fastly / CloudFront / Azure 等大型共享公共 CDN 作为 Reality Target 至关重要。`v1.0.1` 起默认候选池已全部替换为非共享 CDN 的独立基础设施域名并启用自动风险检测；已有老节点请运行 `sudo q doctor` 检查，若命中风险请执行 `sudo q sni` 更换，并通过菜单 `34` 安装 `vnStat` 独立流量监控及开启云厂商 50%/70%/90% 流量告警。
