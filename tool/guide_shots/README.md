# Guide screenshots

Re-shoots every screenshot of the user guide and the setup guide from a built web app, in the Demo workspace,
in each guide language. The contract is `docs/guide/AUTHORING.md`; the specs are `shots/<chapter>.json`.

```
mkdir /tmp/pw && cd /tmp/pw && npm i playwright-core        # once; needs a Chromium (the Playwright cache works)
flutter build web --release -o /tmp/guide-web
PW_DIR=/tmp/pw node tool/guide_shots/capture.mjs --web /tmp/guide-web --repo .                    # all, all languages
PW_DIR=/tmp/pw node tool/guide_shots/capture.mjs --web /tmp/guide-web --lang fr,de --chapter 02   # a chapter
PW_DIR=/tmp/pw node tool/guide_shots/capture.mjs --web /tmp/guide-web --only user-reserve-plan    # one screen
dart run tool/build_user_guide.dart && dart run tool/build_help.dart && dart run tool/build_guide_site.dart
```

- Files: `docs/wiki/images/<id>[--part].<lang>.b<commit>.jpg`; a re-shoot from a newer build writes the new name and
  removes the old one. `docs/wiki/images/_shots.<lang>.json` records build, version and date.
- A shot waits until the screen stopped moving and no spinner is left, clicks tip bubbles away (`keepTips` keeps one),
  and grows the window until a long form no longer scrolls; `parts` cut out one control (from the label `from` to the
  label `to`, or to the lower edge of the control `below`; `padBelow` keeps more under it, for a line that says the
  same words). `field:` before a name means the field that is called so, where a heading or a sentence says the same
  words.
- `cut` cuts the picture of the shot itself the way a part is cut (`from`, `to`, `below`, `pad`, `padTo`, `padBelow`), where a
  fixed `clip` would hold for one language and one build only.
- `show` scrolls until a control stands well inside the page. On a long page it comes before the `click`: a control that
  is off the screen is found, but a tap there goes nowhere. `fill` takes `nth` where the lines of a document have fields
  of one name. The browser keeps the time of the Demo's place (Europe/Paris), wherever the pictures are taken.
- Steps: `hash`, `click` (text, `@arbKey`, `@arbKey|name=value`, where a value may be another `@arbKey`, or a list of alternatives; `via` for a tab behind the
  overflow button), `at`, `viewport` (`[width, height]`), `type`, `fill`, `file` (the control that
  asks for a file, and a picture in `files/`: drawn, never a photo of somebody), `scroll`, `press`, `css`, `eval`, `wait`.
  A `url` shot photographs a static page of the build (the setup wizard) without entering the demo.
- A shot starts in the coworking space of the Demo. One that needs another business names it: `link` is the query of an
  address into the Demo, such as `space=practice&persona=owner&to=/setup`.
- A tip is clicked away by its own button, the smallest control that says it: at the desk the first control that
  holds the words is the whole frame, and a click in its middle once left the business for Me (#4836).
- On a failure the runner leaves a screenshot of the screen it was stuck on in `$TMPDIR/guide-shots-fail-*.png`.
- Defaults (1.2 device pixels, quality 62) keep a screenshot near 20 KB: the in-app help bundles five languages.

The invoicing recipes enter `/#/demo` directly, so capture does not depend on the configured server being current. They use fresh English Demo data: the refund recipe issues the selected synthetic credit, and the guest-pass recipe creates a synthetic sale. The sale temporarily enlarges the viewport to show the form, then restores the phone view. `fill` focuses the Flutter field before entering text.
