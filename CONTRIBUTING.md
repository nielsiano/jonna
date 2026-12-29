# Contributing to Jonna

Thanks for helping. Jonna's goal is a **simple, fast, beautiful** trainer app — every change should
keep it that way. If a feature needs a manual, it probably doesn't belong.

## Getting set up

1. Install Xcode 16 or newer (macOS 14+ to run the Mac app).
2. Clone the repo and open `Bike.xcodeproj`.
3. Pick the **Bike** scheme and a destination — *My Mac*, an iPad/iPhone simulator, or a device.
4. ⌘R. Without a trainer, use **Connect → Demo trainer**.

Building for a physical iPhone or iPad needs your own Apple ID team under
*Signing & Capabilities*. The Mac build signs locally and needs nothing.

## Project layout

| Folder | What lives there |
|---|---|
| `Bike/App` | App entry, settings, platform helpers (macOS vs iOS) |
| `Bike/Trainer` | Bluetooth (FTMS, Tacx FE-C, Cycling Power) and ANT+ USB (Mac) |
| `Bike/Ride` | Ride session, metrics, routes, ride records and TCX export |
| `Bike/Workouts` | Workout model and the built-in library |
| `Bike/Theme` | All visual styling — one `Theme` per look |
| `Bike/Views` | Screens; `Views/HUD` holds the reusable HUD pieces |
| `Bike/Debug` | Debug-only snapshot renderer |
| `design` | App icon source |

## Checking layouts without a trainer

Debug builds can render every screen, in every theme, light and dark, to PNGs:

```sh
xcodebuild -project Bike.xcodeproj -scheme Bike -derivedDataPath build -destination 'platform=macOS' build
build/Build/Products/Debug/Jonna.app/Contents/MacOS/Jonna -snapshots /tmp/jonna-shots
```

Please include before/after snapshots in pull requests that change the UI.

## Adding a theme

1. Add a `static let` `Theme` in `Bike/Theme/Themes.swift` (and a light variant in `named(_:dark:)`).
2. Append it to `Themes.all`.

No view code should need to change. If it does, the theme probably needs a new property in
`Theme.swift` rather than a special case in a view.

## Guidelines

- Keep the HUD fast: live power is pushed through `LiveMetrics` so only the power panel redraws per
  trainer packet. Don't make whole screens observe high-frequency data.
- Match the surrounding code style; small, focused pull requests are easiest to review.
- Make sure both the macOS and iOS Simulator builds succeed before opening a PR.
- Trainer protocol changes: cite the spec section (FTMS, ANT+ FE-C, Cycling Power) in the PR.

## Reporting bugs

Open an issue with your trainer model, connection type (Bluetooth / ANT+), platform and steps to
reproduce. A snapshot or screen recording helps a lot.
