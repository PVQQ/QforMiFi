QforMiFi   https://github.com/PVQQ/QforMiFi
English   https://github.com/PVQQ/QforMiFi/blob/main/README.md
中文      https://github.com/PVQQ/QforMiFi/blob/main/README.zh-CN.md

Join the main Wi-Fi. Open the HTTPS URL shown by the installer.
New installs and web reset use admin. Upgrades keep your password.
Change it in Tools before sharing Wi-Fi.
Compare the certificate fingerprint before signing in. Stop keeps Web online.
手机连主 Wi-Fi，打开安装器显示的 HTTPS 地址。核对证书指纹后用管理密码登录。
新安装和 web reset 的默认密码是 admin。升级保留原密码。共享 Wi-Fi 前请在工具中修改。
停止分流后仍可管理。电脑备用方式为发行包内的 python3 manage.py。

Use web http only on trusted Wi-Fi. It sends credentials in clear text.
仅在可信 Wi-Fi 下使用明文 HTTP。用 web https 切回默认加密连接。
/data/qformifi/qformifi web http | web https
/data/qformifi/qformifi web status | web reset | web off | web on
/data/qformifi/qformifi status | version | check | restart | stop | start | log
/data/qformifi/qformifi update | uninstall | purge

Install or switch clients by pasting an ss:// or vless:// link into the
installer. VLESS needs raw TCP, REALITY and Vision. Check first with
MIFI_ENGINE=xray sh install.sh --check or use MIFI_ENGINE=ss.
Only the selected client is stored here. Keep links and settings private.

在安装器里粘贴 ss:// 或 vless:// 链接可安装或切换客户端。
VLESS 仅支持原生 TCP、REALITY 和 Vision。按上方命令先预检。
本目录只保留所选客户端。请勿公开节点链接和设置文件。

Fresh installs use IPV6='auto'. Upgrades keep your settings. To opt in,
set IPV6='auto' in settings.conf, then run check, restart and status.
IPv6 auto -> block keeps IPv4 active. IPv6 auto -> proxy uses your lists.
Auto checks Cloudflare DNS directly and via the selected server.
Use block or proxy to disable the periodic IPv6 connectivity tests.

新装默认 IPV6='auto'，升级保留原设置。要开启自动检测，请在 settings.conf
中改为 IPV6='auto'，再依次运行 check、restart 和 status。
IPv6 auto -> block 时继续使用 IPv4。IPv6 auto -> proxy 时按名单分流。
自动模式直连和经节点探测 Cloudflare DNS。选用 block 或 proxy 可关闭定期探测。

Edit settings.conf, direct.txt or proxy.txt, then run check and restart.
配置和分流列表修改后请运行 check 和 restart。uninstall 保留配置，purge 确认后删除整个安装目录。
