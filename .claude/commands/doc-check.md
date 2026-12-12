---
description: The whole documentation lint — images against references, anchors against the app and the five languages, the generated help against the guides.
---
# /doc-check — is the documentation honest?

```
dart run tool/media.dart check
dart run tool/build_help.dart && git diff --stat assets/help
flutter test test/lint test/features/help test/core/help
```

Then report, as a short list, every one of these that is not true:
1. Every image a guide references exists; every image on disk is
   referenced by at least one guide.
2. `assets/help/` is in step with `docs/wiki/` (the diff above is empty).
3. Every help symbol has an anchor (`help_coverage_test`), every anchor
   exists in all five guides of its family (`help_anchor_test`), and every
   topic needle is a substring of a heading line in all five (`help_hint_test`).
4. The five guides are structurally parallel: same headings, same
   anchors, same image names.
5. `.media-workbench/index.md` covers every image and no image is
   described as "".
6. `dart run tool/media.dart slots` — list the image slots still waiting.

Fix what is mechanical; list what needs a decision.
