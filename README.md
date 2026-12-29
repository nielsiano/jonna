<p align="center">
  <img src="Bike/Assets.xcassets/AppIcon.appiconset/icon_512.png" width="112" alt="Jonna icon">
</p>

<h1 align="center">Jonna</h1>

<p align="center">
  A calm, fast power HUD for indoor cycling on a smart trainer, over Bluetooth or ANT+.<br>
  No fancy cartoon visuals, no lag. Available for macOS, iPad and iPhone.
</p>

<br>

<p align="center">
  <img src="docs/screenshots/ride-wout.png" alt="Jonna ride screen in the Wout theme" width="900">
</p>

<br>

## Contents

- [Why](#why)
- [Features](#features)
- [Usage](#usage)
- [Screenshots](#screenshots)
- [Supported trainers](#supported-trainers)
- [Install](#install)
- [Your data](#your-data)
- [Contributing](#contributing)
- [License](#license)

## Why

Most trainer apps are video games. Jonna is one clear screen that tells you your power, whether
you're on target and how much is left, updated the moment the trainer reports it.

## Features

- **Instant power** on every trainer packet, with optional 1 s or 3 s smoothing.
- **ERG workouts** with warm-ups, interval countdowns and sound cues: endurance, sweet spot,
  threshold, VO2max and a ramp test. Or build your own.
- **Free rides** to a time, distance or energy goal on a flat, rolling or mountain route.
- **Laps** with one key.
- **Metrics:** power, NP, IF, TSS, W/kg, speed, distance, cadence, heart rate and kcal.
- **Ride summary** with zones, charts, best efforts and an FTP estimate.
- **History and Strava export** (TCX).
- **Metric or imperial** units.
- **Themes:** Wout (default), Clear, Carbon and Monolith, each in light and dark. Switch any time in Settings.

## Usage

1. **Connect** your trainer: Bluetooth, an ANT+ USB stick (Mac), or *Demo trainer* to try it out.
2. Pick a **Free ride** with a route and goal, or a **Workout**.
3. Press **Start ride** and pedal. In ERG workouts the trainer sets the power for you.
4. When you finish, check the summary and export it to Strava.

ANT+ on the Mac needs the ANT+ network key, which Jonna doesn't ship for licensing reasons. It's
free from [thisisant.com](https://www.thisisant.com);
paste it in **Settings → ANT+**.

**Keyboard shortcuts**

- `Return` start a ride from home
- `Space` start, pause or resume
- `L` lap
- `N` skip the current workout step
- `↑` `↓` workout intensity ±5%
- `F` full screen (Mac)
- `Esc` leave full screen, or end the ride
- `⌘ ,` settings

## Screenshots

<p align="center">
  <img src="docs/screenshots/ride-wout-dark.png" alt="Free ride on the mountain route, Wout dark" width="900">
  <br><sub>Free ride on the mountain route · Wout, dark</sub>
</p>

<br>

<p align="center">
  <img src="docs/screenshots/ride-monolith.png" alt="VO2max workout, Monolith theme" width="900">
  <br><sub>VO2max workout · Monolith</sub>
</p>

<br>

<p align="center">
  <img src="docs/screenshots/summary.png" alt="Ride summary" width="900">
  <br><sub>Ride summary</sub>
</p>

<br>

<p align="center">
  <img src="docs/screenshots/home.png" alt="Home screen with workouts" width="900">
  <br><sub>Home</sub>
</p>

<br>

<p align="center">
  <img src="docs/screenshots/ipad.png" alt="Jonna on iPad" height="440">
  &nbsp;&nbsp;
  <img src="docs/screenshots/iphone.png" alt="Jonna on iPhone" height="440">
  <br><sub>iPad and iPhone</sub>
</p>

## Supported trainers

- **Bluetooth FTMS** (macOS, iPadOS, iOS). Tacx Neo, Flux and Flow on current firmware, Wahoo,
  Elite and most modern smart trainers.
- **Tacx FE-C over Bluetooth** (macOS, iPadOS, iOS). Older Tacx firmware.
- **Bluetooth Cycling Power** (macOS, iPadOS, iOS). Power only, no ERG.
- **ANT+ FE-C with a USB stick** (macOS). Garmin ANT USB2 or ANT USB-m. Also reads an ANT+
  heart-rate strap.

Only one app can control a trainer at a time, so close any other training app first.

## Install

Jonna is built from source with Xcode 16 or newer. The Mac app runs on macOS 14 and later;
the iPad and iPhone app on iPadOS and iOS 17 and later.

```sh
git clone https://github.com/nielsiano/jonna.git
cd jonna
open Bike.xcodeproj
```

Choose the **Bike** scheme, pick *My Mac*, a simulator or your device, and press ⌘R.

To build the Mac app and copy it into `/Applications` from the terminal:

```sh
xcodebuild -project Bike.xcodeproj -scheme Bike -configuration Release \
  -derivedDataPath build -destination 'platform=macOS' build
cp -R build/Build/Products/Release/Jonna.app /Applications/
```

Running on a physical iPhone or iPad needs your own Apple ID team under
*Signing & Capabilities*.

## Your data

Everything stays on your device. Rides are saved as JSON in
`~/Library/Application Support/Bike/Rides` on the Mac, or in the app's container on iPad and
iPhone. Custom workouts are in `workouts.json` next to them. Nothing is uploaded; a Strava export is
a file you choose to share.

## Contributing

Contributions are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) for setup, project layout, the
snapshot renderer and how to add a theme.

## License

[MIT](LICENSE)
