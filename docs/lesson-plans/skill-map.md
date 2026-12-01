# Skill map

meadow does not have a grade-level curriculum.
It has a skill map: a dependency graph where every skill lists what the kid must already have.

## Why not age or grade

- The kids meadow serves are behind or barely on track.
  A behind kid almost always has an earlier hole.
- A grade-level textbook assumes last year's skills are in place.
  For these kids they are not, and practicing on top of a hole produces guessing and shame.
- Kumon and Mathnasium both start from where the child actually is, not from the grade on the report card.
- Math Academy shows a mastery graph with spaced repetition works, but it starts at grade 4 and skips early arithmetic.

**Age is only the default starting guess for placement.**
After that, age never overrides what the kid has shown they can do.

## What a skill is

A skill is one small, testable thing a kid can do.
"Add within 20 by making 10" is a skill.
"2nd grade addition" is not.

Each skill in the map has:

| Field | Meaning |
| --- | --- |
| Name in kid words | What the session opener says out loud, for example "making 10". |
| Name in parent words | What the daily sentence and weekly report say. |
| Must already have | The prerequisite skills. This is what makes it a graph. |
| Item generator | The rule the math engine uses to produce problems and check answers. |
| Hint tree | The reviewed sequence of narrower hints, ending in a worked example. |
| Do-it-alone check | The few no-hint items that decide whether the skill counts. |
| Review schedule | When the skill comes back as spaced review after it is passed. |

Steps are tiny on purpose.
Kumon's levels work because each step is small enough that the kid mostly succeeds.

## Skill states

Each skill is in one state per kid.

| State | Meaning | What the kid sees |
| --- | --- | --- |
| Locked | A prerequisite is not solid yet. | Not available. |
| Current | Being practiced now. Hints available. | Today's skill. |
| Passed alone | Passed the do-it-alone check with no hints. | Done for now. |
| Mastered | Passed alone, and passed again on cold recall days later. | Solid. |
| In review | Mastered or passed, and due again on the spaced review queue. | Shows up in the warm-up. |

Placement adds one more kind of item.
A skill that placement only inferred or left unverified gets a short confirming item in the warm-up.
A confirming item is not review, because the skill has not been passed yet.
Passing it alone moves the skill to Passed alone.
See [placement](placement.md).

Rules:

- A skill does not count until the kid does it with no help.
  This is the Mathnasium Mastery Check rule.
- Accuracy first, then speed.
  This is the Kumon rule.
  Speed is only measured once accuracy is solid.
- A level is only granted after independent checks, including cold recall.
- A failed cold recall moves the skill back to current.
  Nothing is lost and nobody is punished; it just returns to practice.

The exact thresholds (how many items, what accuracy, what speed, how many days until cold recall) are not set.
They should be tuned in the pilot, not guessed here.

## Draft map

This is a first draft of the graph, not a reviewed curriculum.
The chain from counting through multi-digit regrouping and on toward early algebra is decided.
The individual nodes and edges below are a proposal to be reviewed and split into smaller steps before any content is built.

```mermaid
graph TD
  subgraph V1["v1 track: facts through multi-digit add and subtract"]
    C1[Count objects to 20] --> C2["Compare numbers: more, less, same"]
    C1 --> C3[Parts of 5]
    C3 --> C4[Make 10]
    C4 --> A1[Add within 10]
    A1 --> S1[Subtract within 10]
    A1 --> A2[Add within 20 by making 10]
    C4 --> A2
    S1 --> S2[Subtract within 20]
    A2 --> S2
    C2 --> P1["Place value: tens and ones"]
    A2 --> P1
    P1 --> A3["2-digit add, no regrouping"]
    P1 --> S3["2-digit subtract, no regrouping"]
    S2 --> S3
    A3 --> A4[2-digit add with regrouping]
    S3 --> S4[2-digit subtract with regrouping]
    A4 --> S4
    P1 --> P2["Place value: hundreds"]
    A4 --> A5[3-digit add and subtract]
    S4 --> A5
    P2 --> A5
  end

  subgraph LATER["Later tracks"]
    M1[Equal groups and skip counting] --> M2[Multiplication facts]
    M2 --> D1[Division facts]
    M2 --> M3[Multi-digit multiplication]
    D1 --> D2[Multi-digit division]
    M3 --> D2
    D1 --> F1[Fractions as parts of a whole]
    F1 --> F2[Equivalent fractions and comparing]
    F2 --> F3[Add and subtract fractions]
    F3 --> F4[Multiply and divide fractions]
    F2 --> DC[Decimals]
    E1[Missing-number sentences] --> E2[One-step equations]
    E2 --> E3[Two-step equations]
  end

  A2 --> M1
  A5 --> M3
  S2 --> E1
  D1 --> E2
  F4 --> E3
```

Notes on the draft:

- The v1 track matches the MVP scope: facts within 20, place value, and 2- and 3-digit addition and subtraction.
- Later tracks follow the research page's "later" list: multiplication and division, fractions, pre-algebra.
- Early algebra starts from missing-number sentences on facts the kid already owns, so it hangs off the arithmetic rather than arriving as a new subject.
- If the product goes younger later, the graph grows downward from "count objects to 20".

## How the daily plan is built from the map

The plan is generated each day, then adjusted by what happens.

Each day's session contains, in this order of priority:

1. **Due review.**
   Skills on the spaced review queue.
2. **The current skill.**
   Whatever is still being mastered.
3. **A tiny next step.**
   Only if yesterday's do-it-alone check passed.

Adjustments:

| What happened | What the plan does |
| --- | --- |
| Warm-up review was shaky | Shrink today's new work so the session still finishes. |
| Missed the do-it-alone check | Stay on this skill tomorrow. |
| Struggling on the current skill | Step back one prerequisite. |
| Flying | Move forward sooner. |
| Anything | Age never overrides. |

For a behind kid, review of gaps takes more of the session than new material.
Most of a session should be items the kid can get right.
New material is a small slice.

## What the parent sees

The parent sees the plan in plain language, not as a graph.

- **Daily:** one sentence, for example "10 of 12, still working on making 10".
- **Weekly:** "this week / next week".
  This is the app's version of a parent conference.
- **Monthly:** where the kid is against grade level, progress since placement, and next month's plan.

Showing level against grade is for the parent only.
The kid sees what they have finished and what is next, not how far behind they are.

See [accountability](accountability.md) for the full parent loop.
