# Meadow: instructions for agents

Meadow is a native SwiftUI math tutoring app for elementary kids on iPhone and iPad (iOS 16+). It is an offline research MVP for families who cannot afford Kumon or Mathnasium. Many of its kids are behind or barely on track.
The repository is `dgmolla/meeto`; the app is called Meadow. Do not rename either.

## Layout

- `App/Meadow.xcodeproj`, scheme `Meadow`: the app (`App/Meadow`) and its UI tests (`App/MeadowUITests`). The project uses synchronized folders, so new files under `App/Meadow` need no project edits.
- `Packages/MeadowEngine`: the portable session engine (problem generators, tutor policy, rewards). Logic that does not need UIKit or SwiftUI belongs here, with tests.
- `site/`: plain-HTML landing, privacy and support pages, plus `robots.txt`, `sitemap.xml` and `llms.txt`, for Vercel; a new address or domain changes `sitemap.xml` and `robots.txt` together. The Vercel project `meadow-site` is linked to this repository with its Root Directory set to `site/`, so `vercel.json` applies and only `site/` is served as the website. The repository itself is public on GitHub: its code, history, issues, pull requests and Actions logs are readable by anyone, so never commit a family's details, a key or anything else meant to stay private. Every merge to `main` deploys `site/` to production at `meadow-site-zeta.vercel.app`, even a merge that changes nothing in `site/`, so a site change is public as soon as it merges. Each pull request gets a preview deployment behind Vercel's sign-in. No deploy by hand is needed.
- `docs/`: research and product decisions. Read `docs/product/engagement-vs-rigor.md` before changing anything a kid sees.
- `.claude/skills/`: `apple-design` (Apple HIG review, MIT licence) `screenshots`, and `meadow-release`. Read `apple-design` before UI work, and `meadow-release` before any upload, TestFlight or release question.

## Product rules (never break these)

These come from the captain and the product docs. They win over generic design advice.

- No coins, pressure timers, power-ups or ranking on individual problems. The game rewards finishing the day, not each tap.
- Never say test, exam, score or grade to a kid, in text or speech.
- A wrong answer is honey (warm yellow), never red. No loss language, no locks, no grey-out.
- The engine grades answers. The tutor never chats freely with a child.
- The line Bee answers a wrong tile on a step with, in practice or the teach step, is one a person read: a slip line with its `reviewed` mark in `slip-lines.json`, or a fallback named in `FixedLines.fallbackReaders`. A fallback with no such record was taken for unread although the captain had read it; the engine's step and teach sweeps now fail on an answer line with no reader. The worked step that a third same-slip tap or Help opens plays the worked example's own words, which those sweeps do not check.
- A slip line for a slip that can happen in more than one place (kept-the-ten, smaller-from-larger) carries the `place` it names in `slip-lines.json`, so it is said only for a slip that happened there: a kind-wide line naming the tens told a child who kept a hundred to look at the tens. A line for a slip that happens in only one place (tens off by one, a left-out new ten) needs no `place`: `Slip.place(on:)` gives none for it, so a tagged one would never be said on a one-tap problem.
- A right answer plays one success cue (`SuccessCue`; the files are made by `scripts/sounds/make_sounds.py`), the same for every right answer (a step that is not the last and the teach step play a softer note), and holds the green tile for `SuccessCue.holdSeconds` before the next card arrives. It is never chosen by speed, count or streak and is never shown or counted; a wrong answer is honey with Bee's line and no sound. The grown-up Sounds switch turns it off; no haptics and no shake. The held card keeps what it showed (Help, the buds, the tiles): read them from the values taken just before the tap (`shownHold`, then `heldHint` and `heldTotal`), not from the engine, which has moved on, and call `engine.cardShown()` when the next card appears so the look clock starts then. A UI test that answers more than once calls `CueHold.waitOut`, because the held card is still on screen and a tap on it lands on nothing.
- The Done screen plays `pollen-finish.wav` (3.6 s, about -21 LUFS) 0.5 s in, as the flower starts to grow, with the Sounds switch silencing the tune and not Bee; Bee reads the card 0.2 s after the tune ends, or 0.2 s after the flower starts where no tune plays (the switch is off or the player would not start), from `FixedLines.doneText`; a UI test sees the tune in the debug element `finishTune` (`sounding` only when the player really started, so launch with `-uitest-cueaudio`), then the read in `beeReadsOnArrival`.
- Every tap target is at least 44 pt. Dynamic Type has caps, so layouts must survive the largest allowed size. Every control has a VoiceOver label. Motion respects Reduce Motion.
- A 44 pt target needs its frame inside the button's label (with `contentShape`): a `.frame(minHeight: 44)` after the button only spaces the layout, and the target stays as tall as its text.
- Give that label frame `minWidth: 44` as well as `minHeight: 44`: text also shrinks at the smallest text size, where a short word such as Back is under 44 pt wide.
- Never make room for a sheet with a fixed padding under the content: a 280 pt gap pushed the talk-through past both edges of an iPhone SE. Stack the sheet under the content and let the content scroll when it does not fit.
- A `.dynamicTypeSize` cap does not reach a sheet presented from inside it, so check every sheet at the system's largest text size; a row whose controls cannot shrink (time pickers) stacks under its title there.
- A fixed-width column of text (a timeline's time beside its step) breaks words mid-character once the text grows past the column at the accessibility sizes: stack it above its label there, as `DayTimeline` does with `typeSize.isAccessibilitySize`.
- A `LazyVGrid` inside a scroll view draws only the tiles in view, so a UI test cannot find the last row until it scrolls there (the gate's answers on an iPhone SE): use a plain `Grid` for a handful of fixed items.
- Beside a title and a `Spacer`, a group of controls that cannot shrink (two time pickers) gets less than it needs, and a short `Text` between them ("to") drops to 0 pt and vanishes, even at the default text size: give the group `.fixedSize()`, with a stacked fallback (`ViewThatFits`) where the row may not fit.
- A screen that does not scroll squeezes its text into an ellipsis once it is taller than the phone, as the largest text size makes it on an iPhone SE: give it a scroll fallback, such as `ViewThatFits(in: .vertical) { content; ScrollView { content } }`.
- A full-screen scroll view whose top meets the safe area draws what it scrolls under the clock and battery: put the page's top margin outside the scroll view, as the grown-up pages do with their bar (`GrownUpPage`). A sheet starts below the status bar and needs nothing.
- A scroll view that starts right under a bar cuts its text at a plain edge there, so at the largest text size a line shows sliced in half under Done: fade what scrolls into the page before that edge: use `FadingScrollView`, as `GrownUpPage`, the gate and the first-run form do. A page that also ends over a bar of its own (the form's Save) passes `fadesAtBottom: true`, but turns it off while a text field has focus: on a small phone the keyboard leaves the focused field right at the faded edge, as the form does with `!focused`.
- A `PreferenceKey` whose `reduce` is `value = nextValue()` loses its one reading to any later sibling's default value: give it a `nil` default and keep the first reading (`value = value ?? nextValue()`).
- A scroll view clips its content at its own frame: keep a card's shadow and a button's lower edge inside it by putting the side and bottom margins in the scroll content, and only the top margin outside.
- A scroll view opens at its top, so the sheet stacked under a step left the lower row of tiles under it on an iPhone SE, a scroll away: where the page's own controls are the only way on (a step's sheet has no reply chips), rest the page at its end while the sheet is open, as `ItemScreen.restAtTheEnd` does.
- A scroll view keeps its position when its content changes: key the scroll view by the item (`.id(item.id)` with `.transition(.identity)`) so each new question opens at its top.
- The cards that open with Bee's line (the session opening, one-tap questions, and the placement start, question and done) read it through `SpeakDot`'s or `SpeakerDot`'s `arrivalKey`: `ReadsOnArrival` waits 0.3 s, then `Speaker.readOnArrival` reads unless VoiceOver is running (or `-uitest-voiceover`) or a right answer is held (`Speaker.holdsArrivals`, set by `SuccessCue.held`: the held card is the question just answered, and Bee read it over the chime when a tap came before the 0.3 s were up; a test taps in that window with `-uitest-settle <seconds>`, as `ArrivalReadUITests` does), and its key lets a card read once only: under a sheet the `reads` flag already holds the read back, and the key is for a layout swap (`ViewThatFits` in `OpenView` and `StageScreen`, at a text size change or an iPad rotation) that rebuilds a dot that may read. No test reaches that swap, so keep the key guard. The welcome, the hand-off and step questions still read from their own `onAppear` or `SessionModel.sync` and are not silenced by VoiceOver. A UI test sees an arrival read in the debug element `beeReadsOnArrival`, since every UI launch is silent. The session's Done card is the one that reads from `CloseView` itself: it calls `Speaker.readOnArrival` with the key `done` after the finish tune, not through a dot. Home stays tap-to-hear.
- A repeating animation started while a sheet or transition is still moving its view pulls parts of it away from the rest (the bee's wings floated off its body): start a loop only after the view has arrived (`Motion.arrivalWait`).
- An `.onChange` on a view that the same update rebuilds (a layout swap, a view keyed by the item) never fires, because the rebuilt view starts with the new value: hang state hooks on a view that survives, such as `ItemScreen`'s outer view, and set the state the rebuilt views animate from a main-queue turn later (`DispatchQueue.main.async`), as the Help tap and the honey and hop do: a value set in the same update as the rebuild is already there when the rebuilt view appears, so it snaps.
- A move whose start is set in `.onChange` and released in the next main-queue turn is never drawn at its start, so the dot jumped to its place: set the start with animations disabled (`Transaction.disablesAnimations`) and release it after a short delay (`asyncAfter` 0.05 s), as `SlideIn` does, and look at a recording of the move.
- A change to what the app stores, schedules or sends updates `site/privacy.html` in the same change, and `site/index.html` and `site/llms.txt` where they repeat it (no account, no network, data stays on the device), so the public pages stay true. A price decision (#43) updates those two as well.
- Local and offline except one path: no network calls, no LLM, no analytics, no third-party SDKs, no new permission prompts. Kids' data stays on the device (COPPA), unless a grown-up turns on iCloud sync (off by default, iOS 17 and later): then it also goes, every field encrypted, to the family's own iCloud through CloudKit (`App/Meadow/Sync`), and to the iCloud of any grown-up it invites through Apple's share sheet (a zone-wide read-write share, one private database for the owner, the shared database for a grown-up who joined), which is the only network path and needs no account of Meadow's own. The CloudKit code stays in the app behind `FamilySync`; MeadowEngine never imports it. Until a lawyer's COPPA read, a build may reach only pilot families the captain invites, and only to a family whose parent has ticked and signed the consent form's sync line (`docs/validation/invite-and-consent.md`; `docs/validation/pilot-security-and-retention.md`): the App Store build and any other family wait for that read. A build that carries the family invite (MDW-267) or grown-up alerts (MDW-268) waits for that read for every family, pilot families included. A Meadow server waits for the criteria there and the captain's decision, and an LLM waits for #42 (tutor policy); until then, do not add either.
- Until a lawyer's COPPA read, Invite a grown-up and joining a family from an invite exist only in debug builds (`FamilyInvites.available`): a TestFlight or App Store build shares no kids with another Apple Account, drops an invite link it opens, and names no invited grown-up in its words. Turning them on for families waits for that read (#41).
- Keep every `accessibilityIdentifier` (for example `homeStart`, `prompt`, `equation`, `streakLabel`) while its element exists. If you must rename one, update the UI tests in the same change and say so.

## Do not decide

Leave these to the captain, and do not close their issues:

- #39 a Meadow server and parent account (CloudKit comes first; `docs/product/architecture.md` says when a server goes back to the captain); #40 one app or a separate parent companion; #41 verifiable parental consent (COPPA); #42 tutor policy (LLM or scripted, on-device or server, kid voice); #43 payments and Free versus Family; #53 how "level against school year" is defined.
- The screen-time lock (stays open) and any rename.

## Do not touch

- Signing, the bundle id (`com.dgmolla.meadow`) and the team. The repo keeps automatic signing; release signing is applied only at archive time, outside the repo.
- Never commit or print keys, passwords or `.p8`, `.p12` or `.mobileprovision` files.
- Never reuse a build number. Bump `CURRENT_PROJECT_VERSION` only in a ship-hygiene or release change (the one that prepares a build for upload), never in a feature change.
- Archive, export, upload and live `asc` commands are for the Internal TestFlight group only. Release builds are made only on GitHub's Mac runners by `.github/workflows/testflight.yml`: never archive, sign or upload from a person's Mac, and never make a signing keychain there. The workflow uploads each merged build without asking first when it is the latest main with nothing unmerged, the full check (`scripts/verify.sh`) passes and GitHub's checks passed for that version (the `UI tests (...)` checks are left out, as they block nothing). A merge that only records a build (its receipt and build-number bump) is not a new build to upload. Otherwise, and for any other archive, export, upload or live `asc` command, ask the captain on a card first. Changing the signing secrets of the `testflight` environment or which branches may read them asks the captain on a card first. Never submit for App Review or press Release; only the captain does.
- The Vercel project's settings (the Git link, the Root Directory `site/`, domains, deployment protection), and deploys, rollbacks or promotions with the Vercel CLI: these change the public site, so ask the captain on a card first. With the Root Directory unset, a deploy from the repository root would serve the whole repository as the website.
- Use no Codex model.
- Do not install skills user-wide, edit `~/.claude/settings.json` or run `claude auth login`.
- Do not post to Slack.

## Build and test

`scripts/verify.sh` is the one gate command: a secrets scan, `swift test` and a build-for-testing of the app. CI runs it as the `Verify` check, and `scripts/verify.sh --ui se 2` (or `pro`, shards 1 to 4; `scripts/ui-test-shards.txt` puts each UI test class on one shard, and a new class must be added there) runs part of the UI tests on that phone as eight `UI tests` checks of their own workflow, `.github/workflows/ui-tests.yml` (one retry, only when no test failed for the app or the test: a run with no failed test, or one whose every failure was the runner failing to attach to the app). That workflow reports but blocks nothing: the TestFlight gate reads `Verify`, and an upload waits only for the Test workflow, so a failed UI test does not stop it; move the jobs into `test.yml` to make them block once the tests are steady. Run the gate, and the UI tests below, before you call a change done.

A change to any words Bee says aloud (hints, slip lines, walkthrough and stage lines, skill names) needs `scripts/voice/lines.txt` and `scripts/voice/pieces.txt` (the words between numbers) regenerated and `scripts/voice/render.py` run on a Mac, or the engine test that every fixed line has a clip fails. A change to the wording of a sentence with a number also needs `scripts/voice/sentences.txt` regenerated and `scripts/voice/render_whole.py` run (hours at full size), or the engine tests on whole sentences fail. Read `scripts/voice/README.md`.

The engine tests alone:

```bash
cd Packages/MeadowEngine && swift test
```

For UI tests, create your own simulator and delete it afterwards. Never use a simulator you did not create.

```bash
SIM=$(xcrun simctl create "meadow-$$" "iPhone 17 Pro")
xcodebuild test -project App/Meadow.xcodeproj -scheme Meadow \
  -destination "platform=iOS Simulator,id=$SIM"
xcrun simctl shutdown "$SIM"; xcrun simctl delete "$SIM"
```

Debug builds accept `-uitest-*` launch arguments (see `App/Meadow/LaunchOptions.swift`) to reach a state; release builds ignore them. `ReleaseBuildUITests` checks what only a release build hides, so it skips in a debug build: when a change touches it, run it in a Release build on a new simulator (`xcodebuild test -configuration Release -only-testing:MeadowUITests/ReleaseBuildUITests`), where it walks a fresh install itself. New engine behavior gets engine tests. A change to what is on screen gets before and after pictures from the `screenshots` skill.

The review-capture tests (`testCapture…ForReview`) skip unless `MEADOW_SCREENSHOT_DIR` is set, so the gate and CI never run them: when a change touches a flow one walks, run them with `TEST_RUNNER_MEADOW_SCREENSHOT_DIR` set as well. The placement one stayed broken unseen after first-run onboarding changed what a launch with no kids opens.

The App Store capture pins its day (`-uitest-clock-day`) as well as its hour: one taken on a Sunday added the kid page's weekly report row and ended every week strip on the capture's own weekday. When an iPad screen stops being a sheet, drop its crop in `scripts/app-store/compose.sh` too: frames 5 and 6 kept a sheet crop, and the capture's date in their status bar, after the grown-up pages became full pages.

On a grown-up tab page, a UI test that must land an element on screen moves the page with held drags no longer than the distance left, as `TapTarget.scrollOnScreen` does: one slow swipe flings, and on an iPhone SE it carried a Plan row past the top of the screen. Count what sits under the floating tab bar as off screen: the kid page's own swipe helper did not, so the largest-text miss actions test read the tab bar's words instead of Shorter today. A sheet over a sheet is the exception: there a slow drag moved the sheet instead of its content, so `TapTarget.bringOnScreen` swipes both ways. Run a test that scrolls on the SE as well as a Pro: `scripts/verify.sh` runs none, and CI runs them only as the `UI tests` checks, four shards per phone (iPhone SE on the oldest iOS the runner image has, iPhone Pro on the newest), where nothing older than that is tried.

`typeText` can return before the app has taken in every key: on a busy iPhone SE the nickname field still read "Maria Gu" as Save was tapped, and that tap saved nothing. Type with `TypedText.enter`, which waits until the field's value equals the typed text before the test taps Save or anything else.

A tap can also fill nothing: on a GitHub iPhone SE runner one of eleven taps on a tap question's dots left its dot empty, though XCTest sent it like the others, and the answer came out one short. Tap each dot until it reads Filled, as `SessionFlowTests.fill` does, and never tap a dot that already reads Filled, which empties it.

On iOS 17, on-device text recognition read nothing in a crop as tight as a short word at the smallest text size (the quiet hours "to"), yet read the same pixels with a margin around them: `ScreenText` frames each crop in its own background before reading, so keep that border.

On iOS 17.5, `tap()` on an answer tile with only its top edge above the open talk-through touched the sheet at the tile's center and pressed nothing, though `isHittable` read true; iOS 26.5 pressed it. Drag a covered one-tap answer above the sheet before touching it, as `SessionFlowTests.press` does with `TapTarget.scrollOnScreen`, which counts what sits under the sheet as off screen. A step's tiles rest above the sheet and need no drag; `StepUITests` checks that with `TapTarget.isShown`.

A UI test loop that waits for an element to appear gets a step limit and checks that the app is still running, as `SessionFlowTests.reachPractice` does: on iOS 17.5 Apple's test automation library sometimes crashes the app (a null `strcmp` in XCTAutomationSupport when the system throttles the app's logging), a stopped app answers every query with nothing, and a loop with no limit polled it for ten minutes until the run was cancelled.

Never drop a form's focus in the same tap that replaces the form: the keyboard's hide animation resizes the form as it goes, the replacement cuts those UIKit animations off, and in 2 of 120 first-kid Saves UIKit reported one started twice and stopped once, so XCUITest never saw the app idle and waited 60 s at every later step. Replace the form with its field still focused, so the keyboard leaves with it and nothing animates, and drop focus only when the form stays (an error), as `FirstKidForm.save` does.

`CKSyncEngine` posts `didFetchChanges` after a failed fetch too, and the event carries no error: with no Apple Account it followed the account check and turned "Sign in to iCloud" into "On. Last checked", so `CloudFamilySync` reads the account again before it says sync is up to date. The UI test of that runs the real sync, which reaches nothing only on a new simulator with no Apple Account, and waits for the debug element `icloudFetchesDone` before it reads the line. It waits for that marker only from iOS 26.5, where the engine was seen to make the fetch: on iOS 26.2 the engine logged "skipping account update for matching accounts" and made no fetch, so the marker never came; there the test waits for the account check's line instead.

A build with `CODE_SIGNING_ALLOWED=NO` carries no entitlements, and CloudKit stops an app without its iCloud entitlement as soon as sync turns on (a breakpoint trap, logged as "your process must have a com.apple.developer.icloud-services entitlement"), so the real-sync UI test read "Application is not running" after the switch tap. Run UI tests with the simulator's own signing (Sign to Run Locally, which uses no provisioning profile); `verify.sh`'s unsigned build-for-testing only proves the code compiles.

A stand-in that changes state on a timer races any read of the state before it: `-uitest-accountlost` turns sync off 1.5 s after it connects, and on GitHub's macOS runners the account-gone test read the switch about 1.9 s after the tap and found it off. Wait for the state the timer leads to, never read the one it replaces.

A simulator has no Mail app: `openURL` with a `mailto:` URL fails there and Meadow stays in front, so a Send feedback test that waited for the app to go to the background failed on every simulator run and merged unrun. A UI test sees such a press by a debug marker set in `openURL`'s completion, as Send feedback's `feedbackMailHanded` does.

`exists` and then `label` are two queries, and the next card can take the element away between them: on GitHub's runners a step gave way to a one-tap card after `stepPrompt` read present, and the label read failed the test instead of reading it gone. Read an element the next card can take away in one query, with `Shown.label`. To wait until it changes, wait for the old one to go, matched by its identifier and its words (`waitForNonExistence`), as `FadeUITests.play` does: on a GitHub runner a read of the prompt just after it had gone retried, the test then stalled 16 s, and the wait timed out past its deadline though the step had moved on.

`isHittable`, or a `hittable` predicate, asked of an element still off screen can fail the test with "Activation point invalid" instead of reading false, as a flower did before the meadow scrolled to today on a GitHub runner: ask it only once the element's frame is inside the window, as `Shown.waitInView` does.

Three wrong answers pause the grown-ups gate for 15 s, and on GitHub's runners reading the paused gate at the largest text size took longer than that, so the gate went back to a question mid-read: a test that reads the paused gate launches with `-uitest-gatepause`.

A switch can still read its old value right after a tap that landed on it, as the family sync switch did on a GitHub runner: wait for the value the tap leads to, as `Shown.waitForValue` does.

On a busy GitHub runner the app showed its blank launch screen 28 s after launch, after XCTest had found it idle, and a gate stayed on screen 7 s after its Cancel was tapped, so the next taps landed on the gate. Give the wait for the first screen a long timeout (`FamilyInviteUITests.firstScreen`). Wait for a closed screen to go before tapping what was under it. Start a check that something does not appear only once the app has drawn.

## How to work

- One pull request per slice, small enough to review on its own, from fresh `main`.
- Done when: the engine tests and UI tests pass, the checks on the pull request are green, and every product rule above still holds. Pushing is not done.
- Write for a stranger in commits and pull request text: no local paths, computer names or account names.
- Commit titles read `type(scope): summary` with feat, fix, chore, test, refactor, docs or perf.
- When a mistake teaches something, add one line to the matching section of this file so the next agent does not repeat it.
- Name every local notification for a kid in `Reminders.IDs` (MeadowEngine): removing a kid cancels only the names listed there, and launch re-plans only kids still in the book, so a removed kid's stray reminder fired for days.
- Keep the kid book in `ProfileStore`'s file (MeadowEngine), never in UserDefaults: UserDefaults puts a write on disk only later, and an app reinstalled in that window opened with a removed kid back.
- Never compare two runs of the adaptive check by their shown counts: each run shows only the skills it asked and infers the ones beneath, so a behind kid's re-check from the age guess read zero gain after learning two skills. Count what the later run showed beyond everything the first found (`ChildProfile.recheckGain`), and start the re-check where the first run started the kid (`PlacementEngine.recheck`).
- A list the sync merge rebuilds sorts by something its records carry that the phone making them already follows, never by a random uid: sorted by uid, a phone that merged one day's two sessions listed them the other way round from the phone that finished them. A day's sessions and stickers sort by `placeInDay`, and a new one takes `nextPlace` (one more than the highest place held, not the count), so a phone holding only part of another phone's day still puts its own last.

- A walkthrough plays on its own clock, and its caption is not on screen while the page holds on the child's step: a UI test waits for `walkPause`, then `WalkWait.forTheEnd`, never for `walkCaption` or a Next button. A silent launch runs the clock 40 times faster; `-uitest-walkrate 1` plays in real time for a test that looks at a moment of it.
- A UI test that reads a label at every beat (the big number counting up) runs the walkthrough's clock slower than real time, such as `-uitest-walkrate 0.25`: one label read can take as long as a beat, and at full speed the poll missed the first number. Even then a poll sees only the beats it lands on: on a GitHub runner one read took 2.4 s and the first crossed-off reading was 4 ones, so such a test checks the order it sees, and the engine tests own each beat (`WalkBlocksTests`).

## Review points

A reviewer of a Careful change checks these before anything else:

1. Kid safety: no new wording or visual that a child could read as a test, a score, a penalty or a comparison with other kids; no red for wrong; no timers.
2. Accessibility: 44 pt targets, Dynamic Type at the largest allowed size on an SE-size screen, VoiceOver labels, Reduce Motion.
3. Offline: nothing reaches the network except iCloud sync, which is off until a grown-up turns it on (and, for a pilot family, only after the signed sync line); no SDK, no permission prompt, no new data leaves the device, and nothing but encrypted kid values goes to iCloud.
4. Scope: no signing, bundle id or team changes in any change; a build-number bump only in the ship-hygiene or release change.
