## What

<!-- One-paragraph summary of the change. -->

<!-- `Refs #NN` for a partial PR; `Closes #NN` only when the whole acceptance is met.
     Ready/Done/closure rules: docs/AGENT_RULES.md#ready-done-and-closure -->
Refs #

## Checklist

- [ ] Linked issue exists (issue-first rule)
- [ ] PR < 400 lines excluding generated files
- [ ] New or changed form: each new field, and where its first value comes from, or why only the person can know it (docs/AGENT_RULES.md#a-form-asks-only-for-what-the-app-cannot-know-5484)
- [ ] No hard-coded user-facing strings — new keys added to ARB with EN + FR + DE + ES + IT
- [ ] Clean codegen (`build_runner` from clean, generated files committed, zero drift)
- [ ] Tests added/updated; full suite green; bug fixes started from a failing test
- [ ] `flutter analyze` clean (including `test/`)
- [ ] No third-party tracking introduced
