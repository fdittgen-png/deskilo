---
description: Refresh the technical reference from the repository; the merge copies the technical pages and their images to the GitHub wiki, and the user and setup guides live only on the guide site.
---
# /doc-wiki — the wiki, current and complete

## 1. The technical reference
Regenerate `docs/wiki/Technical-Reference.md` from what the repo actually
says, never from memory:
- Flutter and Dart versions (`.flutter-version` / the workflow pins), every
  dependency in `pubspec.yaml` with one line on why it is there.
- Architecture: feature-first layout, domain purity (no Flutter, no l10n
  in `domain/`), Riverpod 3 with codegen, freezed, go_router, the
  layering pairs the lint allows.
- The server: Postgres and RLS, writes only through RPCs, the rolled-back
  migration harness, the system columns, the instance bundle.
- Every lint gate in `test/lint/` and what it protects, in a table.
- The workflows: CI, the release train, the web publish, F-Droid.
- The ADR index from `docs/decisions/`, one line each.
- Standards and references the app implements: EN 16931, the VAT
  directive, NF Z 10-011, Factur-X, FEC, SAF-T, DATEV.
- Licences: the app's AGPL-3.0-or-later, the fonts, the assets.

## 2. The copy on the wiki
Nobody copies by hand any more: after each merge to master that changes
`docs/wiki`, the workflow `Publish · Wiki pages` (`wiki.yml`) copies every
page and the images it shows with `scripts/publish_wiki.py`.

The user guide and the setup guide are NOT wiki pages: they are published as
the guide site (`https://fdittgen-png.github.io/deskilo/guide/<lang>.html`,
`setup-<lang>.html`, each section's element id is its anchor) and bundled as
the in-app help. `docs/wiki/User-Guide.md` and its siblings stay in the repo
(they feed `build_help` and `build_guide_site`) but are never copied to the
wiki. A page links a guide by its address on the guide site, never as
`[x](User-Guide#slug)`.

Never write on the wiki itself. A page changed there is not replaced: the run
names it and ends red. Take the text over into `docs/wiki`, or start the
workflow by hand with `overwrite`.

## 3. Check
`python3 scripts/publish_wiki.py --check`: `_Sidebar.md` lists every wiki page,
no page links a guide page, every link and image exists. `_Sidebar.md` also
lists the guide site's ten pages; `/doc-check` is clean.
