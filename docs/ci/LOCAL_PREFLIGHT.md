<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->
# Local preflight

```
dart run tool/preflight.dart --list       # decide only, run nothing — the usual call
dart run tool/preflight.dart              # against origin/master
dart run tool/preflight.dart --base HEAD~1
```

In a worktree, prefer `--list` and run only the generators it names: the
build_runner step of a full run can hang there.

Every generated tree in this repository has a drift gate, and every drift
gate runs in CI. A generator forgotten locally therefore costs a full
round trip — twenty minutes and a runner — to learn something the working
tree already knew: that `lib/l10n/app_en.arb` lacks the string just added
to a fragment.

The preflight reads the changed paths, selects the generators that own
the outputs those paths invalidate, runs them in dependency order, and
says which generated files it had to rewrite.

| exit | meaning |
|---|---|
| 0 | nothing drifted, or nothing was selected |
| 1 | a generated file was out of date and has been rewritten — commit it |
| 2 | a generator failed |

## What selects what

| input | generator |
|---|---|
| a `.dart` source whose `.g.dart` or `.freezed.dart` sibling is checked in | `build_runner build`, first — the capability page's standings depend on the sibling (#1446 C5a) |
| `lib/l10n/_fragments/**` | `build_arb.dart`, then `build_l10n.dart` |
| `workspace_feature.dart` | `build_feature_registry_sql.dart`, `build_builtin_templates.dart` |
| `workspace_process.dart` | `build_process_catalogue.dart`, `build_process_labels.dart` |
| `docs/wiki/**` | `build_help.dart` |
| `supabase/migrations/**` | `build_business_kinds.dart`, `build_dk_codes.dart`, `record_applied_migrations.dart` |
| any hand-written `lib/**.dart` | `l10n_audit.dart` |

The order in `tool/preflight/preflight.dart` is the dependency order: the
ARB aggregate is built before `build_l10n.dart` reads it.

The file that sets up a server is not in this table. Each build of the app
makes it from `supabase/` (`packages/deskilo_asset_gzip`); the repository
holds a small fixed file at `assets/instance/bundle.json`. To read the whole
file: `dart run tool/build_instance.dart` writes `build/instance/bundle.json`.

## What it deliberately does not do

* **It selects nothing for a path it does not recognise.** A preflight
  that ran every generator on every change would be switched off within a
  week. The drift gates in `test/lint` remain the authority; this is the
  reminder, not the proof.
* **A generated file selects nothing by itself.** It is an output. If it
  did select its own generator, running the generator would select it
  again, forever.
* **It never touches a backend or GitHub.** It runs generators and `git`.
  It does not merge, close, assign, dispatch, apply a migration or write
  to a database — the boundary #1447 draws around a delivery helper.
* **It does not replace `flutter analyze --fatal-infos lib test tool`
  or the suite.** Run those too, as `docs/AGENT_RULES.md` requires.

## Adding a generator

Add the input rule in `tool/preflight/preflight.dart`, put the command in
`_order` at the position its inputs demand, and add the case to
`test/tool/preflight_test.dart`. Bump `preflightVersion` when a rule
changes, so a report can say which rules decided.

<!-- dated: 2026-09-26 — #1654 analyzer plugin migration -->
Run `dart analyze --fatal-infos` with the pinned SDK as well as the Flutter check. It waits for Riverpod plugin diagnostics; the Flutter LSP command can finish before those arrive. A plugin setup failure is a failed check.
