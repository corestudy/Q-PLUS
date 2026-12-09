# Q-PLUS

> 跨发行版 Linux VPS 一键代理与安全维护管理脚本（`sing-box` / `AdGuardHome` / `Teleproxy`）

Q-PLUS 提供交互式终端面板，自动适配主流 Linux 发行版的包管理器与服务管理器（`systemd` / `OpenRC`），集成多协议代理部署、去广告 DNS 与看门狗、Telegram MTProto 代理、系统安全补丁、漏洞扫描、自动 Swap 配置以及统一日志查看。

---

## 一键部署

使用具有 `root` 或 `sudo` 权限的账号运行：

```bash
curl -fsSL https://raw.githubusercontent.com/corestudy/Q-PLUS/main/q-plus.sh -o q-plus.sh && sudo bash q-plus.sh
```

或使用 `wget`：

```bash
wget -qO q-plus.sh https://raw.githubusercontent.com/corestudy/Q-PLUS/main/q-plus.sh && sudo bash q-plus.sh
```

> 首次运行后，脚本会自动安装快捷命令，后续在终端直接输入 `q` 或 `Q` 即可再次唤起管理面板；同时支持非交互命令行参数：`q status` / `q update` / `q backup` / `q clean` / `q links`。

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
- 自动拉取 [SagerNet/sing-box](https://github.com/SagerNet/sing-box) 最新稳定版，支持多架构；下载内置 `--retry-all-errors`、低速断流重试与 HTTP/1.1 回退，并自动校验官方 Release **SHA256**。
- 一键生成三协议入站（自动避让已占用端口，自动放行 `ufw` / `firewalld`）：
  - **VLESS-Reality**（TCP，`xtls-rprx-vision`，随机 `short_id`，SNI `www.iij.ad.jp`）
  - **Hysteria2**（UDP，自签 P-256 证书 + `pinSHA256`，伪装 `https://bing.com`）
  - **TUIC v5**（UDP，BBR 拥塞控制，ALPN `h3`）
- 自动生成分享链接并保存至 `/etc/sing-box/url.txt`（`600` 权限），支持**一键重置 UUID / `short_id` 与端口**（菜单 `5`）、彻底卸载与日志轮转（`logrotate`）。

### 2. AdGuardHome 去广告 DNS + 自动看门狗
- 安装与卸载脚本优先固定拉取官方最新 Release Tag（失败再回退 `master`），DNS 仅监听本地 `127.0.0.1:5353`，避免暴露开放递归 DNS。
- 内置关键域名白名单（GitHub、GHCR、各发行版软件源、Cloudflare 等），防止规则误杀系统与软件更新。
- 支持**标准 / 轻量两种规则模式**（菜单 `16` 随时切换）：标准模式订阅 `adblockdns.txt` + `anti-AD`（约 34 万条），轻量模式仅订阅 `anti-AD`（约 9.6 万条，更适合 512MB 以下小内存机器）；订阅前后执行域名解析自检，异常自动回滚，并自动清理重复默认规则。
- 自动将查询日志与统计保留期从默认 90 天缩短为 **24 小时**，降低小磁盘 VPS 写入占用。
- **DNS 看门狗**：每分钟巡检，AdGuardHome 连续 3 次无响应时自动尝试重启；若仍不可用，自动将 `sing-box` 切回系统 DNS，待恢复后再自动切回。

### 3. Teleproxy（Telegram MTProto，Docker 部署）
- 使用官方轻量 Docker 镜像（`ghcr.io/teleproxy/teleproxy:latest`，备用 `rkline0x/teleproxy:latest`），支持 Direct-to-DC 与 Fake-TLS 伪装（默认 `www.cloudflare.com`）。
- 自动生成 `tg://` 与 `https://t.me/proxy` 连接链接，统计与二维码接口默认仅绑定 `127.0.0.1`。
- 支持独立自动更新开关（菜单 `19`），每周日默认**北京时间 `07:00`** 拉取最新镜像并安全重建容器（启动失败自动回滚）。

### 4. 系统安全维护与小内存优化
- **自动安全补丁与自动重启（默认每日北京时间 `07:00`）**：按发行版启用原生每日安全更新（`unattended-upgrades` + `needrestart` / `dnf-automatic` / `yum-cron` / `apk` / `zypper` / 可选 `pacman`），自动按北京时间（UTC+8）换算定时任务，与服务器所在时区无关；当安全更新涉及内核或核心组件时**自动重启（`reboot`）生效**。
- **漏洞与安全更新扫描**：Debian 自动使用 `debsecan --only-fixed`（含 OOM 退出码识别），其他发行版查询对应安全公告源，报告输出至 `/var/log/sb-vuln-scan.log`。
- **自动 Swap**：根据物理内存自动推荐大小（上限 2 GiB，保留至少 1 GiB 根分区空间），兼容 Btrfs，配置 `vm.swappiness=20` 并写入 `/etc/fstab`。

### 5. 一键全套部署、每周自动更新与脚本自更新
- **一键全套部署（菜单 `1`）**：新机推荐直接选择，**先执行系统软件升级**，再免重复交互依次部署 `sing-box`、开启每日补丁与自动重启、开启软件周更、安装并接入 AdGuardHome、订阅校验规则、部署 Teleproxy、开启 Teleproxy 自动更新（顺序 `7 → 2 → 6 → 10 → 15 → 16 → 18 → 19`），并在末尾集中汇总所有节点链接、管理凭据与需放行端口（若本次升级包含内核更新，会在打印完链接后再询问重启）。
- **按北京时间调度与按组件开关**：所有定时任务统一默认**北京时间（UTC+8）`07:00`**（启动时自动迁移旧版服务器时区配置），菜单 `10` 支持自定义时间并按组件（`sing-box` / `AdGuardHome` / `Teleproxy`）独立开关自动更新；`sing-box` 与 `Teleproxy` 升级失败均自动回滚，确认运行正常后自动清理旧内核 `.bak` 释放空间。
- **一键更新脚本（菜单 `14`）**：直接从 GitHub 拉取最新 `q-plus.sh`，校验脚本头与 `bash -n` 语法后自动备份旧版并热重载面板。

### 6. 端口/协议总览、配置备份、缓存清理与日志查看
- **需开放端口与协议总览（菜单 `23`）**：自动读取已部署的 `sing-box`、`Teleproxy`、`AdGuardHome` 实际配置，按端口、传输协议（`TCP`/`UDP`）、实时监听状态以及放行建议（`必须放行` / `按需放行` / `仅本机勿开放`）分类展示，汇总云安全组放行清单，并支持一键放行至本机 `ufw` / `firewalld`（一键全套部署结束后也会自动输出）。
- **配置备份与恢复（菜单 `24` / `q backup`）**：一键打包 `sing-box` / `AdGuardHome` / `Teleproxy` 配置与定时策略至 `/root/q-plus-backups/`（目录权限 `700`，自动保留最近 5 份，不含二进制内核），支持交互恢复、删除历史备份并重启服务。
- **删除备份与清理缓存（菜单 `25` / `q clean`）**：展示当前配置备份、组件升级 `.bak` 文件与 systemd 日志占用，提供一键安全清理（保留最新 1 份备份）、仅清缓存、按需删除配置备份、深度清空 4 种模式；安全清理包管理器缓存与无用依赖、Docker 悬空镜像/构建缓存（不影响运行中容器）以及压缩 systemd 日志至 50MB 以内。
- **日志中心（菜单 `26`）**：统一查看 `sing-box`（支持实时滚动）、`AdGuardHome`、`Teleproxy`、软件自动更新、DNS 看门狗、系统安全补丁与漏洞扫描报告。

---

## 菜单功能一览（顺序编号 `1`–`26`）

| 编号 | 功能 |
| :--- | :--- |
| `1` | **一键全套部署**（先升级系统 `7`，再依次执行 `2 → 6 → 10 → 15 → 16 → 18 → 19` 并汇总链接与端口） |
| `2` – `5` | 安装 / 彻底卸载 `sing-box`、查看节点链接、**重置 UUID / `short_id` 与端口**（`5`） |
| `6` – `9` | 开启系统自动打补丁（每日北京时间 `07:00`，含自动重启）、立即升级系统软件、扫描漏洞、自动配置 Swap |
| `10` – `14` | 开启/修改/关闭每周软件自动更新（北京时间 `07:00`，支持按组件开关）、立即更新 `sing-box` / `AdGuardHome` / `Q-PLUS` 脚本 |
| `15` – `17` | 安装并接入 `AdGuardHome`、订阅/校验去广告规则（支持标准/轻量模式切换）、卸载 `AdGuardHome` |
| `18` – `22` | 部署 `Teleproxy`、开启/管理 Teleproxy 自动更新（北京时间 `07:00`）、查看链接与二维码、立即更新镜像、卸载 |
| `23` – `26` | **查看需开放的端口与协议**（`23`）、**配置备份与恢复**（`24`）、**删除备份与清理缓存**（`25`）、查看运行与更新日志（`26`） |

---

## 主要文件与日志路径

| 路径 | 说明 |
| :--- | :--- |
| `/usr/local/bin/q-plus.sh`（软链 `q` / `Q`） | 脚本本体与快捷命令 |
| `/etc/sing-box/` | `sing-box` 程序、分文件配置（`conf/`）、DNS 模板（`dns-tpl/`）、节点链接（`url.txt`） |
| `/opt/AdGuardHome/` | AdGuardHome 程序、配置及 API 凭据（`.agh.curlrc`，权限 `600`） |
| `/etc/teleproxy/` | Teleproxy Docker 环境配置（`docker.env`）与连接链接（`url.txt`） |
| `/usr/local/lib/sb/` | 自动更新脚本（`autoupdate.sh`）与 DNS 看门狗脚本（`dns-watchdog.sh`） |
| `/root/q-plus-backups/` | 配置备份归档目录（权限 `700`，自动保留最近 5 份） |
| `/var/log/sing-box/sing-box.log` | `sing-box` 运行日志 |
| `/var/log/sb-autoupdate.log` | 每周软件自动更新日志 |
| `/var/log/sb-dns.log` | DNS 看门狗切换日志 |
| `/var/log/sb-vuln-scan.log` | 系统漏洞 / 安全更新扫描报告 |

---

## 使用注意事项

1. **云厂商安全组**：脚本会自动放行系统内的 `ufw` / `firewalld`，若服务器位于阿里云、AWS、Oracle Cloud 等带外层防火墙的平台，请在控制台手动放行输出提示的 TCP/UDP 端口。
2. **AdGuardHome Web 管理端口安全**：管理面板默认监听 HTTP 明文 `3000` 端口。初始化时请设置强密码；如无需公网直连，建议在安全组中封禁 `3000` 端口并改用 SSH 隧道访问（`ssh -L 3000:127.0.0.1:3000 root@<服务器IP>`）。
3. **小内存 VPS 提示**：启用 AdGuardHome 并加载两份去广告规则（约 34 万条）会增加内存占用，建议 512MB–1GB 内存机器先使用菜单 `9` 开启 Swap（使用菜单 `1` 一键全套部署时会自动为 ≤1GB 内存机器创建 Swap），也可在菜单 `16` 中切换为轻量模式（仅 `anti-AD`，约 9.6 万条）。
4. **自动重启说明**：开启菜单 `6`（系统自动打补丁）后，若每日安全更新涉及 Linux 内核或核心组件，服务器会在更新完成后自动执行 `reboot` 使补丁生效（期间代理会短暂中断数十秒，重启后服务自动恢复）。
