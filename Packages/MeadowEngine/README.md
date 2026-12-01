# MeadowEngine

The portable pedagogy engine for meadow, as a Swift Package.
It is pure logic with no SwiftUI or UIKit imports.

What is here:

- Item types (`multipleChoice`, `workspaceTap`), seeded item generators and deterministic answer checking.
- The hint ladder: a wrong answer never shows the solution, then narrower hint, narrower still, worked example, and a retry of the same item.
- The `TutorPolicy` seam, the engine-supplied `TutorContext`, an authored `ScriptedFallbackPolicy`, and a `TutorGuard` that checks every turn so it never states the answer.
- The skill graph and states, with "not checked yet" as its own state that never counts as passed.
- The six-part `SessionEngine` and the parent sentence.

Content is data: `Sources/MeadowEngine/Resources/skills.json`.
Counts and thresholds in `SessionConfig` and the do-it-alone spec are placeholders, to be tuned in the pilot.

Run the tests on the Mac:

```
cd Packages/MeadowEngine
swift test
```

See [architecture](../../docs/product/architecture.md).
