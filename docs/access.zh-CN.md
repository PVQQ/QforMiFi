# 从连上热点到更换运营商

[English](access.md) · [安装 QforMiFi](../README.zh-CN.md#安装) · [版本与恢复](hotspots.zh-CN.md#分清各类版本号)

[T9](#t9) · [T10](#t10) · [A10](#a10) · [LINKZONE 2](#linkzone2) · [TMOHS1](#tmohs1) · [Turbo Hotspot 2](#turbo2)

**QforMiFi 管理密码**与原厂管理页相互独立。v1.4.1 新安装默认为 `admin`，升级保留原密码。以下原厂密码只适用于设备自带的界面。要登录新管理页或重置密码，请看[手机管理](../README.zh-CN.md#手机管理)。

**先看提示出现在哪里。** 连接本机的主 Wi-Fi 后，在浏览器地址栏输入管理页地址。下文的初始登录方式仅适用于本人管理且仍用出厂设置的设备。改过密码请用当前密码。学校、图书馆或公司配发的热点请先找管理员。

| 你要做什么 | 需要什么 |
|---|---|
| 连接热点 | 主 Wi-Fi 的名称和密钥。访客网络可能打不开管理页。 |
| 查看版本、修改 Wi-Fi 或 APN | 网页管理员密码。首次登录后请更换，妥善保存。 |
| 换其他运营商的 SIM | 查[运营商锁](#carrier)和新网络兼容性。使用原运营商且 LTE 已正常时可跳过。 |
| 解除 SIM PIN 或 PUK 提示 | 联系**发卡方**，见 [T-Mobile](https://www.t-mobile.com/support/devices/device-troubleshooting/puk-and-sim-error-troubleshooting) 或 [AT&T](https://www.att.com/support/article/wireless/KM1011771/)。请勿试填网络解锁码。 |
| 预检或安装 QforMiFi | 六款都要有[已授权的 root Shell](#shell)。网页改密、解锁换卡和恢复出厂均不会授予 root。 |

**只查版本时，先别点检查更新。** 部分固件会直接开始安装更新，请保持供电。QforMiFi 的 `update` 只更新应用。

**重置前请备份。** 恢复出厂会清除自定义设置，可能改变管理地址、Wi-Fi、APN 和启动配置。仅为查看版本或换卡无需重置。下列重置步骤均在电池装好、设备开机时进行。重置后重新连接出厂 Wi-Fi。重置键若已禁用，请联系设备管理员。

<a id="imei"></a>
## 在哪里查看 IMEI

**Franklin T9** 可在「工具 → IMEI 与固件版本」点「读取本机信息」。热点只在点击时查询原厂 About 页面，首次仅返回 IMEI 末四位和能识别的 R717 软件、固件及网页版本。通过 HTTPS 登录后，点「显示」可查看完整号码，20 秒后自动清除。收起面板或切走页面也会清除。号码不写入日志、备份或浏览器存储。QforMiFi 不修改 IMEI。

此功能仅用模拟响应测试过。若固件要求另行登录或返回格式不同，请打开原厂管理页按下表查看。QforMiFi 不索取原厂密码。其他机型请展开「工具 → 在哪里查看 IMEI」。请勿公开含完整号码的截图。

| 机型与参考资料 | 原厂菜单或标签位置 |
|---|---|
| [Franklin T9](https://www.t-mobile.com/support/public-files/images/t-mobile/franklin-t9-t-mobile-hotspot/manual/Franklin%20T9%20Mobile%20Hotspot%20User%20Guide.pdf#page=41) | About → Account → IMEI |
| [Franklin T10](https://www.dover.nh.gov/Assets/government/city-operations/library/borrow/library-of-things/franklin-t10-manual.pdf#page=42) | About → Account → IMEI |
| [Franklin A10](https://www.att.com/device-support/article/149068/franklin/franklin-a10/) | About → IMEI |
| [Alcatel LINKZONE 2](https://www.thepattersonfoundation.org/images/Product-Information_Combined.pdf#page=2) | 关机后取下电池，查看电池仓内白色标签。 |
| [TMOHS1](https://files.customersaas.com/files/78HCTTtj25qqkQCHar1HLJO1.pdf#page=10) | Information → Device Information → IMEI |
| [Turbo Hotspot 2](https://www.att.com/device-support/article/148908/att/turbo-hotspot-2/) | System → Device Information → IMEI |

<a id="t9"></a>

## Franklin T9 · R717 · T-Mobile

- **连接和登录**　短按电源键唤醒，再逐页查看 **Wi-Fi Name** 和 **Password**。访问 `http://mobile.hotspot` 或 `http://192.168.0.1`，网页初始密码为小写 `admin`。在 **Settings → Device → Web Interface** 改密。
- **换卡**　先[向 T-Mobile 申请](#tm)，再查看 [Carrier Unlock](#franklin)。[T9 手册第 25 页](https://www.t-mobile.com/support/public-files/images/t-mobile/franklin-t9-t-mobile-hotspot/manual/Franklin%20T9%20Mobile%20Hotspot%20User%20Guide.pdf#page=28)有实际界面。
- **版本与恢复**　先在 **About** 记录各项版本。**Settings → Device → Software Update** 可检查更新。先看 [R717 版本时间线与回退风险](hotspots.zh-CN.md#r717)。忘记网页密码时取下后盖，按住电池旁的 **Reset** 3 秒后松开。[厂商手册](https://helpdesk.franklinaccess.com/support/solutions/articles/68000025758-t9-mobile-hotspot-user-manual)
- **安装选项**　`MIFI_MODEL=t9`，安装器默认 SSH 目标为 `192.168.0.1`。

<a id="t10"></a>

## Franklin T10 · RT410 · T-Mobile

- **连接和登录**　短按电源键查看主 Wi-Fi 名称和密码。访问 `http://mobile.hotspot`，网页初始密码为小写 `admin`。首次登录按提示改密，之后在 **Settings → Device → Web Interface** 修改。
- **换卡**　[向 T-Mobile 申请](#tm)，参照 [T10 手册第 25 页](https://files.customersaas.com/files/EG-jm9xRxoJ7cJTkQBDbc-vt.pdf#page=29)查看 [Carrier Unlock](#franklin)。
- **版本与恢复**　到 **About** 查看版本，在 **Settings → Device → Software Update** 检查更新。[手册第 29 页](https://files.customersaas.com/files/EG-jm9xRxoJ7cJTkQBDbc-vt.pdf#page=33)标明手动上传软件不向公众开放。忘记网页密码时取下后盖，按住 **Reset** 3 秒后松开。[厂商常见问题](https://helpdesk.franklinaccess.com/support/solutions/articles/68000028941-t10-mobile-hotspot-faq)
- **安装选项**　`MIFI_MODEL=t10`，默认 SSH 目标为 `192.168.0.1`。同为 RT410 的 AT&T 版请选 [A10](#a10)。

<a id="a10"></a>

## Franklin A10 · RT410 · AT&T

- **连接和登录**　短按电源键查看[主 Wi-Fi 名称和密码](https://www.att.com/device-support/article/149062/franklin/franklin-a10/)。访问 `http://mobile.hotspot`，网页初始密码为小写 `admin`。首次登录后在 **Settings → Device → Web Interface** 管理密码。
- **换卡**　[向 AT&T 申请](#att)，收到本机的解锁码后再按 [RT410 手册第 25 页](https://www.att.com/idpassets/images/support/device-support/RT410-Mobile-Hotspot-User-Guide.pdf#page=29)查看 [Carrier Unlock](#franklin)。
- **版本与恢复**　在 [Settings → Device → Software Update](https://www.att.com/idpassets/images/support/device-support/RT410-Mobile-Hotspot-User-Guide.pdf#page=33) 查看版本和检查更新。该手册也标明手动上传不向公众开放。忘记网页密码时取下后盖，按住 [RESET](https://www.att.com/device-support/article/149075/franklin/franklin-a10/) 直到屏幕提示恢复出厂并重启。
- **安装选项**　`MIFI_MODEL=a10`，默认 SSH 目标为 `mobile.hotspot`。请按原运营商区分 A10 和 T10，勿混用固件。

<a id="linkzone2"></a>

## Alcatel LINKZONE 2 · MW43TM · T-Mobile

- **连接和登录**　后盖内侧标签分别列出 Wi-Fi 密钥和管理员密码。连接主 Wi-Fi，打开 `http://mobile.hotspot` 或 `http://192.168.0.1`，使用标签的管理员密码。到 **Settings → Device Settings → Account Management** 改密。[登录图解](https://files.customersaas.com/files/FYTmgrAqHS4X8JEZ8rqo3IqE.pdf#page=7)
- **换卡**　[向 T-Mobile 申请](#tm)时注明 **MW43TM**。快速指南未列出 Franklin 式的输入页，按客服给这款设备的指引操作。
- **版本与恢复**　[Information → Device Information](https://files.customersaas.com/files/FYTmgrAqHS4X8JEZ8rqo3IqE.pdf#page=9) 显示版本，在 **Settings → Device Settings → Software Updates** 检查更新。按住后盖内的 [Reset](https://files.customersaas.com/files/FYTmgrAqHS4X8JEZ8rqo3IqE.pdf#page=3) 3 秒，蓝灯会闪两次。
- **安装选项**　`MIFI_MODEL=linkzone2`，默认 SSH 目标为 `192.168.0.1`。请核对型号，初代 LINKZONE 不在本表中。

<a id="tmohs1"></a>

## T-Mobile Hotspot · TMOHS1 · T-Mobile

- **连接和登录**　关机取下电池，查看本机标签上的 Wi-Fi 密钥。装回电池开机，连接对应的 **T-Mobile Hotspot** 网络。访问 `http://192.168.0.1`。按[用户手册第 8 页](https://files.customersaas.com/files/78HCTTtj25qqkQCHar1HLJO1.pdf#page=8)，网页首次登录用 `Admin`（大写 A）紧接本机标签上 IMEI 的末四位。按提示设置新密码后再登录。
- **换卡**　[向 T-Mobile 申请](#tm)时提供具体型号 **TMOHS1**。手册没有列出 Franklin 式的输入页。更换 SIM 后如需设置 APN，请按新运营商提供的参数在 **Settings → Network Settings** 核对。
- **版本与恢复**　[Information → Device Information → Software Version](https://files.customersaas.com/files/78HCTTtj25qqkQCHar1HLJO1.pdf#page=10) 显示版本。手册未列出手动更新步骤，可咨询 T-Mobile。到 **Settings → Device Settings** 改密。忘记密码时按住[底部重置孔](https://files.customersaas.com/files/78HCTTtj25qqkQCHar1HLJO1.pdf#page=14) 6 秒。
- **安装选项**　`MIFI_MODEL=tmohs1`，默认 SSH 目标为 `192.168.0.1`。仅凭 Wi-Fi 名称无法确认型号。

<a id="turbo2"></a>

## Turbo Hotspot 2 · CT2MHS01 · AT&T

- **连接和登录**　[主屏幕](https://www.att.com/device-support/article/148902/att/turbo-hotspot-2/)显示 Wi-Fi 名称和密码。连接后访问 `http://hotspot.webui` 或 `http://192.168.1.1`。按 [AT&T 登录指南](https://www.att.com/device-support/article/148912/att/turbo-hotspot-2/)，网页初始密码是本机 **Device Details** 或电池下标签上 IMEI 的末八位。登录后在 [System → Administrator](https://www.att.com/idpassets/images/support/device-support/Press-User-manual.pdf) 改密。
- **换卡**　[向 AT&T 申请](#att)时核对 **CT2MHS01**。获批后按照通知操作。未核实此型号有与 A10 相同的输入页。
- **版本与恢复**　在 [System → Software Update](https://www.att.com/device-support/article/148920/att/turbo-hotspot-2/) 查看版本，点 **Check for Updates** 检查更新。登录页的 **Forget password** 显示重置说明。按住[底部重置孔](https://www.att.com/device-support/article/148919/att/turbo-hotspot-2/) 6 秒可恢复出厂。
- **安装选项**　`MIFI_MODEL=turbo2`，默认 SSH 目标为 `hotspot.webui`。如主机名无法解析，先确认网关再设置 `MIFI_HOST`。

<a id="carrier"></a>

## 换运营商时如何申请解锁

<a id="tm"></a>

### 向 T-Mobile 申请

1. 登录 [T-Mobile 账户](https://my.t-mobile.com/account/account-overview)，选择 **Accounts → 热点对应线路 → Check device unlock status**。在 T-Life 中可从 **Manage → 对应线路 → Device lock status** 查看。
2. 核对[资格要求](https://www.t-mobile.com/responsibility/consumer-info/policies/sim-unlock-policy)。[官方说明的 Other devices](https://www.t-mobile.com/support/devices/unlock-your-mobile-wireless-device) 将热点列为需要申请解锁码的设备。向 [T-Mobile 客服](https://www.t-mobile.com/contact-us)申请本机解锁码和对应机型步骤。二手设备如不在你的账户中，先联系原机主或客服确认办理方式。

<a id="att"></a>

### 向 AT&T 申请

1. 到 [AT&T Device Unlock](https://www.att.com/deviceunlock/) 按本机情况提交申请。如果收到确认邮件，请在邮件规定的时限内确认。
2. 保存申请编号，用编号和本机 IMEI 在[官方进度页](https://www.att.com/deviceunlock/status)查询。申请编号仅用于查询。获批后按通知操作。

<a id="franklin"></a>

### Franklin T9、T10、A10 获批后

1. 在网页打开 **Settings → Mobile Network → SIM**。查看下半页 **Carrier Unlock Status**。已显示 **Unlocked** 就不用再输入。上半页的 **SIM PIN Lock** 是另一项设置。
2. 仅在仍显示 **Locked** 且已取得原运营商为本机提供的解锁码时，在 **Desired Action** 选 **Carrier Unlock**，将该码填入 **Enter Unlock Code** 并点 **Unlock**。确认状态变为 **Unlocked**。若界面缺失、代码被拒或提示剩余次数，停止尝试并联系原运营商。
3. 换卡后先测 LTE 直连。无服务时先确认套餐和频段兼容，再对照新运营商的 APN 检查 **Settings → Mobile Network → APN**。恢复出厂不能解除网络锁。

<a id="shell"></a>

## 有网页密码，能安装吗？

六款机型都需要设备所有者或管理员已授权的系统权限。上面引用的用户手册介绍网页管理，未提供可用于本项目的通用 root 登录凭据。QforMiFi 不开启 SSH，也不设置系统密码。

- 已有 Shell 时，在热点上执行 `id -u`。返回 `0` 表示当前会话为 root，可按[安装指南](../README.zh-CN.md#安装)进行预检。本机 root Shell 可使用 `--local`。
- SSH 显示 `Connection refused` 时先核对主 Wi-Fi、网关和 SSH 服务。显示 `Permission denied` 时请核对授权账号或密钥。别把网页密码当 SSH 密码反复尝试。
- 只有网页权限时，可保留原厂系统，使用[下游路由器分流](hotspots.zh-CN.md#lte)。排错时请隐藏 IMEI、ICCID、IMSI、标签照片、密码和节点链接。
