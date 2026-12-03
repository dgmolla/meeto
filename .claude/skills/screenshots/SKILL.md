---
name: screenshots
description: Capture Meadow screenshots at iPhone SE size and a current Pro size, on simulators this task creates and deletes. Use when a change alters what is on screen, for before and after pictures.
---

# Screenshots

Take pictures of the real app in a simulator, never of a mockup. Use two sizes: a small one (iPhone SE 3rd generation) and a current Pro (iPhone 17 Pro). For layout changes also take the largest allowed Dynamic Type.

## Rules

- Create your own simulators and delete them when done. Never boot, erase or delete a simulator you did not create.
- Save pictures outside the repository (your task's evidence folder). Do not commit them.
- Open every picture and look before you use it: nothing cut off, covered, blank or half drawn.

## Steps

1. Create simulators. List runtimes and device types with `xcrun simctl list runtimes` and `xcrun simctl list devicetypes` if a name differs.
   ```bash
   RT=$(xcrun simctl list runtimes -j | python3 -c 'import json,sys;print([r["identifier"] for r in json.load(sys.stdin)["runtimes"] if r["isAvailable"] and "iOS" in r["name"]][-1])')
   SE=$(xcrun simctl create "meadow-shot-se-$$" "iPhone SE (3rd generation)" "$RT")
   PRO=$(xcrun simctl create "meadow-shot-pro-$$" "iPhone 17 Pro" "$RT")
   ```
2. Build once for the simulator into a scratch folder:
   ```bash
   xcodebuild build -project App/Meadow.xcodeproj -scheme Meadow \
     -destination "platform=iOS Simulator,id=$PRO" -derivedDataPath "$OUT/dd"
   APP="$OUT/dd/Build/Products/Debug-iphonesimulator/Meadow.app"
   ```
3. For each simulator: boot, install, launch with `-uitest-*` arguments that reach the state (see `App/Meadow/LaunchOptions.swift`; `-uitest-reset` first for a clean profile, `-uitest-silent` to mute speech), wait a moment, capture.
   ```bash
   for D in "$SE" "$PRO"; do
     xcrun simctl boot "$D"; xcrun simctl install "$D" "$APP"
     xcrun simctl launch "$D" com.dgmolla.meadow -uitest-reset -uitest-silent -uitest-report
     sleep 3
     xcrun simctl io "$D" screenshot "$OUT/<state>-$D.png"
   done
   ```
   Largest Dynamic Type: `xcrun simctl ui "$D" content_size accessibility-extra-extra-extra-large` (reset with `large`). Dark mode: `xcrun simctl ui "$D" appearance dark`.
4. Clean up, even when a step fails:
   ```bash
   xcrun simctl shutdown "$SE" "$PRO"; xcrun simctl delete "$SE" "$PRO"
   ```

Name files `before-<state>-<device>.png` and `after-<state>-<device>.png`, with the same state, data and sizes in both, so pairs line up.
