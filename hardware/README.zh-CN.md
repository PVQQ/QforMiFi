# QforMiFi 真机兼容性记录

[English](README.md) · [安装手册](../README.zh-CN.md) · [查看设备版本](../docs/hotspots.zh-CN.md) · [数据文件](devices.json)

**v1.4.1 初始数据库有 0 条真机记录。** 六款机型的模拟测试覆盖 Shadowsocks（`ss`）、精简版 Xray 的 VLESS + REALITY + Vision（`xray`）和 IPv6 自动模式。每份实测报告对应一个机型、固件、应用版本和客户端。统计包含安装失败的记录，不能据此推算成功率或确认其他固件兼容。

**手机验证**　先核对证书，用手机连主 Wi-Fi 登录。在停止代理、LTE 断开和热点重启后三种情况下分别尝试重新打开管理页。手动启动模式请先运行 `web on`。检查不可用的读数是否明确标注。不要提交地址、设备列表、密码、指纹或备份。下方记录工具只统计其列出的项目。

**固件读数**　电池信息取自 `/sys/class/power_supply`。管理页从蜂窝默认接口的 `device` 目录读取 `signal_dbm`、`operator_name`、`network_type`。若固件通过其他接口提供读数，可由受信任的本机适配程序在 `/run/qformifi/radio` 写入这三个同名字段，每行一个 `键=值`，仅 root 可写。文件取前 512 字节，缺少读数时应删除对应字段。不要写入 IMEI、IMSI 或 SIM 信息。

在电脑上的项目根目录或解压后的发行包目录运行以下命令。需要 Python 3.8 或更高版本，无须第三方模块。工具不会上传数据。

```sh
python3 tools/hardware.py summary --lang zh
python3 tools/hardware.py summary --lang zh --model t9 --firmware R717F21.FR.M2602
```

| 机型参数 | 机身标签和原运营商 |
|---|---|
| `t9` | Franklin T9 · R717 · T-Mobile |
| `t10` | Franklin T10 · RT410 · T-Mobile |
| `a10` | Franklin A10 · RT410 · AT&T |
| `linkzone2` | Alcatel LINKZONE 2 · MW43TM · T-Mobile |
| `tmohs1` | T-Mobile Hotspot · TMOHS1 · T-Mobile |
| `turbo2` | Turbo Hotspot 2 · CT2MHS01 · AT&T |

## 记录一次真机测试

1. 核对机身标签和原运营商。从版本页抄录完整的公开固件版本号。如果页面只列出软件版本，填入 `--firmware`。有单独的软件版本和硬件修订号时，可加 `--software` 和 `--revision`，保留前导零。`--version` 填本次测试的应用版本标签。
2. 如需记录资源用量，把 `my-hotspot` 换成自己获授权的 SSH 目标，在实测期间从电脑运行以下命令。

```sh
ssh my-hotspot 'sh -s' < tools/hotspot-check.sh > layout.txt
```

只读脚本无须 root。导入时只取内存总量、当前可用内存、`/data` 和 `/run` 剩余空间以及所选客户端的常驻内存峰值，单位均为 KiB。峰值来自 Linux 的 `VmHWM`，从当前进程启动时开始统计。请在负载测试后、重启前采集。其他进程的内存和存放解压后程序的空间另计。读不到 PID 文件或内核字段时保留未知。只有另行测得客户端峰值时才用 `--peak-kib` 手动填写。

3. 只记录真机上实际观察到的结果。设备检查或安装预检不能单独判定安装成功。`install` 必填一次，未测项目省略，两个客户端分开记录。

| 检查项 | 通过条件 |
|---|---|
| `install` | 安装完成且服务启动成功。安装失败时仅填 `--fail install`。 |
| `tcp`、`udp`、`dns` | 在连接热点 Wi-Fi 的终端上逐项验证，确认直连与代理路径符合预期。 |
| `ipv6` | 启用自动模式且有可用 IPv6 时，验证 IPv6 分流。只有 IPv4 时省略。 |
| `lte` | LTE 断开并恢复后，无须手动重启 QforMiFi，终端仍能通过之前的检查。 |
| `boot`、`rollback`、`uninstall` | 按实际操作分别确认重启后自动启动、应用更新失败后恢复、卸载后恢复正常联网。 |

可选的 `--download-mbps` 记录代理 TCP 下载速率。在没有其他负载时，用 Wi-Fi 终端连续测三次，每次 30 秒，取中位数，单位为十进制 Mbps。先确认流量费用。蜂窝网络状况和服务器速度都会影响结果。

4. 以下模板假定安装和 TCP 测试通过。请按实测修改机型、客户端、版本和结果。未采集资源信息时删去 `--layout layout.txt`，失败的检查项放在 `--fail` 后面。

```sh
printf '请输入公开的固件版本号 '
read -r firmware
python3 tools/hardware.py record --physical --model t9 --firmware "$firmware" \
  --version v1.4.1 --engine ss --layout layout.txt --pass install tcp > report.json &&
python3 tools/hardware.py check report.json
```

**分享前请逐项检查 JSON。** 工具只接收预定义字段，会丢弃资源报告中无法识别的行，但无法识别误填在版本字段里的所有隐私信息。请勿填写设备唯一标识、凭据、地址或服务器链接。原始报告、日志和截图请保留在本地。如自愿贡献，只分享检查过的 JSON。

## 维护本地记录库

```sh
python3 tools/hardware.py add report.json
python3 tools/hardware.py check
python3 tools/hardware.py summary --lang zh
```

`add` 先校验再替换本地 [devices.json](devices.json)，拒绝重复记录。格式版本 1 使用 `profiles` 保存机型目录，`reports` 保存真机记录。未知测量值为 JSON 的 `null`。`tests` 只保留实际检查过的项目，取值为 `pass` 或 `fail`。`physical: true` 表示提交者声明做过真机测试，合并前仍需审阅。升级前请在解压目录之外备份本地记录。
