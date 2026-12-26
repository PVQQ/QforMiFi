# Connecting to your hotspot and switching carriers

[简体中文](access.zh-CN.md) · [Install QforMiFi](../README.md#install) · [Versions and recovery](hotspots.md#identify-the-version)

[T9](#t9) · [T10](#t10) · [A10](#a10) · [LINKZONE 2](#linkzone2) · [TMOHS1](#tmohs1) · [Turbo Hotspot 2](#turbo2)

**QforMiFi has its own password**. New v1.4.1 installations use `admin`. Upgrades keep your existing password. The factory credentials below apply to the built-in dashboard. See [phone access and password reset](../README.md#manage-from-your-phone).

**Check which screen is asking for a password.** Join the hotspot’s main Wi-Fi network, then type its local web address into your browser. The first sign-in instructions below apply to devices you manage that still have their factory settings. If you changed the password, use the current one. For a hotspot issued by a school, library or employer, check with the administrator first.

| What you want to do | What you need |
|---|---|
| Connect to the hotspot | The main Wi-Fi name and key. The guest network may block access to the management page. |
| Check the software version or change Wi-Fi or APN settings | The web admin password. Change it at first sign-in and store it securely. |
| Use a SIM from another carrier | Check the [carrier lock](#carrier) and compatibility with the new network. Skip this if LTE already works with the original carrier. |
| Clear a SIM PIN or PUK prompt | Contact the **SIM issuer**. See [T-Mobile](https://www.t-mobile.com/support/devices/device-troubleshooting/puk-and-sim-error-troubleshooting) or [AT&T](https://www.att.com/support/article/wireless/KM1011771/). Never enter a carrier unlock code here. |
| Run the QforMiFi preflight check or install the app | All six models require an [authorized root shell](#shell). Changing the web password, removing a carrier lock or resetting the hotspot won’t grant root access. |

**To read the version, leave the update button alone.** Checking for updates can start installation on some devices. Keep power connected during an update. The QforMiFi `update` command changes only the application.

**Back up your settings before a factory reset.** A reset clears custom settings and may change the web address, Wi-Fi, APN and startup configuration. You can check the version or change the SIM without resetting the hotspot. For each reset below, leave the battery installed and the hotspot powered on. Reconnect using the factory Wi-Fi details after it restarts. If the reset button is disabled, contact the administrator.

<a id="imei"></a>
## Where to find the IMEI

On a **Franklin T9**, select **Tools → IMEI and firmware → Read from T9**. This requests the regular About page locally when you tap the button. The first response contains only the last four digits and available R717 software, firmware and Web app versions. In HTTPS mode, **Show** requests the full number for 20 seconds. Closing the section or leaving the tab clears it. The number is excluded from logs, backups and browser storage. QforMiFi cannot change it.

This reader has been tested with simulated responses only. If the firmware requires its own sign-in or uses a different response format, open the factory dashboard and use the table below. QforMiFi does not request the factory password. On other models, expand **Tools → Where to find the IMEI**. Keep the full number out of public screenshots.

| Model and reference | Factory menu or label |
|---|---|
| [Franklin T9](https://www.t-mobile.com/support/public-files/images/t-mobile/franklin-t9-t-mobile-hotspot/manual/Franklin%20T9%20Mobile%20Hotspot%20User%20Guide.pdf#page=41) | About → Account → IMEI |
| [Franklin T10](https://www.dover.nh.gov/Assets/government/city-operations/library/borrow/library-of-things/franklin-t10-manual.pdf#page=42) | About → Account → IMEI |
| [Franklin A10](https://www.att.com/device-support/article/149068/franklin/franklin-a10/) | About → IMEI |
| [Alcatel LINKZONE 2](https://www.thepattersonfoundation.org/images/Product-Information_Combined.pdf#page=2) | Power off the hotspot, remove the battery and check the white label inside. |
| [TMOHS1](https://files.customersaas.com/files/78HCTTtj25qqkQCHar1HLJO1.pdf#page=10) | Information → Device Information → IMEI |
| [Turbo Hotspot 2](https://www.att.com/device-support/article/148908/att/turbo-hotspot-2/) | System → Device Information → IMEI |

<a id="t9"></a>

## Franklin T9 · R717 · T-Mobile

- **Connect and sign in** — Tap Power to wake the display, then tap again to cycle through **Wi-Fi Name** and **Password**. Open `http://mobile.hotspot` or `http://192.168.0.1`. The initial web password is `admin` (lowercase). Change it under **Settings → Device → Web Interface**.
- **Switch carriers** — [Request an unlock from T-Mobile](#tm), then check [Carrier Unlock](#franklin). [Page 25 of the T9 manual](https://www.t-mobile.com/support/public-files/images/t-mobile/franklin-t9-t-mobile-hotspot/manual/Franklin%20T9%20Mobile%20Hotspot%20User%20Guide.pdf#page=28) shows the screen.
- **Versions and recovery** — Record the versions shown under **About**. Read the [R717 version history and rollback risks](hotspots.md#r717) before checking **Settings → Device → Software Update**. If you forgot the web password, remove the back cover, hold **Reset** beside the battery for 3 seconds, then release it. [Franklin manual](https://helpdesk.franklinaccess.com/support/solutions/articles/68000025758-t9-mobile-hotspot-user-manual)
- **Install** — Set `MIFI_MODEL=t9`. The installer connects over SSH to `192.168.0.1` by default.

<a id="t10"></a>

## Franklin T10 · RT410 · T-Mobile

- **Connect and sign in** — Tap Power to see the main Wi-Fi name and password. Open `http://mobile.hotspot` and sign in with `admin` (lowercase). Follow the prompt to change the password. To change it later, go to **Settings → Device → Web Interface**.
- **Switch carriers** — [Request an unlock from T-Mobile](#tm), then check [Carrier Unlock](#franklin) as shown on [page 25 of the T10 manual](https://files.customersaas.com/files/EG-jm9xRxoJ7cJTkQBDbc-vt.pdf#page=29).
- **Versions and recovery** — View versions under **About** and check for updates under **Settings → Device → Software Update**. [Page 29 of the manual](https://files.customersaas.com/files/EG-jm9xRxoJ7cJTkQBDbc-vt.pdf#page=33) says manual software uploads are unavailable to the public. If you forgot the web password, remove the back cover, hold **Reset** for 3 seconds, then release it. [Franklin FAQ](https://helpdesk.franklinaccess.com/support/solutions/articles/68000028941-t10-mobile-hotspot-faq)
- **Install** — Set `MIFI_MODEL=t10`. The default SSH host is `192.168.0.1`. For the AT&T version of the RT410, choose [A10](#a10).

<a id="a10"></a>

## Franklin A10 · RT410 · AT&T

- **Connect and sign in** — Tap Power to see the [main Wi-Fi name and password](https://www.att.com/device-support/article/149062/franklin/franklin-a10/). Open `http://mobile.hotspot` and sign in with `admin` (lowercase). After first sign-in, manage the web password under **Settings → Device → Web Interface**.
- **Switch carriers** — [Request an unlock from AT&T](#att). When you receive the code for your device, follow the [Carrier Unlock instructions](#franklin). [Page 25 of the RT410 manual](https://www.att.com/idpassets/images/support/device-support/RT410-Mobile-Hotspot-User-Guide.pdf#page=29) shows the screen.
- **Versions and recovery** — Open [Settings → Device → Software Update](https://www.att.com/idpassets/images/support/device-support/RT410-Mobile-Hotspot-User-Guide.pdf#page=33) to view the version and check for updates. The guide says the public cannot upload updates manually. If you forgot the web password, remove the back cover and hold [RESET](https://www.att.com/device-support/article/149075/franklin/franklin-a10/) until the display confirms a factory reset and restart.
- **Install** — Set `MIFI_MODEL=a10`. The default SSH host is `mobile.hotspot`. Use the original carrier to tell the A10 and T10 apart. Never install firmware from one on the other.

<a id="linkzone2"></a>

## Alcatel LINKZONE 2 · MW43TM · T-Mobile

- **Connect and sign in** — The label inside the back cover lists the Wi-Fi key and the admin password separately. Join the main Wi-Fi network, open `http://mobile.hotspot` or `http://192.168.0.1` and use the admin password on the label. Change it under **Settings → Device Settings → Account Management**. [Illustrated sign-in guide](https://files.customersaas.com/files/FYTmgrAqHS4X8JEZ8rqo3IqE.pdf#page=7)
- **Switch carriers** — Specify **MW43TM** when [requesting an unlock from T-Mobile](#tm). The quick start guide shows no Franklin-style code entry screen. Follow T-Mobile’s instructions for this model.
- **Versions and recovery** — View the version under [Information → Device Information](https://files.customersaas.com/files/FYTmgrAqHS4X8JEZ8rqo3IqE.pdf#page=9) and check for updates under **Settings → Device Settings → Software Updates**. Hold [Reset](https://files.customersaas.com/files/FYTmgrAqHS4X8JEZ8rqo3IqE.pdf#page=3) under the back cover for 3 seconds. The lights flash blue twice.
- **Install** — Set `MIFI_MODEL=linkzone2`. The default SSH host is `192.168.0.1`. Check the model number carefully. This profile excludes the original LINKZONE.

<a id="tmohs1"></a>

## T-Mobile Hotspot · TMOHS1 · T-Mobile

- **Connect and sign in** — Turn off the hotspot, remove the battery and read the Wi-Fi key on the label. Reinstall the battery, turn on the hotspot and join its **T-Mobile Hotspot** network. Open `http://192.168.0.1`. For [first sign-in, p. 8](https://files.customersaas.com/files/78HCTTtj25qqkQCHar1HLJO1.pdf#page=8), enter `Admin` (capital A) immediately followed by the last four digits of the IMEI on your device label. Set a new password when prompted and sign in again.
- **Switch carriers** — Specify **TMOHS1** when [requesting an unlock from T-Mobile](#tm). The manual shows no Franklin-style code entry screen. If the new SIM needs an APN, check **Settings → Network Settings** against the new carrier’s instructions.
- **Versions and recovery** — View the version under [Information → Device Information → Software Version](https://files.customersaas.com/files/78HCTTtj25qqkQCHar1HLJO1.pdf#page=10). The guide gives no manual update procedure. Ask T-Mobile about updates. Change the web password under **Settings → Device Settings**. If you forgot it, hold the [recessed button on the bottom](https://files.customersaas.com/files/78HCTTtj25qqkQCHar1HLJO1.pdf#page=14) for 6 seconds.
- **Install** — Set `MIFI_MODEL=tmohs1`. The default SSH host is `192.168.0.1`. The Wi-Fi name alone cannot identify this model.

<a id="turbo2"></a>

## Turbo Hotspot 2 · CT2MHS01 · AT&T

- **Connect and sign in** — Read the Wi-Fi name and password on the [home screen](https://www.att.com/device-support/article/148902/att/turbo-hotspot-2/). Once connected, open `http://hotspot.webui` or `http://192.168.1.1`. [AT&T’s sign-in guide](https://www.att.com/device-support/article/148912/att/turbo-hotspot-2/) gives the initial web password as the last eight digits of your IMEI, shown in **Device Details** and on the label under the battery. Change it under [System → Administrator](https://www.att.com/idpassets/images/support/device-support/Press-User-manual.pdf).
- **Switch carriers** — Confirm the model is **CT2MHS01** when [requesting an unlock from AT&T](#att). Follow the instructions in the approval notice. We couldn’t verify that this model has the same code entry screen as the A10.
- **Versions and recovery** — Go to [System → Software Update](https://www.att.com/device-support/article/148920/att/turbo-hotspot-2/) to see the version and select **Check for Updates**. On the sign-in page, **Forget password** displays the reset instructions. Hold the [recessed button on the bottom](https://www.att.com/device-support/article/148919/att/turbo-hotspot-2/) for 6 seconds to reset the device.
- **Install** — Set `MIFI_MODEL=turbo2`. The default SSH host is `hotspot.webui`. If the name won’t resolve, confirm the gateway address before setting `MIFI_HOST`.

<a id="carrier"></a>

## Request a carrier unlock

<a id="tm"></a>

### Requesting a T-Mobile unlock

1. Sign in to your [T-Mobile account](https://my.t-mobile.com/account/account-overview), open **Accounts**, select the hotspot’s line and choose **Check device unlock status**. In T-Life, open **Manage**, select the line and look for **Device lock status**.
2. Check [eligibility](https://www.t-mobile.com/responsibility/consumer-info/policies/sim-unlock-policy). The **Other devices** section of [T-Mobile’s instructions](https://www.t-mobile.com/support/devices/unlock-your-mobile-wireless-device) lists hotspots among devices that need an unlock code. Ask [T-Mobile support](https://www.t-mobile.com/contact-us) for the code and instructions for your model. For a secondhand hotspot that isn’t on your account, ask the original owner or support how to proceed.

<a id="att"></a>

### Requesting an AT&T unlock

1. Submit a request for your device through [AT&T Device Unlock](https://www.att.com/deviceunlock/). If you receive a confirmation email, confirm by the deadline in the message.
2. Save the request number. Enter it and your device IMEI on the [status page](https://www.att.com/deviceunlock/status) to track progress. The request number is for tracking only. Once approved, follow the instructions in the notice.

<a id="franklin"></a>

### After approval for a Franklin T9, T10 or A10

1. Open **Settings → Mobile Network → SIM** in the web interface. Check **Carrier Unlock Status** near the bottom. If it says **Unlocked**, skip code entry. **SIM PIN Lock** near the top is a separate setting.
2. If the status is **Locked** and the original carrier has issued a code for this device, choose **Carrier Unlock** under **Desired Action**. Type that code in **Enter Unlock Code** and select **Unlock**. Verify that the status changes to **Unlocked**. If the screen is missing, the code is rejected or you see a warning about remaining attempts, stop and contact the original carrier.
3. After switching SIMs, test LTE directly first. If you have no service, check that the plan and frequency bands are compatible. Then compare **Settings → Mobile Network → APN** with the new carrier’s APN settings. A factory reset won’t remove a carrier lock.

<a id="shell"></a>

## Can I install with just the web password?

All six models require system access authorized by the owner or administrator. The user guides above cover web management and provide no universal root credentials for QforMiFi. QforMiFi neither enables SSH nor sets a system password.

- If you already have a shell on the hotspot, run `id -u`. A result of `0` means this session has root access. Follow the [installation guide](../README.md#install) to run the preflight check. Use `--local` from a root shell on the hotspot.
- If SSH reports `Connection refused`, check the main Wi-Fi connection, gateway and SSH service. For `Permission denied`, check your authorized account or key. Avoid retrying with the web password.
- With web access alone, you can keep the stock firmware and [route traffic through a downstream router](hotspots.md#lte). When asking for help, omit IMEI, ICCID, IMSI, label photos, passwords and server links.
