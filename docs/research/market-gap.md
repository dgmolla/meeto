# Market gap and buyers

Researched November 2026.
Source links are in [sources.md](sources.md).

## Bottom line

The gap is accountability, not content.
Cheap apps are fun, but kids drift.
Centers enforce a daily habit, but cost $170-$500 a month ([Kumon price guide](https://www.ruvimo.com/blog/kumon-cost-price-guide), [cost comparison](https://beyondgradestem.com/guides/how-much-kumon-mathnasium-and-rsm-cost/)).
AI tutors such as Synthesis, Vimi and Khanmigo already sell "a tutor" at prices from $4 a month ([Khanmigo](https://www.khanmigo.ai/pricing)) to $20 ([Vimi](https://www.ynetnews.com/tech-and-digital/article/b1v9yjpsfg)) and $29 ([Synthesis](https://www.synthesis.com/tutor)) a month, so AI alone is not a moat.

The wedge is a short daily mastery session with Socratic hints, plus a parent loop that does the nagging and reporting a Kumon instructor does, for a target of about $15 a month per family (a pricing hypothesis, untested; see [validation](../validation-and-go-to-market.md)).

## The gap is real

| Fact | Source |
| --- | --- |
| Developmental spending per child in 2024: $7,655 a year in the top 10% of households, $575 a year in the bottom 25%. The top decile spends more than 13x the bottom quarter. | [Sociological Science, 2026][socsci] |
| Tutoring use in a given month: 4.6% of top-decile households, 0.5% of bottom-half households. | [NBER w35671, Aug 2026][nber] |
| 24% of US 4th graders scored below NAEP Basic in math in 2024. | [NAEP 2024][naep] |
| Tutoring works: a pooled math effect of about 0.27 SD, larger at 3 or more sessions a week. | [Nickow, Oreopoulos & Quan, 2024][nickow] |

Dosage and consistency are the active ingredients.
That is the part an app can supply cheaply, if the kid actually shows up.

## Price vs accountability

Plot every product by price and by how much structure and accountability it provides.

- **Expensive, high structure:** tutoring centers (Kumon, Mathnasium, Varsity Tutors).
- **Cheap, low structure:** apps and games (Prodigy, Khan Academy Kids, Duolingo Math).
- **Cheap, high structure:** the open gap.
  This is where meadow aims.
- **Expensive, low structure:** rare.

The scored comparison table is in [competitors.md](competitors.md#price-vs-accountability-scores).

## Who buys

The parent pays and decides.
The kid decides whether it sticks.
Every feature needs a reason for both.

Retention is the kid's call.
Renewal is the parent's.

The price ranges below are estimates from the market scan, not measured data.

### Aspirational, budget-conscious parent (primary target)

| | |
| --- | --- |
| Who | Working or immigrant families who see tutoring as how others get ahead. |
| Values | Results they can see, low price, no driving. |
| Today | Free apps, YouTube, worksheets, or nothing. |
| Pays | $5-$15 a month (estimate). Price is the main barrier. |
| Hook | A Kumon-style plan and weekly report at a tenth of the price. |

### Parent of a struggling kid (primary target)

| | |
| --- | --- |
| Who | The child is behind or anxious, and a teacher flagged it. |
| Values | Confidence, patience, catching up fast. |
| Today | Sylvan, Huntington, a private tutor, or guilt. |
| Pays | Highest urgency. Will pay for proof of progress. |
| Hook | A placement that finds the gap, then hints that never shame. |

### High-achiever parent

| | |
| --- | --- |
| Who | Already pays for Kumon, RSM or Beast Academy. |
| Values | Acceleration, rigor, being ahead of grade. |
| Today | Centers plus a supplement app. |
| Pays | $20-$50 a month for an add-on (estimate). |
| Hook | Daily practice between center visits, and fluency charts. |

### Homeschool parent

| | |
| --- | --- |
| Who | Owns the whole curriculum and is very active online. |
| Values | Scope and sequence, records, less prep work. |
| Today | Beast Academy, Math Academy, Khan, workbooks. |
| Pays | Will pay for a full core program, and buys annual. |
| Hook | Mastery records and a plan they can hand off. |

### The kid (ages 5-10)

- Wants to win, collect, and feel smart.
- Quits on boredom, shame or long sessions.
- Many young kids read poorly, so audio and tap-first input are a design choice (no universal age cutoff is claimed).

## Which buyer comes first

The product is aimed at the first two personas: families who cannot afford centers, with kids who are behind or barely on track.
The high-achiever and homeschool parents are real buyers, but the product should not bend toward acceleration or contests at the cost of the behind kid.
See [engagement vs rigor](../product/engagement-vs-rigor.md) for how that shapes the design.

[socsci]: https://sociologicalscience.com/download/volume-13/october/SocSci_v13_1179to1203.pdf
[nber]: https://www.nber.org/system/files/working_papers/w35671/w35671.pdf
[naep]: https://www.nationsreportcard.gov/reports/mathematics/2024/g4_8/?grade=4
[nickow]: https://journals.sagepub.com/doi/10.3102/00028312231208687
