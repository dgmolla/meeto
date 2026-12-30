# Pilot security and retention: iCloud sync

This note covers only the pilot families a captain invites, and only when a grown-up has signed the sync line on the [consent form](invite-and-consent.md).
It is not legal advice. The App Store build and every other family wait for a lawyer's read (see [Backend in the architecture](../product/architecture.md#backend)).

## What sync keeps, and where

- Sync is off until a grown-up turns it on, behind the parental gate: in Family, or through This family already uses Meadow on the first-run form.
- With it on, a child's nickname, age guess, progress and plan (with any reward the grown-up writes) are saved encrypted in the family's own iCloud, in the private database of the Apple Account signed in on the device.
- Each record is sealed on the device before it goes. The keys that seal it stay in the account holder's iCloud Keychain, and Meadow has no key of its own.
- Meadow runs no server, has no account of its own, and cannot read what is stored there.
- Apple can see each record's kind and metadata, such as when it changed and its size. It never sees any child value in readable form.

## What Meadow and the team keep

| What | Where | Kept for |
| --- | --- | --- |
| The study sheet: first name, how to reach the grown-up, the child's nickname and age, answers and notes | The team's private sheet, outside this repository | Until the study ends, then deleted within 30 days |
| Signed consent forms, and the reply that says yes | The team's private sheet's folder, outside this repository | The same 30 days |
| Meadow's copy of a family's synced data | Nowhere | Meadow keeps no copy |

Signed forms and the study sheet never go into this repository, a public place.

## What we never hold

- No copy of synced data: Meadow has no server and receives nothing, so the team cannot open a family's iCloud data.
- No key that decrypts it.
- No analytics and no third-party SDK.

## How a family removes it

- Remove a child on the child's page: the child's records go from every synced device and from iCloud, leaving one encrypted marker that the child was removed.
- Remove Meadow's copy from iCloud on the Family page: deletes everything Meadow saved in iCloud and turns sync off. The children stay on the device.
- Deleting the Meadow app leaves the iCloud copy. Use Remove Meadow's copy from iCloud first, or delete Meadow's data in the iCloud settings of the Apple Account.
- A family can also ask the team to delete the study sheet and forms at any time, as the consent form says.

## Limits

- Sync needs iOS 17 or later. On an Apple Account change or sign-out, sync turns itself off.
- The TestFlight invite goes only to a family whose signed form has the sync line ticked. A family that leaves it unticked waits.
- A build that carries the family invite (MDW-267) or grown-up alerts (MDW-268) waits for a lawyer's COPPA read for every family, pilot families included. TestFlight and App Store builds leave the family invite out until that read (`FamilyInvites.available`), so it holds no pilot build back.
- Apple's iCloud backups may include Meadow's data under the family's own settings. Meadow does not control that.
- The App Store build with sync waits for a lawyer's read, and so does any family outside this pilot. Issue #41 (verifiable parental consent) stays the captain's decision.
