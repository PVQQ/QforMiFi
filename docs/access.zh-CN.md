# 热点登录与恢复

[English](access.md) · [安装 QforMiFi](../README.zh-CN.md) · [热点指南](hotspots.zh-CN.md)

先核对**机身型号和原运营商**。T-Mobile 版 Franklin T10 和 AT&T 版 Franklin A10 的型号都写作 RT410。学校或机构管理的设备，请先联系管理员再修改设置或重置。

## 连接主 Wi-Fi 并登录管理页

用手机或电脑连接主 Wi-Fi，避开访客网络。连接后，在浏览器地址栏输入下表中的本地地址。改过网页密码就用当前密码，首次登录后请更换出厂密码。

| 机型与官方支持 | Wi-Fi 名称和密码 | 管理页地址与首次登录 |
|---|---|---|
| T-Mobile [Franklin T9（R717）](https://helpdesk.franklinaccess.com/support/solutions/articles/68000025758-t9-mobile-hotspot-user-manual) | 点亮屏幕，短按电源键逐页查看 **Wi-Fi Name** 和 **Password**。 | `http://mobile.hotspot` · 小写 `admin` |
| T-Mobile [Franklin T10（RT410）](https://helpdesk.franklinaccess.com/support/solutions/articles/68000028941-t10-mobile-hotspot-faq) | 短按电源键依次查看网络名称和密码。 | `http://mobile.hotspot` · 小写 `admin` |
| T-Mobile [Alcatel LINKZONE 2（MW43TM）](https://www.t-mobile.com/support/tutorials/device/alcatel/linkzone-2/topic/connections-amp-network/change-wireless-password/2) | 查看后盖内侧标签上的 Wi-Fi 信息。 | `http://mobile.hotspot` · 使用同一标签上的**管理员密码**。 |
| [T-Mobile Hotspot（TMOHS1）](https://www.t-mobile.com/support/tutorials/device/t-mobile/hotspot/topic/update-amp-backup/how-to-perform-a-factory-reset/3) | 关机后查看电池下方标签上的 Wi-Fi 密钥。装回电池并开机，选择本机的 **T-Mobile Hotspot** 网络。 | `http://192.168.0.1` · 对照本机标签，按[手册第 8 页](https://files.customersaas.com/files/78HCTTtj25qqkQCHar1HLJO1.pdf#page=8)的首次登录说明操作。 |
| AT&T [Franklin A10（RT410）](https://www.att.com/device-support/article/149062/franklin/franklin-a10/) | 短按电源键逐页查看名称和密码。 | `http://mobile.hotspot` · 小写 `admin` |
| [AT&T Turbo Hotspot 2（CT2MHS01）](https://www.att.com/device-support/article/148902/at%26t/turbo-hotspot-2/) | 开机后查看主屏幕。 | `http://hotspot.webui` · 对照 **Device Details** 或电池下方的标签，按 [AT&T 登录指南](https://www.att.com/device-support/article/148912/att/turbo-hotspot-2/)操作。 |

**网页管理权限仅供配置热点。** 安装 QforMiFi 还需要已有授权的 root Shell。网页密码不能赋予 SSH 权限。请勿公开标签照片、设备标识、密码或节点链接。

## 查看版本、更新或找回网页访问权限

**恢复出厂设置会清除自定义配置。** 能登录时先备份。重置时保持开机，电池留在机内。等设备重启后，使用出厂 Wi-Fi 信息重新连接。若重置键已禁用，请联系管理员或运营商。

| 机型与手册 | 版本与更新 | 忘记网页密码时恢复出厂设置 |
|---|---|---|
| [T9](https://www.t-mobile.com/support/public-files/images/t-mobile/franklin-t9-t-mobile-hotspot/manual/Franklin%20T9%20Mobile%20Hotspot%20User%20Guide.pdf) 和 [T10](https://files.customersaas.com/files/EG-jm9xRxoJ7cJTkQBDbc-vt.pdf) | 在 **About** 查看版本，到 **Settings → Device → Software Update** 检查更新。 | 取下后盖，按住电池旁的 **Reset** 3 秒后松开。 |
| [LINKZONE 2](https://files.customersaas.com/files/FYTmgrAqHS4X8JEZ8rqo3IqE.pdf) | 在 **Information → Device Information** 查看版本，到 **Settings → Device Settings → Software Updates** 检查更新。 | 按住后盖内侧的 **Reset** 小孔 3 秒，指示灯会闪两次蓝光。 |
| [TMOHS1](https://files.customersaas.com/files/78HCTTtj25qqkQCHar1HLJO1.pdf) | 查看 **Information → Device Information → Software Version**。手册未列出手动更新步骤，请向 [T-Mobile](https://www.t-mobile.com/contact-us) 查询。 | 用回形针按住机身底部重置孔内的按键 6 秒。 |
| [A10](https://www.att.com/idpassets/images/support/device-support/RT410-Mobile-Hotspot-User-Guide.pdf) | 到 **Settings → Device → Software Update** 查看版本和检查更新。 | 取下后盖，按住 [RESET](https://www.att.com/device-support/article/149075/franklin/franklin-a10/)，直到屏幕显示重启提示。 |
| [Turbo Hotspot 2](https://www.att.com/device-support/article/148920/att/turbo-hotspot-2/) | 到 **System → Software Update** 查看版本，点 **Check for Updates**。 | 用回形针按住[机身底部重置孔](https://www.att.com/device-support/article/148919/att/turbo-hotspot-2/)内的按键 6 秒。 |

检查更新可能直接触发安装，请保持供电。恢复出厂设置只能还原配置，无法指定旧版固件。QforMiFi 的 `update` 只更新应用。

## SIM 卡与运营商锁

- **提示 SIM PIN 或 PUK** 时请停止尝试，向发卡运营商查询，例如 [T-Mobile](https://www.t-mobile.com/support/devices/device-troubleshooting/puk-and-sim-error-troubleshooting) 或 [AT&T](https://www.att.com/support/article/wireless/KM1011771/)。
- **想换运营商** 时先向原运营商确认解锁资格。前四款 T-Mobile 设备参见 [T-Mobile 解锁政策](https://www.t-mobile.com/responsibility/consumer-info/policies/sim-unlock-policy)。A10 和 Turbo Hotspot 2 可通过 [AT&T Device Unlock](https://www.att.com/deviceunlock/) 查询和申请。若页面没有对应机型，请联系客服。恢复出厂设置不能解除运营商锁。
