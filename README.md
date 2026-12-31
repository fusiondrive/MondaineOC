# MondaineOC — Swiss Railway World Clock for macOS

<p align="center">
  <img src="screenshots/home.png" alt="World Clock home: city cards above a dotted world map" width="720"/>
</p>
<p align="center">
  <i>The iconic Swiss railway clock, its "stop2go" movement intact, in a World Clock built for the Mac with Liquid Glass controls.</i>
</p>

---

MondaineOC is a native macOS clock by **Steve Wang**, an Electrical and Computer Engineering student at **The Ohio State University**. It recreates the railway clock Hans Hilfiker designed for Swiss Federal Railways in 1944. The World Clock layout comes from the iPad's iOS 6 Clock app, and the controls use the current macOS design language.

## Highlights

### World Clock
* **One card per city**, each with its own time zone and its own day or night dial, based on that city's local time rather than your system appearance.
* **Dotted world map** shows each city's local time and current temperature at its location.
* **Add, remove and reorder cities.** Your list is saved between launches and stored by IANA time zone, so daylight saving time is handled for you.

### Full-screen clock
* Click a card and its dial **zooms smoothly to full screen**. On the way back, the big dial shrinks exactly onto the small one.
* The second hand keeps its real position throughout the zoom.
* **Solid backgrounds** keep the dial in focus: graphite at night, a soft blue-grey by day.

<p align="center">
  <img src="screenshots/fullscreen-night.png" alt="Full-screen night clock for Columbus" width="420"/>
  <img src="screenshots/fullscreen-day.png" alt="Full-screen day clock for Beijing" width="420"/>
</p>

### Edit cities
* **Cities** panel, laid out following Apple's Human Interface Guidelines.
* **Two-step delete:** click the red minus, then confirm with **Delete**. There are no accidental removals.
* **Drag the ≡ handle to reorder.** Other rows move aside as you drag, and the clock strip updates to match.
* **Temperature row** to switch between °F and °C.
* Every control has an accessibility label for VoiceOver.

<p align="center">
  <img src="screenshots/edit-cities.png" alt="Edit Cities panel with delete, reorder and temperature controls" width="720"/>
</p>

### The movement
* **Authentic "stop2go":** the second hand sweeps the dial in 58.5 s, and pauses at 12. While it waits, the minute hand jumps forward on its own; then the second hand sets off again on the full minute.
* **One shared time source** drives every clock on screen, so dials never drift apart.

### Liquid Glass, with a classic fallback
* On **macOS 26 and later**, floating controls use `NSGlassEffectView`: city cards, the Edit button and the Edit panel. The dials and map stay clear and calm underneath.
* On **macOS 12–25**, the same interface falls back to `NSVisualEffectView` materials.
* A classic, more skeuomorphic style is still available. Launch with `-WCUseClassicStyle YES`.

### Desktop widget
* **Widget mode:** a borderless, floating clock in several size presets. Switch to it from the right-click menu.
* **WidgetKit widget:** a clock for the desktop and Notification Center (macOS 14+).

## Technical Details

| | |
|---|---|
| **Platform** | macOS 12.0+ (Liquid Glass on macOS 26+, WidgetKit widget on macOS 14+) |
| **Language** | Objective-C |
| **Frameworks** | AppKit, Core Animation (QuartzCore), Core Location, WidgetKit |
| **Data** | Apple Core Location for reverse geocoding; [Open-Meteo](https://open-meteo.com) for weather |
| **Design** | Dial artwork redrawn in Figma from scratch |

### Architecture
* **Layer-first rendering:** every tick, hand and shadow is its own `CALayer`. Each piece animates independently and stays sharp at any resolution. The second hand's sweep is a keyframe animation, so most of the work happens off the main thread.
* **One rendering engine, many clocks:** each clock is a `ClockView` given a city, time zone and day/night state, and all of them share one `WCTimeService` heartbeat.
* **Separate service layer:** location, weather, sunrise/sunset day/night, the city database and city persistence are separate services, kept out of the views.
* **Snapshot transitions:** the card-to-full-screen zoom animates a snapshot layer's bounds, corner radius and `contentsRect` along 30 keyframes. This keeps the dial centered and correctly sized at every frame.

## Installation

1. Clone the repository.
2. Open `MondaineOC.xcodeproj` in Xcode.
3. Under **Signing & Capabilities → App Sandbox**, enable:
    * **Location**, for your current city.
    * **Outgoing Connections (Client)**, for weather.
4. Make sure `NSLocationWhenInUseUsageDescription` is in `Info.plist`.
5. Build and run the **MondaineOC** scheme.

## License

This project is licensed under the **GNU Affero General Public License v3.0**. See [LICENSE](LICENSE.txt) for the full text.

---

*Disclaimer: This project is a personal tribute. It is not affiliated with, sponsored or endorsed by Swiss Federal Railways (SBB) or Mondaine.*
