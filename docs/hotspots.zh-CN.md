# QforMiFi 机型检查、版本与恢复

[安装手册](../README.zh-CN.md) · [Wi-Fi、网页密码与重置](access.zh-CN.md) · [其他 LTE 路由器](#lte) · [English](hotspots.md)

## 选择机型

**QforMiFi v1.2.0 的六款机型均为模拟测试目标。** 各机型和固件仍需真机验证。先核对机身标签和原运营商。多款设备使用 MDM9207 芯片，单看 RT410 也无法区分 T10 与 A10。点击安装选项值可查看本机的登录、重置和换卡说明。

| 热点 | 型号 | 原运营商 | `MIFI_MODEL` |
|---|---|---|---|
| Franklin T9 | R717 | T-Mobile | [`t9`](access.zh-CN.md#t9) |
| [Franklin T10](https://missiontelecom.org/wp-content/uploads/2026/04/Franklin-T10-4G-LTE-Mobile-Hotspot-Spec-Sheet.pdf) | RT410 | T-Mobile | [`t10`](access.zh-CN.md#t10) |
| Franklin A10 | RT410 | AT&T | [`a10`](access.zh-CN.md#a10) |
| [Alcatel LINKZONE 2](https://us.alcatelmobile.com/alcatel-linkzone-2/) | MW43TM | T-Mobile | [`linkzone2`](access.zh-CN.md#linkzone2) |
| T-Mobile Hotspot | TMOHS1 | T-Mobile | [`tmohs1`](access.zh-CN.md#tmohs1) |
| AT&T Turbo Hotspot 2 | CT2MHS01 | AT&T | [`turbo2`](access.zh-CN.md#turbo2) |

**T9 用户**连接主 Wi-Fi 后，可访问 [mobile.hotspot](http://mobile.hotspot) 或 [192.168.0.1](http://192.168.0.1)。在 **Settings → Wi-Fi → Basic** 查看主网络及已启用的访客网络，在 **Settings → Device → Web Interface** 更改网页密码。遇到 SIM PIN、PUK 或 SPC 提示，请联系运营商。

## 安装前检查

**只读报告**适用于已有授权 Shell 的设备。在电脑上进入仓库或发行包解压目录，将 `my-hotspot` 换成已配置的 SSH 目标，再运行[只读脚本](../tools/hotspot-check.sh)。

```sh
ssh my-hotspot 'sh -s' < tools/hotspot-check.sh
```

脚本无需 root，报告架构、可用空间、内存、启动目录、缺失的命令，以及 `bridge0`、`br0`、`br-lan`、`wlan0`、`ap0` 是否存在。它不会读取密码、修改规则或向第三方上传结果。无法读取的数值显示为 `unknown`。即使看到 `missing_tools=none`，内核也可能缺少必要功能。

**安装器测试**需要已有授权的 root 权限。连接主 Wi-Fi 后，在电脑上进入已校验的 v1.2.0 安装包目录。下面以使用默认地址的 T-Mobile T10 为例，请按实际情况替换机型和 SSH 地址。

```sh
MIFI_MODEL=t10 MIFI_HOST=192.168.0.1 MIFI_ENGINE=xray sh install.sh --check
```

VLESS + REALITY + Vision 选 `MIFI_ENGINE=xray`，Shadowsocks 选 `MIFI_ENGINE=ss`。也可直接在热点上预检，例如 `MIFI_MODEL=t10 MIFI_ENGINE=xray sh install.sh --local --check`。预检无需节点链接，会检查存储空间、运行选中的程序、检查 LAN 的 IPv4 UDP 53 端口是否有服务监听，并在临时防火墙链中测试 TPROXY。服务未运行时还会临时测试策略路由。这一步不会安装应用。通过后仍需实际测试 DNS 解析、LTE 和节点连通性。

- 只有主 Wi-Fi 的网关地址属于 `br0` 时才指定 `MIFI_LAN=br0`。不要选访客网络或 LTE 上行接口。
- 若缺少可写的 SysV 启动环境，测试和安装时都可指定 `MIFI_BOOT=manual`。手动模式安装成功后会立即运行，并移除原有的 QforMiFi 自启。以后每次重启都要执行 `/data/qfort9/qformifi start`。
- 核对输出中的机型和接口，正式安装时使用相同的机型和网络参数。[节点链接](../README.zh-CN.md#节点链接)决定实际安装的引擎。`/data/qfort9` 只保留一种客户端。若空间不足以安装 Xray，可继续使用 Shadowsocks。

## 安装后确认 IPv6

六款机型新装 v1.2.0 都默认使用 `IPV6='auto'`。两种客户端都使用相同的 IPv6 检测，升级保留原设置，可按[自动检测说明](../README.zh-CN.md#ipv6-自动检测)手动切换。

在热点上运行 `/data/qfort9/qformifi status`。`IPv6 auto -> proxy` 表示直连和节点的 IPv6 检测都通过了。`IPv6 auto -> block` 时仍可使用 IPv4。若持续显示 `block`，请核对主 LAN 的公网 IPv6 地址、运营商 IPv6 默认路由和内核支持，并确认直连和节点都能通过 IPv6 访问 Cloudflare 的 TCP 及 UDP 53 端口。预检通过只能说明可以安装。

## 分清各类版本号

先查看[对应机型的版本页面](access.zh-CN.md)。T9 在 **About** 中记录 **Model**、**Hardware Revision**、**Software Version**、**Firmware Version** 和 **Web App Version**。整页截图可能泄露 Wi-Fi 密码、手机号、IMEI、IMSI 和 ICCID。

| 显示值 | 含义 |
|---|---|
| `R717F21.FR.100`、`R717F21.FR.823` | T-Mobile 的 T9 手册示例，不能据此判断最新版。 |
| `891`（也写作 `0891`）、`1311`、`2602` | 社区常用的 R717 软件版本尾号。有人报告降级后失去蜂窝服务，尚无已确认的通用降级路径。 |
| `R717F21.FR.2602`、`R717F21.FR.M2602`、`R717F21.FR.A2602` | 同一台 T9 的软件、固件和网页应用可能分别显示这些版本。请保留全部前缀和字母。 |
| `RT410F21.FR.1792`、`RT410F21.FR.M1792`、`RT410F21.FR.A1792` | [T10 手册第 42 页](https://calyxinstitute.org/rails/active_storage/blobs/proxy/eyJfcmFpbHMiOnsiZGF0YSI6MzAxODAsInB1ciI6ImJsb2JfaWQifX0%3D--5c03911f8c081f507548f6864f4b615fd7b5cce0/franklin-t10-manual.pdf#page=42)中的软件、固件和网页版本示例。不能据此给 A10 选固件。 |
| `v1.2.0` | QforMiFi 应用版本。在热点上运行 `/data/qfort9/qformifi version` 查看。保留原目录和旧命令 `/data/qfort9/qfort9`。 |
| `v1.0.0` | 旧版 QforT9，**仅适用于 R717**。用 `/data/qfort9/qfort9 version` 查看。旧安装器会根据 MDM9207 判断是否在热点本机运行，无法用它识别其他机型。 |

### 送测样机的版本示例

以下摘自公开的设备认证测试报告。只用来辨认标签和版本字段。送测样机可能早于零售版，表中数值不能作为当前最新版、刷机目标或 QforMiFi 兼容认证。

| 机型标识 | 硬件修订 | 报告中的软件版本 |
|---|---|---|
| [RT410](https://fcc.report/FCC-ID/XHG-RT410/7650485.pdf#page=5)（T10 和 A10 共用标识，报告未按运营商区分） | `P2` | `RT41021.FR.2669` |
| [LINKZONE 2 · MW43TM](https://fcc.report/FCC-ID/2ACCJB117/4630742.pdf#page=1) | `03` | `MW43_ZZ_02.00_01` |
| [TMOHS1](https://fcc.report/FCC-ID/2APXW-TMOHS1/4988612.pdf#page=1) | `89527_1_11` | `TMOHS1_0.01.15` |
| [Turbo Hotspot 2 · CT2MHS01](https://fcc.report/FCC-ID/2APXW-CT2MHS01/4957453.pdf#page=1) | `89323_1_21` | `CT2MHS01_0.01.41` |

<a id="r717"></a>

### T9 的版本记录与回退风险

**仅适用于 T-Mobile Franklin T9（R717）。** 下列资料记录了特定设备当时的表现。QforMiFi 没有指定必需的 T9 固件版本，安装时也不会刷写固件。

| 时间与来源 | 能确认的内容 | 对使用者的意义 |
|---|---|---|
| 2020-09-19，Server Network Tech，Chris B 的 R717 研究 | 作者记录了 Test Drive 设备上的 `R717F21.FR.891`，并讨论了系统权限和非官方网络解锁码。 | 两种权限互不相通。早期设备上的观察不能外推到后续固件或其他机型。 |
| 2021 年，原文更新 | 作者报告 `2602` 收紧了系统访问限制，当时没有找到回退路径。 | 这是当年的研究结论。应先核对当前版本和可用权限。 |
| 2022 年，[Calyx 用户报告](https://www.reddit.com/r/Calyx/comments/sqs5pp/) | 有用户报告回退后失去蜂窝服务，重置后仍未恢复。 | 能进入管理页不代表 SIM 可以注册到网络。 |
| 2022-11-09，PhilTel《Firmware Downgrade a Franklin T9 Hotspot》 | 作者记录了从 `2602` 到 `1311` 的个案。 | 不能据此认定 `1311` 是推荐版本，或其他硬件修订、运营商版本也能回退。 |

如果 LTE 和授权 Shell 都能用，先[预检当前系统](#安装前检查)。若只是要换 SIM，请直接查[网络锁状态](access.zh-CN.md#franklin)。若只是 QforMiFi 更新后出现问题，先回退应用。三种情况都无需先尝试固件降级。

**其他五款**请查看各自的版本和更新菜单。[T10](access.zh-CN.md#t10) 与 [A10](access.zh-CN.md#a10) 共用 RT410 标识，手册截图也可能沿用同一个示例。[LINKZONE 2](access.zh-CN.md#linkzone2)、[TMOHS1](access.zh-CN.md#tmohs1) 和 [Turbo Hotspot 2](access.zh-CN.md#turbo2) 都不能按 R717 的尾号选择固件。当前没有经项目真机验证的可回退版本清单。

<a id="legacy"></a>

### 为什么还能看到 qfort9？

QforT9 是原项目名。安装后可以用 `/data/qfort9/qformifi status` 查看当前机型与运行状态。所有机型都共用以下名称，请勿手工改目录或删掉内部脚本。

| 名称 | 保留原因 |
|---|---|
| `/data/qfort9`、`/run/qfort9` | 保存配置、名单与程序，或运行时状态。升级和回滚按原路径查找。 |
| `qformifi`、`qfort9`、`/etc/init.d/qfort9` | 日常使用 `qformifi`，它会调用原服务脚本。旧命令、进程识别和自启沿用原名。 |
| `T9_*` 防火墙链 | 供服务检查、修复和清除规则。链名不代表当前机型。 |
| `T9_HOST`、`QforT9.tar.gz` | 旧环境变量和 v1.0.0 更新器的下载文件名。新安装请用 `MIFI_HOST` 和 `QforMiFi.tar.gz`。 |

## 恢复上网

改动前先记录 APN，能备份时保存设备设置，并单独备份 `/data/qfort9/` 下的 `settings.conf`、`proxy.txt` 和 `direct.txt`。文件中含密码，请妥善保管。

| 现象 | 处理方法 |
|---|---|
| 安装后无法上网 | 执行 `/data/qfort9/qformifi stop`，重新连接主 Wi-Fi，测试 LTE 直连。此时流量直接走运营商网络。若恢复，先检查节点、名单和日志，再启动服务。 |
| 应用更新报错 | 重试前先查 `version` 和 `status`。如果只是注册开机自启失败，新版代理可能还在运行。重启前请确认启动方式。 |
| 新版应用有问题 | 选择[适用于本机的版本](https://github.com/PVQQ/QforMiFi/releases)，使用同一版本的压缩包、校验文件和安装器，按照[离线安装与回退步骤](../README.zh-CN.md#离线安装与回退)操作。若在使用 Xray，回退到 v1.1.x 或更早版本前，先用 v1.2.0 安装器切换到可用的 Shadowsocks 链接。回退到 v1.1.0 或更早版本前还需将 `auto` 改成 `block`。仅 R717 可用 v1.0.0。 |
| 改错 T9 设置 | 到 **Settings → Device → Backup and Restore**。用 **Back Up Now** 备份，或用 **Choose File → Restore Now** 恢复本机的兼容备份。恢复出厂设置会清除自定义配置，无法指定旧固件。 |
| LTE 直连也失败 | 先向运营商确认 SIM 状态、套餐和 APN，再决定是否需要恢复系统。 |

### T9 固件恢复

T-Mobile 手册介绍了本地上传和在线更新，未承诺可以从 `2602` 回退到 `1311` 或 `891`。不要跨机型或跨运营商混用固件。

1. 请 [Franklin](https://franklinaccess.com/support/) 或运营商核对硬件修订、运营商版本和目标版本。只有取得匹配的官方恢复包和操作指引后才能继续。
2. 接好稳定电源，核对文件和校验值。仅在支持人员指定使用网页上传时，进入 **Settings → Device → Software Update → Choose File → Upload Software**。若菜单缺失或校验失败，请停止操作并联系支持。QforMiFi 压缩包不能当作固件。
3. 保持供电直到重启完成。重新检查 **About**、管理页和 LTE 直连，再检查 SSH 和 QforMiFi。只恢复与新系统兼容的备份。

**Check for New Software** 可能直接安装更新。T9 还可能在开机时检查，在关机或长时间接电期间安装更新。QforMiFi 的 `update` 只更新应用。

<a id="lte"></a>

## 其他 LTE 路由器

| 路由器 | 可选方案 |
|---|---|
| GL.iNet [Mudi / Mudi V2](https://docs.gl-inet.com/router/en/4/user_guide/gl-e750/)（GL-E750 / GL-E750V2）、[Puli](https://docs.gl-inet.com/router/en/4/user_guide/gl-xe300/)（GL-XE300） | 便携 4G 方案。使用 [QLite](https://github.com/PVQQ/QLite) 的 MIPS 包，先检查固件是否具备 nftables 和足够空间。 |
| GL.iNet [Spitz Plus](https://docs.gl-inet.com/router/en/4/user_guide/gl-x2000/)（GL-X2000）、[Puli AX](https://docs.gl-inet.com/router/en/4/user_guide/gl-xe3000/)（GL-XE3000）、[Spitz AX](https://docs.gl-inet.com/router/en/4/user_guide/gl-x3000/)（GL-X3000）、[Mudi 7](https://docs.gl-inet.com/router/en/4/user_guide/gl-e5800/)（GL-E5800） | QLite 已列入 ARM64 机型表。先按[安装手册](https://github.com/PVQQ/QLite/blob/main/docs/install.md#检查兼容性)运行 `--check`。 |

**只有网页权限时**，可保留热点原厂系统。让一台支持 QLite 的路由器保持路由模式，在 **Internet → Repeater** 选择热点 Wi-Fi 作为 [WISP 上游](https://docs.gl-inet.com/router/en/4/interface_guide/internet_repeater/)。两台设备的局域网使用不同网段。先测普通上网，再配置 QLite。两套软件默认分流规则不同，只有连接下游路由器的设备才会使用它的规则。

**反馈兼容性时**，请提供所选客户端、机型、硬件修订、运营商、完整软件版本和只读报告摘要，并说明真机测过哪些项目，例如 TCP/UDP、DNS、IPv6、LTE 重连、重启、卸载和更新失败后的恢复。请勿公开设置、截图、备份、原始日志或 `ss://`、`vless://` 链接。

## 资料来源

- [T-Mobile T9 用户手册](https://www.t-mobile.com/support/public-files/images/t-mobile/franklin-t9-t-mobile-hotspot/manual/Franklin%20T9%20Mobile%20Hotspot%20User%20Guide.pdf)（印刷页 10–12、28–30、38、42）和 [Franklin 手册入口](https://helpdesk.franklinaccess.com/support/solutions/articles/68000025758-t9-mobile-hotspot-user-manual)。
- 社区实例包括[软件与固件字段](https://www.reddit.com/r/tmobile/comments/v81r8h/)和[回退后失去服务的报告](https://www.reddit.com/r/Calyx/comments/sqs5pp/)，仅供识别版本和了解风险。
- [QLite v0.5.0 机型表](https://github.com/PVQQ/QLite/blob/v0.5.0/README.md)和[安装检测逻辑](https://github.com/PVQQ/QLite/blob/v0.5.0/install.sh)。
