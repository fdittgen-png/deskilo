# Adding a language

How a maintainer adds a language to DesKilo and has it reviewed. The languages the
app ships are one list: the ARB bundles under `lib/l10n/`, which
`AppLocalizations.supportedLocales` reads. Every other place that names the
languages is held to that list by `test/lint/locale_lists_test.dart`; adding the
bundles turns that test red at each place that still names the old set, and the
red lines are the checklist below.

English (`en`) is the canonical language (ADR 0007). A language ships only with a
reviewed translation of every key: a partial or machine-only translation is not
published.

## How a language is resolved

- **App strings.** Flutter's own resolution over `supportedLocales`, which lists
  English first (`tool/build_l10n.dart` puts it there). A device in a
  shipped language reads it in any region (`fr_LU` reads French); a device in a
  language the app does not ship reads English (`test/i18n/locale_fallback_test.dart`).
  There is no `localeResolutionCallback`, and the script of a locale is not used:
  a language is one bundle. On the web only English is in the first download; the
  others are fetched when a person or a document needs them (`loadAppLocalizations`).
  There is no `l10n.yaml`: with one, the Flutter tools write over that part.
- **Regional formats.** Numbers and dates follow the format locale, which is
  independent of the reading language: the shown language paired with the
  device's region (personal surfaces) or the business's country (business
  screens), else the closest pairing, else the language's home region
  (`defaultFormatLocale` and `kFormatLocales` in `lib/core/i18n/app_format.dart`,
  `test/core/i18n/default_format_locale_test.dart`). A new language needs its
  pairings in `kFormatLocales`, its home region first, and `intl` must have
  symbols for them.
- **Documents.** A document is printed in the reader's language, else the
  business's document language, else the country's first shipped language, else
  English (`lib/core/locale/report_language.dart`). The server accepts a document
  language through `document_language_supported`.

## The procedure

1. **Open an issue** naming the language, the reviewer (a person who reads it
   natively) and the regions it is used in.
2. **Translate the strings.** Add `<feature>_<lang>.arb` beside every
   `<feature>_en.arb` in `lib/l10n/_fragments/`, add the code to
   `supportedLocales` in `tool/build_arb.dart`, then run
   `dart run tool/build_arb.dart` and `dart run tool/build_l10n.dart`. Placeholders, plural
   and select branches follow the English entry (`test/i18n/arb_icu_test.dart`);
   proper names and technical codes stay as they are.
3. **Run `flutter test test/lint/locale_lists_test.dart`.** Each failure names a
   file and line, or a SQL function or table check, that still lists the old
   languages. Update each one:
   - the Dart sets and pickers in `lib/` (the language pickers' endonyms, the
     help and guide languages, the report template overlays, the role, question
     and postal-name editors, the demo organisation);
   - the tools (`tool/build_arb.dart`, the MCP label languages, the guide and web
     checks);
   - the web pages under `web/` (boot status, welcome, product, guide);
   - the Edge functions under `supabase/functions/` (push notification bodies,
     invoice and reminder emails), with their texts in the new language;
   - the SQL: one new migration redefines every function the test names and
     replaces every table check it names (never edit an applied migration),
     with its pgTAP proof. `document_language_supported` is the server's list of
     document languages.
4. **Write the guides.** The user and setup guides under `docs/wiki/` in the new
   language, added to `guides` in `tool/build_help.dart` and to the guide site
   tools; then `dart run tool/build_help.dart` writes `assets/help/<lang>.md` and
   its anchors, which the test also requires.
5. **Add the regional formats** to `kFormatLocales` and the rows of
   `default_format_locale_test.dart` for the new language.
6. **Platform prerequisites.** The store listings (`fastlane/metadata/android/`
   and `fastlane/metadata/ios/`) and the F-Droid metadata gain the language when it is
   published there. The till board's screen has its own languages, compiled into
   its firmware (`firmware/till/main/strings.c`); the app offers the board only
   those (`lib/core/devices/esp_rom/board_settings.dart`), so a board language
   is a separate firmware change.
7. **Run the gates.** `test/i18n` walks the main surfaces and every screen of the
   accessibility matrix in each non-English bundle at phone width
   (`text_expansion_test.dart`, `screen_locales_test.dart`); they read the
   bundles, so the new language is walked without editing them. Tests elsewhere
   that name languages for their own cases keep their lists.

## The review

The reviewer reads the app in the new language on a phone and on a desktop
window, and records on the issue, by surface: onboarding, a reservation, an
approval, an invoice and its PDF, the help guide, a notification and an email.
For each: clipped or overflowing labels, wrong register or terminology, untranslated
text, number and date formats, and whether invoice references, amounts, phone
numbers and account identifiers read and copy whole. A finding becomes a fix in
the language's pull request or a new issue; the language is switched on only
with the review recorded.

## Right-to-left and other scripts

Every shipped language is written left to right in the Latin script. Part of the
layout uses directional insets and alignments, part still says left and right;
no right-to-left bundle or pseudo-locale exists, and the report fonts are Roboto. A
right-to-left language, or one in another script, starts with its own issue:
the directional review of every surface, the fonts of the app and of the printed
documents, and how identifiers and amounts are isolated inside right-to-left
text.
