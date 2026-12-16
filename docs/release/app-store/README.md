# App Store screenshot set

Eight frames per device over one continuous meadow (the set is one picture cut in eight, so hills, clouds and
flowers run across every edge, and the guide bee flies from frame 1 into frame 2). Lead: "A patient math guide,
10 minutes a day". The screens are real captures of the redesigned app. Nothing here is uploaded: uploading to
App Store Connect is a separate, captain-approved step.

| Frame | Message | Screen |
| --- | --- | --- |
| 1 | A patient math guide, 10 minutes a day (For ages 6 to 8) | A question with the bud bar and the bee's Help |
| 2 | Mistakes get help, not red marks | The honey tile and the bee's one question |
| 3 | No ads. No accounts. Works offline. | The home meadow |
| 4 | Finishing the day grows their meadow | Done for today |
| 5 | See their day at a glance | A kid's grown-up page |
| 6 | A weekly note in plain words | The weekly report |
| 7 | You set the plan. Quiet hours keep it. | The daily plan |
| 8 | A picture for every number | The walkthrough, dots filling a counting frame |

Frames carry no price, award, research claim or other app's name. "Ages 6 to 8" and "10 minutes a day" come from
the README and `docs/lesson-plans/session-structure.md`.

Sizes: `iphone-N.png` 1320 x 2868 (6.9 inch), `ipad-N.png` 2064 x 2752 (13 inch); RGB, no transparency.

## Remake

1. Capture the raw screens on an iPhone 17 Pro Max and an iPad Pro 13-inch simulator you create (clean status
   bar: `xcrun simctl status_bar <id> override --time 9:41 --batteryState charged --batteryLevel 100 --cellularMode active --cellularBars 4 --wifiMode active --wifiBars 3`), with
   `TEST_RUNNER_MEADOW_SCREENSHOT_DIR=<raw>/iphone` (or `ipad`) and
   `-only-testing:MeadowUITests/SessionFlowTests/testCaptureAppStoreLessonFramesForReview` plus
   `-only-testing:MeadowUITests/ParentLoopUITests/testCaptureAppStoreGrownUpFramesForReview`.
2. `scripts/app-store/compose.sh <raw> docs/release/app-store` (needs Google Chrome and Pillow). On iPad the
   plan editor (frame 7) is cropped to its floating sheet first, and the status bar gets the day the frames show
   (the capture pins Saturday 9 January 2027 and writes it to `day.txt`), since the simulator's override fixes only
   the time there.

Headlines live in `scripts/app-store/compose.html`.
