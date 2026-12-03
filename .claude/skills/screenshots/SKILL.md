---
name: screenshots
description: Capture Meadow screenshots at iPhone SE size and a current Pro size, on simulators this task creates and deletes. Use when a change alters what is on screen, for before and after pictures.
---

# Screenshots

Take pictures of the real app in a simulator, never of a mockup. Use two sizes: a small one (iPhone SE 3rd generation) and a current Pro (iPhone 17 Pro). For layout changes also take the largest allowed Dynamic Type.

## Rules

- Create your own simulators and delete them when done. Never boot, erase or delete a simulator you did not create.
- Only one simulator runs at a time on this Mac, across all projects. Every step that boots or runs a simulator holds the shared lock `$HOME/fitsy-refactor/loop/sim.lock` (via `lockf`, the same file Fitsy uses). Never change that path. Call it exactly as Fitsy does, `lockf -t 3600 <path>` and never `-k`: without `-k`, `lockf` deletes the file after each hold and creates it at the next, so the file is normally absent between holds, and mixing `-k` with holders that delete it can let two run at once. Boot, capture and shut down each simulator inside one hold, then release it before the next simulator.
- Save pictures outside the repository (your task's evidence folder). Do not commit them.
- Open every picture and look before you use it: nothing cut off, covered, blank or half drawn.

## Steps

1. Set folders. `OUT` holds only the kept pictures (your task's evidence folder); `DD` is the bulky build scratch (your temporary folder). Set `PHASE` to `before` or `after`.
   ```bash
   OUT="<evidence folder>"; DD="<temporary folder>/dd"; PHASE=before
   ```
2. Create simulators. List runtimes and device types with `xcrun simctl list runtimes` and `xcrun simctl list devicetypes` if a name differs.
   ```bash
   RT=$(xcrun simctl list runtimes -j | python3 -c 'import json,sys;print([r["identifier"] for r in json.load(sys.stdin)["runtimes"] if r["isAvailable"] and "iOS" in r["name"]][-1])')
   SE=$(xcrun simctl create "meadow-shot-se-$$" "iPhone SE (3rd generation)" "$RT")
   PRO=$(xcrun simctl create "meadow-shot-pro-$$" "iPhone 17 Pro" "$RT")
   ```
3. Build once for the simulator into a scratch folder:
   ```bash
   xcodebuild build -project App/Meadow.xcodeproj -scheme Meadow \
     -destination "platform=iOS Simulator,id=$PRO" -derivedDataPath "$DD"
   APP="$DD/Build/Products/Debug-iphonesimulator/Meadow.app"
   ```
4. For each simulator, one at a time: take the lock, boot, install, launch with `-uitest-*` arguments that reach the state (see `App/Meadow/LaunchOptions.swift`; `-uitest-reset` first for a clean profile, `-uitest-silent` to mute speech), wait a moment, capture, and shut it down before the lock is released. The shutdown runs even when a step fails. `lockf -t 3600` waits up to an hour for the lock and exits non-zero if it cannot get it; do not boot without it. The wait counts against your shell's command time limit, so give step 4 the longest limit your shell allows (over an hour); a command stopped mid-hold leaves a booted simulator outside the lock.
   ```bash
   STATE=home   # name of the state you reached
   LOCK="$HOME/fitsy-refactor/loop/sim.lock"
   export OUT PHASE STATE APP
   for PAIR in "se:$SE" "pro:$PRO"; do
     NAME=${PAIR%%:*}; D=${PAIR#*:}
     lockf -t 3600 "$LOCK" bash -c '
       D=$1; NAME=$2
       trap "xcrun simctl shutdown \"$D\"" EXIT
       xcrun simctl boot "$D" && xcrun simctl install "$D" "$APP" &&
       xcrun simctl launch "$D" com.dgmolla.meadow -uitest-reset -uitest-silent -uitest-report &&
       sleep 3 &&
       xcrun simctl io "$D" screenshot "$OUT/$PHASE-$STATE-$NAME.png"
     ' _ "$D" "$NAME"
   done
   ```
   Largest Dynamic Type: `xcrun simctl ui "$D" content_size accessibility-extra-extra-extra-large` (reset with `large`). Dark mode: `xcrun simctl ui "$D" appearance dark`. Run these inside the same locked block, after boot and before the screenshot.
5. Clean up, even when a step fails:
   ```bash
   xcrun simctl shutdown "$SE"; xcrun simctl shutdown "$PRO"; xcrun simctl delete "$SE" "$PRO"; rm -rf "$DD"
   ```

Files are named `$PHASE-<state>-se.png` and `$PHASE-<state>-pro.png`, so before and after pairs line up when you use the same state, data and sizes. Delete `$DD` when done.
