# Architecture

This is the first technical doc for meadow.
It decides the platform and the shape of the app.
It does not decide anything the product docs leave open.
Where something is unknown, it says **open** and names who decides.

Nothing here is code.
App code and the Xcode project wait until this doc has merged.

## Decided and open

| Item | Status | Who |
| --- | --- | --- |
| Swift and SwiftUI, one Xcode project | Decided Dec 1, 2026 | Dawit |
| Android later, not now. Keep the pedagogy engine portable. | Decided Dec 1, 2026 | Dawit |
| E2E tests on the iOS Simulator with XCUITest | Decided Dec 1, 2026 | Dawit |
| Talk-through tutor policy: constrained or open, on-device or server, kid voice, transcripts | **Open** | Dawit |
| Hints are written by an LLM, not a fixed tree (the model never grades, never states the answer, never marks Passed). Whether any hint is free-form stays open. | Direction stated Dec 1, 2026 | Dawit |
| Item types are small reusable building blocks, so a new lesson is content data | Decided Dec 1, 2026 | Dawit |
| Long-form response: whether a kid ever types or writes free text | **Open** | Dawit |
| One app with a parent mode, or a separate parent companion app | **Open** | Dawit, depends on Apple |
| Backend | **Open**, decide before the parent loop is built | Dawit |
| Screen-time lock | **Open** | Dawit |

## 1. Platform

- iPhone and iPad, SwiftUI, one Xcode project.
- iPad uses the same flows as iPhone.
  Layouts adapt with size classes.
  There is no separate iPad product.

### Portable vs iOS-only

| Portable engine (pure logic) | iOS only |
| --- | --- |
| Item generators and answer checking | SwiftUI screens |
| Hint ladder state and tutor policy | Audio playback |
| Do-it-alone rules | Local notifications and push |
| Skill states and the skill graph | StoreKit |
| Daily plan builder | Parental gate |
| Spaced review scheduling | Any future Screen Time code |
| The parent sentence | |

- The engine has no SwiftUI or UIKit imports.
  It sits behind a clear boundary.
- Skill, item and hint content ship as data files, for example JSON, not Swift code.
  Android can later reuse the content and port or share the logic.
- Suggested shape: the engine is a Swift Package inside the one Xcode project.
- No cross-platform sharing technology is chosen here.
  That is a later decision.
  React Native, Expo, Flutter and Kotlin Multiplatform are all out of scope for now.

```mermaid
graph TD
  UI["SwiftUI screens: kid session, meadow, parent mode"] --> ENG
  UI --> PLAT["iOS services: audio, notifications, StoreKit, parental gate"]
  ENG["Engine package: session, items, hints, tutor policy, skill graph, plan, review"] --> CONTENT["Content data: skills, item banks, tutor material"]
  ENG --> STORE["Local store: child profile, skill state, practice record"]
  PARENT["Parent module"] --> ENG
  SYNC["Sync, later"] --> STORE
  LOCK["Screen-time module, only if approved"] -.-> ENG
```

## 2. App shape

- One app with a parent mode, or a separate parent companion app, is **open**.
  See the Decision needed table in [iOS parent app and screen-time lock](ios-parent-app-and-screen-time.md).
- The parent side is its own module, so either answer works.

### Kids Category constraints

From [iOS parent app and screen-time lock](ios-parent-app-and-screen-time.md) and [Risks](../risks.md):

- No third-party ads or analytics that send identifiers.
  First-party analytics only.
- Purchases, outside links and settings sit behind a parental gate.

### Parental gate

- One shared component.
  Every place that needs a gate uses it.

### Devices

Both setups must work, as in the Devices table of [iOS parent app and screen-time lock](ios-parent-app-and-screen-time.md).

| Setup | Architecture implication |
| --- | --- |
| Kid has their own device | Kid reminders are local. Parent alerts reach another device, so they need a server. |
| Shared family iPad | A session and the local child profile work on one device with no server and no network. The parent account, sync and alerts need a connection and attach when the device is online (see section 6). A Guided Access walkthrough is the fallback that needs no entitlement. |

## 3. Session engine

The engine owns items, skill state, the hint ladder, the do-it-alone check and "done".
Screens render engine state and send the kid's input back.
There is no pedagogy logic in views.

### The six parts as engine states

From [Session structure](../lesson-plans/session-structure.md).

| Part | Engine state |
| --- | --- |
| Open | `open`: today's skill, problem count, audio and picture |
| Warm-up from yesterday | `warmUp`: due review items and placement confirming items |
| Teach, only when needed | `teach`: up to four examples that fade backward (watch, finish the last step, finish the last two); the fade level is kept per skill in its record |
| Practice | `practice`: items, the hint ladder |
| Do-it-alone check | `doItAlone`: no hint state exists |
| Close | `close`: "done", the streak, the parent sentence |

### Hint ladder

A wrong answer does not show the solution.
The ladder is: narrower hint, narrower still, worked example, then a retry of the **same item**.
The engine tracks the rung.
A wrong choice is built from a named slip, and its line follows that slip: the first tap of a slip gets a line that points where to look, the same slip again gets a line that names it, and the third same-slip tap opens the worked example (a mix of slips reaches it on the fourth turn).
On the five bigger adding and taking-away skills (`StepList` in the engine), a tap whose slip names a place does not wait for the third tap: it opens the problem's steps at that place, and the opening tap counts as the first tap of its slip: the same slip on the step gets the line that names it, and the third tap of that slip, counting the one that opened the steps, shows that one step on a nearby example.
The first two practice problems of a new or shaky skill start in steps, and the worked example of these skills is built from the same step list, so the two never disagree.
Steps never appear in the warm-up or the do-it-alone check.
The lines are reviewed text in the engine's `slip-lines.json`, at most 12 words, and a line is spoken only once its `reviewed` mark names who read it.
A wrong tile with no reviewed line of its own (a near-miss filler), or whose line would say the answer, gets a fallback line a person also read: `FixedLines.fallbackReaders` names who read each by its exact words, and engine tests fail when the line Bee answers a wrong tile on a step with, in practice or the teach step, is one no person read.
The worked step that the third same-slip tap or Help opens plays the worked example's own words, which those tests do not check.
A line that names a place (`place`, such as "Did the tens go down by one ten?") is said only for a slip that happened there. On a take-away, smaller-from-larger happened in the first place whose top digit is smaller than the one under it, and kept-the-ten in the place above it, so 652 − 381, which trades only a hundred for ten tens, hears the tens and hundreds lines. A slip on a step happened in the place the step lights.
A wrong tap faster than a tenth of the child's usual time for that kind of problem, counted from when Bee stops speaking, gets the look-first line instead.
The Socratic rungs are written by the tutor policy (section 4), not by a fixed script.
The screen shows what the engine says.

### Rules

- A deterministic math engine generates every problem and checks every answer.
  AI never grades, never states the current item's answer, and never marks a skill Passed.
  The split is in section 4.
- Item generation is seeded, so runs are repeatable.
- A session is sized in problems, not minutes.
- What happens when a kid quits mid-session is still open (see Open questions in [Session structure](../lesson-plans/session-structure.md)).
  The engine keeps session state serializable, so either answer is possible.
- The engine is testable with plain unit tests on the Mac, without the Simulator.

### Item types

An item type is a building block the engine knows how to present, answer-check and hint.
A lesson is built from item types, so new lessons plug in as data.

| Item type | Content shape | How the kid answers | How the engine checks | In the hint ladder and talk-through | Renderer | v0 |
| --- | --- | --- | --- | --- | --- | --- |
| Multiple choice | A prompt, objects to show, 2 to 4 choices, the correct choice | Taps one choice | Compares the choice id | The tutor asks about the prompt and objects, never the choice. Retry shows the same choices. | `ChoiceItemView` | In v0 (the `7 + ? = 10` tiles) |
| Number answer | A prompt and the correct number or numbers | Taps a number or fills a digit pad | Compares numbers exactly | Same as multiple choice, and the tutor never states the number | `NumberItemView` | Later. The v0 mockups use choices and touch, not a digit pad. |
| Tap, count or manipulate objects | A workspace (for example dots) and a target state | Touches or drags objects | Checks the final workspace state | The tutor can ask the kid to act on the workspace; the engine sends the workspace state back as context | `WorkspaceItemView` | In v0 (touch the empty spots) |
| Constructed or long-form response | A prompt and a way to judge a worked answer | Writes or builds a longer answer | Not defined yet | Not defined yet | Not defined yet | **Later. Open, see below.** |

The table fixes the same five things for every item type (renderer names are placeholders): content shape, how the kid answers, how the engine checks, how it sits in the hint ladder and the talk-through, and which one SwiftUI renderer shows it.
Screens contain no checking logic.
The catalog starts small on purpose.

### Plug-in rule

- A new lesson or skill is **content data**: the skill node, its prerequisites, the item-type ids it uses, generators or item banks, tutor material, and the do-it-alone spec.
- Adding a lesson needs no new engine scoring and no new session-flow code.
- A **new item type** is the extension point.
  It needs engine support, one renderer and tests.
- A skill points at item types, not at custom screens.
  The meadow (section 5) shows skills, so it needs no change for a new lesson either.

### Constructed response: open

A long-form or constructed answer may conflict with two current rules: the kid does not type free text (see the tutor v0 default in section 4), and Kids Category and COPPA limits on free-text child data (see [Risks](../risks.md)).
Options, none chosen: a kid-built answer inside a constrained workspace, a later and parent-facing format, or a later age band.
**Open for Dawit.**

## 4. Socratic talk-through tutor

Added Dec 1, 2026 by Dawit.
When a kid is stuck, they can talk it through with a tutor, and it fits inside the session, not as a separate chatbot screen.

### What is deterministic and what is not

Stated by Dawit, Dec 1, 2026: hint trees should not be deterministic. That is where the LLM comes in.

| Stays deterministic | LLM | Never the LLM |
| --- | --- | --- |
| Problem generation, the correct answer, checking the kid's answer, skill and mastery state, the do-it-alone check | The Socratic hint or talk-through after a miss and from the bee's Help button: what to ask next, how to phrase it, narrower after each miss | Grading, stating the current item's answer, deciding Passed or mastery |

This **changes** the earlier AI rule that AI only picks and phrases hints from reviewed hint trees.
See section 12.
The wrong-answer path is unchanged: the solution is never shown, and the tutor digs in Socratically.

### Where it sits

- Inside the practice step's hint ladder.
- It opens from the existing hint zone of the three-zone screen (problem, hint button, progress).
- It stays on the same item.
  It never leaves the session, has no menu, and returns to retrying the same item.
- Not available in the do-it-alone check, where there are no hints.

### Order

1. Talk-through turns are the Socratic part of the ladder: one question at a time, narrower after each miss.
2. Then the worked example.
3. Then the kid retries the same item.

### Rules the tutor keeps

- It must not reveal the answer.
  The engine knows the answer, and the tutor never states it.
- The engine, not the tutor, decides whether an answer is correct.

### Conflict, not resolved here

The README, the AI rules in [Engagement vs rigor](engagement-vs-rigor.md) and the COPPA and AI sections of [Risks](../risks.md) say AI only picks and phrases hints from reviewed hint trees, and that there is no open chat with the child.
LLM-written hints change the first rule.
A free-form talk-through also touches the second.
**The tutor policy is open, for Dawit.**
Those three docs are not edited in this PR.
What, if anything, still constrains the LLM is also open: the engine-known answer it must not state, the skill and item context, the kid's last answer, and perhaps a reviewed set of strategies or misconceptions instead of a scripted tree.

### Proposed v0 default

This is a proposal.
It stays inside the current rules.

- Tutor turns are spoken and shown.
- They are written by the tutor policy from the context in the next subsection: Socratic, one question at a time, narrower after each miss.
- The kid answers each turn by tapping a choice, a number, or manipulating objects.
- No free text and no recorded child voice is captured.
- Where the tutor policy runs (on the device or on a server) and what happens without a connection are open, see below.

### Tutor context from the engine

The engine, not the model, supplies the context.
It includes at least:

- The current item: the question as shown, the skill, and the objects or workspace state on screen.
- The kid's attempts on this item, in order, each already checked wrong by the engine.
- Prior tutor turns on this item (the questions asked and the kid's replies), so the tutor narrows instead of repeating.
- The engine-known correct answer, **as a do-not-state constraint**, not something to read out.

The tutor uses this to guide toward understanding Socratically, one question at a time.
It never shows or says the current answer, and the engine still grades.

This context is child practice data (attempts and replies) if it leaves the device.
Whether it may leave, and how long it is kept, is open and falls under the COPPA rules in [Risks](../risks.md).

### No connection

A session must still run fully offline (section 6).
If hints need a model that is not on the device, there is no model-written hint without a connection.
What the kid sees then is **open**.
Candidate behaviors, none chosen: the same ladder with authored hint templates as a fallback policy, a short "I'll help when we're online" with the worked example only, or an on-device model so it never arises.

### Options beyond v0, none chosen

| Option | COPPA | Kids Category | Offline | Accuracy |
| --- | --- | --- | --- | --- |
| (a) Kid speech, transcribed on-device, mapped to choices | Child speech is likely child data even if only transcribed, so the consent and retention rules apply; counsel to confirm | Open question | Works if transcription is on-device | Mapping to choices keeps the engine in charge |
| (b) A server LLM, constrained by the engine-supplied context | Child input leaves the device; verifiable parental consent first; no third-party SDK may receive child data | Open question | Needs a connection | LLMs make arithmetic mistakes, so it must be constrained and the engine must check |
| (c) An on-device model | Child data stays on the device; retention still applies | Open question | Works offline | Same arithmetic risk; the engine must check |

COPPA points above refer to [Risks](../risks.md): free-text child data, verifiable parental consent before any child data, no third-party SDKs receiving child data, and a retention policy.
No vendor is chosen.

### Audio

The tutor speaks because pre-readers cannot read well (see the design constraints in [Engagement vs rigor](engagement-vs-rigor.md)).
**Decided for the fixed lines:** Bee's fixed lines are made ahead of time on a Mac with an open voice model, checked by transcribing each clip back, and shipped in the app as AAC clips (`scripts/voice`, `Packages/MeadowEngine/Sources/MeadowEngine/Clips`). One voice speaks a whole line: the app plays clips only when every sentence of the line has one, and otherwise reads the whole line with the phone's own voice. The captain chose that Bee takes over all at once, so the clips shipped before they were switched on; with numbers recorded and the nickname greeting covered, `SpokenClips.recordedVoiceIsLive` is on. Numbers 0 to 999 are recorded in two tones (still going, and ending a sentence) and joined to short template clips (`pieces.txt`) with a 60 ms gap; a number with no clip sends its whole line to the phone voice. No model, network call or permission enters the app. Every nickname is greeted with a recorded "Hi there!" for now: no name clips ship for now. The hand-off screen speaks only its greeting line and keeps its title on screen, and the kid's nickname never leaves the device or reaches a model.
Still open, with the tutor policy (#42): audio for model-written hints, which no clip can cover.

| Source | Trade-off |
| --- | --- |
| Pre-recorded | Best voice quality and fully reviewable. Every line must be recorded, so it only fits authored fallback lines, not model-written hints. |
| On-device text-to-speech | Works offline and covers any text. Voice quality is lower. |
| Generated | Most flexible. Needs a service and the consent rules above. |

### Engine seam

- A `TutorPolicy` protocol in the engine.
  It can be the LLM policy or an authored fallback policy.
  Policies can be swapped without touching screens or scoring.
- The engine owns correctness.
  It never takes the tutor's word for an answer.
- Tutor turns are logged as part of the practice record, which the parent loop and review need.
  Logging stays within the COPPA minimum.

## 5. Skill graph as a meadow of flowers

Added Dec 1, 2026 by Dawit.

- The dependency graph from the Draft map in [Skill map](../lesson-plans/skill-map.md) is shown to the kid as a meadow of flowers.
- Each skill is a flower.
  Prerequisites are visible paths, for example "count to ten", then "make ten" depends on it.
- It is a key progress surface for the kid.

### This changes the earlier direction

Issue #10 and `mockups/10-skill-progress.html` said the kid sees only the current skill and no graph.
From Dec 1, 2026 that is replaced.
The mockup refresh will update the mockup.

### Rules that stay

- No ranking, no leaderboard, no comparison to other kids.
- Level against school year stays parent-only (see "What the parent sees" in [Skill map](../lesson-plans/skill-map.md) and the monthly view in [Accountability](../lesson-plans/accountability.md)).
- A skill not yet checked by placement or practice is **never** shown as passed.
  "Not checked yet" is its own visual state.

### States

Visual states map one to one to the states in [Skill map](../lesson-plans/skill-map.md), plus "not checked yet".
The growth names are suggestions.
The mockup refresh decides the look.

| Skill state | Suggested metaphor |
| --- | --- |
| Not checked yet | A seed packet, not planted |
| Locked | A seed in the ground |
| Current | A bud |
| Passed alone | A bloom |
| Mastered | A full flower |
| In review | A flower being watered |

A failed cold recall moves a flower back to current without anything looking lost or punished.

### Data model

| Entity | Fields | Kind |
| --- | --- | --- |
| Skill | id, kid-words name, parent-words name, prerequisites, item generator id, item-type ids, tutor material id, do-it-alone spec, review schedule | Static content, versioned, shipped with the app |
| SkillState (per child) | state, last check date, review due date, evidence | User data |

Thresholds stay unset.
The skill map says they should be tuned in the pilot.

### Open and scaling

- Whether the parent also sees the meadow, or only plain words, is **open**.
- The draft map has 15 named v1 nodes plus later tracks.
  The view shows only the v1 track and the near frontier at once.
  iPad supports pan and zoom.
  The kid's current flower is always centered.

## 6. Data, offline and sync

- A parent-owned account with up to 3 child profiles in the MVP (see MVP scope in [Validation and go-to-market](../validation-and-go-to-market.md)).
- The child has a profile, not an account (see [Risks](../risks.md)).
- The parent account is created during parent setup, which needs a connection once.
  After that, a session needs neither the account nor the network: the child profile lives on the device, and the account and profile link when the device is online.
  Until then, nothing leaves the device.
- Minimum child data: nickname, age guess, practice record.
- **A session runs fully offline.**
  That covers the engine, content and the session's audio.
- Practice records queue locally and sync later.
- Verifiable parental consent comes before any child practice data is collected or synced.
  The method is open for counsel (see [Risks](../risks.md)).

### What needs a server

| Needs a server | Does not |
| --- | --- |
| Parent account | The session itself |
| Cross-device sync, kid device to parent phone | Kid reminders, which are local notifications |
| Parent push alerts | Placement and the do-it-alone check |
| Weekly and monthly reports, if computed server-side | |

### Backend

**Open**, to decide before the parent loop is built.
No choice is made here.

| Option | Shared iPad and two-device cases | Android later |
| --- | --- | --- |
| CloudKit | Natural for Apple devices on one family. Tied to Apple accounts. | Apple-only, so Android would need another path. Not decided. |
| A first-party backend | Works for any device mix. More to build and run. | Works the same. |

## 7. Notifications

As specified in [Accountability](../lesson-plans/accountability.md).
This doc adds no new notification types.

| Notification | Delivery |
| --- | --- |
| Kid reminder | Local, on the kid's device |
| Quiet done summary or daily digest | Server push to the parent |
| Miss alert with four actions (nudge, rest day, move to tomorrow, shrink goal) | Server push to the parent. The nudge needs a push to the kid's device on another device. |
| Two-misses adjustment | Server push to the parent |
| Sunday report and monthly view | In-app, delivered as the quiet digest, never as an alert. A proposal: it does not count as the one alert a day, and a miss alert on the same day takes precedence. |

At most one alert a day to the parent, and only when action is needed.
Timing and wording are a design proposal to test.

## 8. Screen-time lock: OPEN

- v1 must work without it (see [Validation and go-to-market](../validation-and-go-to-market.md) and [iOS parent app and screen-time lock](ios-parent-app-and-screen-time.md)).
- It is not designed as committed.
- The only seam named here: a separate module or target boundary where Family Controls, Managed Settings and a Device Activity extension would live if Dawit says yes.
  It is fed by a "today's session is done" event from the engine.
- No entitlement is assumed.
  Apple has not been asked yet, and whether Kids Category and Family Controls can share one app is unknown (see "Why this is still open" in [iOS parent app and screen-time lock](ios-parent-app-and-screen-time.md)).
- Family Controls cannot be meaningfully tested on the Simulator in the normal way.
  If it is built, verify it on a device.

## 9. v0 slice

The first build slice, after this doc merges.
This is a proposal.

In v0:

- The engine package with 2 or 3 skills from the v1 track (for example count to 20, parts of 5, make 10) as content data.
- One kid profile stored locally on the device.
  v0 is a development build that runs on synthetic practice data and sends nothing off the device.
  The parental consent flow comes before any real child practice data is collected or synced (see section 6).
- The six-part session for those skills, with the hint ladder and the talk-through behind the `TutorPolicy` seam (tap answers).
  v0 has no server, so which policy runs in v0 (an on-device model or the authored fallback) is open, see section 4.
- The item types marked in v0 in section 3.
- The do-it-alone check.
- The close with the parent sentence.
- The meadow view for those skills.
- Offline only.

Out of v0: accounts, sync, a server, parent alerts, payments, placement beyond a stub, and the lock.

Each v0 item will be its own lane issue later.
This doc does not create them.

## 10. Testing

| Layer | How |
| --- | --- |
| Engine | Unit tests (XCTest or Swift Testing) with `swift test` or `xcodebuild test` on the Mac |
| UI | XCUITest on the iOS Simulator, with `xcodebuild test -destination 'platform=iOS Simulator,...'` |
| Visual | SwiftUI previews while iterating. Simulator screenshots compared by eye against `mockups/` in PR review. |

First UI flows:

1. Complete a session on the correct path.
2. Wrong answer, hint ladder, talk-through, worked example, retry the same item.
3. The do-it-alone check has no hint button.
4. The meadow shows "not checked yet" and never shows an unchecked skill as passed.

Other rules:

- Every interactive element gets an accessibility label.
  XCUITest finds elements by those labels.
  That also gives VoiceOver support, which matters for a kids app.
- Item generation is seeded, so tests are repeatable.
- The HTML mockups in `mockups/` are the visual reference, not shared code.
  One exception: the kid skill screen in `mockups/10-skill-progress.html` on `main` still shows the older no-graph direction.
  The meadow map in the open mockup refresh (issue #16, PR #18) replaces it and is the reference for that screen.
- Whether the review runner should later screenshot Simulator runs is a later issue.
  The runner is not changed here.

## 11. Non-goals

- An Android app now.
- React Native, Expo or Flutter.
- Open chat with the child as a committed feature.
- AI grading.
- Contests, leaderboards and pods.
- A store or mini-games inside the session.
- Coins, pressure timers or power-ups per problem.
- The screen-time lock as committed.
- A backend vendor choice.
- Multiplication and later tracks in v0.
- Any app code or Xcode project in this PR.

## 12. Decisions this doc changes or reopens

| Decision | Change | Doc that still states the old rule |
| --- | --- | --- |
| Talk-through tutor | Reopens "no open chat with the child". **Open for Dawit.** | [README](../../README.md), [Engagement vs rigor](engagement-vs-rigor.md), [Risks](../risks.md) |
| Kid sees the skill graph as a meadow | Changes issue #10 and `mockups/10-skill-progress.html`. Decided Dec 1, 2026. | `mockups/10-skill-progress.html`, [Skill map](../lesson-plans/skill-map.md) |
| Swift, SwiftUI and XCUITest | Decided Dec 1, 2026 | None |
| Hints are written by an LLM, not a fixed hint tree | Changes the AI rule that AI only picks and phrases hints from reviewed hint trees. Stated by Dawit, Dec 1, 2026. The tutor policy is still open. | [Engagement vs rigor](engagement-vs-rigor.md) (AI rules), [Risks](../risks.md), [README](../../README.md) |
| Item types as building blocks, lessons as data | New. Decided Dec 1, 2026. | None |

A later docs PR can update the docs in the right-hand column.
A mockup refresh will update the mockups.

## 13. Open questions for Dawit

1. The tutor input mode and AI policy.
2. Server or on-device for the tutor.
3. One app with a parent mode, or a companion parent app.
4. The backend.
5. Does the parent see the meadow too.
6. The screen-time lock.
7. Audio for model-written tutor lines. (Fixed lines are decided: clips made ahead, phone voice as fallback.)
8. What happens when a kid quits mid-session.
9. Constructed or long-form response: does a kid ever type or write free text, in what workspace, and at what age.
10. What still constrains the LLM (answer, item context, last answer, reviewed strategies) and whether any hint is ever free-form.
11. What the kid sees when a model-written hint is not available offline.
12. Whether tutor context (attempts, replies) may leave the device, and its retention.
