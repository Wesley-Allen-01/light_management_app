# Handoff: custom_app_test (iOS app)

Written 21 December 2026, moving from a Claude chat to Claude Code.

## Where things stand

- The Xcode setup is finished. The SwiftUI template app ("Hello, world!") builds and runs on Wes's own iPhone 16.
- The app controls Wes's six Tuya bulbs (protocol 3.5) directly over the home Wi-Fi. No cloud, no account.
- Setup: run `python -m tinytuya wizard`, get `snapshot.json` onto the phone, and choose it in the app. **It contains the bulbs' keys, so never commit it.** The app keeps them in the Keychain.
- Keys change when a bulb is paired again. Repeat the setup then.
- To run without bulbs, add the launch argument `--simulated-lights`.

## Goal

A native iPhone app for Wes's own use, installed straight from Xcode. There is no plan to put it on the App Store.

What the app does: shows Wes's lights and light groups on one screen, and changes on/off, brightness and color. As simple as possible, with nothing else on screen.

Groups are made in the app and stored on the phone. SmartLife's own groups aren't read.

## Environment

| Item | Value |
|---|---|
| Mac | MacBook Pro 13-inch, M2, 16 GB, macOS 27.2.1 |
| Xcode | 27, from the App Store |
| `xcode-select -p` | `/Applications/Xcode.app/Contents/Developer` (correct) |
| iOS platform installed | 27.3 (some 26.5 simulators are also present) |
| Test phone | iPhone 16, iOS 27.2.1, shown in Xcode as "Wes's iPhone (2)" |
| Free disk space | About 64 GB before Xcode and the 9 GB iOS platform went on, so less now |

## Project

| Item | Value |
|---|---|
| Project and target | `custom_app_test` (created as `MyApp`, then renamed on save) |
| Bundle ID | `com.wesleyallen.MyApp123` |
| Signing team | Wesley Allen (Personal Team), free account |
| UI | SwiftUI |
| Minimum iOS | 27.0 |
| Destinations | iPhone, iPad |
| Git | Xcode shows a `main` branch |

The template's files were `ContentView.swift`, `MyApp.swift` and `Assets`. The rename may have changed file and folder names, so check them.

## Constraints

- **Keep the minimum iOS at 27.2 or lower.** The phone runs 27.2.1. The template default of 27.3 made Xcode list it as incompatible.
- **Keep the bundle ID.** The original placeholder failed to register with Apple, and a free account can only register 10 app IDs at a time, each lasting 7 days.
- **Installed builds expire after 7 days.** Running from Xcode again renews them.
- **Free signing blocks some features.** Remote push notifications, TestFlight and the App Store need the $99/year program. Check that a capability works on a Personal Team before designing around it.
- **Only the iOS platform was installed.** Don't add watchOS, tvOS or visionOS without asking, because of disk space.

## Start here

1. Confirm the setup:

   ```
   git status
   git log --oneline -5
   xcodebuild -list
   xcrun devicectl list devices
   ```

2. If the template isn't committed yet, commit it, so there is a clean point to return to.
3. Build one screen, run it on the phone, then move on.

## Build and run

These have not been run yet. They assume the scheme is `custom_app_test`, so check it against `xcodebuild -list`.

Simulator build:

```
xcodebuild -scheme custom_app_test -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath build build
```

Phone build, install and launch (phone plugged in and unlocked):

```
xcodebuild -scheme custom_app_test -destination 'generic/platform=iOS' -derivedDataPath build -allowProvisioningUpdates build
xcrun devicectl device install app --device DEVICE_ID build/Build/Products/Debug-iphoneos/custom_app_test.app
xcrun devicectl device process launch --device DEVICE_ID com.wesleyallen.MyApp123
```

Take `DEVICE_ID` from `xcrun devicectl list devices`. Add `build/` to `.gitignore`.

If signing fails from the terminal, have Wes click Run in Xcode once. macOS may ask for his login password to use the signing key.

## Only Wes can do these

- Enter passwords, sign in to his Apple Account, and accept license agreements
- Unlock the phone, and approve Trust or Developer Mode prompts on it

## Working with Wes

- Software engineer, comfortable with Python and Rust. This is his first app on this setup, so explain Swift and SwiftUI choices briefly.
- Wants pushback: point out weak ideas and problems instead of agreeing.
- Uses the Fish shell, so avoid Bash-only syntax in commands for him to run.

## Optional cleanup

- Rename the project and target. The phone already shows "Lights" under the icon.
