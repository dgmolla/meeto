# Risks

Source links are in [research/sources.md](research/sources.md#privacy-app-store-and-retention).
This doc is product planning, not legal advice.
Get the COPPA items reviewed by a lawyer before launch.

## Summary

| Risk | Why it matters | Mitigation |
| --- | --- | --- |
| Kids' privacy (COPPA) | The amended rule has been in full effect since April 22, 2026: separate consent for third-party sharing, a written security program, and a retention policy. | Parent-owned account, minimal child data, no third-party SDKs, published retention policy. |
| App Store Kids Category | No third-party ads or analytics that send identifiers. Purchases and links must be behind a parental gate. | First-party analytics only. Parental gate on paywall, settings and links. |
| Retention | Education apps keep about 2% of users at day 30 (Business of Apps). | Parent loop, short sessions, annual plans, onboarding that gets a win on day 1. |
| Willingness to pay | Budget families anchor on free. The target buyer is the least able to pay. | Generous free tier, annual price under $100, family plans, school and library partnerships later. |
| AI accuracy and safety | General LLMs still make arithmetic mistakes. Any wrong answer kills parent trust. | The engine checks every answer. AI never grades. Reviewed hint templates. No free chat. |
| Engagement vs learning | Prodigy-style games can bury the math. | Rewards for finishing and mastery only. Time on real math is the north star. |
| Competition | Synthesis at $119 a year is close and funded. Vimi and the big AI labs can copy features quickly. Free options anchor price at $0. | Compete on the parent loop and daily discipline, not on "AI tutor". |
| Screen-time lock depends on Apple | The lock needs an entitlement Apple may not grant, and may conflict with the Kids Category. | Treat as open. v1 must work without it. |

## COPPA

The amended COPPA Rule has been in full effect since April 22, 2026 ([summary][coppa]).
Per the research, it requires:

- Separate consent for third-party sharing.
- A written security program.
- A retention policy.

What this means for the design:

- **Verifiable parental consent comes first.**
  No practice data is collected from a child until a parent has given verifiable consent through a COPPA-accepted method.
  A parent-owned account alone is not that consent.
  The method (for example a small card transaction, or a signed form) is an open question for counsel.
  See the [FTC COPPA FAQ](https://www.ftc.gov/business-guidance/resources/complying-coppa-frequently-asked-questions).
  Get a legal review before launch.
- The parent owns the account.
  The child has a profile, not an account.
- Collect the minimum about the child.
  The product needs a first name or nickname, an age guess for placement, and the practice record.
- No third-party SDKs that receive child data.
- Publish the retention policy.
- No open chat with the child, which removes a whole category of free-text child data.
- Any feature that connects children to each other (pods) needs its own consent design before it is built.
- Before and after video clips for marketing need explicit consent.

## Apple Kids Category

From the [App Review Guidelines][apple]:

- No third-party ads or analytics that send identifiers.
- Purchases and links out of the app must be behind a parental gate.

Design consequences:

- First-party analytics only.
- The paywall, settings and any external link sit behind a parental gate.

Open question: whether an app in the Kids Category can also use Family Controls for the screen-time lock.
See [iOS parent app and screen-time lock](product/ios-parent-app-and-screen-time.md).

## Retention

Education apps keep about 2% of users at day 30 ([Business of Apps][boa]).
This is the risk most likely to kill the product.

The whole design is aimed at it:

- A session short enough to finish.
- A first week that is mostly success, because placement follows the evidence, which for a behind kid is usually below the age guess.
- A game layer that rewards finishing.
- A parent who knows the same day, with one useful action.
- "Adjust, don't nag" after two misses, so a bad week shrinks the goal and does not end the habit.
- Annual plans.

The pilot target of 40%+ week-4 kid retention is an estimate, not a benchmark.
If families who use Meadow after launch do not reach 5 days a week by week 3 (see [learning from families](validation/README.md)), that is the signal to rework the habit loop before building more.

## Willingness to pay

The target buyer is the least able to pay, and free options anchor the price at $0.
The $5-$15 a month range for the budget-conscious parent is an estimate.

- All pricing is a hypothesis until the fake-door test and the paid pilot.
- The parent of a struggling kid has the highest urgency and will pay for proof of progress, so the 4-week re-check matters commercially as well as educationally.
- Selling annual on the web where possible matters: Prodigy's App Store prices run about 27% above its web price ([source](https://www.thepricer.org/how-much-does-prodigy-membership-cost/)).

See [validation and go-to-market](validation-and-go-to-market.md).

## AI accuracy and safety

- The math engine is deterministic.
  It generates problems and checks answers.
- AI picks and phrases hints from reviewed hint trees.
  It does not write new math and does not grade.
- No open chat with the child.

The cost of this choice is content work: every problem type needs a reviewed hint tree.
That is accepted.
One confidently wrong answer to a 7-year-old is worse than a slower roadmap.

## Engagement vs learning

Both failure modes are real: the game buries the math (Prodigy), or the math is right and nobody comes back (Kumon without the instructor).
The rules are in [engagement vs rigor](product/engagement-vs-rigor.md), along with the signals that show the balance is off.

## Product risks specific to this audience

These follow from the product decisions and are not from the research page.

- **Below-grade placement can alarm parents.**
  A 3rd grader starting on "making 10" needs an explanation up front.
- **Shared devices.**
  Reminders, the lock and "the kid's device" all assume one device per kid.
  Many target families share one.
- **The parent is busy.**
  The loop assumes a parent who opens one alert a day and one report a week.
  If that is too much, the loop is dead.
  The weekly report open rate is the early warning.
- **Stigma.**
  A product described as "for kids who are behind" is hard to recommend to a friend.
  Position it on the plan and the progress, not on being behind.

## Open questions

| Question | Where it gets answered |
| --- | --- |
| Screen-time lock: ship it or not, and in what form | Apple's answer plus parent interviews. Open. |
| Kids Category and Family Controls in one app | Ask Apple. |
| What price budget families will actually pay | Fake-door test, paid pilot. |
| Whether the parent loop holds without a human coach | Post-launch check-ins with TestFlight and App Store families ([playbook](validation/README.md)). |
| Mastery thresholds (items, accuracy, speed, recall delay) | Tune in the pilot. |
| Peer or sibling pressure as a driver | Parent interviews. No solid study was found. |

[coppa]: https://www.finnegan.com/en/insights/articles/coppas-amended-rule-is-now-in-full-effect-what-operators-need-to-know.html
[apple]: https://developer.apple.com/app-store/review/guidelines/
[boa]: https://www.businessofapps.com/data/education-app-benchmarks/
