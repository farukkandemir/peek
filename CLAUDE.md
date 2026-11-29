# Peek

macOS window switcher. Read these before any work:

- `SPEC.md` — what to build. Only build what's in it.
- `DECISIONS.md` — decisions on open details, the build plan with progress checkboxes, and technical notes. Update it when a new decision is made or a step is finished.

## Working rules

- I'm new to Mac development: keep explanations short and simple.
- Don't add features beyond SPEC.md. Polish ideas go under "Later" in DECISIONS.md.
- Ask before any big decision.
- Work in small steps from the build plan; each step must be runnable and tested before moving on.

## Definition of done (every build step)

A step is done only when all of these are true, in this order:

1. **Code** — the step's code is written, nothing beyond the step.
2. **Functional tests** — unit tests (Swift Testing) for the step's logic, e.g. window order, key-press handling, This Desktop / All Desktops filtering. They all pass.
3. **UI tests** — XCUITest tests for Peek's own windows (switcher panel, Dock preview, Preferences). UI views take plain window data, so tests can feed fake windows instead of needing real apps open. They all pass.
4. **Real-app check** — build and run the real app, and check what tests can't reach (real Cmd+Tab, other desktops, the Dock) by driving it and taking screenshots. Write that step's manual checklist in DECISIONS.md.
5. **Fresh-agent review** — a new agent with no chat history reviews the step. It gets only SPEC.md, DECISIONS.md, CLAUDE.md and the step's diff, and reports bugs, missing tests, and anything outside the spec. Fix every real finding, or write down why not.
6. **User test** — I run it myself and say OK.
7. **Record** — tick the step's checkbox in DECISIONS.md and commit.

Never skip or reorder these. If a check fails, say so plainly with the output.
