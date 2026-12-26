# QforMiFi hardware reports

[简体中文](README.zh-CN.md) · [Installation](../README.md) · [Device versions](../docs/hotspots.md) · [Data](devices.json)

**The initial v1.4.0 database contains zero physical reports.** Simulation covers Shadowsocks (`ss`), Xray with VLESS + REALITY + Vision (`xray`) and automatic IPv6 on all six profiles. A physical report describes one model, build, release and client. Counts include failed installations. They do not establish a success rate or certify other firmware.

**Phone check.** Verify the certificate and sign in on the main Wi-Fi. Test reopening the page with the proxy stopped, LTE disconnected and after a reboot. In manual mode run `web on` first. Check how missing readings appear. Keep addresses, device lists, passwords, fingerprints and backups private. The report tool records only its listed checks.

**Firmware readings.** Battery data comes from `/sys/class/power_supply`. For cellular data the manager reads `signal_dbm`, `operator_name` and `network_type` in the default cellular interface’s `device` directory. If a firmware exposes these elsewhere, a trusted local adapter can write the same three fields as separate `key=value` lines in `/run/qformifi/radio`. Restrict writes to root. Only the first 512 bytes are read. Omit unavailable fields and never include IMEI, IMSI or SIM identifiers.

Run the following from the project or extracted package on a computer with Python 3.8 or newer. No third-party modules or uploads are involved.

```sh
python3 tools/hardware.py summary
python3 tools/hardware.py summary --model t9 --firmware R717F21.FR.M2602
```

| Model key | Label and original carrier |
|---|---|
| `t9` | Franklin T9 · R717 · T-Mobile |
| `t10` | Franklin T10 · RT410 · T-Mobile |
| `a10` | Franklin A10 · RT410 · AT&T |
| `linkzone2` | Alcatel LINKZONE 2 · MW43TM · T-Mobile |
| `tmohs1` | T-Mobile Hotspot · TMOHS1 · T-Mobile |
| `turbo2` | Turbo Hotspot 2 · CT2MHS01 · AT&T |

## Record a real test

1. Check the device label and original carrier. Copy the full public firmware code from the version page. If it shows a single software build, use that for `--firmware`. When available, add separate `--software` and hardware `--revision` codes. Keep leading zeroes. Use the application tag you tested for `--version`.
2. Optionally capture a resource snapshot during the test. With an authorized SSH destination in place of `my-hotspot`, run the following on your computer.

```sh
ssh my-hotspot 'sh -s' < tools/hotspot-check.sh > layout.txt
```

The read-only script works without root. The importer reads only total and available RAM, free space on `/data` and `/run`, and the selected client's peak resident memory in KiB. The peak is Linux `VmHWM` since that process started. Capture it after load and before restarting. It excludes other processes and the extracted executable's storage. If the PID file or kernel field is unavailable, the value stays unknown. Use `--peak-kib` only to supply a measured client peak manually.

3. Mark only outcomes you observed on physical hardware. A layout check or installer preflight alone cannot establish an installation result. Include `install` once. Omit untested checks. Use one report per client.

| Test | What to verify |
|---|---|
| `install` | Installation and service startup completed. For a failed installation, use only `--fail install`. |
| `tcp`, `udp`, `dns` | On a connected Wi-Fi client, verify each protocol separately, including the expected direct and proxy paths. |
| `ipv6` | With automatic mode and working IPv6, verify the expected IPv6 paths. Omit if only IPv4 was available. |
| `lte` | After an LTE disconnect and reconnect, repeat the client checks without manually restarting QforMiFi. |
| `boot`, `rollback`, `uninstall` | When performed, check automatic startup after reboot, application recovery after a failed update, or normal routing after removal. |

For optional `--download-mbps`, measure a proxied TCP download from a Wi-Fi client with no other load. Use the median of three 30-second transfers in decimal megabits per second. Check the data cost first. Cellular conditions and server speed affect this result.

4. The following template assumes a successful installation and TCP test. Replace the model, client, version and outcomes with your observations. Omit `--layout layout.txt` if you skipped the snapshot. Use `--fail` for any failed checks.

```sh
printf 'Public firmware build? '
read -r firmware
python3 tools/hardware.py record --physical --model t9 --firmware "$firmware" \
  --version v1.4.0 --engine ss --layout layout.txt --pass install tcp > report.json &&
python3 tools/hardware.py check report.json
```

**Review the JSON before sharing anything.** The generator accepts only predefined fields and discards unrecognized snapshot lines. It cannot recognize every private value typed into a version field. Never enter device identifiers, credentials, addresses or server links. Keep raw snapshots, logs and screenshots private. Only share a reviewed report if you choose to contribute.

## Maintain a local database

```sh
python3 tools/hardware.py add report.json
python3 tools/hardware.py check
python3 tools/hardware.py summary --lang zh
```

`add` validates before replacing the local [devices.json](devices.json) and rejects duplicate reports. Schema 1 stores the model directory in `profiles` and physical runs in `reports`. Unknown measurements use JSON `null`. Only observed checks appear in `tests`, with values `pass` or `fail`. The marker `physical: true` is a contributor declaration. Review evidence before including a contribution. Keep a copy outside the extracted package when upgrading.
