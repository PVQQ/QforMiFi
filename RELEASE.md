# QforMiFi v1.4.1

[English guide](https://github.com/PVQQ/QforMiFi/blob/v1.4.1/README.md) · [中文手册](https://github.com/PVQQ/QforMiFi/blob/v1.4.1/README.zh-CN.md)

## T9 and other hotspots

- The hotspot serves the dashboard, styles and scripts in one response. Losing a separate stylesheet request can no longer leave oversized icons on screen. Icons also have explicit fallback dimensions.
- Sign in with `admin` after a fresh install or `/data/qformifi/qformifi web reset`. Upgrades keep existing passwords. Change yours in **Tools** before sharing Wi-Fi. Short passwords are allowed. Encrypted backups still require a separate 12–128 byte password.
- Interactive installation keeps pasted links visible. Keep the terminal private or use `--stdin`.
- For a trusted private Wi-Fi network, run `/data/qformifi/qformifi web http` and open the printed URL. HTTP transmits credentials and links in clear text. Use `/data/qformifi/qformifi web https` to switch back to the default. Neither command restarts the proxy.

Upgrade from v1.4.0 with `/data/qformifi/qformifi update`. If the firmware cannot verify GitHub download certificates, verify the matching offline archive on a trusted computer, transfer it to the hotspot and extract it. Run `sh install.sh --local --keep` inside the extracted folder. Your node and rules are kept.

## T9 等六款热点

- 热点一次返回整个管理页，样式和脚本不再单独请求。所有图标都有尺寸限制，避免样式加载失败时占满屏幕。
- 新安装或执行 `/data/qformifi/qformifi web reset` 后用 `admin` 登录。升级保留原密码。共享 Wi-Fi 前建议在「工具」里修改，允许短密码。加密备份仍需独立的 12 至 128 字节密码。
- 安装向导和普通交互安装均显示粘贴的节点链接。请勿录屏或分享终端内容，需要保密时可用 `--stdin`。
- 可信主 Wi-Fi 下可执行 `/data/qformifi/qformifi web http`，打开输出的网址。HTTP 会明文传输管理密码和节点链接。执行 `/data/qformifi/qformifi web https` 可切回默认加密模式。切换不重启代理。

从 v1.4.0 升级可运行 `/data/qformifi/qformifi update`。若固件无法验证 GitHub 下载证书，请在可信电脑上校验对应协议的离线包，传到热点并解压，在解压目录运行 `sh install.sh --local --keep`，保留节点和规则。
