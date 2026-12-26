# QforMiFi v1.4.0

[English guide](https://github.com/PVQQ/QforMiFi/blob/v1.4.0/README.md) · [中文手册](https://github.com/PVQQ/QforMiFi/blob/v1.4.0/README.zh-CN.md)

## Manage your hotspot from a phone

After installation, join the main Wi-Fi and open the HTTPS address printed by the installer. Verify the self-signed certificate fingerprint before entering the separate Web password. The dashboard runs on the hotspot and stays available when LTE or proxy routing is down. A computer with SSH remains an option.

- Save up to 12 servers, check TCP latency and opt into automatic failover within the same protocol. Switching within the installed engine needs no software download.
- Edit routing with six domain presets, check IPv6 fallback reasons and export a filtered diagnostic log. Traffic estimates, recent clients, cellular information and battery readings depend on firmware.
- Back up servers and rules to an encrypted file. Restore keeps the previous running or stopped state. Reconnect after an update to check the result.
- Choose the full archive for offline setup or the smaller `-ss` or `-xray` archive for one protocol. Check the file against `SHA256SUMS`. GitHub’s source archives omit compiled components.

**Upgrade from v1.3.0** · Run `/data/qformifi/qformifi update` in an authorized shell on the hotspot. Save the address, fingerprint and new password privately. If the password was missed, run `/data/qformifi/qformifi web reset`. Use `web off` to disable the dashboard.

T9, T10, A10, LINKZONE 2, TMOHS1 and Turbo Hotspot 2 have simulated coverage for Shadowsocks and VLESS + REALITY + Vision. Physical firmware validation is still pending. Initial installation requires authorized root access.

## 手机连 Wi-Fi 即可管理

安装完成后，手机连接热点主 Wi-Fi，打开安装器显示的 HTTPS 地址。先核对自签名证书指纹，再输入独立的管理密码。管理页直接运行在热点上，LTE 断线或停止代理后仍可访问。电脑端 SSH 管理方式继续保留。

- 最多保存 12 个节点，可测 TCP 延迟，按需开启同协议自动故障切换。切换同协议节点无需下载程序。
- 支持六组域名预设、IPv6 回退原因和脱敏日志导出。流量估算、近期设备、蜂窝网络和电池信息取决于固件。
- 节点和规则可加密备份，恢复时保留原有启停状态。更新期间手机断线，重连后可检查结果。
- 离线安装可选完整包，或按协议选择更小的 `-ss`、`-xray` 包。请用 `SHA256SUMS` 校验。GitHub 自动生成的源码包缺少编译好的组件。

**从 v1.3.0 升级**　请在热点的授权终端运行 `/data/qformifi/qformifi update`，妥善保存管理地址、证书指纹和新密码。若未记下密码，运行 `/data/qformifi/qformifi web reset`。使用 `web off` 可单独关闭管理页。

T9、T10、A10、LINKZONE 2、TMOHS1 和 Turbo Hotspot 2 均覆盖 Shadowsocks 与 VLESS + REALITY + Vision 模拟测试。六款机型仍待真机验证。首次安装需要已授权的 root 权限。
