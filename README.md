# Q-PLUS

> 跨发行版 Linux VPS 一键代理、多机节点 YAML 自动汇总与安全运维管理脚本（`sing-box` / `AdGuardHome` / `Teleproxy` / `Multi-VPS Hub`）

Q-PLUS 提供响应式交互终端面板，自动适配主流 Linux 发行版的包管理器与服务管理器（`systemd` / `OpenRC`），集成多协议代理部署、**多 VPS 节点变更自动推送与统一 YAML 汇总分流**、BBR + QUIC/UDP 内核调优、去广告 DNS 与看门狗、Telegram MTProto 代理、系统安全补丁、漏洞扫描、一键健康诊断（`q doctor`）及统一日志查看。

---

## 🚀 傻瓜式一键部署（复制一行回车，全程免交互）

### 场景 A：多台 VPS 自动汇总为一个订阅（最推荐）

1. **在第 1 台主 VPS（汇总中心）上执行**（自动完成全套部署 + 开启汇总中心 + 自动启用 `MetaCubeX/meta-rules-dat` 高星分流规则）：

```bash
curl -fsSL https://raw.githubusercontent.com/corestudy/Q-PLUS/main/q-plus.sh | sudo bash -s -- hub-auto
```

> 执行完成后，终端会直接给出两行可一键复制的内容：
> - **📱 客户端一键订阅地址**（直接粘进 Clash Verge Rev / FlClash / Mihomo Party / Shadowrocket）
> - **🖥️ 其他 VPS 傻瓜式一键加入命令**

2. **在第 2 ~ N 台 VPS 上，直接粘贴主 VPS 输出的「一键加入命令」回车即可**：

```bash
curl -fsSL https://raw.githubusercontent.com/corestudy/Q-PLUS/main/q-plus.sh | sudo bash -s -- join "http://<主VPS_IP>:18888" "<推送密钥>"
```

> - **全自动按 GeoIP 地区命名防冲突**（如 `jp-tokyo-42`、`us-losangeles-18`、`sg-singapore-9`），汇总中心自动归类到对应地区 `url-test` 分组，无需手动起名！
> - **新机自动全套部署并推送，已装机 2 秒完成绑定并推送**；此后任意一台 VPS 重置密钥/换端口/换 SNI/定时更新时都会自动刷新并合并进同一个订阅链接，客户端直接刷新即可。

### 场景 B：单台 VPS 零交互一键全套部署

```bash
curl -fsSL https://raw.githubusercontent.com/corestudy/Q-PLUS/main/q-plus.sh | sudo bash -s -- auto
```

### 场景 C：打开交互式管理面板

```bash
curl -fsSL https://raw.githubusercontent.com/corestudy/Q-PLUS/main/q-plus.sh -o q-plus.sh && sudo bash q-plus.sh
```

> 首次运行（包括 `curl | bash` 管道模式）后会自动安装快捷命令，后续在终端直接输入 `q` 或 `Q` 即可唤起面板；支持全量非交互快捷命令：
> `q auto` / `q hub-auto` / `q join` / `q status` / `q doctor` / `q hub` / `q sync` / `q push` / `q sub` / `q bbr` / `q ports` / `q restart` / `q update` / `q backup` / `q clean` / `q links`

---

## 系统兼容性

| 类别 | 支持范围 |
| :--- | :--- |
| **发行版** | Debian / Ubuntu / CentOS / Rocky / Alma / Fedora / Alpine / Arch / openSUSE |
| **包管理器** | `apt` / `dnf` / `yum` / `apk` / `pacman` / `zypper` |
| **服务管理** | `systemd` / `OpenRC` |
| **CPU 架构** | `amd64` (`x86_64`) / `arm64` (`aarch64`) / `armv7` / `386` / `s390x` |

---

## 核心功能

### 1. sing-box 多协议代理（官方 SagerNet 内核）
- 自动拉取 [SagerNet/sing-box](https://github.com/SagerNet/sing-box) 最新稳定版，支持多架构；下载内置 `--retry-all-errors`、低速断流重试、HTTP/1.1 回退、**GitHub API 限流重定向回退**，并自动校验官方 Release **SHA256**。
- 一键生成三协议入站（三协议独立强密码、自动避让已占用端口、自动放行 `ufw` / `firewalld`、systemd 服务 `NoNewPrivileges` / `PrivateTmp` 加固）：
  - **VLESS-Reality**（TCP，`xtls-rprx-vision`，随机 `short_id`，`fp=chrome`，**自动 TLS 1.3 测速优选最低延迟 SNI**，支持菜单 `27` 免重装热切换）
  - **Hysteria2**（UDP，带 SAN 的自签 P-256 证书 + `pinSHA256`，伪装 `https://bing.com`，遵循官方 `hysteria2://` URI 规范）
  - **TUIC v5**（UDP，BBR 拥塞控制，ALPN `h3`）
- **原生安全分流策略（菜单 `28`）**：采用 sing-box 1.11+/1.12+ Rule Actions（`sniff` + 默认拦截 `bittorrent` 防 DMCA 投诉封机 + 默认拦截 `ip_is_private` 防代理 SSRF 访问本机与云元数据地址）。
- **纯本地多端订阅与二维码（菜单 `4` / `q sub`）**：本地自动生成分享链接（`url.txt`）、Base64 聚合订阅（`sub.b64`）与 Mihomo / Clash Meta 配置（`clash-meta.yaml`），可选终端二维码展示，零第三方转换泄露风险；支持**一键重置凭据、轮换 Reality 公私钥与端口**（菜单 `5`）。

### 2. 多 VPS 节点自动同步与 YAML 统一汇总中心（菜单 `31`）
面向多台 VPS 的自动化节点汇聚方案，**零第三方依赖**（仅使用 Python 3 标准库），支持 `systemd` / `OpenRC`：

```text
[节点 VPS A (jp-tokyo)] ─(节点变更自动推送 YAML)─┐
[节点 VPS B (us-la)]    ─(节点变更自动推送 YAML)─┼─▶ [汇总中心 Hub VPS (q-plus-hub)]
[节点 VPS C (sg-01)]    ─(节点变更自动推送 YAML)─┘        │
                                                         ├─ 校验并保存 /etc/q-plus-hub/nodes/<node>.yaml
                                                         ├─ 自动去重合并 + 按地区正则动态分组
                                                         ├─ 套用 GitHub 高星 (>1k★) 主流分流规则
                                                         └─ 输出 /etc/q-plus-hub/merged.yaml
                                                            提供 Token 订阅接口: http://<HUB>:<PORT>/sub/<SUB_TOKEN>
```

- **节点变更全自动更新与推送**：当任意节点 VPS 执行安装（`2`）、重置凭据/端口（`5`）、切换 Reality SNI（`27`）、每周定时更新或手动执行 `q push` 时，自动刷新本地 `clash-meta.yaml` 并实时推送至汇总中心 VPS，汇总中心收到后立即原子合并生成最新 `merged.yaml`。
- **双推送模式**：
  - **HTTP(S) Token API（推荐）**：基于 `Authorization: Bearer <HUB_PUSH_TOKEN>`（恒定时间校验 + 节点名正则校验防路径穿越 + 256KB 请求体限制），支持直连或配合 Caddy/Nginx 反代 HTTPS。
  - **SSH / SCP 密钥推送**：零额外开放端口，通过免密 SSH 推送并触发远端合并。
- **智能地区分组与业务分流**：节点名包含地区标识（如 `hk` / `jp` / `sg` / `us` / `tw` / `de` / `uk`）时自动归入对应地区 `url-test` 分组（无匹配节点的空地区分组自动裁剪，杜绝无效空组）；同时提供 `🤖 AI 服务`（自动优先非香港地区）、`📺 海外流媒体`、`📲 电报消息`、`🌐 谷歌与GitHub`、`🪟 微软服务`、`🍎 苹果服务`、`🛑 广告拦截`、`🎯 全球直连`、`🐟 漏网之鱼` 策略组。
- **GitHub 高星（>= 1k Stars）主流分流规则集（菜单 `31 → 5` 随时切换）**：
  - **默认 `meta-mrs`**：[MetaCubeX/meta-rules-dat](https://github.com/MetaCubeX/meta-rules-dat)（**5.8k+ Stars**）官方 `.mrs` 二进制规则集，Mihomo 内核加载极快、内存占用最低。
  - **可选 `loyalsoldier`**：[Loyalsoldier/clash-rules](https://github.com/Loyalsoldier/clash-rules)（**29.6k+ Stars**）+ [blackmatrix7/ios_rule_script](https://github.com/blackmatrix7/ios_rule_script)（**28.8k+ Stars**）经典 YAML 规则集。

#### 快速配置多机汇总（傻瓜式 2 步完成）
1. **在主汇总 VPS 上**：直接执行 `curl -fsSL https://raw.githubusercontent.com/corestudy/Q-PLUS/main/q-plus.sh | sudo bash -s -- hub-auto`（若本机已装好 Q-PLUS 可直接运行 `sudo q hub auto`），脚本自动完成部署并打印 **客户端订阅地址** 和 **其他 VPS 一键加入命令**。
2. **在其他任意 VPS 上**：整行复制粘贴主 VPS 输出的 `join` 命令回车（自动按 GeoIP 地区命名防冲突、未装机则自动全套部署、已装机 2 秒完成绑定并推送），客户端导入主 VPS 的 `http://<HUB_IP>:<PORT>/sub/<SUB_TOKEN>` 即可永久自动同步全部节点（响应头自带 `Profile-Update-Interval: 1` 每小时自动刷新，支持 `HUB_SUB_NAME` / `HUB_SUB_INTERVAL` 自定义）。

### 3. 内核网络加速（TCP BBR + QUIC/UDP 缓冲区调优）
- 依据 VPS 物理内存自适应配置 `net.core.rmem_max` / `wmem_max`（16 / 25 / 64 MiB）、`fq + bbr`、`tcp_fastopen`、`tcp_mtu_probing` 与 `tcp_slow_start_after_idle=0`，持久化至 `/etc/sysctl.d/99-q-plus-net.conf`。
- 显著提升 **Hysteria2 / TUIC** 等 QUIC/UDP 协议在高丢包链路下的吞吐表现；自动检测只读容器环境（OpenVZ / 非特权 LXC）并安全跳过。安装 `sing-box` 时自动生效，也可随时通过菜单 `29` 或 `q bbr` 单独运行。

### 4. AdGuardHome 去广告 DNS + 本地安全锁定 + 看门狗
- 安装脚本优先固定拉取官方最新 Release Tag（支持 GitHub API 限流重定向回退），**Web 管理面板与 DNS 强制仅监听 `127.0.0.1`**（彻底杜绝 HTTP 明文管理面板与开放 DNS 暴露公网；管理面板仅限 SSH 隧道访问，已有旧配置可通过 `sudo q agh-lock` 一键锁定）。
- 小内存机器（≤768MB）自动启用轻量去广告模式，默认 `5353` 端口冲突时自动切换空闲本地端口；初始化异常自动停止向导服务防止未授权接管。
- **自动 DNS 性能与安全调优**：自动通过 `/control/dns_config` 配置 `ratelimit: 0`（彻底消除 `sing-box` 单机转发触发默认 20 QPS 限流的瓶颈）、并行加密 DoH 上游（Cloudflare + Google，`upstream_mode: parallel`）、**乐观缓存（`cache_optimistic: true`）**、`refuse_any: true` 及按内存自适应缓存大小，同时将查询日志与统计保留期缩短至 **24 小时**。
- 内置关键域名白名单，支持**标准 / 轻量规则模式**（`adblockdns` + `anti-AD` / 仅 `anti-AD`），订阅前后自检异常自动回滚，配套每分钟巡检的 **DNS 看门狗**（连续 3 次无响应自动切回系统 DNS，恢复后切回）。

### 5. Teleproxy（Telegram MTProto，Docker 部署）
- 使用官方轻量镜像（`ghcr.io/teleproxy/teleproxy:latest`，备用 `rkline0x/teleproxy:latest`），启用 Direct-to-DC、Fake-TLS 伪装（默认 `www.cloudflare.com`）与 **`RANDOM_PADDING=true`** 随机填充抗流量分析，容器启用 `--security-opt no-new-privileges:true` 与 `--pids-limit 128` 加固。
- 自动生成 `tg://` 与 `https://t.me/proxy` 链接，统计与二维码接口默认仅绑定 `127.0.0.1`，支持独立每周自动更新与失败回滚（菜单 `19`）。

### 6. 系统安全维护、自动 Swap 与一键诊断（`q doctor`）
- **系统自动安全补丁与自动重启（每日北京时间 `07:00`）**：适配所有主流发行版原生更新机制，内核更新后自动重启生效；支持按发行版执行 CVE/安全公告扫描（菜单 `8`）。
- **自动 Swap（菜单 `9`）**：按物理内存推荐（上限 2 GiB，根分区至少保留 1 GiB），兼容 Btrfs，配置 `vm.swappiness=20` 并保持 `/etc/fstab` 正确 `644` 权限。
- **一键健康与安全诊断（菜单 `30` / `q doctor`）**：端到端检查核心服务与配置语法、公网端口暴露安全、AdGuardHome 正常解析与广告拦截、AGH 调优状态、Reality SNI TLS 1.3 连通性、BBR/UDP 缓冲区、NTP 时钟同步（防 Reality / Fake-TLS 握手失败）、Hub/同步状态及系统资源。
- **端口总览、备份恢复、缓存清理与日志中心（菜单 `23`–`26`）**：支持安全组放行汇总与本机防火墙一键放行、配置备份（含 `/etc/q-plus-hub`）与恢复、缓存/旧 `.bak`/Docker 悬空镜像/systemd 日志清理，以及 9 类日志统一查看。

---

## 菜单功能一览（编号 `1`–`31`）

| 编号 | 功能 |
| :--- | :--- |
| `1` | **一键全套部署**（先升级系统 `7`，再依次执行 `2 → 6 → 10 → 15 → 16 → 18 → 19` 并汇总链接与端口） |
| `2` – `5` | 安装 / 彻底卸载 `sing-box`、**查看节点链接 / 本地订阅 / 二维码**（`4`）、**重置凭据、密钥与端口**（`5`） |
| `27` – `28` | **切换 Reality 伪装域名（自动 TLS 1.3 测速）**（`27`）、**安全分流策略（防 BT / 防 SSRF）**（`28`） |
| `6` – `9`, `29` | 开启系统自动打补丁（含自动重启）、立即升级系统、漏洞扫描、自动配置 Swap、**开启 BBR + QUIC/UDP 缓冲区加速**（`29`） |
| `10` – `14` | 开启/修改/关闭每周自动更新（支持按组件开关：**Q-PLUS 脚本与汇总引擎** / `sing-box` / `AdGuardHome` / `Teleproxy`）、立即更新各组件与脚本 |
| `15` – `17` | 安装并接入 `AdGuardHome`（自动并行 DoH + 乐观缓存 + 去限速）、订阅/校验规则（切换标准/轻量模式）、卸载 |
| `18` – `22` | 部署 `Teleproxy`（Fake-TLS + 随机填充）、开启/管理自动更新、查看链接与二维码、立即更新镜像、卸载 |
| `23` – `26` | 查看需开放端口与协议（`23`）、配置备份与恢复（`24`）、删除备份与清理缓存（`25`）、查看运行与更新日志（`26`） |
| `30` – `31` | **一键健康与安全诊断 `doctor`**（`30`）、**多 VPS 节点自动同步与 YAML 汇总中心**（`31`） |

---

## 快捷命令（CLI）一览

| 命令 | 说明 |
| :--- | :--- |
| `q` / `Q` | 打开交互式运维面板 |
| `q auto` / `q hub-auto` | **零交互一键全套部署**（单机 / 全套 + 汇总中心主机） |
| `q join <URL> <TOKEN> [NAME]` | **傻瓜式一键加入汇总中心**（自动 GeoIP 地区命名，未装机自动部署，已装机 2 秒绑定推送） |
| `q status` | 查看系统资源、BBR/UDP、核心服务与多机汇总状态 |
| `q doctor` | 运行端到端健康与安全诊断 |
| `q hub [auto\|init\|merge\|info\|nodes\|rules\|rotate\|uninstall]` | 一键自动/交互部署、合并、轮换密钥与管理多 VPS 汇总中心（Hub） |
| `q agh-lock` | 强制将 AdGuardHome Web 面板与 DNS 锁定为仅本机 `127.0.0.1` 访问 |
| `q sync [setup\|push\|off]` / `q push` | 绑定汇总中心、立即刷新并推送本机 YAML |
| `q sub` / `q links` | 输出 Base64 聚合订阅 / 输出所有节点与 Teleproxy 链接 |
| `q bbr` | 一键应用自适应 BBR + QUIC/UDP 内核调优 |
| `q ports` / `q restart` | 查看需开放端口与协议 / 一键重启所有已安装服务 |
| `q update` / `q backup` / `q clean` | 执行软件更新与漏洞扫描 / 备份配置 / 一键安全清理 |

---

## 主要文件与日志路径

| 路径 | 说明 |
| :--- | :--- |
| `/usr/local/bin/q-plus.sh`（软链 `q` / `Q`） | 脚本本体与快捷命令 |
| `/etc/sing-box/` | `sing-box` 程序、分文件配置（`conf/`）、DNS 模板（`dns-tpl/`）、节点链接（`url.txt`）、本地订阅（`sub.b64` / `clash-meta.yaml`）、节点同步配置（`sync.env`） |
| `/etc/q-plus-hub/` | 多 VPS 汇总中心配置（`hub.env`）、各机节点目录（`nodes/`）与统一合并输出（`merged.yaml`，权限 `600`） |
| `/opt/AdGuardHome/` | AdGuardHome 程序、配置及 API 凭据（`.agh.curlrc`，权限 `600`） |
| `/etc/teleproxy/` | Teleproxy Docker 环境配置（`docker.env`）与连接链接（`url.txt`） |
| `/usr/local/lib/sb/` | 自动更新脚本（`autoupdate.sh`）、DNS 看门狗（`dns-watchdog.sh`）与汇总中心引擎（`q-plus-hub.py`） |
| `/etc/sysctl.d/99-q-plus-net.conf` | TCP BBR 与 QUIC/UDP 缓冲区内核调优配置 |
| `/root/q-plus-backups/` | 配置备份归档目录（权限 `700`，自动保留最近 5 份） |
| `/var/log/sing-box/sing-box.log` | `sing-box` 运行日志 |
| `/var/log/q-plus-hub.log` / `/var/log/sb-sync.log` | 多 VPS 汇总中心服务日志与节点推送同步日志 |
| `/var/log/sb-autoupdate.log` / `/var/log/sb-dns.log` | 软件自动更新日志与 DNS 看门狗切换日志 |
| `/var/log/sb-vuln-scan.log` | 系统漏洞 / 安全更新扫描报告 |

---

## 使用注意事项

1. **云厂商安全组**：脚本会自动放行系统内的 `ufw` / `firewalld`，若服务器位于阿里云、AWS、Oracle Cloud 等带外层防火墙的平台，请在控制台手动放行 `q ports` 输出提示的 TCP/UDP 端口（汇总中心 VPS 需放行 `q-plus-hub` 监听端口或反代 443 端口）。
2. **多机汇总隐私与传输安全**：`merged.yaml` 包含所有节点凭据，请妥善保管 `HUB_SUB_TOKEN` 与 `HUB_PUSH_TOKEN`（切勿提交至公开 GitHub 仓库）；建议在汇总中心前配置 Caddy / Nginx 反向代理为 `https://`，实现节点推送与客户端订阅全链路加密。
3. **AdGuardHome Web 管理面板安全**：脚本已强制将 AdGuardHome Web 面板与 DNS 均绑定在 `127.0.0.1`（禁止暴露到公网），请始终通过 SSH 隧道访问管理界面（`ssh -L 3000:127.0.0.1:3000 root@<服务器IP>`，本地打开 `http://127.0.0.1:3000`）；已有旧部署可执行 `sudo q agh-lock` 一键锁定。
4. **小内存 VPS 提示**：启用 AdGuardHome 并加载两份去广告规则（约 34 万条）会增加内存占用，建议 512MB–1GB 内存机器开启 Swap（菜单 `9`，一键全套部署会自动创建）或在菜单 `16` 中切换为轻量模式（仅 `anti-AD`，约 9.6 万条）。
5. **自动重启说明**：开启菜单 `6`（系统自动打补丁）后，若每日安全更新涉及 Linux 内核或核心组件，服务器会在更新完成后自动执行 `reboot` 使补丁生效（期间代理会短暂中断数十秒，重启后服务自动恢复）。
