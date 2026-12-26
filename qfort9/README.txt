QforMiFi   https://github.com/PVQQ/QforMiFi
English   https://github.com/PVQQ/QforMiFi/blob/main/README.md
中文      https://github.com/PVQQ/QforMiFi/blob/main/README.zh-CN.md

/data/qfort9/qformifi status | version | check | restart | stop | start | log
/data/qfort9/qformifi update | uninstall | purge

Fresh installs use IPV6='auto'. Upgrades keep your settings. To opt in,
set IPV6='auto' in settings.conf, then run check, restart and status.
IPv6 auto -> block keeps IPv4 active. IPv6 auto -> proxy uses your lists.
Use block or proxy to disable the periodic IPv6 connectivity tests.

新装默认 IPV6='auto'，升级保留原设置。要开启自动检测，请在 settings.conf
中改为 IPV6='auto'，再依次运行 check、restart 和 status。
IPv6 auto -> block 时继续使用 IPv4。IPv6 auto -> proxy 时按名单分流。
选用 block 或 proxy 可关闭定期探测。

Edit settings.conf, direct.txt or proxy.txt, then run check and restart.
配置和分流列表修改后请运行 check 和 restart。uninstall 保留配置，purge 确认后删除整个安装目录。
