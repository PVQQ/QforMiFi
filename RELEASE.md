# QforMiFi v1.4.3

[中文手册](https://github.com/PVQQ/QforMiFi/blob/v1.4.3/README.zh-CN.md#手机管理) · [English guide](https://github.com/PVQQ/QforMiFi/blob/v1.4.3/README.md#manage-from-your-phone)

## 中文

- 在 **节点 → 编辑** 查看完整的已保存链接和明文密钥。添加或编辑节点时，可直接粘贴链接，也可逐项填写地址、端口、Shadowsocks 加密方式和密码，或 VLESS 的 UUID、SNI、REALITY 公钥、短 ID 和指纹。
- 保存失败会保留输入。保存成功后，点 **启用** 才会切换连接。关闭窗口会清空编辑内容。
- 登录后，版本号显示在顶部「热点管理」旁。移除了 T9 上无法可靠读取的 IMEI 与固件面板及相关接口。

**节点隐私**　任何能登录管理页的人都能查看已保存的密钥。共享 Wi-Fi 前请修改默认管理密码。HTTP 会明文传输链接和密钥，请仅在可信网络使用。

**从 v1.4.2 升级**　在原 HTTP 或 HTTPS 管理页的概览点 **在线更新** 并确认。安装完成后等 20–30 秒，重新加载页面，用原密码登录。更新保留管理协议、节点和分流规则。

## English

- Open **Servers → Edit** to see the full saved link and unmasked key. Paste a link or enter individual fields when adding or editing a server. Edit the address, port, Shadowsocks cipher and password, or the VLESS UUID, SNI, REALITY public key, short ID and fingerprint.
- Failed saves keep your draft. After saving, select **Use** to switch connections. Closing the editor clears the fields.
- After sign-in, the version appears beside **Hotspot management**. The unreliable T9 IMEI and firmware panel and its endpoints have been removed.

**Server privacy** · Anyone who can sign in can read saved keys. Change the default management password before sharing Wi-Fi. Use HTTP only on a trusted network because it sends links and keys in clear text.

**Upgrade from v1.4.2** · Select **Update** on Overview at your existing HTTP or HTTPS address and confirm. Once installation finishes, wait 20–30 seconds, reload the page and sign in with your existing password. Web mode, servers and routing rules are preserved.
