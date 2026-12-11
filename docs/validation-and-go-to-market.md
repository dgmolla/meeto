# Validation and go-to-market

What to build first, what to charge, how to reach families, and how to find out in 8 weeks whether the wedge is real.

Everything on pricing and targets here is a hypothesis to test.

## Positioning

> Kumon-grade daily practice and a patient tutor in your pocket, for under $15 a month. You see progress every day.

## The wedge

Start narrow: math-fact fluency through multi-digit addition and subtraction, for ages 6-8.

- It is narrow and measurable.
- It is the root of most later struggles.
- Parents can see the before and after on a short fluency check.

The product vision runs through basic algebra and may go younger later.
The wedge is where it starts, not where it ends.

## MVP scope (v1)

- iPhone and iPad app, a parent account, up to 3 child profiles.
- A short placement, then one track: facts within 20, place value, 2- and 3-digit addition and subtraction.
- A daily session: review, new step, do-it-alone check.
  A Socratic hint tree on every problem type.
  Audio for pre-readers.
- A progress map the kid can see.
  Streaks, stickers, one simple collectible.
- Parent side, the full loop from [accountability](lesson-plans/accountability.md): goal, deadline, quiet hours and reward setting; a quiet done summary; one miss alert with its four actions; the two-misses adjustment; the Sunday weekly report; and the monthly conference view.

Not in v1:

- Multiplication and division, fractions, pre-algebra.
- A human coach add-on.
- Contests, leaderboards, pods.
- The screen-time lock.
  The ship decision is still open, so v1 is scoped to work without it and does not depend on it.
  If Dawit decides to ship it, the scope is revisited.
  See [iOS parent app and screen-time lock](product/ios-parent-app-and-screen-time.md).

## Pricing hypotheses

All prices are hypotheses to test, not recommendations.

| Plan | Price | What to test |
| --- | --- | --- |
| Free | $0 | Placement and the daily session with no session cap, one kid, the quiet done summary |
| Family | $12.99 a month or $89 a year | Up to 3 kids, the miss alert actions, weekly report and monthly conference view |
| Family + Coach (later) | $49-$79 a month | A weekly 10-minute human check-in. About half of Kumon's median of $170 a month at the low end (a pricing hypothesis; the $79 end is not under half of Kumon's low price). |

Notes:

- Sell annual on the web where possible.
  Prodigy's App Store prices run about 27% above its web price ([source][prodigy-price]).
- The pilot tests the daily habit, so the free tier never caps sessions.
  What the pilot validates is whether the habit holds with the quiet done summary alone, before the miss alert actions and reports.
  If free users drift without the accountability loop, that is the evidence to move the loop into the free tier.
  The paid tier is gated on parent-loop depth and number of kids instead.
  Whether gating the miss alert actions hurts the habit or the accountability moat is itself a hypothesis to test.

## Go-to-market channels

- **Search.**
  "Kumon cost" and "Kumon alternative" already attract a pile of competitor SEO pages.
  Write the honest comparison page.
- **Parent communities.**
  Local parent Facebook groups, r/Parenting, r/homeschool, homeschool co-ops.
- **Short video.**
  Real fluency before and after clips, with consent, on TikTok, Instagram and YouTube Shorts.
- **Referrals.**
  A free month for both families.
  Sibling plans.
- **Later, through institutions.**
  Libraries, PTAs, after-school programs, employer benefits.

The institutional channel is listed as "later" on the research page.
It may matter sooner for this audience, because the families who most need the product are the hardest to reach with paid ads and the least likely to be searching for a "Kumon alternative".
Ask about it in the interviews.

## Validation plan, weeks 1-8

Meadow now launches first and learns from families afterwards; see [Learning from families after launch](validation/README.md). The table below is the earlier pre-launch sketch.

| When | Step | What happens | Pass |
| --- | --- | --- | --- |
| Weeks 1-2 | 15-20 parent interviews | Spread across the four personas. Ask what they pay for now, what made them quit, and who enforces practice. | n/a |
| Weeks 1-2 | Fake-door landing page | The same page at $9.99, $14.99 and $24.99 a month. Small ad spend. Measure waitlist rate by price. | n/a |
| Weeks 2-4 | Concierge pilot with 8-10 kids | Daily 10-minute sets by text or Google Form, with a person as the coach messaging parents. | 5 days a week for 3 weeks |
| Weeks 3-6 | TestFlight prototype | A facts-to-20 module with hint trees, mastery gates and the parent digest, for 20-30 families. Watch sessions per week and the re-check. | See metrics below |
| Weeks 6-8 | Paid pilot | Ask pilot families to prepay a discounted annual plan. | 20%+ pay |

If the paid pilot fails, rework the price or the wedge before building more.

### What to ask in the interviews

Beyond the three questions above, the docs in this repo leave these open:

- Whose device does the kid use, and is it shared?
- Would a screen-time lock help or cause fights?
  Would they set it up?
- How do they react to their kid starting below grade?
- How many alerts a day is too many?
- Does anything outside the family (siblings, cousins, friends, church, school) push practice?
  The research found no solid study on this.

### Weight the sample toward the target

The research spreads interviews across four personas.
The product is for two of them: budget-conscious families, and parents of kids who are behind.
Most of the interviews and pilot families should come from those two.
A pilot that passes with high-achiever families proves a different product.

## Metrics for the pilot

Targets are estimates for a first pilot, not industry benchmarks.

| Metric | Why | Early target (estimate) |
| --- | --- | --- |
| Sessions per kid per week | Dosage is the product | 5+ |
| Week-4 kid retention | Habit formed or not | 40%+ |
| Parent weekly report open rate | Is the accountability loop alive | 60%+ |
| Re-check skill gain after 4 weeks | Proof it works | The re-check's gain in skills passed; the pilot's learning bar in [validation playbook](validation/README.md) |
| Trial to paid | Willingness to pay | 10%+ |

More in [success metrics](research/success-metrics.md).

## What the concierge pilot is really testing

The concierge pilot has a human doing the parent loop by hand.
It answers the most important question cheaply: if someone reminds the kid, tells the parent, and adjusts the goal after misses, does a behind kid do math 5 days a week?

If yes, the app's job is to automate that person.
If no, building the app will not fix it.

[prodigy-price]: https://www.thepricer.org/how-much-does-prodigy-membership-cost/
