# iOS parent app and screen-time lock

meadow runs on iPhone and iPad.
This doc covers the parent side of the product on iOS, and the screen-time lock.

> **OPEN: the screen-time lock is not decided.**
> Everything in the screen-time section below is research and options, not a commitment.
> Confirm later.

Source links are in [sources](../research/sources.md#ios-screen-time).

## The parent side

The parent owns the account.
The kid has a profile under it.

| Area | What the parent does |
| --- | --- |
| Account | Parent-owned account, with up to 3 child profiles in the MVP. |
| Setup | Sets the daily goal, deadline, quiet hours and reward. |
| Daily | Gets a quiet "done" summary, or one miss alert with actions: nudge, rest day, move to tomorrow, shrink goal. |
| Weekly | Sunday report: done / not-done strip, minutes, skills mastered, skills shaky, this week / next week, one thing to praise. |
| Monthly | Conference view: level against grade, progress since placement, next month's plan. |
| Help | A one-line "how to help" tip for the skill the kid is on. |

The loop itself is described in [accountability](../lesson-plans/accountability.md).

### Requirements from the App Store Kids Category

If meadow ships in the Kids Category:

- No third-party ads or analytics that send identifiers.
- Purchases and outside links sit behind a parental gate.
- So the paywall, settings and any links are behind a parental gate, and analytics are first-party only.

See [risks](../risks.md) for COPPA.

### Devices

Families in the target market often share one device.
Both setups have to work.

| Setup | Notes |
| --- | --- |
| Kid has their own iPhone or iPad | Reminders go to the kid's device. Parent alerts go to the parent's phone. |
| Shared family iPad | The app can walk the parent through Guided Access, which locks the iPad to the app for the session. It is manual, and the parent starts it each time. |

Whether the parent side is a mode inside one app or a separate companion app is not decided.
It depends partly on the Kids Category question below.

## Screen-time lock: OPEN

### The idea

Screens compete with practice.
Earn-screen-time apps such as Pickles and TimeSchool exist for this reason.
That screens are a top parent pain point is a read of the market, not a measured finding.

The proposed design on the research page is a **daily gate**:

- The parent picks apps to hold, for example YouTube or Roblox.
- Those apps stay shielded until today's session is done.
- Then they open until midnight.
- Daily time caps stay in Apple's own Screen Time settings.

### What the research found

A real lock is possible on the App Store through Apple's own Screen Time API: Family Controls, Managed Settings and Device Activity.
An approved app can shield the apps a parent picks and lift the shield when the kid finishes.
Pickles already locks apps until a kid earns minutes with math.

The catches:

- Apple must grant a Family Controls distribution entitlement.
- A parent must approve on the kid's device.
- Some things can never be blocked, such as Settings.

### Options

| Option | What it does | Locked until done? | Limits |
| --- | --- | --- | --- |
| Family Controls + Managed Settings (in meadow) | Shields parent-chosen apps or categories. The app removes the shield when the session is done. Device Activity re-applies it on a schedule, such as at midnight. | Yes | Needs Apple's Family Controls distribution entitlement. Apple's [license terms](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/) may also require Family Controls to be a primary purpose of the app, which a math tutor may not meet, so this option is not confirmed feasible. The app sees only opaque app tokens, not names. Cannot shield Settings. |
| Child authorization (kid has own device) | A parent in the same Family Sharing group approves on the kid's device. | Yes, strongest | The kid cannot delete the app or sign out of iCloud while it is authorized. Requires a Family Sharing child account. |
| Individual authorization (shared or parent's device) | The device owner approves with Face ID or passcode. | Partly | No delete or sign-out protection. Whoever knows the passcode can undo it. |
| Apple Screen Time: Downtime, App Limits, Always Allowed | The parent schedules downtime and limits. meadow can be Always Allowed so it is the only thing open. | Time-based only | Cannot read "session complete". The parent lifts limits by hand or approves an Ask for More Time request. |
| Guided Access | Locks the device to one app with a separate passcode and optional time limit. | Per session, manual | The parent starts it each time. Good for a shared iPad. |
| Focus modes and Shortcuts | User-controlled filters and automations. | No | The user can turn them off. Not a parental control. |
| MDM / supervised devices | Enterprise-style device management. | Possible, not for v1 | App Store Guideline 5.5 allows MDM for parental controls only in limited cases, with Apple's approval and strict data rules. Heavy setup. |
| Jailbreak or private APIs | n/a | No | App Review rejection. Never ship. |

### Why this is still open

1. **Apple's approval is not in hand.**
   It is unknown whether Apple will grant the Family Controls entitlement for an education app.
2. **Kids Category conflict.**
   It is unknown whether one app can be in the Kids Category and also use Family Controls.
   If not, the options are a separate parent-setup flow or a companion app.
3. **It is weakest where the target families are.**
   The lock is strongest on the kid's own device in Family Sharing.
   On a shared iPad, anyone with the passcode can undo it.
   Families who cannot afford Kumon are more likely to be sharing one device.
4. **It changes the tone of the product.**
   A lock makes math the thing standing between the kid and what they want.
   That may help the habit or sour it.
   This is a hypothesis either way.
5. **Gate vs earn-minutes is untested.**
   Earn-minutes (the Pickles model) rewards grinding.
   A daily gate rewards the habit.
   The research page suggests testing both in the pilot.

### Fallbacks that need no entitlement

- **Always Allowed plus Downtime.**
  Time-based only.
  The parent lifts it by hand.
- **Guided Access.**
  For a shared iPad, per session.

Focus modes and Shortcuts are not real locks and should not be presented to parents as one.

### What to do before deciding

- Ask Apple early about the entitlement for an education app, and about Kids Category plus Family Controls in one app.
- Ask about screens and locks in the parent interviews: would they use it, on whose device, and would they pay for it.
- Run the v1 pilot without the lock.
  The parent loop is the core bet and must work on its own.
  If the lock is added later, it should be an optional setup step, not a requirement.

### Decision needed

| Question | Owner | Status |
| --- | --- | --- |
| Ship a screen-time lock at all? | Dawit | Open |
| Daily gate or earn-minutes? | Dawit | Open, test in pilot |
| One app or a companion parent app? | Dawit | Open, depends on Apple's answer |
| Will Apple grant the entitlement? | Apple | Not yet asked |
