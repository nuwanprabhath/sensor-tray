# Web page on the home network

Anyone at home can open a page and see what the popover shows.

## Decisions

- The menu bar app serves the page itself (`NWListener`, port 8787). No second server, no dependencies.
- Plain HTTP. On Android, "Add to Home screen" makes a shortcut that opens in Chrome. A full PWA
  install needs HTTPS, which was left out for now; only the serving would change.
- Off by default; switched on in the Sensors window. The listener accepts local-link peers only.
- View-only: GET/HEAD, fixed routes, no files read from disk, nothing about the widget feed.
- The `Host` header must be an IP address or a local name, so a public web page can't reach the
  data by pointing its own domain at this Mac (DNS rebinding).
- No password: anyone on the same network can read the readings.
- Works only while the Mac is awake.

## Page

A card per sensor and purifier (current values, 24 h sparkline and range, battery, staleness, filter
state, indoor against outdoor) and a chart (temperature, humidity, PM2.5; 6H to All; step back and
forward; markers and the change since the newest one). Calibration follows the app's switch.

## Routes

`/`, `/app.js`, `/style.css`, `/manifest.webmanifest`, `/icon-192.png`, `/icon-512.png`,
`/api/now`, `/api/history?range=&metric=&end=`, and `/widget?size=small|strip|wide|large|max` (one script-free SVG per
home screen size, for Android "website widget" apps; `/widget` lists them; `/widget.css`).

## Code

`SensorTrayCore/WebSite.swift` (parsing, routing, JSON; tested by `SensorTrayChecks`),
`SensorTrayCore/WebAssets.swift` (page), `SensorTray/WebServer.swift` (listener),
`SensorTray/WebSection.swift` (settings).

## Away from home (0.8.0)

A static page on GitHub Pages (`site/widget`, published by `scripts/publish-widget-page.sh`) draws the
five widget sizes from a message the Mac sends through ntfy.sh. The message is raw-deflated JSON
sealed with AES-256-GCM (`SensorTrayCore/HouseholdFeed.swift`). One secret, carried after `#` in the
share link, gives both the topic and the key. Off by default. `WidgetPage.swift` (home) and
`widget.js` (away) draw the same layouts, so change them together.
