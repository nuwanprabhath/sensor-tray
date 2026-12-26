# sensor-tray

A native macOS menu bar app for Bluetooth thermo-hygrometers and Wi-Fi air purifiers. It shows the temperature and humidity of your main sensor in the menu bar (and, if you have one outside, the outdoor sensor next to it), and a click opens every sensor with a chart of its history. It replaces juggling the Govee and ThermoPro phone apps.

<p align="center">
  <img src="docs/screenshot-dark.png" alt="Sensor Tray popover: cards for Living room, Outdoor, a calibrated Bedroom (with its calibration switch) and an air purifier, each with a one-hour sparkline and an indoor-versus-outdoor comparison, above a six-hour temperature chart where the calibrated Bedroom line tracks Living room, a marker strip, and the Calibrated switch in the footer" width="360">
</p>

## Supported sensors

| Brand | Models | Live readings | Onboard history |
|---|---|---|---|
| Govee | H5075, H5072 | ✓ (advertisements, every few seconds) | ✓ 20 days, minute resolution |
| ThermoPro | TP357S | ✓ | ✓ 20 days, minute resolution |
| ThermoPro | TP357 / other TP3xx | ✓ | ✓ 24 h by minute + 7 days hourly |
| Philips (Air+ app) | AC0850/70 (800i), likely other Air+ CoAP models | ✓ PM2.5, allergen index, mode, filter life, over Wi-Fi | recorded by the app every minute |

You can add as many sensors of these models as you like and name them.

## Features

- **Menu bar**: the main (★) sensor's `25.1°  62%`, dimmed when the reading is more than 10 minutes old.
- **Indoor vs outdoor**: mark a sensor as outdoor (the tree button in the Sensors window) and the menu bar shows both at a glance, each dimmed on its own when stale. Pick the layout under **Menu bar** in the Sensors window: **Stacked** (the default and narrowest: indoor on the top line, outdoor below), **Columns** (humidity in small type over each temperature, like a CPU meter) or **Side by side** (full size). Every indoor card shows how that room compares with outside (`+1.6°C  −12% vs 🌳`: indoor minus outdoor).
- **Popover**: a card per sensor (temperature, humidity, battery, min–max and a sparkline) and a combined chart with a temperature/humidity toggle and a hover read-out. The card sparklines share one time axis and width, so they can be compared straight down the column. They show the last 24 hours by default; choose 15m, 1h, 3h, 6h or 12h under **Card charts** in the Sensors window. Gaps (Mac asleep, sensor out of range) show as breaks in the chart, not misleading straight bridges.
- **History for as long as you run it**: every minute reading is kept, with no expiry. Choose **6H / 24H / 7D / 30D / 1Y / All**, then step back with **‹ ›**, drag the chart, or swipe sideways on the trackpad to move through time; **Now** jumps back to the present. At 1Y and All, each sensor also gets a shaded daily min–max band, so seasonal changes stand out.
- **Event markers**: press **Mark** above the chart when something happens (windows opened, heating off). A flag stays at that moment on the chart and on every card's sparkline as time moves on, with the time after it shaded. A strip under the chart shows each sensor's change since then (`Living room 26.0°C → 25.4°C −0.6°C`). Label a marker with a preset or your own words, click a flag to focus it, or hover to see its label. Markers are kept with the history.
- **Calibration**: different brands disagree, often by several percent humidity. Put two thermometers side by side for a few hours, then in **Sensors → Calibrate sensors…** choose the one to correct, the one it should match, and when they were together. A live preview shows the measured difference and the fitted correction before you save. Corrections apply everywhere (cards, menu bar, comparisons, charts, markers, plus extra CSV columns), and a **Calibrated** switch in the popover shows the raw readings instead. Each calibrated card also has its own mini switch next to the name, to compare one sensor raw and corrected. Stored readings are never changed.
- **History backfill**: on launch, on wake, every 6 hours and on demand, the app connects briefly to each sensor and downloads only the stretch of its onboard memory that's missing locally, then disconnects so the phone apps keep working. If a sensor doesn't connect (weak signal), it retries 10 minutes later.
- **Air purifiers**: Philips Air+ purifiers are read locally over Wi-Fi, without the Philips cloud or your Philips account. A card shows PM2.5 with an air-quality level (Good / Fair / Poor / Very poor), the allergen index, the mode, and filter warnings ("Replace the filter"), and the chart gets a PM2.5 view. It's read-only; Sensor Tray never changes the purifier's settings.
- **Web page for the household**: off by default. Switch it on in the Sensors window and anyone on the same Wi-Fi can open the address it shows (port 8787) to see the current readings, purifier and history charts. View only, no password, and only while the Mac is awake. On Android, open it in Chrome and choose **Add to Home screen**. It is plain HTTP, so it opens as a browser shortcut rather than a full installed app. It also has a layout for each Android widget size; see [Web page and Android widget](#web-page-and-android-widget).
- **Sensors window**: add nearby sensors (with signal bars, so you can tell which is which), rename, pick each sensor's color (click its dot), reorder, choose the menu bar sensor and the outdoor one, export history as CSV, and remove. It also opens the Calibration window. It also has a launch-at-login toggle.
- Live data is read passively from Bluetooth advertisements, so no pairing is needed. Everything stays on this Mac in `~/Library/Application Support/SensorTray/sensortray.sqlite`, at about 8 MB per sensor per year.

## How calibration works

For each corrected sensor, against the reference you pick:

1. **Pair** the two sensors' minute readings from each side-by-side session, skipping the first 30 minutes (adjustable) while the moved sensor settles, and average them per 10 minutes. This smooths out each brand's response speed and its 0.1° / 1% rounding.
2. **Fit** the difference `reference − raw`, separately for temperature and humidity, as a line in the raw reading: `correction(x) = offset + slope · (x − x̄)`. A Theil–Sen line (the median of pairwise slopes) first flags outliers more than 3 robust standard deviations away, such as the sensor being picked up. The final line is then a least-squares fit to the remaining pairs.
3. **Only fit a slope when the data supports one**: the readings must span at least 3 °C or 10 %RH. Otherwise the correction is a constant offset (the median difference). Slopes are capped at ±0.2.
4. **Pool sessions**: several sessions (say, a cool day and a warm day) are fitted together, so the correction can change with temperature. Beyond the calibrated range it holds at its edge value instead of extrapolating.
5. **Chains** work: if A matches B and B matches C, A is fitted to B's corrected readings. Cycles can't be created.

The window reports how much of a difference is left after correcting (RMS). For example, a ThermoPro TP357S side by side with a Govee H5075 for a day came out at −0.09 °C for temperature. For humidity it needed +7.9 % at 45 %RH, easing to +6.6 % at 55 %RH, with ±0.08 °C and ±0.6 % left. The humidity readings spanned more than 10 %, so that correction varies with the reading.

<p align="center">
  <img src="docs/calibration.png" alt="Calibration window: Bedroom calibrated to match Living room (temperature −0.09 °C, humidity +7.9 % at 45 % to +6.6 % at 55 %) from a session on 20 Oct, 8:45 am to 7:15 pm, above the form for adding a side-by-side session with a live preview of the fit and a chart of the measured difference against the applied correction" width="520">
</p>

## Storage & performance

- **Compact rows**: one row per sensor-minute, with an integer sensor key and °C / %RH stored as integer tenths (about 20 bytes a row including the rollup, versus about 95 in 0.1.x). Older databases are migrated automatically on first launch.
- **Hourly rollup**: a `hourly` table (count, sum, min, max) is updated with every write, so 30D / 1Y / All read about 8,760 rows per year instead of 525,600. Ranges up to 7 days read minute rows directly.
- **Bounded charts**: every range is bucketed to 400 points or fewer per sensor (1 min … 2 weeks per point), however many years are stored.
- **Off the main thread**: chart queries run on a background queue over a separate read-only SQLite connection (WAL mode). Requests coalesce, so dragging through months only ever runs the most recent query. Hovering and the chart's marks don't query the database at all.
- Measured by `swift run SensorTrayChecks` on a synthetic year (525,600 minutes): insert in ~0.9 s, 20 bytes/minute, every range queried in ≤ 2 ms, and no memory growth over 1,800 consecutive chart loads.

<p align="center">
  <img src="docs/year-view.png" alt="The 1Y view: a year of daily averages per sensor with shaded daily min–max bands, peaking in January and dipping in July" width="360"><br>
  <sub>1Y view (generated sample data, via <code>--generate-demo</code>)</sub>
</p>

<p align="center">
  <img src="docs/sensors.png" alt="Sensors window listing configured sensors with outdoor, star, reorder, export and remove controls, a Nearby section, Card charts, Calibration and Menu bar settings, and an iPhone widget feed switch and address, and a Launch at login toggle" width="480">
</p>

## iPhone widget

An optional feed for an iPhone widget that shows your rooms. Turn on **iPhone widget** in the Sensors window and give it an address (paste the one your widget uses, or press **New** and give the new one to the widget). While the Mac is awake, Sensor Tray posts the latest readings every 10 minutes by default (choose 30 seconds, 1, 5, 10 or 15 minutes with **Send every**), and right away whenever you tap refresh on the widget, with calibration applied, to that address on [ntfy.sh](https://ntfy.sh), a free public relay.

It is off by default. There is no login: anyone who knows the address can read the messages, so keep it private and long. A message holds sensor names, colours, temperature, humidity and PM2.5, at most 4,000 bytes, and ntfy.sh drops it after about 12 hours. The address is kept in this Mac's preferences only. `SensorTray --widget-message` prints what would be sent, and sends nothing.

## Web page and Android widget

Everyone at home can see the readings on their own phone or computer, with no account. It's off by default, view-only, and works while the Mac is awake and the phone is on the same network. There is no password, so anyone on that network can see sensor names and readings.

### Turn it on (on the Mac)

1. Open the **Sensors** window and switch on **Web page on home network**.
2. Note the address it shows, such as `http://<mac-address>:8787`. Use the numeric one on Android phones, which don't always resolve `.local` names.
3. If macOS asks whether to allow incoming connections, allow it.
4. In your router, give the Mac a fixed (reserved) IP address, so the address doesn't change.

To just look at the readings, open that address in any browser. In Chrome on Android, **⋮ → Add to Home screen** gives it an icon.

### Add a home screen widget (Android)

This uses [AnyWidget: Live Website Widget](https://play.google.com/store/apps/details?id=com.webwidget.app), a third-party app that shows part of a web page as a widget. It's free with ads.

1. Connect the phone to your home Wi-Fi.
2. In the phone's browser, open `http://<mac-address>:8787/widget`. It previews every size with its address.
3. Install **AnyWidget** from Google Play.
4. In AnyWidget, paste the address for the size you want, including `?size=…`:

   | Widget size | Address ends with | Shows |
   |---|---|---|
   | Small 2×2 | `/widget?size=small` | A list with temperature, humidity and trend |
   | Strip 4×1 | `/widget?size=strip` | The same, in columns |
   | Wide 4×2 | `/widget?size=wide` | Tiles with larger trend lines |
   | Large 4×3 | `/widget?size=large` | Adds the 24-hour low and high |
   | Max 4×4 | `/widget?size=max` | Adds indoor against outdoor, battery and allergens |

5. Choose the **same size** in AnyWidget and tap **Add to home screen**.
6. When asked to frame the page, fit the tiles and the "As of" line inside the frame.

The widget is a picture of the page, so check the "As of" time. In AnyWidget's free plan it refreshes every 30 minutes at the quickest, or when you tap refresh. Away from home it can't refresh.

### Widgets away from home

The widget above only refreshes on your home network. For one that also works on mobile data:

1. On the Mac, open the **Sensors** window and switch on **Widgets away from home**.
2. Click **Copy link** (or **QR code**) and send the link to the people in your household, for example by WhatsApp.
3. On the phone, open the link. It previews the five sizes.
4. Tap **Copy address** under your size, paste it into AnyWidget, choose the same size and add the widget.

How your readings stay private: the Mac encrypts them before sending them to ntfy.sh, a public relay, and the page at `nuwanprabhath.github.io/sensor-tray/widget/` unlocks them in the phone's browser. The key is the part of the link after `#`, which browsers don't send to any server; it isn't in this repository. ntfy.sh sees only encrypted data, when it was sent and the network addresses involved.

**The link is the key.** Anyone who has it can read your readings, and a widget app you paste it into can see it. If it gets out, click **New link…** and send the new one to your household.

Readings are sent every 20 minutes by default (15 to 60) while the Mac is awake and online, so a widget can be that old plus its own refresh delay. ntfy.sh allows about 250 messages a day from one home connection, shared with the iPhone widget feed below; choose a longer interval if it reports the limit. It forgets messages after 12 hours, after which a phone shows the last reading it saw, dimmed.

On iPhone, the web page works in Safari (**Share → Add to Home Screen**); for a widget, see the next section.

## Download & install

**[⬇ Download Sensor Tray for macOS](https://github.com/nuwanprabhath/sensor-tray/releases/latest/download/Sensor-Tray-macOS.zip)**. It's a universal build for Apple Silicon and Intel and needs macOS 14 Sonoma or later. All versions are on the [Releases](https://github.com/nuwanprabhath/sensor-tray/releases) page.

1. Unzip it and drag **Sensor Tray.app** into **Applications**.
2. Open it. The app is ad-hoc signed, not notarized by Apple, so macOS blocks the first launch. Go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to "Sensor Tray". Or, in Terminal:
   ```sh
   xattr -dr com.apple.quarantine "/Applications/Sensor Tray.app"
   ```
3. Allow **Bluetooth** when asked, and **Local Network** if you have an air purifier. A thermometer and reading appear in the menu bar.
4. Click it → **Sensors…** → **Add** your sensors (and purifiers) under *Nearby*, and name them. History from the sensors' memory downloads in the background (about a minute per sensor).

To start it at login, turn on **Launch at login** in the Sensors window.

## Build from source

Requires macOS 14+ and the Xcode Command Line Tools.

```sh
./build.sh
open "dist/Sensor Tray.app"                     # run it
cp -R "dist/Sensor Tray.app" /Applications/     # install
```

## Releasing

Every push of a `v*` tag runs [the release workflow](.github/workflows/release.yml) on a macOS runner. It runs the checks, builds a universal ad-hoc-signed app, and publishes a GitHub Release with `Sensor-Tray-macOS.zip`, using the tag's `CHANGELOG.md` section as release notes.

1. Bump `VERSION` and add a `## x.y.z` section to `CHANGELOG.md`.
2. Commit, then `git tag vx.y.z && git push origin main vx.y.z`. The workflow fails if the tag doesn't match `VERSION`.

`./scripts/package-release.sh` builds the same zip locally (add `--universal` with full Xcode). Running the workflow manually (*Actions → Release → Run workflow*) is a dry run that uploads the zip as a workflow artifact without releasing.

## CLI / development

The same binary doubles as a test tool:

```sh
.build/release/SensorTray --scan [seconds]            # list nearby sensors with live readings + advert counts
.build/release/SensorTray --history <uuid> [minutes]  # download a sensor's onboard history
.build/release/SensorTray --dump                      # configured sensors and stored data
.build/release/SensorTray --purifier [seconds]        # find Philips purifiers and print their status updates
.build/release/SensorTray --generate-demo /tmp/demo.sqlite 2   # 2 years of synthetic minute data
SENSORTRAY_DB=/tmp/demo.sqlite .build/release/SensorTray        # run the app (or any flag) against it
.build/release/SensorTray --snapshot docs/screenshot-dark.png dark [sensors] [--range 1Y]   # render the UI to PNG
SENSORTRAY_DEBUG=1 .build/release/SensorTray --scan   # print raw advertisement bytes
swift run SensorTrayChecks                            # protocol, storage, migration, chart-window and performance checks
```

`SensorTrayChecks` is a plain assertion runner, because XCTest and swift-testing need a full Xcode install. For the same reason the SwiftUI views use a small `ViewState` object instead of `@State`, which is a macro on the macOS 27 SDK and has no plugin in the Command Line Tools.

## Protocol notes

- **Govee H5075** advertises two manufacturer records, `88 EC 00 T2 T1 T0 BB 00` and an Apple iBeacon, and CoreBluetooth concatenates them into one blob. `T2T1T0` is one decimal number, `TTTHHH`: `0x03D6E3` = 251619 → 25.1 °C, 61.9 %. History uses the `494e5445-4c4c-495f-524f-434b535f…` ("INTELLI_ROCKS") service: write `33 01 <minutes-back> 00 01 … xor` to `…2012`, and records stream back on `…2013` six per packet. Based on [GoveeBTTempLogger](https://github.com/wcbonner/GoveeBTTempLogger).
- **ThermoPro** puts the reading straight into the manufacturer data (the "company id" bytes included): `Int16LE temp/10`, humidity, battery level. The TP357 history opcodes are `a7`/`a6`; the TP357S needs an `a5` time-sync handshake followed by `cccc…6666`-framed requests. Based on [thermopro-ble](https://github.com/Bluetooth-Devices/thermopro-ble), [tpy357](https://github.com/alexpacini/tpy357) and [pasky/tp357](https://github.com/pasky/tp357).
- **Philips Air+ purifiers** speak encrypted CoAP on UDP 5683.
  - Discovery is a plaintext `GET /sys/dev/info` sent to multicast 224.0.1.187 and the subnet broadcast. macOS 27 hides the ARP table, so a MAC address can't be used to find the device.
  - The session is `POST /sys/dev/sync`, then `GET /sys/dev/status` with Observe=0.
  - Each notification is `KEY + AES-128-CBC ciphertext + SHA-256`, with the key and IV taken from `MD5("JiangPan" + KEY)`.
  - The purifier only reports **changes**, so the app keeps the last report and records it every minute while empty-CON pings show the device is reachable.
  - Based on [aioairctrl](https://github.com/kongo09/aioairctrl) and [philips-airpurifier-coap](https://github.com/kongo09/philips-airpurifier-coap).
  - Only one app per Mac receives a purifier's updates (the newest subscription wins).
- Background (menu bar) apps on macOS scan passively, so a sensor's name, which arrives in its scan response, is often missing. Govee units are recognised by their manufacturer data, and configured sensors by their stored Bluetooth identifier.
