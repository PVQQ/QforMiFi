# QforMiFi

[English](README.md) · [最新稳定版](https://github.com/PVQQ/QforMiFi/releases/latest)

QforMiFi 在 Linux 随身热点上为连接它的设备分流。默认只有 Spotify 走代理，其他 IPv4 流量直连。新装默认自动检测 IPv6，两条路径都可用时按同一名单分流。热点自身的连接保持原样。

**安装需要热点的 root 权限。** 已有授权的 SSH 或本机 root Shell，可直接[预检和安装](#安装)。只有网页权限时，可先看[登录与运营商解锁](docs/access.zh-CN.md)或用[下游路由器](docs/hotspots.zh-CN.md#lte)。换卡解锁不会开启 SSH。

**已安装？** 手机连主 Wi-Fi，打开安装器显示的 [管理页](#手机管理)。日常管理无需电脑或外网。

## 机型与协议

点击机型查看 Wi-Fi、管理页初始密码、版本、重置和换卡说明。另见 [T9 固件时间线](docs/hotspots.zh-CN.md#r717)。**✓ 表示该机型配置通过模拟网络测试，六款均待实机验证。** RT410 要按原运营商区分 T10 和 A10。

| 机型与标签 | `MIFI_MODEL` | Shadowsocks | VLESS + REALITY + Vision | IPv6 |
|---|---|---|---|---|
| [Franklin T9](docs/access.zh-CN.md#t9) · R717 | `t9` | ✓ | ✓ | Auto |
| [Franklin T10（T-Mobile）](docs/access.zh-CN.md#t10) · RT410 | `t10` | ✓ | ✓ | Auto |
| [Franklin A10（AT&T）](docs/access.zh-CN.md#a10) · RT410 | `a10` | ✓ | ✓ | Auto |
| [Alcatel LINKZONE 2](docs/access.zh-CN.md#linkzone2) · MW43TM | `linkzone2` | ✓ | ✓ | Auto |
| [T-Mobile Hotspot](docs/access.zh-CN.md#tmohs1) · TMOHS1 | `tmohs1` | ✓ | ✓ | Auto |
| [AT&T Turbo Hotspot 2](docs/access.zh-CN.md#turbo2) · CT2MHS01 | `turbo2` | ✓ | ✓ | Auto |

- **选节点。** `ss://` 安装 Shadowsocks，建议在 `/data` 预留 5 MiB。`vless://` 安装精简 Xray，建议在 `/data` 预留 7 MiB，仅支持原生 TCP 上的 REALITY + Vision。两个引擎均可转发 TCP 和 UDP。每次只安装一个，详见[节点链接](#节点链接)。
- **看测试范围。** 六套配置都测了安装、DNS、TCP、UDP 和 IPv6 自动分流。Vision 内层 TLS、双引擎切换和切换失败回滚用 T9 配置另测。ARMv7 客户端在 QEMU 模拟的 Cortex-A7 上单独测试。具体固件、最低可用内存和持续吞吐量仍需实测。
- **真机结果。** [按固件查询或记录一次实测](hardware/README.zh-CN.md)。初始记录为 0 条，在电脑上用 `python3 tools/hardware.py summary --lang zh` 查看本地记录库。另见[版本与恢复](docs/hotspots.zh-CN.md#分清各类版本号)。

## 安装前准备

- 从电脑安装时，预检和安装都需要登录热点的 root 账号。若只知道网页密码，先看[权限说明](docs/access.zh-CN.md#shell)。
- 从服务器取得自己的 `ss://` 或 `vless://` 链接，确认节点符合[链接要求](#节点链接)，并支持转发 TCP 和 UDP。不要公开链接、配置或原始日志。
- 设备需支持 ARMv7、BusyBox、dnsmasq、iptables、ip6tables、TPROXY 和策略路由。所有模式均要求 IPv6 REJECT 可用，且能读取 `ip -6 rule`。请预留路由表 233、标记 `0x1000000`、优先级 100 和端口 60053、60054、60055、60080。运行期间 QforMiFi 独占路由表 233。
- 在热点上运行 `df -h /data /run /` 和 `free`。`/data` 和 `/run` 需可写且允许运行程序。两种客户端压缩后分别约为 4.35 MiB 和 6.34 MiB。仅 Xray 解压到 `/run` 后就需要约 16.75 MiB。安装器会按实际文件检查空间。根分区需留出启动脚本的空间，`/run` 需要内存存放解压后的程序和临时备份。内存紧张时优先从电脑安装。

## 安装

**下载发行文件。** 在线安装请在 Mac 或 Linux 电脑的空目录中下载 [install.sh](https://github.com/PVQQ/QforMiFi/releases/download/v1.4.3/install.sh)。离线安装请下载 [QforMiFi.tar.gz](https://github.com/PVQQ/QforMiFi/releases/download/v1.4.3/QforMiFi.tar.gz) 和 [SHA256SUMS](https://github.com/PVQQ/QforMiFi/releases/download/v1.4.3/SHA256SUMS)，[校验后解压](#离线安装与回退)，进入解压目录并跳过下方的下载命令。GitHub 的 **Source code** 和 **Code → Download ZIP** 缺少构建好的管理服务和 Xray。

**首次安装**　连接热点主 Wi-Fi，确认 LTE 直连正常。六款机型都使用 `/data/qformifi` 和 `/run/qformifi`。从 v1.3.0 或 v1.4.0 升级可在热点授权终端运行 `/data/qformifi/qformifi update`。保留原有配置和管理密码，首次启用管理页时密码为 `admin`。更早版本目录不同，请先用原版卸载命令清理。

### 安装向导

```sh
curl -fsSLo install.sh https://github.com/PVQQ/QforMiFi/releases/download/v1.4.3/install.sh
MIFI_LANG=zh sh install.sh --wizard
```

确认 SSH 地址并核对主机密钥。向导读取机型和可用资源，询问启动方式，根据粘贴的私密链接识别协议。核对摘要并确认后，才会预检并安装。读取信息和安装时可能各需一次 SSH 认证。语言默认跟随终端，可用 `MIFI_LANG=zh` 或 `MIFI_LANG=en` 指定。在热点本机可用 `sh install.sh --local --wizard`。装好后记下终端显示的地址、密码和指纹，按[手机管理](#手机管理)登录。

推荐引擎时会计入替换原客户端压缩包可释放的空间。界面显示的剩余空间仍为当前实测值。数值供选型参考，实际安装空间由预检根据文件计算。

| 客户端 | 可用内存 | /data 剩余 | /run 剩余 |
|---|---:|---:|---:|
| Shadowsocks | 24 MiB | 5 MiB | 16 MiB |
| 精简版 Xray | 48 MiB | 7 MiB | 26 MiB |

内存优先读取 `MemAvailable`，旧内核缺少此项时改为估算。若 `/run` 在内存中，解压文件也会占用内存。资源紧张时请从电脑安装。

### 手动安装

向导安装成功后可跳过本节。将示例中的 `t10` 换成[机型表](#机型与协议)中对应的值。

```sh
curl -fsSLo install.sh https://github.com/PVQQ/QforMiFi/releases/download/v1.4.3/install.sh
export MIFI_MODEL=t10
```

按要安装的引擎**任选一条**预检。省略 `MIFI_ENGINE` 时沿用已安装的配置，新设备默认检查 Shadowsocks。

```sh
MIFI_ENGINE=ss sh install.sh --check
# 或
MIFI_ENGINE=xray sh install.sh --check
```

看到 `preflight passed` 后，核对输出里的机型、LAN 接口和自启方式。在同一终端运行下列命令，按提示粘贴节点链接并按回车，终端会显示粘贴的链接。若不希望显示，使用下方的 `--stdin` 从私密文件读取。首次安装必须提供链接，已有配置才可以直接按回车保留原节点。正式安装由链接选择引擎，`MIFI_ENGINE` 仅用于未提供链接时的预检。

```sh
sh install.sh
```

- 预检会检查空间、运行程序、检查 LAN 的 IPv4 UDP 53 端口是否有 DNS 服务监听，并使用临时防火墙规则。服务未运行时还会测试策略路由。预检无需节点凭据，无法验证实际 DNS 解析或节点连通性。只需收集系统信息时用[只读报告](docs/hotspots.zh-CN.md#安装前检查)。
- 要检查自己的链接，可将单行链接存入仅自己可读的文件，运行 `sh install.sh --check --stdin < node.txt`。安装时运行 `sh install.sh --stdin < node.txt`。这样链接不会出现在命令历史或进程列表里。用完请删除该文件。
- 安装器可以识别明确的机型标识。只检测到 RT410 时，需按原运营商选择 T10 或 A10。只显示芯片型号时请核对标签并指定机型。与已识别机型或历史记录冲突时会退出。
- SSH 默认连接 `192.168.0.1`，明确选择 A10 时用 `mobile.hotspot`，Turbo Hotspot 2 用 `hotspot.webui`。若地址不同，预检前运行 `export MIFI_HOST=192.168.1.1` 并换成实际地址。
- 默认从 SSH 连接地址或唯一的私网接口选取主 LAN。若无法确定，核对主 Wi-Fi 网关所属接口，再用例如 `export MIFI_LAN=br0` 指定。保留已安装的接口，除非明确指定新值。
- 默认使用 SysV 自启。固件没有可用的 `update-rc.d` 或启动目录只读时，预检前运行 `export MIFI_BOOT=manual`。手动模式安装后会启动服务并取消原有自启。设备重启后分别运行 `/data/qformifi/qformifi web on` 和 `/data/qformifi/qformifi start`。升级会沿用选择，设为 `sysv` 可切回。
- 已在热点的 root Shell 中时，可将完整包放在空间充足的临时目录，进入包目录并设置机型。先运行 `MIFI_ENGINE=xray sh install.sh --local --check`（也可选 `ss`），再运行 `sh install.sh --local`，无需从电脑发起 SSH。

安装后重新连接热点。在热点运行 `/data/qformifi/qformifi status`，确认服务和选中的客户端（`sslocal` 或 `xray`）均在运行，防火墙显示 `set`。用名单内外的网站分别测试分流。

## 手机管理

**从 v1.4.1 或更新版本升级**　在原 HTTP 或 HTTPS 管理页登录，点概览页的 **在线更新** 并确认。登录后，顶部「热点管理」旁显示版本号。完成后等 20–30 秒，重新加载浏览器页面，用原密码登录并核对版本。更新会保留管理协议、节点和分流规则。

如果旧版提示下载失败，请检查设备时间和网络。旧版缺少根证书时，可在已连接热点主 Wi-Fi 的 Mac 或 Linux 电脑上，进入空目录执行一次下列命令。安装器通过 SSH 更新热点，提示时输入热点的 root 密码。此后可继续在管理页更新。

```sh
curl -fsSLo install.sh https://github.com/PVQQ/QforMiFi/releases/download/v1.4.3/install.sh &&
  sh install.sh --keep
```

**从 v1.4.0 升级**　热点能正常验证 GitHub 下载证书时，可运行 `/data/qformifi/qformifi update`。没有 curl 时安装器可使用 wget。如果证书校验失败，请在可信电脑上下载并校验与当前协议一致的[离线包](#离线安装与回退)，传到热点后在新目录解压，进入解压出的目录运行 `sh install.sh --local --keep`。保留节点和规则，不必再次输入链接。

**在可信局域网使用 HTTP**　在热点执行 `/data/qformifi/qformifi web http`，打开输出的网址，通常是 `http://192.168.0.1:8080/`。端口从 8080 到 8089 依次尝试，重启后保留选择。HTTP 会明文传输密码、会话和节点链接，请勿与访客共用网络。运行 `/data/qformifi/qformifi web https` 可切回默认加密模式。切换只重启管理服务，需要重新登录。

**默认 HTTPS 登录步骤**

1. **保存安装结果，别把终端截图发给别人。** 记下 HTTPS 地址和证书 SHA-256 指纹。新安装或执行 `web reset` 后，QforMiFi 的管理密码为 `admin`。修改前，能访问管理页的人都可以用默认密码登录。此后可以关掉电脑。
2. 手机连热点的**主 Wi-Fi**，在浏览器打开安装器显示的完整地址，例如 `https://192.168.0.1:8443/`。服务在 8443 到 8452 中选择第一个空闲端口。原厂管理页的地址和密码保持不变。
3. 每台热点各自生成自签名证书。输入密码前，请把浏览器显示的证书指纹与安装结果核对，也可通过可信 SSH 运行 `/data/qformifi/qformifi web status` 查看。无法核对或指纹意外变化时，先用[电脑端 SSH 管理](#本地管理页)。热点的 LAN 地址变化后会重新生成证书。
4. 用 **QforMiFi 管理密码**登录。共享 Wi-Fi 前，建议在「工具 → 备份与安全 → 修改管理密码」中改密。允许单个数字、空格、中文等，长度为 1 至 128 个 UTF-8 字节，不能包含控制字符。可收藏网址，或在 Safari、Chrome 菜单提供「添加到主屏幕」时添加快捷方式。只保存网址。页面支持中英文，深浅配色跟随系统，所有资源均由热点提供。

<p><img src="https://raw.githubusercontent.com/PVQQ/QforMiFi/87d7d3d33e5e6b623361b25268225cd55b17dc98/docs/screens/phone-zh.png" width="26%" alt="手机主页显示节点状态、流量和近期设备"> <img src="https://raw.githubusercontent.com/PVQQ/QforMiFi/87d7d3d33e5e6b623361b25268225cd55b17dc98/docs/screens/desktop-zh.png" width="71%" alt="电脑浏览器打开同一热点的管理页"></p>

*上图为使用模拟数据的旧版 Chrome 截图。当前概览页直接显示节点名称、完整地址和端口。*

**节点隐私。** 能登录管理页的人都能查看节点密钥。共享 Wi-Fi 前请修改默认管理密码。HTTP 会明文传输密钥。编辑窗口只读取选中的节点，关闭后清空输入框。热点保存的是规范化链接，节点名称单独保存。

**断网时也能管理。** 停止代理后恢复直连，管理页仍可用。LTE 中断时，即使手机提示无互联网，也请保持连接热点 Wi-Fi。服务绑定所选 LAN 的私网 IPv4 地址，只接受该接口同子网的连接。若访客和主 Wi-Fi 共用网桥与子网，访客也可能看到登录页。请在固件中隔离访客或关闭管理服务。不要把端口转发至公网。端口被占满或固件无法运行管理服务时，代理仍可独立运行。

| 想做什么 | 操作和注意事项 |
|---|---|
| 查看当前节点 | 概览页显示已保存的节点名称、完整 IP 地址或域名和端口。当前配置与节点库中的记录都不匹配时，仍显示地址和端口，并标注「未保存到节点列表」。 |
| 检查网络 | 查看客户端内存、防火墙、IPv6 回退原因、近期设备和估算流量。诊断会在工具可用时检查本地服务、DNS 和节点 TCP 端口。可导出筛选后的事件摘要，不含原始日志。 |
| 编辑节点 | 点「节点 → 编辑」，可查看完整链接和明文密钥。可粘贴链接，也可逐项修改地址、端口、加密方式和密码，或 VLESS 的 UUID 和 REALITY 参数。点「保存节点」后，再点「启用」应用更改。「添加节点」也支持逐项填写。 |
| 切换节点 | 最多保存 12 个节点。快速切换不会自动保存新链接。同协议切换无需下载程序。跨协议需要联网下载另一客户端并留足空间。切换后会启动分流。 |
| 自动故障切换 | 先启用已保存的节点，再添加同协议、不同地址或端口的备用节点。有移动网络路由时，约每分钟检测一次，连续三次 TCP 连接失败才尝试可连通的备用节点。切换后等五分钟再检测。TCP 延迟无法验证账号、UDP 或实际网速。 |
| 修改分流 | 点选 Spotify、YouTube、Netflix、Disney+、Google 或 ChatGPT，核对域名后保存。全局代理和全局直连会把原名单保留为注释。本地地址和 IPv6 策略仍然生效。要完全绕过客户端，请停止代理。 |
| 启用 GFW 黑名单 | 进入「分流 → GFW 黑名单」，先点「下载黑名单」，再点「保存规则」。以后可点「更新黑名单」手动刷新。 |
| 备份与恢复 | 妥善保管加密的 `.qfm` 文件，另存独立的备份密码。备份密码长度为 12 至 128 个 UTF-8 字节。恢复会覆盖当前链接、节点库、故障切换偏好、默认策略、IPv6 和两份名单。本机 DNS、管理密码、流量累计和自启设置保持不变。跨协议恢复需要下载。原先停用的代理保持停用。 |
| 在线更新 | 先保存或放弃草稿。热点下载稳定版并启动分流。已受理的任务在手机断开 Wi-Fi 后仍会继续。重新打开页面，先确认状态和版本再决定是否重试。管理服务重启会清空任务记录，需要重新登录。 |

- **账号安全**　连续五次登录失败后暂停认证一分钟。最多四个会话，每个会话 15 分钟无请求或累计八小时后过期。共用手机请主动退出。修改密码会让已有会话失效。忘记管理密码时，可在授权终端运行 `/data/qformifi/qformifi web reset`。备份密码遗失后无法找回。
- **统计口径**　从首次采样起，按热点的本地日期和自然月累计所识别蜂窝接口的上下行流量。约每小时和跨日时写入闪存，重启可能丢失最近的用量。计费以运营商为准。近期设备来自 ARP 和 DHCP，可能包括已离线设备。关闭管理服务也会暂停后台统计与自动故障切换。
- **自动恢复失败时**　保持热点通电，通过可信 SSH 检查 `/run/qformifi/snapshot.*/old`、`/run/qformifi.*/old` 和 `/data/qformifi/.rules.*`。这些副本可能含凭据，重启会清除内存中的备份。

## 本地管理页

**电脑端 SSH 备用方案。** 热点端 HTTPS 不可用或已关闭时仍可使用，功能限于状态、服务控制、规则、单链接切换和更新。

下载与热点版本一致的[完整发行包并校验解压](#离线安装与回退)。在装有 Python 3.9+ 和 OpenSSH 的 Mac 或 Linux 电脑上连接热点主 Wi-Fi，进入解压目录运行

```sh
python3 manage.py --model t10
```

将 `t10` 换成对应机型。也可用 `python3 manage.py --host 192.168.0.1` 指定实际 SSH 地址。在终端完成认证，用**这台电脑**的浏览器打开打印出的私密链接。保持终端运行，请勿分享链接。管理页只监听电脑的 `127.0.0.1`，复用一条 root SSH 连接，所有资源均在本地。备用方案不依赖热点端管理服务。

- **状态**显示机型、客户端、防火墙、IPv6 检测结果和内存。点刷新获取最新读数。直接显示节点名称、完整地址和端口。状态接口不返回已保存的凭据。
- **分流规则**支持两份 UTF-8 名单，每份最多 32 KiB。保存时先校验，再重启运行中的服务。原来已停止的服务会保持停止。若其他页面抢先保存，请先另存草稿，再放弃修改并重新加载。更大的名单可通过 SSH 编辑。
- **切换节点**接受一条私密链接并启动对应客户端。**在线更新**由热点下载最新稳定版并启动。升级后请用相同版本的发行包重新打开管理页。使用这些操作前，先保存或放弃未提交的规则。
- 等操作完成后，在终端按 Ctrl+C 退出管理程序，热点继续独立运行。连接中断后先确认实际状态再重试。若自动恢复失败，请保持设备通电，通过 SSH 检查 `/run/qformifi.*/old` 或 `/data/qformifi/.rules.*`。备份可能含凭据，请勿公开。

## 节点链接

**Shadowsocks** 使用原生 `ss://` 链接。新建服务器可选 `chacha20-ietf-poly1305`，也支持 `aes-128-gcm`、`aes-256-gcm`、`2022-blake3-aes-128-gcm`、`2022-blake3-aes-256-gcm` 和 `2022-blake3-chacha20-poly1305`。安装器兼容别名 `chacha20-poly1305`。请使用符合相应方法要求的密钥。

**Xray** 接受单个基于原生 TCP、REALITY 和 Vision 的 `vless://` 节点。以下是格式示例，请用服务商提供的实际参数替换占位符。IPv6 服务器地址需加方括号。

```text
vless://UUID@SERVER:443?type=tcp&encryption=none&security=reality&flow=xtls-rprx-vision&sni=NAME&fp=chrome&pbk=PUBLIC_KEY&sid=SHORT_ID
```

- 链接必须包含标准 UUID、`security=reality`、`flow=xtls-rprx-vision`、服务器名称（`sni`）和 43 位无填充 Base64url 公钥（`pbk`）。不要填服务器私钥。`sid` 最长 16 位，使用偶数位十六进制字符。仅当服务器接受空 ID 时才可留空。
- `type` 可选 `tcp` 或 `raw`，`encryption` 和 `headerType` 只接受 `none`。这三项可省略。客户端支持转发包括 443 端口在内的 UDP，链接仍使用标准 Vision 流控。
- `fp` 默认 `chrome`，也可用 `firefox`、`safari` 和 `random`。`spx` 可省略或填 `/`。安装器会拒绝不支持的 VLESS 选项。精简客户端不支持额外传输层、插件或导入通用 Xray JSON 配置。

**切换引擎。** 先将旧链接保存到安全的地方。按新引擎预检，再运行 `sh install.sh` 并粘贴新链接。切换会保留分流名单、默认策略和 IPv6 设置，并替换引擎压缩包及其许可文件。切回 Shadowsocks 时会清除 REALITY 参数。仅修改 `METHOD` 无法安装另一种引擎。

## 分流设置

在热点上编辑 `/data/qformifi/settings.conf`，保留单引号。root 会把这个文件当作 Shell 脚本读取，请妥善保管，只使用可信配置。升级前建议备份配置和两份名单。

| 设置 | 效果 |
|---|---|
| `DEFAULT='direct'` | 仅 `proxy.txt` 中的目标走代理。 |
| `DEFAULT='proxy'` | 除 `direct.txt` 和本地例外外，默认走代理。 |
| `IPV6='auto'` | 六款机型新装时的默认值。检测通过后启用 IPv6 分流，否则阻止转发。 |
| `IPV6='block'` | 始终阻止 IPv6 转发。 |
| `IPV6='proxy'` | 跳过自动检测，IPv6 按 IPv4 规则分流。热点和服务器都需支持 IPv6。 |
| `DNS='1.1.1.1'` | 代理域名使用的 DNS，通过服务器访问。 |
| `LAN='bridge0'` | 主 Wi-Fi 的局域网接口，安装时选定。 |

在 `proxy.txt` 或 `direct.txt` 中每行填一个域名、IP 或 CIDR 网段。域名规则包含子域名。请保留直连名单里的 `mobile.hotspot` 和 `hotspot.webui`。例如，在默认代理名单中追加以下两行。

```text
example.org
203.0.113.0/24
```

先运行 `/data/qformifi/qformifi check`，通过后运行 `/data/qformifi/qformifi restart`，再让设备重新连接热点。尽量避免名单重叠。共用 CDN 地址的网站可能会命中同一条规则。

两种客户端都使用 `SERVER` 和 `PORT`。Shadowsocks 的 `METHOD` 和 `PASSWORD` 分别是加密方法和密钥。Xray 使用 `METHOD='vless'`，`PASSWORD` 存放 UUID，安装器还会写入 `SNI`、`PUBLIC_KEY`、`SHORT_ID` 和 `FINGERPRINT`。

按域名分流需要客户端使用热点 DNS。选择 Xray 后，dnsmasq 会把请求交给本机 `127.0.0.1:60054` 上的 TCP/UDP 监听服务。直连域名通过 UDP 查询热点的解析器，代理域名通过代理查询 `DNS` 指定的服务器。UDP 应答被截断时，沿同一路径向同一解析器改用 TCP 重试。Xray 在内存中短暂记录 A 和 AAAA 应答对应的分流选择。代理查询失败时不会再向运营商查询。

### GFW 黑名单

Shadowsocks 和 Xray 都支持此模式。只有名单内的域名和子域名走代理，其余流量直连。本地例外和 IPv6 策略仍然生效。切回「按名单」并保存，即可恢复自定义名单和原来的默认策略。

黑名单仅支持手动更新。QforMiFi 从 [Johnshall 的固定 HTTPS 地址](https://johnshall.github.io/Shadowrocket-ADBlock-Rules-Forever/sr_top500_banlist.conf) 读取规则，仅保留 `DOMAIN-SUFFIX,…,Proxy`，去掉重复项和已被上级域名覆盖的子域名，跳过 IP 网段、关键词、外部规则集和其他 Shadowrocket 设置。页面显示精简后的域名数量和源文件的 UTC 生成日期。

首次下载后，保存规则才会切换模式。黑名单模式运行期间，更新后的规则会立即生效，连接可能短暂中断。更新失败会回退到原名单。备份不含黑名单缓存，恢复使用此模式的备份前，请先在目标热点下载黑名单。

请让联网设备使用热点 DNS。私人 DNS 或 DNS over HTTPS 可能导致域名无法匹配，共用 IP 的网站也可能走同一条线路。仅在此模式下，Shadowsocks 会在本机 `127.0.0.1:60056` 增加 DNS 转发服务。Xray 沿用现有的 DNS 监听端口。

### IPv6 自动检测

**升级会保留原有模式。** 升级后想启用自动检测，请在 `/data/qformifi/settings.conf` 中把原来的设置改成 `IPV6='auto'`，再在热点上运行以下命令。

```sh
/data/qformifi/qformifi check &&
/data/qformifi/qformifi restart &&
/data/qformifi/qformifi status
```

- `IPv6 auto -> block` 是启动时的状态。IPv4 继续分流。启用 IPv6 需要内核支持 IPv6 TPROXY 和策略路由，局域网接口有公网 IPv6 地址，且系统有 IPv6 默认路由。若启动时无法建立 IPv6 监听，请等固件就绪后重启 QforMiFi。
- `IPv6 auto -> proxy` 表示检测通过。IPv6 按名单和 `DEFAULT` 决定直连或代理，防火墙阻止流量经 `FORWARD` 绕过分流。后续检测失败会退回 `block`，重试通过后自动恢复分流。

满足条件时，热点约每分钟用 TCP 和 UDP 向 Cloudflare 的 `[2606:4700:4700::1111]:53` 查询 `one.one.one.one` 的 A 记录。先测直连，再通过 `127.0.0.1:60055` 上的临时隧道，用选中的引擎测试当前节点的 IPv6 出口。探测只查询这个固定域名，不发送用户访问的域名。若网络拦截这些查询，即使部分 IPv6 网站可用，也可能保持 `block`。选用固定模式可关闭探测。

客户端仍通过热点的 IPv4 DNS 服务查询 A 和 AAAA 记录。防火墙会拒绝客户端经 IPv6 发往 53 端口的普通 DNS 请求。

## 热点上的命令

在下列命令前加 `/data/qformifi/qformifi`，例如 `/data/qformifi/qformifi status`。

| 命令 | 用途 |
|---|---|
| `version` / `status` | 查看版本，或查看运行状态、内存、防火墙和最近日志。 |
| `check` | 检查配置、名单、系统工具、路由和内核支持。 |
| `web status` / `web reset` | 查看管理地址和证书指纹，或将管理密码重置为 `admin` 并启动管理页。 |
| `web http` / `web https` | 切换局域网管理协议，同时只监听一种协议。 |
| `web off` / `web on` | 单独关闭或开启管理服务，升级和重启保留选择。 |
| `nodes list` | 只列出节点名称、编号、协议和选中状态，以及自动切换偏好。 |
| `log` | 查看现有启动日志和运行日志。 |
| `restart` | 重启并应用修改。 |
| `stop` / `start` | 临时恢复直连，直到下次启动或重启设备。用 start 可立即恢复分流。 |
| `gfw-update` | 下载或更新 GFW 黑名单，保持当前分流模式。 |
| `update` | 下载并校验最新稳定版，保留机型、配置和名单。 |
| `uninstall` | 停止代理和管理服务，取消开机自启。程序文件和密码仍保留在设备上。 |
| `purge` | 输入 `DELETE` 确认后删除整个 /data/qformifi 目录，包括配置和自行添加的文件。 |

若更新失败，安装器会尝试恢复原文件、运行状态和自启状态。若仅注册自启失败（退出码 3），新版会继续运行。请清理根分区空间并在重启之前重新安装。

## 离线安装与回退

如果确定只需要一种协议，可选 [QforMiFi-ss.tar.gz](https://github.com/PVQQ/QforMiFi/releases/download/v1.4.3/QforMiFi-ss.tar.gz) 或 [QforMiFi-xray.tar.gz](https://github.com/PVQQ/QforMiFi/releases/download/v1.4.3/QforMiFi-xray.tar.gz)。把下方校验与解压命令中的文件名一起换掉。两种精简包均含热点管理页。在线安装已知协议或从 v1.4.0 更新时会优先下载单协议包。向导尚未确定协议时使用完整包。

回退至 v1.3.0 前请先在热点运行 `/data/qformifi/qformifi web off` 并妥善保存备份。旧版不提供热点管理页，也不会恢复节点库。

从[版本列表](https://github.com/PVQQ/QforMiFi/releases)选择适用于本机的版本。以 v1.4.3 为例，下载 `QforMiFi.tar.gz` 和 `SHA256SUMS` 到空目录。macOS 请将 `sha256sum` 换为 `shasum -a 256`。

```sh
awk '$2 == "QforMiFi.tar.gz"' SHA256SUMS | sha256sum -c - &&
tar -xzf QforMiFi.tar.gz &&
cd QforMiFi-v1.4.3
```

进入解压目录，运行向导或按手动步骤安装。要重装目录结构相同的已知可用版本，请用该版本的校验文件和安装器。请私下备份配置和名单。校验能发现下载损坏，无法独立证明发布者身份。

## 常见问题

- **部分网站仍直连。** 域名分流需要客户端使用热点 DNS。开启私人 DNS 或浏览器的 DNS over HTTPS 后，通常只剩 IP 规则和默认策略生效。代理客户端重启后，缓存中的域名可能直连约一分钟，重新连接热点可刷新。
- **无法上网。** 依次检查 `status`、`log` 和 `check`。服务器故障主要影响代理网站。代理客户端退出时，直连的 TCP 和 UDP 也可能中断，守护进程通常在五秒内重启它。热点管理页面和 SSH 仍可访问，执行 `stop` 可恢复直连。
- **路由表 233 已占用。** 用 `ip rule`、`ip -6 rule`、`ip -4 route show table 233` 和 `ip -6 route show table 233` 检查冲突来源。确认其他服务不再使用该表后重试，请勿直接清空共享路由表。
- **下载或校验失败。** 换用电脑重试，或校验后离线安装。不要跳过校验。
- **恢复期间临时直连。** 开机、固件重置防火墙、升级失败回滚时都可能短暂直连。开机启动失败时可能一直直连。QforMiFi 只处理客户端的 TCP 和 UDP。IPv4 私有地址、ping 和 IPsec 等协议不经代理。公网直连的 TCP 和 UDP 仍经过代理客户端，速度受热点 CPU 限制。

## 构建与测试

在 Linux 的仓库根目录运行 `sh build.sh`，从固定的上游版本重新生成 ARM 版 Shadowsocks 客户端压缩包。若要从 `tools/probe6.c` 重建 IPv6 探测程序，请在 Ubuntu 24.04 上准备 `gcc-arm-linux-gnueabihf`、`make`、`curl`、`sha256sum`、`tar` 和 `gzip`，运行 `sh tools/build-probe6.sh`。脚本会校验 musl 1.2.6 并静态编译，生成 `build/probe6.gz`。热点上无需安装编译器。

打包前需要构建管理服务和 Xray。沿用上面的交叉编译工具，另装 Go 1.27.4、Git、bzip2 和 Python 3。管理服务脚本校验 Mbed TLS 3.6.8 源码，将网页嵌入静态 ARMv7 程序。

```sh
sh tools/build-web.sh
sh tools/build-xray.sh
sh package.sh
```

脚本会拉取固定的 [Xray-core v26.12.22 源码](https://github.com/XTLS/Xray-core/tree/cb0b20ee851d7fd68a903756b0c6ae3cd6486349)，测试本仓库 `xray/` 下的客户端，并构建 ARMv7 和 x86-64 程序。`build/release` 中的发行包包含两种压缩后的 ARM 客户端，离线安装请使用发行包。

本机安装 GCC 后可运行 `sh tools/build-web.sh native` 和 `python3 tests/https.py --browser` 测试真实 HTTP 和 HTTPS。浏览器测试需要 Playwright 和 Chrome。用 `sh tests/nodes.sh`、`sh tests/snapshot.sh`、`sh tests/insights.sh` 和 `sh tests/web-service.sh` 检查各项功能。

完成本机构建后，运行 `sh tests/gfw-update.sh`、`python3 tests/gfw-dns.py` 和 `python3 tests/gfw-tls.py`，验证黑名单更新、失败回退、DNS 分流和证书校验。在 Linux 上可给 TLS 测试加上 `--feed sr_top500_banlist.conf`，通过本地回放测量更新期间的内存峰值，测量范围不含客户端重启。

无需 root 即可运行 `sh tests/unit.sh`、`sh tests/wizard.sh`、`sh tests/panel.sh`、`python3 tests/manager.py` 和 `python3 tests/hardware.py`。`python3 tests/browser.py` 通过 Playwright 和 Chrome 操作模拟热点页面。请仅在两台独立、可销毁的虚拟机中分别运行 `tests/network.sh` 和 `tests/xray-network.sh`。两者会改动网络和启动配置，Shadowsocks 测试还会更改 root 登录设置并验证 SSH 管理。

发布时同步更新主程序、安装脚本和发行说明中的版本号。在通过测试的 main 提交上推送对应版本标签，或从 main 手动运行 Release。也可在推送到 `main` 时一并变更 `RELEASE.md`，将最后一次提交的完整消息写成 `Release QforMiFi vX.Y.Z`（填入实际版本号）。发布流程会等待主线同一提交的推送测试通过。

## 许可

项目使用 [MIT 许可证](LICENSE)。随包提供 [shadowsocks-rust](https://github.com/shadowsocks/shadowsocks-rust) v1.25.0 和 [domain-list-community](https://github.com/v2fly/domain-list-community) 的 Spotify 域名列表。管理服务和 IPv6 探测程序静态链接 musl。管理服务使用 [Mbed TLS](qformifi/LICENSE.mbedtls)。Xray-core 采用 [MPL 2.0](https://github.com/XTLS/Xray-core/blob/cb0b20ee851d7fd68a903756b0c6ae3cd6486349/LICENSE)。发行包附带 `qformifi/LICENSE.Xray`、`qformifi/LICENSES.xray.gz` 和其他上游许可证。
