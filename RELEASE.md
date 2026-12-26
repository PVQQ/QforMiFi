## QforMiFi v1.3.0

Use the **QforMiFi.tar.gz** release asset for the manager and both clients. Verify it against SHA256SUMS, then extract it on a Mac or Linux computer. The source archive lacks the built Xray client.

- Run `sh install.sh --wizard` for model detection, startup options and a memory and storage estimate. The link selects Shadowsocks or VLESS + REALITY + Vision over raw TCP.
- Run `python3 manage.py --model t10` from the extracted package, substituting your model. Open the private URL on the same computer to check status, switch servers, edit routing lists, control the service or update. Requires Python 3.9+ and OpenSSH. The hotspot runs no additional Web server.
- Use `python3 tools/hardware.py summary` to check the local hardware records. No telemetry is sent.
- **Clean installation required.** All profiles use `/data/qformifi/qformifi`. There is no automatic migration from earlier releases. Remove any previous installation first.

Franklin T9, T10, A10, Alcatel LINKZONE 2, TMOHS1 and AT&T Turbo Hotspot 2 have simulated coverage for both engines and automatic IPv6. Physical devices and firmware remain unverified. Installation requires authorized root access. [English guide](https://github.com/PVQQ/QforMiFi/blob/v1.3.0/README.md)

## 中文说明

请下载发行附件 **QforMiFi.tar.gz**，用 SHA256SUMS 校验后在 Mac 或 Linux 电脑上解压。完整包内含管理页和两个客户端，源码包缺少已构建的 Xray。

- 运行 `MIFI_LANG=zh sh install.sh --wizard` 识别机型、选择启动方式、查看内存和存储建议。向导根据链接选择 Shadowsocks 或基于原生 TCP 的 VLESS + REALITY + Vision。
- 在解压目录运行 `python3 manage.py --model t10`，将 t10 换成实际机型。在本机打开私密链接，即可查看状态、切换节点、编辑分流、启停和在线更新。电脑需有 Python 3.9+ 和 OpenSSH，热点无需常驻 Web 服务。
- 运行 `python3 tools/hardware.py summary --lang zh` 查看本地真机记录，不自动上报数据。
- **请全新安装。** 六款机型统一使用 `/data/qformifi/qformifi`，不自动迁移旧版。若已装过早期版本，请先卸载。

Franklin T9、T10、A10、Alcatel LINKZONE 2、TMOHS1 和 AT&T Turbo Hotspot 2 均有双引擎及自动 IPv6 模拟测试覆盖，具体真机与固件仍待验证。安装需要已授权的 root 权限。[中文手册](https://github.com/PVQQ/QforMiFi/blob/v1.3.0/README.zh-CN.md)
