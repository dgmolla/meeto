---
name: meadow-release
description: Ship a Meadow build to the Internal TestFlight group, report its state honestly, and roll a bad build back. Use for any upload, TestFlight, App Review or release question.
---

# Meadow release

Meadow ships to the **Internal** TestFlight group with `scripts/release/testflight.sh`. Read this whole page before you run it or answer a question about a build's status.

## Who may do what

- A real upload (archive, export, `asc builds upload`) is for the Internal group only. The captain has allowed it without a card first when the build is the latest main with nothing unmerged, the project's full check (secrets scan, engine tests, app build) passes, and GitHub's checks passed for that version. A merge that only records a build (its receipt and build-number bump) is not a new build to upload. Any other upload, and any other live `asc` command, first asks the captain on a card. The script's own refusals do not replace these conditions.
- **Submit for App Review and Release are human-only.** No agent submits a build, creates an App Store version, sets a release date or presses Release. Only the captain does. The script has no code path for any of these; do not add one.
- Never touch external testers, external groups or Beta App Review. Internal TestFlight needs no Beta App Review.
- Never print or commit key material, passwords, key ids, issuer ids, presigned URLs (never pass `--include-sensitive`), or `.p8`, `.p12`, `.mobileprovision` files. Signing stays out of git: the project keeps automatic signing, and manual Release signing is applied only at build time by the script.
- Stay on `asc` 7.x. If a 7.x command behaves differently from this page, stop and report; do not upgrade.
- Never use `--no-verify`.

## Four states, never conflated

| State | Meaning | How you know |
|---|---|---|
| Uploaded | The IPA reached Apple | `asc builds upload` succeeded and returned a build id |
| Processed | Apple finished processing it | `processingState` is `VALID` |
| Submitted | Sent to App Review | The captain did it in App Store Connect |
| Released | Public on the App Store | The captain pressed Release |

Report exactly the state you observed, in those words. An uploaded or processed build is never "accepted", "approved" or "live". The script ends at *processed and in the Internal group*; it says "Not submitted, not released" on purpose. Proof is the receipt file under `docs/release/receipts/`, not pasted logs.

## The script

```
scripts/release/testflight.sh --dry-run --assume-latest-build N   # safe anywhere: no asc, archive, signing or upload; temp files only (the gate builds into .build/)
scripts/release/testflight.sh                                      # real run, only when the upload rule in "Who may do what" allows it
scripts/release/test-testflight.sh                                 # its tests: stubs for asc, gh, xcodebuild, security
scripts/release/unlock-signing-keychain.sh                         # unlocks the signing keychain; runs only as an injected program (see "Unlocking the signing keychain")
```

## Unlocking the signing keychain

The keychain's own password (not the Mac login password) is kept in Secrets as "Meadow signing keychain password". Nobody types it in a shell. The crew runs the unlock wrapper with that password injected for that one program only, then runs the release script:

```
infinitary-secrets-axi inject --env '{"MEADOW_SIGNING_KEYCHAIN_PASSWORD":"<kept reference>"}' --reason '<why>' --id <intent> -- scripts/release/unlock-signing-keychain.sh
scripts/release/testflight.sh
```

The wrapper passes the password to `security` on stdin, never on a command line. Its unlock and the keychain check each have a time limit (`MEADOW_KEYCHAIN_TIMEOUT`, 20 s by default), and the first asc call has one too (`MEADOW_ASC_TIMEOUT`, 120 s). A keychain prompt that nobody answers stops the run with a message rather than holding it.

A real run, in order, stopping at the first failure:

1. **Safety checks:** clean tracked tree; HEAD equal to `origin/main` on any branch or detached (a task's working copy need not have a local `main`); `scripts/verify.sh` passes; GitHub reports no failing or pending checks for HEAD; the signing keychain is readable, checked with a time limit (the script never reads a password; if it is locked, unlock it as in "Unlocking the signing keychain" above).
2. **Build number:** the larger of App Store Connect's next number and the project's `CURRENT_PROJECT_VERSION`. Never reused, never lowered. If it is above the project's value, the script commits only those lines on a local branch `release/build-N`; it never pushes to `main`.
3. **Tag** `build/<version>-<build>`; refused if the tag exists on origin at a different commit. Pushed only after the upload succeeds.
4. **Archive and export** with manual Release signing in a generated `signing.xcconfig` and `ExportOptions.plist` under `build/`, never committed. The xcconfig resolves the profile only for the app's bundle id, so the `MeadowEngine` package target keeps its own settings. It checks afterwards that tracked files are unchanged.
5. **Upload** with `asc builds upload --wait`.
6. **Wait for `VALID`.** `INVALID` or `FAILED` stops the run.
7. **Encryption flag:** set only if App Store Connect has none. The app's Info.plist declares the key (no non-exempt encryption), so a processed build normally already carries it and the script sets nothing; the receipt says which case happened.
8. **Internal group:** add the build to the internal group named `Internal` (`MEADOW_TESTFLIGHT_GROUP` overrides, but the lookup only accepts internal groups). A missing or external group stops the run; the script never creates groups or testers.
9. **Receipt** written to `docs/release/receipts/<version>-<build>.json`, not committed. Record it and the build-number bump in a small PR, `chore(release): record build N`. That record merge only records a build: it is not a new build to upload.

If you do the steps by hand, each is its own command from the list above; the same order and the same refusals apply.

## Stop rule: required agreements

If App Store Connect answers `FORBIDDEN.REQUIRED_AGREEMENTS_MISSING_OR_EXPIRED`:

1. Keep the exact refusal text in your report.
2. Stop. Do not retry the same command.
3. Do not accept agreements for anyone, and do not look for another way around it.
4. The captain resolves it in App Store Connect. Resume only after they say so.

## App Review notes template

Use this only when the captain submits a build; they own the submission.

The notes live in `docs/release/app-store/listing.md` under Notes for App Review; paste them from there, so there is one copy.

Add no claim the app does not meet. The captain chose the Kids Category (ages 6 to 8); the age rating and privacy answers are drafted in `docs/release/app-store/listing.md` for the captain to enter.

## Rollback: expire a bad TestFlight build

TestFlight has no delete. To stop testers installing a bad build, expire it, with the captain's card first:

```
asc builds expire --build-id <BUILD_ID> --confirm
```

Then fix forward: the fix ships as a **new, higher build number**. Never reuse the expired number. Say in the report that the bad build was expired and which build replaces it. A build already submitted for review is the captain's to withdraw in App Store Connect.

## First real run

The script was written and tested against `asc` help text and stubs only; no real run had happened when this page was written. On the first real run, check that:

- the JSON fields it reads (`nextBuildNumber`, `buildId`, `processingState`, `usesNonExemptEncryption`, group ids and names) match what `asc` 7.x returns;
- the archive succeeds with the `MeadowEngine_MeadowEngine` resource bundle. The scoping was checked with `xcodebuild -showBuildSettings` for the app and UI-test targets, but a package target cannot be listed that way, so only a real archive proves it;
- a run that fails before the upload starts undoes its own local branch and tag. From the moment the upload starts they are kept, because the number may already be at Apple: the script says so and prints the two commands that undo them if App Store Connect has no such build. Do not reuse that number.

Fix what the run finds in a follow-up pull request, and add a lesson below.

## Lessons

When a release mistake teaches something, add one line here, in the form `YYYY-MM-DD: what went wrong; what to do instead.` One line, no story. Read them before you ship.

- 2026-12-19: A keychain prompt that nobody answered held a release run silently for 44 minutes; bound the keychain-reading calls that run before the upload, and check for a waiting `security` child before waiting longer. Archive, export and the calls after the upload are not bounded yet.

None yet.
