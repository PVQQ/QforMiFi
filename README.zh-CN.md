# QforT9

[English](README.md) · [最新稳定版](https://github.com/PVQQ/QforT9/releases/latest)

QforT9 为已取得 root 权限的 Franklin T9（R717）热点提供分流。默认仅 Spotify 通过 Shadowsocks 服务器，其他 IPv4 流量直连，阻止 IPv6 转发。热点自身的流量保持原样。

[首次登录、默认密码与固件回退](docs/hotspots.zh-CN.md) · [其他 LTE 热点与兼容性检查](docs/hotspots.zh-CN.md#lte)

## 安装前准备

- 连接热点，确认可通过 SSH 以 root 身份登录。默认地址为 `192.168.0.1`。QforT9 不提供获取 root 权限的功能。
- 在服务器开启原生 Shadowsocks 的 TCP 和 UDP，复制 `ss://` 链接。新建服务器建议使用 `chacha20-ietf-poly1305`。
- 设备需支持 ARMv7、BusyBox、dnsmasq、iptables、ip6tables、TPROXY 和策略路由。请预留路由表 233、标记 `0x1000000`、优先级 100 和端口 60053、60054、60080。运行期间 QforT9 独占路由表 233。
- 在热点上运行 `df -h /data /run /` 和 `free`。首次安装建议在 /data 至少预留 5 MiB，压缩后的程序约占 4.35 MiB。根分区需要空间写入启动脚本，/run 需要内存存放解压后的程序和更新备份。内存较紧时优先从电脑安装。

**测试范围**　自动化测试使用模拟热点、8,300 KiB 数据分区和 x86-64 代理程序，另行比对随包提供的 ARM 程序与固定版本的上游文件。具体 T9 固件版本、最低内存和持续吞吐量仍需实机验证。

## 安装

在已连接热点的 Mac 或 Linux 电脑上运行以下命令。

```sh
curl -fsSL https://github.com/PVQQ/QforT9/releases/latest/download/install.sh | sh
```

按提示粘贴链接，再输入热点的 SSH 密码。若热点地址不同，可把末尾的 `sh` 换成 `T9_HOST=192.168.1.1 sh`。Windows 用户可以先通过 SSH 登录热点。若设备上的 wget 支持 HTTPS 和重定向，可直接在热点上运行以下命令。

```sh
wget -qO- https://github.com/PVQQ/QforT9/releases/latest/download/install.sh | sh
```

安装脚本下载与自身版本对应的发行包，在解压前使用 `sha256sum` 或 `shasum` 校验 SHA256。看到 `installed` 后，断开并重新连接热点。在热点上运行 `/data/qfort9/qfort9 status`，确认服务和 sslocal 均为 running，防火墙为 set。再访问名单中的网站，启动检查无法判断服务器密码是否正确。

## 分流设置

在热点上编辑 `/data/qfort9/settings.conf`，保留单引号。root 会把这个文件当作 Shell 脚本读取，请妥善保管，只使用可信配置。升级前建议备份配置和两份名单。

| 设置 | 效果 |
|---|---|
| `DEFAULT='direct'` | 仅 `proxy.txt` 中的目标走代理。 |
| `DEFAULT='proxy'` | 除 `direct.txt` 和本地例外外，默认走代理。 |
| `IPV6='block'` | 阻止 IPv6 转发，默认开启此选项。 |
| `IPV6='proxy'` | IPv6 与 IPv4 使用相同的分流规则，服务器需具备 IPv6 连接。 |
| `DNS='1.1.1.1'` | 代理域名使用的 DNS，通过服务器访问。 |
| `LAN='bridge0'` | 热点的局域网接口。 |

在 `proxy.txt` 或 `direct.txt` 中每行填一个域名、IP 或 CIDR 网段。域名规则包含子域名。请保留直连名单里的 `mobile.hotspot`。例如，在默认代理名单中追加以下两行。

```text
example.org
203.0.113.0/24
```

先运行 `/data/qfort9/qfort9 check`，通过后运行 `/data/qfort9/qfort9 restart`，再让设备重新连接热点。尽量避免名单重叠。共用 CDN 地址的网站可能会命中同一条规则。

安装器从链接读取 SERVER、PORT、METHOD 和 PASSWORD。可识别 `aes-128-gcm`、`aes-256-gcm`、`chacha20-ietf-poly1305`（兼容名称 `chacha20-poly1305`）、`2022-blake3-aes-128-gcm`、`2022-blake3-aes-256-gcm` 和 `2022-blake3-chacha20-poly1305`。请使用符合相应方法要求的密钥。不支持插件和附加传输层。

## 热点上的命令

在下列命令前加 `/data/qfort9/qfort9`，例如 `/data/qfort9/qfort9 status`。

| 命令 | 用途 |
|---|---|
| `version` / `status` | 查看版本，或查看运行状态、内存、防火墙和最近日志。 |
| `check` | 检查配置、名单、系统工具、路由和内核支持。 |
| `log` | 查看现有启动日志和运行日志。 |
| `restart` | 重启并应用修改。 |
| `stop` / `start` | 临时恢复直连，直到下次启动或重启设备。用 start 可立即恢复分流。 |
| `update` | 下载并校验最新稳定版，保留服务器配置和名单。 |
| `uninstall` | 停止分流，取消开机自启。程序文件和密码仍保留在设备上。 |
| `purge` | 输入 `DELETE` 确认后删除整个 /data/qfort9 目录，包括配置和自行添加的文件。 |

要更换服务器，在电脑上重新运行安装命令并粘贴新链接。直接回车沿用原有服务器。安装成功后默认启用开机自启。更新失败时，安装器会尝试恢复旧文件、运行状态和自启状态。如果仅注册自启失败，新版会继续运行。请清理根分区空间并在重启之前重新安装。

## 离线安装与回退

从[版本列表](https://github.com/PVQQ/QforT9/releases)下载同一版本的三个附件，放入空目录。以下以 Linux 安装 v1.0.0 为例。选择其他版本时，请相应修改目录名。macOS 将第一行的校验命令替换为 `shasum -a 256 -c SHA256SUMS`。

```sh
sha256sum -c SHA256SUMS &&
tar -xzf QforT9.tar.gz &&
sh QforT9-v1.0.0/install.sh
```

回退到旧版也按以上步骤操作。必要时恢复与旧版兼容的配置。请从可信渠道获取文件。同一发行页提供的校验值可发现下载错误，无法独立证明发布者身份。

## 常见问题

- **部分网站仍直连。** 域名分流需要客户端使用热点 DNS。开启私人 DNS 或浏览器的 DNS over HTTPS 后，通常只剩 IP 规则和默认策略生效。sslocal 重启后，缓存中的域名可能直连约一分钟，重新连接热点可刷新。
- **无法上网。** 依次检查 `status`、`log` 和 `check`。服务器故障主要影响代理网站。sslocal 退出时，直连的 TCP 和 UDP 也可能中断，守护进程通常在五秒内重启它。热点管理页面和 SSH 仍可访问，执行 `stop` 可恢复直连。
- **路由表 233 已占用。** 用 `ip rule`、`ip -6 rule`、`ip -4 route show table 233` 和 `ip -6 route show table 233` 检查冲突来源。确认其他服务不再使用该表后重试，请勿直接清空共享路由表。
- **下载或校验失败。** 换用电脑重试，或校验后离线安装。不要跳过校验。
- **恢复期间临时直连。** 开机、固件重置防火墙、升级失败回滚时都可能短暂直连。开机启动失败时可能一直直连。QforT9 只处理客户端的 TCP 和 UDP。IPv4 私有地址、ping 和 IPsec 等协议不经代理。公网直连的 TCP 和 UDP 仍经过 sslocal，速度受热点 CPU 限制。

## 构建与测试

在 Linux 上运行 `sh build.sh` 从固定的上游版本重新生成 ARM 压缩包。运行 `sh package.sh` 将发行文件写入 `build/release`。普通用户可运行 `tests/unit.sh`。网络测试 `tests/network.sh` 会更改 root 登录设置、启动文件和网络配置，请只在可销毁的虚拟机中按脚本说明执行。

发布时同步更新主程序、安装脚本和发行说明中的版本号。在通过测试的 main 提交上推送对应版本标签，或从 main 手动运行 Release。发布流程会检查该提交的推送测试是否通过。

## 许可

项目使用 [MIT 许可证](LICENSE)。随包提供 [shadowsocks-rust](https://github.com/shadowsocks/shadowsocks-rust) v1.25.0 和 [domain-list-community](https://github.com/v2fly/domain-list-community) 的 Spotify 域名列表。两份上游许可证均保留在 `qfort9/` 中。
