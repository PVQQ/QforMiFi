# QforT9

A small Shadowsocks proxy for a rooted Franklin T9 (R717) hotspot. It routes by domain and IP address, for TCP, UDP and DNS, over IPv4 and IPv6.

As shipped, everything goes direct and only Spotify goes through your server.

## Install

You need root SSH access to the T9. On your server, add a Shadowsocks inbound with method `chacha20-ietf-poly1305`, TCP and UDP both on, and copy its `ss://` link.

On a Mac or Linux computer connected to the T9:

```sh
curl -fsSL https://raw.githubusercontent.com/PVQQ/QforT9/main/install.sh | sh
```

Paste the link, then enter the T9's SSH password. When it says `installed`, disconnect your devices from the hotspot and connect again.

On Windows, log in to the T9 over SSH and run this there:

```sh
wget -qO- https://raw.githubusercontent.com/PVQQ/QforT9/main/install.sh | sh
```

On a Mac or Linux you can also download this repository, unpack it and run `sh install.sh` in its folder.

To update, run the same command and press Enter when it asks for the link. Your settings and lists stay as they are. If the new version does not work, the previous one comes back.

## Routing

| `DEFAULT` in `settings.conf` | Result |
|---|---|
| `direct` | Everything goes direct, except `proxy.txt` |
| `proxy` | Everything goes through the server, except `direct.txt` |

The settings and both lists are in `/data/qfort9` on the T9. The lists take one domain, IP address or range per line. `proxy.txt` comes with the domains of geosite:spotify. Run `/data/qfort9/qfort9 restart` after a change.

## Commands

`/data/qfort9/qfort9` followed by:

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
- Traffic can go direct for a short time in three cases: at boot, until the rules
  are set; if the T9 resets its own firewall, usually for less than 10 seconds;
  and if an update fails, until the previous version is back.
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

## Tests

`tests/unit.sh` checks how links, settings and lists are read. `tests/network.sh` runs everything else in a simulated network, on a Linux machine you can throw away. GitHub runs both after every change.

## Credits

- [shadowsocks-rust](https://github.com/shadowsocks/shadowsocks-rust) v1.25.0, MIT License. `qfort9/sslocal.gz` is `sslocal` from its official ARMv7 release, unmodified. `build.sh` makes that file again.
- [domain-list-community](https://github.com/v2fly/domain-list-community), MIT License, for the Spotify domains.
