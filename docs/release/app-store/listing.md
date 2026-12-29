# App Store listing and answers

Everything the captain pastes into App Store Connect for Meadow's first release, in one place.
Nothing here is submitted. Only the captain submits a build for App Review or presses Release.

Each text field below is in its own code block, headed by its limit, so `scripts/app-store/check-listing.sh` can count it.

## Decisions already made

- Kids Category, age band 6 to 8. Apple's help says the Made for Kids choice and its age range cannot be changed once App Review approves the app.
- Measurement is Apple's own reports only (App Store Connect analytics, Xcode and TestFlight crash reports). No SDK, no network call.
- No landing-page direction is chosen here. The page is not part of this listing.
- The listing leads with each child's own pace: the subtitle is "Math help at your child's pace", the promo text and description carry convenient and affordable, and the description has an AT YOUR CHILD'S PACE section. The screenshot frames still lead with the patient guide until they are remade.
- The captain's direction: never sell Meadow as "cheap". Use wording like "affordable" and try copy variations (see Copy to try).

## Text fields

### App name (30 characters)

```text name
Meadow: Daily Math for Kids
```

### Subtitle (30 characters)

```text subtitle
Math help at your child's pace
```

### Promotional text (170 characters)

```text promo
Convenient, affordable math help at your child's own pace, ages 6 to 8. The next skill opens only when they are ready. A plain weekly note for you. No ads, no accounts.
```

### Keywords (100 characters, comma-separated, no spaces after commas)

```text keywords
addition,subtraction,tutor,practice,homework,counting,numbers,arithmetic,learn,elementary,ten frame
```

### Description (4000 characters)

```text description
Meadow is convenient, affordable, tailored math help for children aged 6 to 8, and every child moves at their own pace. One short session a day at home, about 10 minutes, with a clear end. When it is done, it is done.

Meadow starts where your child is, not where their school year says they should be. It begins with a few friendly questions to find the right level, then goes one small step at a time: counting, adding and subtracting, and making 10.

AT YOUR CHILD'S PACE
- Every child follows the same 15 skills, from counting to 20 to adding and subtracting three-digit numbers.
- A new skill opens only after three new questions right, on their own.
- Not there yet? The same skill comes back next time, taught again.
- Still hard after two goes? Meadow steps back to the skill underneath and builds that up first.
- Skills already learned come back days and weeks later, so they stick.

FOR KIDS
- A bee guide reads everything aloud, so your child does not need to read to follow along.
- A wrong answer gets a warm hint and another try, never a red mark.
- Pictures for every number: dots, ten-frames and counting frames.
- Finishing the day grows a meadow of flowers and stickers. There are no coins, no ranking and no countdown clocks.

FOR GROWN-UPS
- You set the plan: a daily time and quiet hours.
- A gentle reminder for your child, and one note for you if a day is missed.
- A plain-words view of each day, and a weekly note you can share as text.
- A grown-up area behind a question a young child is unlikely to answer.

PRIVATE BY DESIGN
- No ads, no accounts, no sign-in and no tracking.
- Works without an internet connection.
- Your child's nickname and progress stay on your iPhone or iPad. Meadow sends nothing anywhere.
- Reminders are planned on the device itself.

Meadow is made for families who want steady, patient practice at home at an affordable price, without the cost of a tutoring centre. It works best as a daily habit: short, kind and finishable.

Questions or feedback? Use "Send feedback" in the grown-up area, or the support page.
```

## Copy to try

Alternates for the fields above, counted by the same script. The three `-today` blocks are the text the captain's pacing picks (MDW-214) replaced: the earlier subtitle, promo text and description. The captain picks one, or a later version swaps one in.

```text variant-subtitle-today
Affordable, tailored math help
```

```text variant-subtitle-c
Patient help, 10 minutes a day
```

```text variant-subtitle-a
Affordable math help at home
```

```text variant-subtitle-b
A kind daily math habit
```

```text variant-promo-a
Affordable, patient math help at home for ages 6 to 8. A short daily session, help instead of red marks, and a plain weekly note. No ads, no accounts.
```

```text variant-promo-b
Ten kind minutes of math a day for ages 6 to 8. The guide meets your child where they are and tells you in plain words how it went. Works offline.
```

```text variant-promo-today
Convenient, affordable math help that fits your child, ages 6 to 8. A short daily session at home and a plain weekly note for you. No ads, no accounts.
```

```text variant-description-today
Meadow is convenient, affordable, tailored math help for children aged 6 to 8. One short session a day at home, about 10 minutes, with a clear end. When it is done, it is done.

Meadow starts where your child is, not where their school year says they should be. It begins with a few friendly questions to find the right level, then goes one small step at a time: counting, adding and subtracting, and making 10. A new step opens only when your child can do the last one on their own.

FOR KIDS
- A bee guide reads everything aloud, so your child does not need to read to follow along.
- A wrong answer gets a warm hint and another try, never a red mark.
- Pictures for every number: dots, ten-frames and counting frames.
- Finishing the day grows a meadow of flowers and stickers. There are no coins, no ranking and no countdown clocks.

FOR GROWN-UPS
- You set the plan: a daily time and quiet hours.
- A gentle reminder for your child, and one note for you if a day is missed.
- A plain-words view of each day, and a weekly note you can share as text.
- A grown-up area behind a question a young child is unlikely to answer.

PRIVATE BY DESIGN
- No ads, no accounts, no sign-in and no tracking.
- Works without an internet connection.
- Your child's nickname and progress stay on your iPhone or iPad. Meadow sends nothing anywhere.
- Reminders are planned on the device itself.

Meadow is made for families who want steady, patient practice at home at an affordable price, without the cost of a tutoring centre. It works best as a daily habit: short, kind and finishable.

Questions or feedback? Use "Send feedback" in the grown-up area, or the support page.
```

## Fixed fields

| Field | Value |
| --- | --- |
| Primary category | Education |
| Secondary category | Leave empty unless the captain picks one. |
| Kids Category | Yes, age band 6 to 8 |
| Price | The captain decides (issue #43). Nothing in the app sells anything, so the first version can be free. |
| Platforms | iPhone and iPad, iOS 16 or later |
| Support URL | https://meadow-site-zeta.vercel.app/support (the `site/` support page, live on the captain's Vercel project) |
| Privacy policy URL | https://meadow-site-zeta.vercel.app/privacy (required before App Review) |
| Marketing URL | Leave empty. No landing page yet. |
| Copyright | The captain's name or company, with the year. |
| Export compliance | Not using non-exempt encryption. The app already sets `ITSAppUsesNonExemptEncryption` to NO. |
| Sign-in for review | None. There are no accounts. |

## Age rating answers

Answer the questionnaire from what the app does. Every content question is None or No: no violence, no mature or suggestive themes, no horror, no gambling or contests, no unrestricted web access, no user-generated content, no chat, no in-app purchases, no medical content.

The questionnaire also asks the In-App Controls questions. Parental Controls: Yes, because the grown-up area shows progress and sets the daily plan and quiet hours behind the grown-up question. Age Assurance: No, because the app checks no one's age.

The Kids Category choice sets the age band to 6 to 8.

## Privacy answers

Answer from Apple's own view of what the app does, and nothing more.

| Question in App Store Connect | Answer | Where it comes from |
| --- | --- | --- |
| Do you or your third-party partners collect data from this app? | No. The label reads "Data Not Collected". | Meadow runs no server and receives nothing. With iCloud sync on (a grown-up's switch, off by default), kid data is saved encrypted in the grown-up's own iCloud, which Meadow cannot read. `NSPrivacyCollectedDataTypes` in `App/Meadow/PrivacyInfo.xcprivacy` is empty. |
| Tracking | No. | `NSPrivacyTracking` is false and there are no tracking domains. |
| Third-party SDKs | None. | The app has no package dependencies beyond `MeadowEngine`, which is in this repository. |
| Required-reason APIs | UserDefaults, reason CA92.1 (the app's own saved settings). | Declared in the privacy manifest. |
| Permission prompts | One: notifications. | Local reminders only. iCloud sync adds no prompt. No camera, microphone, location, contacts or photos. |

Why "Data Not Collected" is true: Apple counts data as collected only when it leaves the device in a way the developer or a partner can read it. Meadow's nickname, age guess and progress stay in the app's own storage, or in the grown-up's own iCloud when they turn sync on: every value is encrypted there and only that Apple Account's devices, and the Apple Accounts of grown-ups it invites through Apple's share sheet, can read it. The share sheet sends text only when a grown-up taps Share the week and picks a destination. Send feedback opens a mail in the grown-up's mail app to the support address; Meadow does not send it.

Kids Category rules this meets: no third-party analytics or advertising, no links out of the app, and no purchases. The share buttons (Share the week, and Invite a grown-up while iCloud sync is on) are behind the grown-up question.

Apple's own crash and usage reports come from Apple's systems, not from Meadow, and need no answer in the label.

The lawyer's COPPA read is still pending, and it can overturn the "Data Not Collected" answer for sync. It gates the App Store build: no App Store build carries sync before it. The pilot families the captain invites may use sync once a parent signs the consent form's sync line (see [pilot security and retention](../../validation/pilot-security-and-retention.md)), so the pilot does not wait for the read, unless the build carries the family invite or grown-up alerts, which wait for every family. If a later version adds anything that leaves the device, this table and `site/privacy.html` change in the same pull request, before the build ships.

## Screenshots plan

The set is already made and lives in this folder. See [README.md](README.md) for the frames, the capture steps and the compose script.

| Device | Files | Size |
| --- | --- | --- |
| iPhone 6.9 inch | `iphone-1.png` to `iphone-8.png` | 1320 x 2868 |
| iPad 13 inch | `ipad-1.png` to `ipad-8.png` | 2064 x 2752 |

Upload order is frame 1 to 8, in the order in README.md. The first three frames are the ones shown in search, and today they carry a patient guide, help instead of red marks, and no ads or accounts. The listing text now leads with each child's own pace, so new headlines for those frames are a later step; the captain may upload the set as it is.

Before upload, the captain checks that the build on screen matches the frames (the frames show the redesigned app). Remake them with the README steps if the look has changed.

No app preview video in the first version.

## Notes for App Review

Paste into the review notes field. The captain submits; no agent does.

> No sign-in is required; there are no accounts. The grown-up area is behind a multiplication question a young child is unlikely to answer. Share the week opens the system share sheet with plain text; a grown-up chooses where it goes. Send feedback opens a mail to the support address, which the grown-up sends from their own mail app. Reminders are local notifications planned on the device. Meadow makes no network requests of its own: the only network path is iCloud sync, which is off until a grown-up turns it on, and Invite a grown-up, which opens Apple's share sheet so a grown-up can share the family's iCloud space with another Apple Account. Meadow has no analytics, ads or third-party SDKs.

## Words to avoid

Kid-facing text and the listing never say test, exam, score or grade as something done to a child, and carry no price, award, research claim or other app's name. The keywords carry no grade words either.

## Before the captain submits

1. Send feedback reaches the support address (dgmolla@gmail.com, the captain's choice in MDW-273), because App Review guideline 1.5 asks for an easy way to reach the developer. The support page does not show an address yet.
2. The privacy and support pages stay live at the addresses above. If a custom domain replaces the Vercel address, update both URLs here and in App Store Connect.
3. An Internal TestFlight build has been tried on a real device.
4. The Kids Category choice is made knowingly: Apple locks it once a version is approved. One open question sits behind it: whether a Kids Category app can also use Family Controls, which the screen-time lock and #40 depend on (see `docs/risks.md`).
5. The captain, and no agent, creates the App Store version, attaches a build and presses Submit.
