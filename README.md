# meadow

meadow is a gamified math tutoring app for iPhone and iPad, built for elementary school kids.
It covers arithmetic fundamentals through basic algebra.
It is for families who cannot afford Kumon, Mathnasium or Russian School of Math.
Most of the kids it serves are behind or barely on track.

This repository holds the app (native SwiftUI, iOS 16 and later), its portable session engine, and the product docs.
The app is a local, offline research MVP: no accounts, network, analytics or third-party SDKs.

## The problem

Structured math help works, and it is priced out of reach for most families.

- Kumon costs $120-$210 per subject per month, and Mathnasium costs $350-$560 per month ([Kumon price guide](https://www.ruvimo.com/blog/kumon-cost-price-guide), [Mathnasium and RSM cost comparison](https://beyondgradestem.com/guides/how-much-kumon-mathnasium-and-rsm-cost/); see [competitors](docs/research/competitors.md)).
- Top-decile households spent $7,655 per child on developmental spending in 2024, against $575 in the bottom quarter ([Sociological Science, 2026](https://sociologicalscience.com/download/volume-13/october/SocSci_v13_1179to1203.pdf)).
- 24% of US 4th graders scored below NAEP Basic in math in 2024 ([NAEP 2024](https://www.nationsreportcard.gov/reports/mathematics/2024/g4_8/?grade=4)).
- Tutoring has a pooled math effect of about 0.27 SD, larger at 3 or more sessions a week ([Nickow, Oreopoulos & Quan, 2024](https://journals.sagepub.com/doi/10.3102/00028312231208687)).
  Dosage and consistency are the active ingredients.

Cheap apps are fun, but kids drift.
Centers enforce a daily habit, but cost $170-$500 a month.
The gap is accountability, not content.

## Strategy

**Positioning:** Kumon-grade daily practice and a patient tutor, for a target price under $15 a month (an untested hypothesis, see [validation](docs/validation-and-go-to-market.md)), with progress the parent can see every day.

1. **Start narrow.**
   The first version targets ages 6-8: math facts through multi-digit addition and subtraction.
   This is measurable, and it is the root of most later struggles.
2. **One short daily session that the kid can finish.**
   10-15 minutes for K-2, up to about 20-25 minutes for 3rd-5th grade.
   Finishing is the habit.
   A behind kid who never finishes a 30-minute session learns to quit.
3. **A skill map, not an age-based curriculum.**
   Every skill lists what the kid must already have.
   Age is only the starting guess.
   A behind kid almost always has an earlier hole, and the plan goes and finds it.
4. **Rigor inside the math, game around finishing.**
   Inside the session: correct answers, self-correction, and no moving up until the kid can do it alone.
   The game layer rewards completing the day, not each tap.
   No coins, pressure timers or power-ups on individual problems.
5. **The parent loop is the moat.**
   The app does the marking, logging, reminding and reporting that a Kumon instructor and a Kumon parent do by hand.
   The parent gets at most one alert a day, and only when action is needed.
6. **Safe AI by design.**
   A deterministic math engine generates problems and checks answers.
   AI only picks and phrases hints from reviewed hint trees.
   There is no open chat with the child.

An AI tutor alone is not a moat.
Synthesis, Vimi, Khanmigo and ChatGPT Study Mode already sell or give away "a tutor".
What they do not have is the daily discipline and the parent loop.

## Build and test

- `App/Meadow.xcodeproj`, scheme `Meadow`: the iPhone and iPad app and its UI tests.
- `Packages/MeadowEngine`: the session engine (problems, tutor hints, rewards), tested on its own.

Run `scripts/verify.sh` (CI runs it as the `Verify` check) and the UI tests below before a change is done. The script runs the secrets scan, the engine tests and a build-for-testing; it does not run the UI tests: CI runs those as eight more checks in their own workflow (they report and block nothing), four shards on each of two phones (`scripts/verify.sh --ui se 1` and so on).

Shipping to TestFlight happens on GitHub: `.github/workflows/testflight.yml` runs `scripts/release/testflight.sh` after each merge to `main` passes its tests (try the script safely with `--dry-run --assume-latest-build N`; its tests are `scripts/release/test-*.sh`). The rules, the four release states and rollback are in `.claude/skills/meadow-release/SKILL.md`. Submitting for App Review and releasing stay with the captain.

```bash
cd Packages/MeadowEngine && swift test
xcodebuild test -project App/Meadow.xcodeproj -scheme Meadow \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

Contributors and coding agents: read [AGENTS.md](AGENTS.md) first. It holds the product rules (no coins, timers or ranking; honey, not red, for wrong answers; accessibility; offline only) and what never to touch (signing, bundle id, build numbers).

## Status

- The app runs on iPhone and iPad as a TestFlight research build.
- Product docs: first draft, from the November 2026 market scan and the product decisions made on November 30, 2026.
- All prices, targets and scores marked as estimates or hypotheses are untested.
- **Decided:** CloudKit sync in each family's own iCloud is the backend for now (#39), built in pieces after the engine seam.
- **Open decisions:** a Meadow server and parent account (#39, with criteria for when to build one in [Architecture](docs/product/architecture.md#when-to-build-a-meadow-server)), one app or a parent companion (#40), parental consent (#41), tutor policy (#42), payments (#43), "level against school year" (#53), and the screen-time lock (blocking parent-picked apps until today's session is done).
  For the lock, see [iOS parent app and screen-time lock](docs/product/ios-parent-app-and-screen-time.md).

## Docs

### Research

| Doc | What it covers |
| --- | --- |
| [Market gap and buyers](docs/research/market-gap.md) | Evidence that the gap is real, and who buys. |
| [Tutoring practices](docs/research/tutoring-practices.md) | How Kumon, juku, hagwon, RSM, Mathnasium, Chinese weekend school and Indian American tuition and contest practice work, and what to borrow. |
| [Competitors](docs/research/competitors.md) | Centers, live online tutoring, apps and games, and AI tutors, with prices and sources. |
| [Success metrics](docs/research/success-metrics.md) | How existing programs measure success, and what meadow will measure. |
| [Sources](docs/research/sources.md) | Every source link behind the research. |

### Lesson plans

| Doc | What it covers |
| --- | --- |
| [Skill map](docs/lesson-plans/skill-map.md) | The dependency graph of skills that replaces a grade-level curriculum, and how the daily plan is built from it. |
| [Placement](docs/lesson-plans/placement.md) | The short "let's see where you are" check that finds the kid's floor. |
| [Session structure](docs/lesson-plans/session-structure.md) | The six parts of a daily session and how hints work. |
| [Accountability](docs/lesson-plans/accountability.md) | The parent loop: daily goal, reminders, one alert, weekly report, monthly conference. |

### Product

| Doc | What it covers |
| --- | --- |
| [Engagement vs rigor](docs/product/engagement-vs-rigor.md) | Where the game goes, where it does not, the session screen, and the AI rules. |
| [Architecture](docs/product/architecture.md) | Swift and SwiftUI app, portable session engine, talk-through tutor (policy open), meadow skill graph, offline and sync, testing, and the v0 slice. |
| [iOS parent app and screen-time lock](docs/product/ios-parent-app-and-screen-time.md) | What the parent side does on iOS, and the open screen-time lock decision. |

### Plan

| Doc | What it covers |
| --- | --- |
| [Risks](docs/risks.md) | COPPA, the Apple Kids Category, retention, willingness to pay, AI accuracy, and open questions. |
| [Validation and go-to-market](docs/validation-and-go-to-market.md) | MVP scope, pricing hypotheses, channels, and the pre-launch validation sketch. |
| [Learning from families after launch](docs/validation/README.md) | Invite, consent, check-ins, the week 4 interview, pass bars and the fast feedback loop. |
