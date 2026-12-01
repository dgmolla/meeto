# Engagement vs rigor

The parent buys rigor.
The kid votes daily on whether it is fun.
Most products pick one: Prodigy is loved and the game overwhelms the math, and Kumon is rigorous and dull.

meadow's answer is to put each in a different place.

**Rigor goes inside the math.
The game goes around finishing the session.**

## Rigor: inside the math

- Correct answers.
  The math engine checks every one.
- Self-correction.
  A wrong answer leads to hints and a retry of the same item, not to the solution.
- No moving up until the do-it-alone check passes.
- Speed only after accuracy.
- Spaced review, so skills are still there weeks later.

## Game: around finishing

- A streak of sessions finished.
- A clear "session complete" moment.
- A character or world that advances when the day is done.
- Rewards the parent set.

The kid is rewarded for showing up and finishing, which is the habit that produces the learning.

## What is kept off individual problems

For kids who are behind, these are not attached to individual problems:

- Coins per answer.
- A timer used as pressure.
- Power-ups.

They teach rushing and guessing.
A kid who is behind and is paid per tap learns to tap faster, not to think.

This sharpens the research page, which proposed timed fluency gates.
Speed still matters as a mastery gate (it is half of how Kumon decides a child is ready), but it is measured after accuracy is solid, and it is not shown to the kid as a countdown.

## Most of the session should feel like winning

- Most items should be ones the kid can get right.
- New material is a small slice.
- Placement follows the evidence, which for a kid who is behind is usually below the age guess, so week one is mostly success.

The kid in the research wants to "win, collect, and feel smart", and quits on "boredom, shame or long sessions".
Short sessions and a high success rate deal with shame and length directly.
Finishing, streaks and a world that advances deal with winning and collecting.

## Inside vs after the session

| | Inside the session | After "done" |
| --- | --- | --- |
| Path | Problem, hint, retry, next | Free |
| Store | No | Allowed |
| Mini-games | No | Allowed |
| Rewards | Progress toward "done" | Sticker, streak, world advances, parent reward |

A store or mini-games can exist only after "done".

## The session screen

Three zones only:

1. **The problem.**
2. **The hint button.**
3. **Progress toward "done".**

Design constraints that follow from who the user is:

- Audio for anything the kid would have to read.
  Many young kids cannot yet read well, so reading is never required.
- Tap and drag input first.
- No menu to wander in at the start.
  The session opens straight into today.
- The progress zone shows how much is left, so the end is always visible.

## Tone

- Never shame errors.
- Praise effort.
- A wrong answer changes what comes next.
  It does not produce a red X and a sad sound.
- Parent-facing wording is supportive too.
  Alerts suggest what to say.

This follows Kumon's guidance that parents never scold errors, and a study of adolescents that associated supportive parenting with better outcomes than harsh control ([Kim et al., 2013](https://pmc.ncbi.nlm.nih.gov/articles/PMC3641860/)).

## Competition and social features

No contests or leaderboards until the kid is solid.

External milestones and peers do drive practice in contest culture and weekend schools.
They also tell a behind kid exactly how far behind they are.
These features wait, and when they come they are gated on mastery.
See [accountability](../lesson-plans/accountability.md#deferred-challenges-contests-and-pods).

## AI rules

General LLMs still make arithmetic mistakes, and any wrong answer kills parent trust.

- A deterministic math engine generates every problem and checks every answer.
- AI never grades.
- AI only picks and phrases hints from reviewed hint trees.
- No open chat with the child.

This also keeps the product simpler to defend on privacy.
See [risks](../risks.md).

## The Socratic hint style

Adapted from a coaching method for adults, simplified for young kids.

1. One question at a time.
2. A narrower question after a wrong answer.
3. After 2-3 misses, explain the method, then re-test.
4. Grant a mastery level only after independent checks, including cold recall.

The step-by-step version is in [session structure](../lesson-plans/session-structure.md).

## What the kid can see of their progress

The research page's MVP includes a mastery map the kid can see, plus streaks, stickers and one simple collectible.

That stays, with one condition: the kid's map shows what they have finished and what is next.
It does not show grade level or how far behind they are.
Level against grade is on the parent's side only.

## How to tell if the balance is wrong

| Signal | Likely problem |
| --- | --- |
| Sessions started but not finished | Too long or too hard. Shrink. |
| High time in app, low problems done | The game is burying the math. |
| Fast answers, low accuracy | Something is rewarding speed or taps. |
| Do-it-alone always passes first try | Placed too low; move forward sooner. |
| Kid finishes daily, cold recall fails | Practice is too easy or review is too thin. |

Metric definitions are in [success metrics](../research/success-metrics.md).
