QforMiFi   https://github.com/PVQQ/QforMiFi
English   https://github.com/PVQQ/QforMiFi/blob/main/README.md
中文      https://github.com/PVQQ/QforMiFi/blob/main/README.zh-CN.md

All six models use /data/qformifi. Run python3 manage.py on your computer.
六款机型均使用 /data/qformifi。在电脑上运行发行包中的 python3 manage.py 可打开管理页。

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
