# QforMiFi v1.5.0

[中文手册](https://github.com/PVQQ/QforMiFi/blob/v1.5.0/README.zh-CN.md#gfw-黑名单) · [English guide](https://github.com/PVQQ/QforMiFi/blob/v1.5.0/README.md#gfw-blacklist)

## 中文

- Shadowsocks 和 Xray 都支持精简版 GFW 黑名单。进入 **分流 → GFW 黑名单**，点 **下载黑名单**，再点 **保存规则**。名单中的域名和子域名走代理，其余直连。切回 **按名单** 并保存可恢复自定义规则。
- **更新黑名单** 只在手动点击时下载。页面显示精简后的域名数量和源文件日期。下载或校验失败时保留原名单。已启用黑名单时，规则变更可能短暂中断连接。
- 概览直接显示当前节点的名称、完整地址和端口。管理密码和备份口令继续遮挡。

黑名单只使用 Johnshall 规则中的代理域名后缀。请让设备使用热点 DNS。私人 DNS 或浏览器的加密 DNS 可能影响匹配。备份不含黑名单缓存，跨设备恢复此模式前请先下载名单。

**从 v1.4.3 升级**　在原 HTTP 或 HTTPS 管理页的概览点 **在线更新** 并确认。安装后等 20–30 秒，重新加载页面，用原密码登录。升级保留管理协议、节点和分流规则，默认不会启用或下载黑名单。

## English

- Shadowsocks and Xray now support a compact GFW blacklist. Open **Routing → GFW blacklist**, choose **Download list**, then **Save rules**. Listed domains and their subdomains use the proxy. Other traffic goes direct. Select **Use lists** and save to restore your custom rules.
- Choose **Update list** to refresh it manually. The dashboard shows the domain count and source date. Failed downloads and validation errors leave the previous list in place. Applying a changed list while this mode is active may briefly interrupt connections.
- Overview shows the current server name, full address and port. Management passwords and backup passphrases stay masked.

The list includes only proxy domain suffixes from Johnshall's rules. Use hotspot DNS. Private DNS or browser DNS over HTTPS may bypass matching. Backups omit the cached list. Download it on the destination hotspot before restoring a backup that uses this mode.

**Upgrade from v1.4.3** · Select **Update** on Overview at your current HTTP or HTTPS address and confirm. After installation, wait 20–30 seconds, reload the page and sign in with your existing password. The update keeps your Web protocol, servers and routing rules. The blacklist stays off until you download and enable it.
