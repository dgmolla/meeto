# Accountability: the parent loop

Every tutoring system that works has a person who notices when the kid skips.
At Kumon it is the parent with the record sheet and the instructor who reviews it.
At a center it is the teacher and the monthly bill.
meadow has no center, so the app recruits the parent into that role and does the labor for them.

This is the moat.
The session content can be copied.
The loop that gets a kid to show up every day for months is harder.

## Principles

- **The kid is reminded first.**
  The parent is not the alarm clock.
- **At most one alert a day to the parent, and only when action is needed.**
- **Every alert comes with something to do.**
  Not just "your kid didn't do it".
- **Adjust instead of nag.**
  Repeated misses mean the goal is wrong, not the kid.
- **No parent labor.**
  The app marks, times and logs every problem.
  That is the Kumon record sheet, done for them.
- **Warm, never shaming.**
  In one study of adolescents, supportive parenting was associated with better grades and wellbeing than harsh control (an association, not proof for this product) ([Kim et al., 2013](https://pmc.ncbi.nlm.nih.gov/articles/PMC3641860/)).

## The daily loop

| Step | When | Who hears | What happens |
| --- | --- | --- | --- |
| 1. Setup | Once, then editable | Parent | The parent sets the daily goal (one session), a deadline such as 7 pm, quiet hours, and a reward. |
| 2. Reminder | After school, when the start window opens | Kid only | A friendly local notification on the kid's device. The parent hears nothing yet. |
| 3. Done | On completion | Parent, quietly | A short summary. Parents can switch these to a daily digest only. |
| 4. Miss | At the deadline | Parent, once | One alert with four actions. |
| 5. Two misses in a row | After the second miss | Parent | Suggest adjusting the goal, not another nag. |

Timing and wording are a design proposal to test.

### The "done" summary

The summary comes from the one-sentence close of the session.

> Done in 11 min, 18/20, mastered 7 + 8.

or, on a day the skill is not there yet:

> 10 of 12, still working on making 10.

It says what was done and what is still in progress, in words a parent can repeat to the kid.

### The miss alert

> Maya hasn't done today's 12-minute session.

Actions, right on the alert:

| Action | What it does |
| --- | --- |
| Nudge | Sends a reminder to the kid's device. |
| Grant a rest day | Today does not count against the streak. |
| Move to tomorrow | Today's plan carries over. |
| Shrink the goal | Today's session gets shorter so it can still be finished. |

Alerts suggest supportive wording for the parent to use.

### Two misses in a row

The app suggests a smaller goal or a new time slot, with a short supportive script for the conversation.
It does not send a third "not done" alert that reads like the first two.

## Weekly report (Sunday)

The weekly report is the app's version of a Kumon or Mathnasium parent conference.

- A 7-day done / not-done strip.
- Minutes.
- Skills mastered.
- Skills still shaky.
- This week / next week, in plain language.
- One specific thing to praise.

The last item is deliberate.
It gives the parent a warm, concrete thing to say, which is the opposite of a nag.

## Monthly conference view

- Level against grade.
- Progress since placement.
- The plan for next month.

This view is for the parent.
The kid does not see how far behind grade they are.

## Rewards and rest days

- The parent sets a real-world reward.
  The app tracks progress toward it.
- Streaks count sessions finished, not coins or points.
- Rest days are granted by the parent, so a sick day or a birthday does not break the streak and teach the kid that one miss ruins everything.

## Help when the kid is stuck

Kumon tells parents not to teach the method themselves, and many parents can't or won't.

- The hint ladder handles being stuck inside the session.
  See [session structure](session-structure.md).
- The parent gets a one-line "how to help" tip tied to the skill the kid is on.

## Needs mapped to mechanics

From the research on [parent pain points](../research/tutoring-practices.md#parent-pain-points-and-needs).
The feasibility notes are from the research page.

| Need | Mechanic | How the app does it | iOS feasibility |
| --- | --- | --- | --- |
| Daily consistency | Short daily session and streak | One session a day, sized to the kid. Streak with parent-granted rest days. | Easy: standard app |
| Know it was done | Done / not-done alerts | One push at the deadline if not done. A quiet summary when done. | Easy: push and a parent account |
| Less parent labor | Auto-marking and record | The app marks, times and logs every problem. | Easy |
| Right level, mastery | Placement and mastery gates | Short placement. Move up on accuracy, then speed, then a cold-recall check days later. | Easy |
| Help when stuck | Socratic hint tree and parent tip | Narrower question after each miss; after 2-3, show the method. The parent gets a one-line tip. | Easy, no live chat needed |
| Benchmarks | Grade-level map and monthly conference | Shows level against grade and next month's plan. | Easy |
| Push without burnout | Warm tone and supportive nudges | Never shame errors. Praise effort. Cap alerts at one a day. | Easy |
| Screens compete | Screen-time gate | **OPEN, not decided.** See [iOS parent app and screen-time lock](../product/ios-parent-app-and-screen-time.md). | Feasible only with Apple's Family Controls entitlement |
| Shared family iPad | Guided Access session | The app walks the parent through locking the iPad to the app for the session. | Manual, Apple built-in |
| External milestones | Weekly challenge; contest track later | A Saturday challenge set. Later, contest-prep tracks for older kids. | Easy. **Deferred:** see below. |
| Community and peers | Parent-approved pods of 3-5 kids | Shared team streak and weekly challenge. No chat, no strangers. Parents invite each other. | Feasible; needs COPPA consent design. **Deferred:** see below. |

### Deferred: challenges, contests and pods

The research page proposed a weekly challenge, contest tracks and small pods.
These borrow the external milestones and community norms that work in contest culture and weekend schools.

The decision for now: **no contests or leaderboards for a kid until they are solid.**
A behind kid ranked against peers learns that they are behind.
These features are not in v1.
When they come, they are gated on the kid's mastery state, and pods need a COPPA consent design first.

## What is not in the loop

- No open chat between the app and the child.
- No chat between children.
- No alerts during the parent's quiet hours.
- No more than one alert a day.

## Open questions

- Whether the screen-time lock is part of the setup step.
  This is open.
- Default deadline and reminder times.
- Whether "done" summaries default to instant or to the daily digest.
- Whether two parents or caregivers can share one loop without doubling the alerts.
