# Changelog

## 0.8.0 — 2026-12-26

- **Widgets away from home**: switch on **Sensors → Widgets away from home** and send the household the link (**Copy link** or **QR code**). It opens a page that lists the five widget sizes, each with a **Copy address** button for a website widget app. The readings travel through ntfy.sh encrypted with a key that exists only in the link, so the public page and the relay can't read them. **New link…** cuts off the old one. Off by default; sends every 20 minutes (15 to 60).

## 0.7.4 — 2026-12-22

- README: how to turn on the web page and add the Android home screen widget, step by step.

## 0.7.3 — 2026-12-22

- **A layout for each home screen widget size**: `/widget?size=small`, `strip`, `wide`, `large` or `max` is drawn in that shape (2×2, 4×1, 4×2, 4×3, 4×4), with more shown as the size grows. `/widget` now lists all five with their addresses.

## 0.7.2 — 2026-12-22

- The `/widget` view now draws each sensor's and the purifier's last 24 hours as a small trend line in its tile.

## 0.7.1 — 2026-12-22

- **Compact view for a phone widget**: the web page's new `/widget` address shows just the big numbers for each sensor and the purifier, with the time they're from. Add it to an Android "website widget" app for a home screen widget. The full page links to it.

## 0.7.0 — 2026-12-22

- **Web page on your home network**: switch on **Sensors → Web page on home network** and anyone on the same network can open the address it shows. The page has a card per sensor and purifier and the history charts with markers, uses the same calibration as the popover, and refreshes every 30 seconds. On Android, **Add to Home screen** in Chrome gives it an icon.
- Off by default and view-only. It has no password, only accepts connections from the local network, and works only while the Mac is awake.

## 0.6.3 — 2026-12-21

- **Fixed: Reconnect did nothing for a sensor macOS was still connected to.** A thermometer stops advertising while connected, and the leftover connection wasn't visible to the check added in 0.5.2, so the app only rescanned and reported the sensor as out of range. **Reconnect** now connects to every thermometer it can't hear and reads it directly.
- The app also does this by itself: a quiet thermometer that macOS is connected to is read over that connection every 5 minutes or so, without pressing anything.

## 0.6.2 — 2026-12-17

- **Refresh on the widget now fetches a current reading.** The widget posts a request to `<address>-r` when you tap refresh, and Sensor Tray, which listens there while the feed is on, answers with a fresh message within a few seconds. Requests older than 15 seconds are ignored, and answers are at least 5 seconds apart.
- The default send interval is now 10 minutes, and **Send every** also offers 10 minutes. ntfy.sh allows 250 messages a day per network address, so 5 minutes (288 a day) and shorter intervals would reach it; the Sensors window says so, and a send blocked by the limit shows a plain message and resumes by itself.
- The ntfy address can be at most 62 characters, to leave room for `-r`.

## 0.6.1 — 2026-12-17

- The iPhone widget feed now sends every 5 minutes by default instead of every 15, so the widget lags the Mac less. **Sensors → iPhone widget → Send every** offers 30 seconds, 1, 5 or 15 minutes. The widget only shows the last message it was sent, so refreshing it on the phone can't fetch anything newer than that.

## 0.6.0 — 2026-12-17

- **iPhone widget feed**: Sensor Tray can send the latest readings to an iPhone widget through ntfy.sh, every 15 minutes while the Mac is awake and once when switched on. It replaces the separate `sensor-tray-widget.sh` script (and its launchd job): it is built in, uses the same calibration as the popover, and reads the database directly, with no `sqlite3`, `osascript` or `curl`. The message format is unchanged, byte for byte.
- Off by default. **Sensors → iPhone widget** has the switch, the ntfy address (hidden, with **Copy** and **New**) and the last send's status. The address needs at least 20 letters, digits, `-` or `_`. It lives in this Mac's preferences, is never logged, and is not in the source.
- `--widget-message` prints the message that would be sent, and sends nothing.

## 0.5.2 — 2026-12-16

- Fixed: a thermometer could go silent for good while the app ran, and **Reconnect** and the automatic scan restart did nothing. A connect request that outlived its timeout (e.g. when Bluetooth dropped during sleep) could complete later with nobody using it. A connected sensor stops advertising, so it was never heard again until the app was quit.
- The app now cancels connections nobody is waiting for as they appear, and releases leftover connections to its sensors when Bluetooth comes back, when the scan restarts by itself, and when **Reconnect** is pressed.

## 0.5.1 — 2026-12-03

- **Reconnect** button on a thermometer card that has been quiet for 10 minutes (or has no data yet): restarts the Bluetooth scan, listens for 15 seconds, then fills the gap from the sensor's onboard history.
- The app now restarts the scan by itself when a thermometer has been silent for 3 minutes, at most once every 5 minutes.

## 0.5.0 — 2026-10-20

- **Calibration**: correct one thermometer to match another, from periods when the two sat side by side. Open **Sensors → Calibrate sensors…**, pick the sensor to correct and the reference, set when they were together, and how many minutes to skip while the moved sensor settles (30 by default). A live preview shows the number of 10-minute pairs, the fitted temperature and humidity corrections, the difference left after correcting, and a chart of the measured difference against the correction.
- The fit is robust and only as complex as the data supports. A Theil–Sen first pass rejects outliers, then least squares fits the rest. The correction varies with the reading when the sessions span at least 3 °C / 10 %RH (slope capped at ±0.2); otherwise it's a constant offset. It holds at its edge value outside the calibrated range. Sessions accumulate and are fitted together, calibrations can chain (A → B → C), and cycles are prevented.
- Corrections apply when displaying, never to stored data: cards, menu bar, indoor/outdoor comparisons, all charts and sparklines, hover read-outs and marker changes. A **Calibrated** switch in the popover footer shows raw readings everywhere instead. Calibrated cards show a tuning fork with a mini switch next to the name, to turn that sensor's calibration off or on right there (the tooltip gives the correction). CSV exports add `temperature_c_calibrated` / `humidity_pct_calibrated` columns.
- Each calibration can be switched off, have sessions removed (it refits), or be deleted, in the Calibration window. Removing a sensor removes the calibrations that use it.
- Schema v6 adds the `calibrations` and `calibration_sessions` tables. Developer tool: `--calibrate <sensor> <reference> <start> [end] [settle]` prints the pairs and the fit.

## 0.4.0 — 2026-10-19

- **Event markers**: a **Mark** button above the chart drops a marker at the current minute, so you can see what happens afterwards (open the windows and watch the rooms cool). Markers appear on every chart and range as dashed lines with a flag, move with time like the readings, and are kept with the history.
- A strip under the chart shows the focused marker (the newest, or one you click). It has an editable label with presets (Windows opened/closed, Heating on/off, Air con on/off, Purifier on, Cooking, Shower), when it was ("8:29 pm · 40 min ago"), and each sensor's change from the marker to now for the metric on screen, with temperature drops in blue and rises in red. The time after the focused marker is shaded on the chart, and hovering near a marker shows its label in the read-out. Markers can be removed from the strip.
- Schema v5 adds the `events` table; existing databases migrate automatically.
- Card sparklines use a fixed last-24-hours axis labelled `−24h · −12h · now` (previously they stretched whatever data existed across the full width, so a sensor added an hour ago looked like a day of data), show event markers as dashed lines with a flag, and shade the time after the focused marker.
- **Card charts** setting in the Sensors window: the sparklines can show the last 15m, 1h, 3h, 6h, 12h or 24h (default). The axis labels and the card's min–max (`1h 25.6–26.5°C`) follow it, and short windows use one-minute points, so a marker's effect is easy to see.
- All cards (thermometers and purifiers) share one fixed-width value column, so every sparkline has the same width and lines up vertically for direct comparison.
- Every indoor thermometer card (not just the main one) shows how that room compares with outside (`+1.6°C  −9% vs 🌳`), and differences that round to zero read `+0` instead of `-0`.
- Fixed: the app could quit silently (no crash report) right after launch when a purifier send failed, e.g. while macOS was still asking for Local Network access. SIGPIPE is now ignored and the purifier sockets use `SO_NOSIGPIPE`.

## 0.3.0 — 2026-10-19

- **Indoor vs outdoor in the menu bar**: mark one thermometer as outdoor with the new tree button in the Sensors window. The menu bar then shows the main (indoor) reading and the outdoor one together, each dimmed on its own when stale. Three layouts, picked in the Sensors window: **Stacked** (default, about 75 pt wide: indoor on the top line, outdoor below, digits in aligned columns), **Columns** (icon and humidity in small type over each temperature) and **Side by side** (`⌂ 26.5° 63%  🌳 27.9° 54%`, full size).
- The main (indoor) card in the popover shows how it compares with outside (`+1.2°C  +5% vs 🌳`: indoor minus outdoor), and the outdoor card has a tree badge.
- The outdoor sensor is never the main one: marking the main sensor as outdoor moves the star to the next indoor thermometer.
- Schema v4 adds the outdoor flag; existing databases migrate automatically.

## 0.2.0 — 2026-10-17

- **Long-term history**: new **1Y** and **All** ranges, plus navigation through time with **‹ ›** (one window per step), dragging the chart, or a two-finger sideways swipe on the trackpad. **Now** returns to the present. The label shows the period on screen ("Last 24 hours", "10–17 Oct 2026", "Oct 2025 – Oct 2026").
- At day-or-coarser resolution (1Y, All) each sensor shows a shaded daily min–max band behind its average line, so seasonal changes and day/night spread are visible, and the hover read-out adds the day's range.
- **Storage rewrite (schema v2)**: compact integer rows (~20 bytes per sensor-minute versus ~95) plus an hourly rollup table maintained on every write. Existing databases migrate automatically on first launch (about 5.5 MB → 1.1 MB for the first three weeks of data).
- **Performance**: chart and sparkline data now load on a background queue over a separate read-only SQLite connection, with coalesced requests and a cap of 400 points per line at any zoom. Hovering no longer re-queries the database, and backfills insert through one prepared statement.
- **Philips air purifiers** (Air+ app, tested on the AC0850/70): read locally over Wi-Fi with no Philips cloud or account. The app finds the purifier with a network probe, stays subscribed to its status (encrypted CoAP), and checks every minute that it's still reachable. A purifier card shows PM2.5 with an air-quality level, the allergen index, the mode, filter life and a "Replace the filter" warning. PM2.5 history is recorded every minute (schema v3 `air` / `air_hourly` tables) and charted with the new PM2.5 metric. Purifiers can be added, renamed, recoloured, exported to CSV and removed in the Sensors window. Read-only throughout.
- X-axis ticks are calendar-aligned (hours, days, weeks, quarters, half-years) and kept clear of the plot edges, so labels never clip or collide.
- Developer tools: `--purifier [seconds]` finds purifiers and prints their status updates, `--generate-demo <db> [years]` writes synthetic multi-year data, `SENSORTRAY_DB` points the app or CLI at another database, `--snapshot … --range <R>`; `SensorTrayChecks` now covers migration (v1 → v3), rollups, window/pan maths, a full synthetic year with timings, memory growth, and the Philips protocol (byte-exact against packets captured from a real purifier, plus decryption and status parsing).

## 0.1.1 — 2026-10-17

- Pick a color per sensor: click its dot in the Sensors window for palette swatches, a custom color, or Reset. The color is used for the card, sparkline and chart line.
- Temperatures show their unit everywhere in the popover: `25.0°C` on the cards, `24h 21.1–25.7°C`, the chart's axis (`24°C`) and its hover read-out.
- Chart grid lines are more visible.
- The last time label on the chart's x axis is no longer clipped. The axis now always spans the whole selected range.
- README shows the dark-mode screenshot only.
- First published release: a tag-triggered GitHub Actions workflow builds a universal (Apple Silicon + Intel) app and attaches `Sensor-Tray-macOS.zip` to the release. The README links straight to the latest download.

## 0.1.0 — 2026-10-17

- First release: menu bar thermo-hygrometer for Govee H5075/H5072 and ThermoPro TP357/TP357S.
- The menu bar shows the main sensor's temperature and humidity (dimmed when stale).
- The popover has per-sensor cards (battery, 24 h min–max, sparkline) and a combined Swift Charts history with 6H/24H/7D/30D ranges, a temperature/humidity toggle and a hover read-out.
- History backfill from the sensors' onboard memory (up to 20 days) on launch, on wake, every 6 h and on demand, with a 10-minute retry when a sensor doesn't connect.
- Sensors window: add nearby sensors, rename, reorder, set the main sensor, export CSV, remove, and a launch-at-login toggle.
- CLI tools: `--scan`, `--history`, `--dump`, `--snapshot`.
