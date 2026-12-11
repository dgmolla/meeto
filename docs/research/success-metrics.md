# Success metrics

How existing programs decide a kid is succeeding, what the research says actually drives results, and what meadow will measure.
Source links are in [sources.md](sources.md).

## How existing programs measure success

| Program | What counts as progress | Who sees it |
| --- | --- | --- |
| Kumon | Standard Completion Time plus accuracy on each worksheet set. The child repeats or moves up on those two numbers. Pages are self-corrected to 100. | Parent logs it daily on a record sheet. The instructor reviews it at each visit. |
| Mathnasium | A Mastery Check done alone, without help, before a skill counts. Periodic Progress Checks retest. | Parents get reports. |
| RSM | At least one grade most lessons (homework, classwork, quiz or test). Report cards in January and June. | Parents see results online. |
| Hagwon | Regular academy tests and level placement (varies by academy). | Parents. |
| Contest practice | Contest results and levels: Math Bee, AMC 8, MATHCOUNTS, Olympiads. | Parents, coaches, the community. |

Three things repeat across all of them.

1. **Accuracy comes first, and speed is a second gate.**
   Kumon will not move a child up on speed alone or on accuracy alone.
2. **Independence is the test.**
   A skill does not count until the kid does it with no help.
3. **A record exists that an adult looks at.**
   The measurement only matters because someone checks it on a schedule.

## What the research says drives results

- Tutoring has a pooled math effect of about 0.27 SD, and the effect is larger at 3 or more sessions a week ([Nickow, Oreopoulos & Quan, 2024][nickow]).
- In one small 1997 study, the measurable difference between groups was minutes of daily practice: 20.6 against 4.7 ([Huntsinger & Jose][huntsinger]).
- Supportive parenting was associated with better grades and wellbeing than harsh control in one adolescent study ([Kim et al., 2013][kim]).

So the primary thing to measure is dosage: did the kid do the work, on most days, for weeks.
Learning gain is the proof.
Parent engagement is the mechanism.

## The baseline meadow has to beat

Education apps keep about 2% of users at day 30 ([Business of Apps][boa]).
An app that only matches the category will not form a habit, no matter how good the math is.

## What meadow measures

The north star is time on real math, in sessions that get finished.

The early targets below are estimates for a first pilot.
They are not industry benchmarks.

| Metric | Why | Early target (estimate) |
| --- | --- | --- |
| Sessions per kid per week | Dosage is the product | 5+ |
| Week-4 kid retention | Habit formed or not | 40%+ |
| Parent weekly report open rate | Is the accountability loop alive | 60%+ |
| Re-check skill gain after 4 weeks | Proof it works | The re-check's gain in skills passed; the pilot's learning bar in [validation playbook](../validation/README.md) |
| Trial to paid | Willingness to pay | 10%+ |

Supporting measures worth tracking from day one:

- **Session completion rate.**
  The share of started sessions that reach "done".
  Finishing is the habit the product is built around, so a low completion rate means sessions are too long or too hard.
- **Do-it-alone pass rate.**
  The share of do-it-alone checks passed on the first attempt.
  Very high means the kid is placed too low.
  Very low means the steps are too big.
- **Cold-recall pass rate.**
  Whether a skill still holds days later.
  This separates real mastery from same-day performance.
- **Hint depth.**
  How far down the hint ladder kids go before self-correcting.
- **Miss alerts acted on.**
  Whether parents use the nudge, rest day, move or shrink actions, or ignore the alert.

No targets are set for the supporting measures yet.
Set them after the first families' check-ins produce real numbers ([playbook](../validation/README.md)).

## What meadow does not optimize

- **Total time in app.**
  Time in a store or mini-game is not learning.
- **Coins or items earned.**
  Prodigy-style games can bury the math.
- **Raw speed on individual problems.**
  Speed is measured only after accuracy is solid, and is never shown to a behind kid as a pressure timer.
- **Number of parent notifications sent.**
  The rule is at most one alert a day.

## What the parent sees as success

Parents do not read dashboards.
They need three plain answers.

1. Did my kid do it today?
2. What can they do now that they could not do before?
3. Are they on track, and what is next?

The daily summary answers the first, the weekly report answers the second, and the monthly conference view answers the third.
See [accountability](../lesson-plans/accountability.md).

[nickow]: https://journals.sagepub.com/doi/10.3102/00028312231208687
[huntsinger]: http://files.eric.ed.gov/fulltext/ED410026.pdf
[kim]: https://pmc.ncbi.nlm.nih.gov/articles/PMC3641860/
[boa]: https://www.businessofapps.com/data/education-app-benchmarks/
