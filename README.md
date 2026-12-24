# QforT9

A small Shadowsocks proxy for a rooted Franklin T9 (R717) hotspot. It routes by domain and IP address, for TCP, UDP and DNS, over IPv4 and IPv6.

As shipped, everything goes direct and only Spotify goes through your server.

## Install

You need root SSH access to the T9. On your server, add a Shadowsocks inbound with method `chacha20-ietf-poly1305`, TCP and UDP both on.

1. Get `t9proxy.tar` from Releases, or run `./build.sh`.
2. On a computer connected to the T9:

   ```sh
   ssh root@192.168.0.1 'tar -xf - -C /data' < t9proxy.tar
   ```

3. On the T9, fill in `SERVER`, `PORT` and `PASSWORD`:

   ```sh
   vi /data/t9proxy/settings.conf
   ```

4. Install, then disconnect your devices from the hotspot and connect again:

   ```sh
   /data/t9proxy/t9proxy install
   ```

Step 2 replaces `settings.conf`, `direct.txt` and `proxy.txt`. Keep a copy when you update.

## Routing

| `DEFAULT` in `settings.conf` | Result |
|---|---|
| `direct` | Everything goes direct, except `proxy.txt` |
| `proxy` | Everything goes through the server, except `direct.txt` |

Both lists take one domain, IP address or range per line. `proxy.txt` comes with the domains of geosite:spotify. Run `t9proxy restart` after a change.

## Commands

`/data/t9proxy/t9proxy` followed by:

| Command | What it does |
|---|---|
| `status` | Shows what is running, memory use and the last messages |
| `restart` | Applies changes to the settings and lists |
| `stop` | Goes direct until the next start or reboot |
| `start` | Turns it on again |
| `log` | Shows all messages since the last start |
| `uninstall` | Stops it and removes it from startup |

## Good to know

- If your server fails, only proxied traffic stops. If sslocal fails, all TCP and
  UDP from your devices stops until it restarts, normally within 5 seconds. The
  admin page at http://192.168.0.1 and SSH keep working. Use "stop" to go direct.
- After sslocal restarts, a listed domain such as Spotify can go direct for about
  a minute, until devices look it up again. Reconnecting them fixes it at once.
- Traffic can go direct for a short time in two cases: at boot, until the rules
  are set, and if the T9 resets its own firewall, for up to about 5 seconds.
- If the proxy cannot start at boot, for example because of a typo in
  settings.conf, traffic goes direct. Check "status" after a change.
- Only TCP and UDP are proxied. Ping and VPN types such as IPsec go direct over
  IPv4. So do private address ranges.
- A domain rule also applies to the IP address behind it. Other sites on the same
  address, common with CDNs, can then follow the same rule.
- Rules by domain need the device to use the T9 for DNS. A browser with its own
  encrypted DNS still works, but its traffic follows only IP rules and DEFAULT.
- The T9's own traffic (updates, time) is not proxied, only connected devices.
- Even direct traffic passes through sslocal, so the T9's processor limits its speed.

## Credits

- [shadowsocks-rust](https://github.com/shadowsocks/shadowsocks-rust) v1.25.0, MIT License. `build.sh` packs its official ARMv7 release unmodified.
- [domain-list-community](https://github.com/v2fly/domain-list-community), MIT License, for the Spotify domains.
