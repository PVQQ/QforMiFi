# Franklin T9 上手、恢复与其他热点

[返回安装手册](../README.zh-CN.md) · [English](hotspots.md) · [其他 LTE 机型](#lte)

先看电池附近的型号标签，或连接热点后打开 [mobile.hotspot](http://mobile.hotspot) 的 **About** 页面。以下操作适用于 T-Mobile 版 **Franklin T9（R717）**。T10 的型号为 RT410。二手设备、其他运营商或定制固件请以本机提示为准。

## 第一次登录

| 需要什么 | 去哪里找 |
|---|---|
| 主 Wi-Fi 名称和密码 | 点亮屏幕，短按电源键逐页查看 **Wi-Fi Name** 和 **Password**。每台设备的密码可能不同。屏幕未显示时，在已登录的管理页查看 **Settings → Wi-Fi → Basic**。 |
| 访客 Wi-Fi 密码 | 打开多 SSID 后，去同一页面的 **Guest Wi-Fi** 查看或修改。要管理热点，请连接主 Wi-Fi。 |
| 网页管理密码 | T-Mobile 的 R717 手册列出的出厂值为小写 `admin`。连接热点后访问 [mobile.hotspot](http://mobile.hotspot) 或默认网关 [192.168.0.1](http://192.168.0.1)。首次登录后到 **Settings → Device → Web Interface** 更改。 |
| SIM PIN、PUK | 向 SIM 卡运营商查询。连续输错三次 PIN 会要求 PUK。看到 SPC 提示也请联系运营商。 |
| QforT9 安装器的 SSH 密码 | 使用你自己为这台设备配置或获得授权的 `root` SSH 凭据。官方用户手册没有公布通用 SSH 密码。只有网页权限时，请先停在这里。 |
| Shadowsocks 密码 | 来自你自己的服务器链接 `ss://`，与热点登录无关。 |

**忘记网页密码时**，优先确认是否有人修改过。需要重置自己设备时，保留电池并开机，取下后盖，按住电池槽旁的 Reset 约 3 秒后松开，等它重启，再看屏幕上的 Wi-Fi 信息。重置可能清除个性化设置，设备也可能已禁用该按键。受管理的设备请先联系管理员。

## 看懂版本号

在 **About** 抄下 Model、Hardware Revision、Software Version、Firmware Version 和 Web App Version。只抄这几项，整页截图可能含 Wi-Fi 密码、手机号、IMEI、IMSI 和 ICCID。

| 显示值 | 含义 |
|---|---|
| `R717F21.FR.100`、`R717F21.FR.823` | T-Mobile 手册不同页面的示例值，不能据此判断当前最新版。 |
| `891`（也写作 `0891`）、`1311`、`2602` | 社区讨论中的 R717 软件版本尾号。有人报告回退后失去蜂窝服务。没有逐版验证 QforT9，也没有确认这些版本之间存在通用降级路径。 |
| `R717F21.FR.2602` / `R717F21.FR.M2602` / `R717F21.FR.A2602` | 同一台设备可能在软件、固件、网页三个字段中分别显示这些值。记录时保留字母和完整前缀。 |
| `v1.0.0` | QforT9 自身的版本。登录热点运行 `/data/qfort9/qfort9 version` 查看。 |

## 降级、恢复或更新

| 你想解决的问题 | 首选操作 |
|---|---|
| 装完 QforT9 后无法上网 | 在热点上执行 `/data/qfort9/qfort9 stop`，重新连接主 Wi-Fi，测试原有 LTE 网络。若恢复，检查节点、名单和日志。 |
| 想退回旧版 QforT9 | 从[版本列表](https://github.com/PVQQ/QforT9/releases)选之前正常的版本，下载该版本的三个附件，按照[离线安装步骤](../README.zh-CN.md#离线安装与回退)校验后运行包内安装脚本。v1.0.0 是首版，没有更早的正式包。 |
| 改错热点设置 | 到 **Settings → Device → Backup and Restore**。用 **Back Up Now** 备份，用 **Choose File → Restore Now** 恢复这台设备的兼容备份。**Restore Factory Defaults** 会清除用户设置，无法指定固件版本。 |
| 系统升级后出现异常 | 先检查 SIM 状态、套餐和 APN。若直连也失败，先排查蜂窝网络，再决定是否需要恢复系统。 |

### 经厂商或运营商确认的固件回退

常见讨论会提到从 `2602` 回到 `1311` 或 `891`。T-Mobile 手册介绍了本地上传和在线更新，未承诺可以回退到上述版本。不要把这些数字当作必须依次刷入的顺序。

1. 先把 **About** 的版本信息与机身标签核对，向[Franklin 支持](https://www.franklinwireless.com/support/)或运营商确认当前硬件和运营商版本能否回退到指定版本。没有确认或没有匹配的官方恢复包时，到此为止。
2. 在电脑上保存设备备份，另行备份 `/data/qfort9/` 下的 `settings.conf`、`proxy.txt` 和 `direct.txt`，并记录 APN。备份中含密码，请妥善保管。
3. 接好稳定电源。若支持人员指定使用网页上传，核对其提供的文件和校验值，在 **Settings → Device → Software Update → Choose File** 选择对应固件，确认后点 **Upload Software**。QforT9 的 `.tar.gz` 不能用作固件。若菜单缺失或校验失败，停止操作并联系支持。
4. 保持供电直到重启完成。重新连接后在 **About** 核对实际版本，先测管理页和 LTE 直连，再检查原有 SSH 访问和 QforT9。只有确认备份与新系统兼容时才恢复设置。

**Check for New Software** 用于获取新版本，可能直接安装更新。T9 也可能在开机检查、关机或长期接电期间自动应用更新。QforT9 的 `update` 只更新应用。

<a id="lte"></a>

## 其他 LTE 机型

| 设备 | 目前的用法 |
|---|---|
| Franklin T9（R717） | QforT9 的目标设备。需已有 root SSH，实机表现取决于固件。 |
| GL.iNet [Mudi / Mudi V2](https://docs.gl-inet.com/router/en/4/user_guide/gl-e750/)（GL-E750 / GL-E750V2）、[Puli](https://docs.gl-inet.com/router/en/4/user_guide/gl-xe300/)（GL-XE300） | 便携 4G 方案。使用 [QLite](https://github.com/PVQQ/QLite) 的 MIPS 包，先检查固件是否具备 nftables 和足够空间。 |
| GL.iNet [Spitz Plus](https://docs.gl-inet.com/router/en/4/user_guide/gl-x2000/)（GL-X2000）、[Puli AX](https://docs.gl-inet.com/router/en/4/user_guide/gl-xe3000/)（GL-XE3000）、[Spitz AX](https://docs.gl-inet.com/router/en/4/user_guide/gl-x3000/)（GL-X3000）、[Mudi 7](https://docs.gl-inet.com/router/en/4/user_guide/gl-e5800/)（GL-E5800） | QLite 已列入 ARM64 机型表。先按[安装手册](https://github.com/PVQQ/QLite/blob/main/docs/install.md#检查兼容性)运行 `--check`。 |
| [Franklin T10](https://missiontelecom.org/wp-content/uploads/2026/04/Franklin-T10-4G-LTE-Mobile-Hotspot-Spec-Sheet.pdf)（RT410）、[Alcatel LINKZONE 2](https://us.alcatelmobile.com/alcatel-linkzone-2/) | 优先评估的两款机型。目前可作为上游热点，未验证在设备上直接运行 QforT9。 |

**别用芯片名判断机型。** T10 和 LINKZONE 2 也使用 MDM9207 系列。v1.0.0 安装脚本会根据 `MDM9207` 判断自己是否在热点本机运行，无法据此确认型号。请勿在候选机型执行 T9 安装命令，也不要混用固件。

**现有热点没有 SSH 时**，保留原厂系统。让一台支持 QLite 的路由器保持路由模式，在 **Internet → Repeater** 选择热点 Wi-Fi，作为 [WISP 上游](https://docs.gl-inet.com/router/en/4/interface_guide/internet_repeater/)。确保两台设备的局域网网段不同。先测直连，再在下游路由器配置 QLite。手机、电脑连接下游路由器的 Wi-Fi 才会经过分流。留意两套系统的默认分流规则不同。

### 如何评估新机型

若已有授权的本地 Shell，可先查看[只读检查脚本](../tools/hotspot-check.sh)。在仓库根目录用以下命令把脚本通过现有 SSH 会话送到设备执行，将 `my-hotspot` 替换为你已配置的 SSH 主机名。

```sh
ssh my-hotspot 'sh -s' < tools/hotspot-check.sh
```

它只报告内核架构类别、`bridge0`、启动目录、存储和内存容量、缺失的命令。不会安装软件、修改规则、读取密码或上传结果。`missing_tools=none` 仅表示所列命令都在。工具可以在普通用户权限下运行，读不到的数值会显示为 `unknown`。

提交兼容性反馈时，请提供型号、硬件修订、运营商、完整软件版本和以上摘要。确认原生支持还需要实测 ARM 程序、TCP/UDP、DNS、IPv6、TPROXY、策略路由、LTE 重连、重启、卸载和失败回滚。不要公开整页 About、配置文件、备份、原始日志或 `ss://` 链接。

## 资料来源

- [T-Mobile T9 用户手册](https://www.t-mobile.com/support/public-files/images/t-mobile/franklin-t9-t-mobile-hotspot/manual/Franklin%20T9%20Mobile%20Hotspot%20User%20Guide.pdf)（印刷页 10–12、28–30、38、42）和 [Franklin 手册入口](https://helpdesk.franklinaccess.com/support/solutions/articles/68000025758-t9-mobile-hotspot-user-manual)。
- 社区实例包括[软件与固件字段](https://www.reddit.com/r/tmobile/comments/v81r8h/)和[回退后失去服务的报告](https://www.reddit.com/r/Calyx/comments/sqs5pp/)，仅供识别版本和了解风险。
- [QLite v0.5.0 机型表](https://github.com/PVQQ/QLite/blob/v0.5.0/README.md)和[安装检测逻辑](https://github.com/PVQQ/QLite/blob/v0.5.0/install.sh)。
