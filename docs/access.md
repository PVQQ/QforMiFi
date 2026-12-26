# Hotspot sign-in and recovery

[简体中文](access.zh-CN.md) · [Install QforMiFi](../README.md) · [Hotspot guide](hotspots.md)

Match the label **and the original carrier**. Franklin uses RT410 for both the T-Mobile T10 and the AT&T A10. On a managed hotspot, ask the administrator before changing settings or resetting it.

## Join the main Wi-Fi and sign in

Select the main network on your phone or computer. Once connected, type the local address below into your browser. Use your current web password if you changed it. Replace the factory password on first use.

| Model and official support | Wi-Fi name and password | Web address and first sign-in |
|---|---|---|
| T-Mobile [Franklin T9 (R717)](https://helpdesk.franklinaccess.com/support/solutions/articles/68000025758-t9-mobile-hotspot-user-manual) | Wake the display and tap Power to cycle through **Wi-Fi Name** and **Password**. | `http://mobile.hotspot` · `admin` |
| T-Mobile [Franklin T10 (RT410)](https://helpdesk.franklinaccess.com/support/solutions/articles/68000028941-t10-mobile-hotspot-faq) | Tap Power to show the network name and password in turn. | `http://mobile.hotspot` · `admin` |
| T-Mobile [Alcatel LINKZONE 2 (MW43TM)](https://www.t-mobile.com/support/tutorials/device/alcatel/linkzone-2/topic/connections-amp-network/change-wireless-password/2) | Read the Wi-Fi details inside the back cover. | `http://mobile.hotspot` · Use the **admin** password on the same label. |
| [T-Mobile Hotspot (TMOHS1)](https://www.t-mobile.com/support/tutorials/device/t-mobile/hotspot/topic/update-amp-backup/how-to-perform-a-factory-reset/3) | Power off to check the key under the battery. Reassemble, turn on and select your **T-Mobile Hotspot** network. | `http://192.168.0.1` · Follow the [first-login instructions, p. 8](https://files.customersaas.com/files/78HCTTtj25qqkQCHar1HLJO1.pdf#page=8) using your device label. |
| AT&T [Franklin A10 (RT410)](https://www.att.com/device-support/article/149062/franklin/franklin-a10/) | Tap Power to cycle through the name and password. | `http://mobile.hotspot` · `admin` |
| [AT&T Turbo Hotspot 2 (CT2MHS01)](https://www.att.com/device-support/article/148902/at%26t/turbo-hotspot-2/) | Read the home screen after power-on. | `http://hotspot.webui` · Follow [AT&T’s sign-in guide](https://www.att.com/device-support/article/148912/att/turbo-hotspot-2/) using **Device Details** or the label under the battery. |

**Web access lets you manage the hotspot.** Installing QforMiFi separately requires an authorized root shell. The web password grants no SSH access. Keep labels, device identifiers, passwords and server links private.

## Check software or recover a forgotten web password

**Factory reset erases custom settings.** Back up when possible. Keep the hotspot powered on and the battery installed during reset. After it restarts, reconnect using the factory Wi-Fi details. If Reset is disabled, contact the administrator or carrier.

| Model and guide | Version and updates | Factory reset |
|---|---|---|
| [T9](https://www.t-mobile.com/support/public-files/images/t-mobile/franklin-t9-t-mobile-hotspot/manual/Franklin%20T9%20Mobile%20Hotspot%20User%20Guide.pdf) and [T10](https://files.customersaas.com/files/EG-jm9xRxoJ7cJTkQBDbc-vt.pdf) | **About** shows versions. **Settings → Device → Software Update** checks for updates. | Remove the back cover. Hold **Reset** beside the battery for 3 seconds, then release. |
| [LINKZONE 2](https://files.customersaas.com/files/FYTmgrAqHS4X8JEZ8rqo3IqE.pdf) | **Information → Device Information** shows the version. Check **Settings → Device Settings → Software Updates**. | Hold the recessed **Reset** under the back cover for 3 seconds. The LEDs flash blue twice. |
| [TMOHS1](https://files.customersaas.com/files/78HCTTtj25qqkQCHar1HLJO1.pdf) | **Information → Device Information → Software Version**. The guide lists no manual update procedure. Ask [T-Mobile](https://www.t-mobile.com/contact-us) about updates. | Hold the bottom reset pinhole for 6 seconds using a paper clip. |
| [A10](https://www.att.com/idpassets/images/support/device-support/RT410-Mobile-Hotspot-User-Guide.pdf) | **Settings → Device → Software Update** shows the version and checks for updates. | Remove the back cover and hold [RESET](https://www.att.com/device-support/article/149075/franklin/franklin-a10/) until the restart message appears. |
| [Turbo Hotspot 2](https://www.att.com/device-support/article/148920/att/turbo-hotspot-2/) | **System → Software Update → Check for Updates**. | Hold the [bottom reset pinhole](https://www.att.com/device-support/article/148919/att/turbo-hotspot-2/) for 6 seconds using a paper clip. |

Checking for updates may start installation. Keep power connected. A factory reset restores settings without selecting an earlier firmware. QforMiFi’s `update` changes only the application.

## SIM and carrier locks

- **SIM PIN or PUK prompt** — Stop guessing. Get help from the SIM issuer, such as [T-Mobile](https://www.t-mobile.com/support/devices/device-troubleshooting/puk-and-sim-error-troubleshooting) or [AT&T](https://www.att.com/support/article/wireless/KM1011771/).
- **Switching carriers** — Check eligibility with the original carrier. For the four T-Mobile models, see [T-Mobile’s unlock policy](https://www.t-mobile.com/responsibility/consumer-info/policies/sim-unlock-policy). For A10 and Turbo Hotspot 2, use [AT&T Device Unlock](https://www.att.com/deviceunlock/). Ask the carrier if your model is missing. Resetting the hotspot does not unlock its network.
