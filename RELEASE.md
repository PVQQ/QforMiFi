# QforMiFi v1.4.2

[English guide](https://github.com/PVQQ/QforMiFi/blob/v1.4.2/README.md#manage-from-your-phone) · [中文手册](https://github.com/PVQQ/QforMiFi/blob/v1.4.2/README.zh-CN.md#手机管理)

## 手机管理

- 在 v1.4.1 的 HTTP 或 HTTPS 首页点版本号旁的 **在线更新** 并确认。完成后等 20–30 秒，重新加载页面，用原密码登录。保留管理协议、节点和规则。
- 新版更新器在系统根证书过旧时可使用内置根证书重试，仍验证下载证书和安装包。首次升级若卡在旧版的证书校验，可按中文手册从电脑升级一次。
- 登录时锁定密码框和提交按钮，显示进度，失败后可重试。
- T9 的工具页可按需读取固件版本和 IMEI。完整号码显示 20 秒，离开时隐藏。HTTP 明文传输，仅在可信的私人网络使用。

## Phone dashboard

- On v1.4.1, select **Update** beside the version on the HTTP or HTTPS home page and confirm. After installation, wait 20–30 seconds, reload and sign in with your existing password. Web mode, nodes and routing rules are preserved.
- The updater retries certificate failures with bundled roots on supported clients and still verifies the archive. If the old downloader fails certificate validation, follow the computer upgrade instructions in the guide once.
- Sign-in locks the password field and submit button while the request is pending. Failures allow a retry.
- T9 Tools can read the firmware version and show the full IMEI for 20 seconds on request. Leaving the view hides it. Use HTTP only on a trusted private network because it sends data in clear text.
