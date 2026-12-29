# Learning from families after launch

Meadow launches first and learns from the families who use it.
This playbook is how: who to invite, what to ask them, what counts as a sign of fit, and the fast loop that turns what we hear into quick changes.

Everything here is a hypothesis to test, not a result.
It is not legal advice; a lawyer should read the consent text before it goes to a family you do not know.
It replaces the pre-launch validation table in [Validation and go-to-market](../validation-and-go-to-market.md); that page keeps the scope, pricing and channel ideas.

## The rules this playbook keeps

- Meadow sends nothing off the device, except iCloud sync: it sends encrypted data only to the family's own iCloud, and only for a pilot family that has signed the sync line ([pilot note](pilot-security-and-retention.md)).
  Every signal below comes from Apple's own reports, from what a family chooses to tell us, or from a call.
  Do not add an analytics SDK to run this playbook.
- A grown-up consents for every child, in writing, before anything is asked of the child.
  See [Invite and consent](invite-and-consent.md).
- Nothing a kid hears or reads says test, exam, score or grade.
  Use "practice" and "check" with kids; the fit survey is for grown-ups only.
- We keep a grown-up's first name and contact, a child's nickname and age, and notes of what they tell us, in one private sheet outside this repository.
  Never commit a family's details here.

## Who to invite

Aim for 8 families in the first wave and about 20 over the first month.
Half the kids should be behind in math or only just keeping up.
Friends' kids tend to be ahead, so ask for the others on purpose: through the families already in, parent groups, tutoring centres and libraries.
A pass among high-achieving kids proves a different product.

Kids are 6 to 8, matching the App Store listing.

## Pass bars

A bar is a sign to act on, not a verdict.
Judge each bar once a family reaches that bar's week.

| Sign | Bar | Where it comes from |
| --- | --- | --- |
| Daily habit | 5 or more days a week per kid, in week 3 | A family's shared weekly report, or the day 7 and 21 calls |
| Works without an adult | 6 of 8 kids finish a session with no adult helping | The watch tally and later self-report |
| Still going at week 4 | 40% of started kids | Shared weekly reports |
| Would miss it | 40% of grown-ups answer "very disappointed" | The fit survey in [Check-ins and interview](check-ins-and-interview.md) |
| Learning | Re-check gain above zero for 3 in 4 of the kids who take it | The "Re-check" line in the shared weekly report, or the monthly page |
| Willing to pay | 20% prepay, only if a paid plan exists | A later paid offer; skip while Meadow is free |

The first and third come from the project's own pilot targets, the "works without an adult" bar from the launch plan, and the prepay bar from the project's paid pilot.
The "very disappointed" bar is the usual product-fit survey threshold.
Fewer than 10 answers is a direction, not a number: say so when you report it.

The learning bar counts the skills a kid does on their own at the re-check that placement had neither passed nor marked likely known.
The app offers the re-check once 28 days have passed since placement.
It asks the same way placement does, but it starts on the skill placement started the kid on, not at the age guess, so the skills a kid has worked on since are the first it asks.
Read it from the "Re-check" line in the week a family shares after taking it, or ask the grown-up to open the monthly page and read the "Same check, run again after 4 weeks" card, not the page's other "skills done on their own" figure; count only kids who took it, and report how many did.
That figure comes from daily practice, and it also counts skills placement marked likely known that the kid has since done on their own, so it can read higher than the re-check.
It is a coarse count, not a learning rate: it is not timed, a lucky guess can pass a skill, and the 3 in 4 share is a first guess to tune in the pilot, like the mastery thresholds.
It counts new skills only: a skill the re-check misses, or does not reach, takes nothing away.
Like placement, it climbs only until the first miss, so a new skill on another branch past that miss is not asked.
Ask whether the re-check was run more than once, because each run replaces the last.

If a bar is missed, read the calls before changing the product: the cause is often a setup step, not the math.

## Fast feedback loop

The captain talks to each family directly, one to one: no helper, no survey tool in between.
Speed matters more than polish, so learn from every family as they go, not at the end of a week.

1. **Talk soon.** Call or video-chat each family on day 2, day 7 and day 21, and hold the week 4 interview.
   About ten minutes each, fifteen for the week 4 interview; the questions are in [Check-ins and interview](check-ins-and-interview.md).
2. **Write it down the same day.** Add each stuck moment, wish and complaint to the private sheet as one line with the child's nickname and what it touches (placement, a session, hints, Bee's voice, the plan, the weekly report or reminders).
3. **Fix the first thing you hear twice.** When two families hit the same thing, make that one small change, even mid-week.
   A kid-safety problem needs only one family.
   Break ties toward kid safety, then toward the behind kids.
   A single family's setup problem is fixed for them on the spot, not built into the product.
4. **Ship it quickly.** Build it as an ordinary small change and send it to TestFlight families first, then the App Store.
5. **Close the loop.** Tell the families who asked what changed, ideally on the next call, and ask whether it helped.

Once a week, spend about 30 minutes reading App Store Connect usage and retention, TestFlight crashes and tester notes, App Store reviews, feedback mail and the weekly reports families shared, and check them against the bars.
Review the bars monthly; a bar that has held for a month needs no more work.

## Files

- [Invite and consent](invite-and-consent.md): the message, what a family agrees to, and the consent form.
- [Pilot security and retention](pilot-security-and-retention.md): what iCloud sync keeps for a pilot family, what the team keeps, and how a family removes it.
- [Check-ins and interview](check-ins-and-interview.md): the day 2, 7 and 21 calls, the optional watch session, and the week 4 interview with the fit survey.
