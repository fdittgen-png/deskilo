// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Forms are built from the form kit (lib/core/ui/form_kit.dart), not by hand.
// See .claude/skills/deskilo-forms.
//
// The design system stopped at the form field: tokens, radii and colours
// are enforced, but each form chose its own field, spacing and fallback
// text. Measured on master 2026-10-07 (hand-written lib/, generated files
// excluded):
//
//   * raw `TextField(` / `TextFormField(` outside lib/core/ui   — counted
//   * `SizedBox(height: <number>` in presentation code           — counted
//   * `l10n?.key ?? '<English>'` fallbacks                        — counted
//   * an e-mail field without `autofillHints`                     — counted
//
// ## Ratchets, the house mechanism
//
// Nothing here is banned outright: existing forms migrate when they are
// touched. Each number may only FALL. A change that lowers one lowers the
// ceiling in the same commit (the failure says so), so the ground taken is
// kept; a change that raises one is asked to use the kit instead.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// Ceilings measured 2026-10-07, then lowered by the expense sheet's move to
/// the kit and the e-mail autofill fixes. Lower them as forms move.
const int _rawDropdownCeiling = 3; // #4795 slice 10 remainder: the rest of money's pickers are the kit's AppDropdownField or, in a bar or at the end of a row, its AppCompactDropdown; the directory's two and the studio's session offer stay with #4794 (32 -> 3); #4795 slice 10 remainder: the workspace, stock, profile, booking and help pickers and the first half of money's pick through the kit's AppDropdownField or, in a bar, a toolbar or at the end of a row, its AppCompactDropdown (97 -> 32); #4795 slice 10 the SAF-T header, the leases, the rented room and its members, and the guide's destinations pick through the kit (106 -> 97); #4795 slice 10 the valuation movements and replaced batch and the equipment line pick through the kit (109 -> 106); #4795 slice 10 the question type, the stock variant values, the supplier article, the resource slot, connector and fee pick through the kit (117 -> 109); #4795 slice 10 the desk's booking and filters and the privacy records pick through the kit (123 -> 117); #4795 slice 5 the money tasks' eighteen pick through the kit (141 -> 123); #4704 the service VAT rate, the supply class and the two VAT regime fields are the kit's (147 -> 143); #4662 the VAT group and the book's issuer (143 -> 141)
const int _rawFieldCeiling = 9; // #5540 a search of Me's is the kit's field (10 -> 9); #4795 slice 10 remainder: every form field outside Me's pages and the directory's threads is the kit's AppTextField, the search boxes the kit's AppSearchField and the composers its AppComposerField; Me's and the directory's stay with #4794 (127 -> 12); #4795 slice 10 the VAT exemption reason, the recorder's note and the guide's title and step text are the kit's (131 -> 127); #4795 slice 10 the export accounts, the level price and the connection form are the kit's (148 -> 131); #4795 slice 10 the question labels, choices and rule, the validation threshold and the seat name and chair are the kit's (154 -> 148); #4795 slice 10 the text prompt, the message edit, the application comment, the reset phrase and the deletion reason are the kit's (159 -> 154); #4795 slice 6 the accessory's name and supplement, the wording's search and word are the kit's (163 -> 159); #4810 the group name dialog is the kit's field (164 -> 163); #4662 the mention lines, the VAT rate row and the book chart's account are the kit's (169 -> 164); #4657 the legal identity address, identifiers, reason and VAT account are the kit's (176 -> 169); #4644 the payment instructions fields are the kit's (177 -> 176); #4660 a new rights request is the kit's form task (178 -> 177); #4659 the change by law is the kit's task with its rate and date fields (180 -> 178); #4501 the VAT exemption reason is picked (181 -> 180); #4492 the document library's add form is the kit's sheet (183 -> 181); #3650 the WhatsApp dialog and the invite sheet take the phone in the kit's phone field (186 -> 184); #3612 the money module's payment, schedule and member-payment amounts and dates use the kit's amount and date fields (189 -> 186); #3552 the services screen and the setup step share the kit's service sheet (191 -> 189); #3563 the book, bank, supplier, tax and onboarding country/currency fields use the lookup kit (193 -> 191); #3072 the fee-band rows use the kit too (196 -> 193); the billing and carnet editors use the kit; the book's software is a list; #2383 the legacy new-conversation sheet left lib/.
const int _literalGapCeiling = 1; // #5540 a gap of Me's reads its token (2 -> 1); #4795 slice 10 remainder: the hairline gaps take AppSpacing.xxs, the waiting slots and the splash a named KitMetrics value; Me's and the directory's stay with #4794 (12 -> 2); slice 10 the PIN, the bill cards, the act form, the filters, the journey, the usage line, the policy card and the bubble read AppSpacing (24 -> 12); #4421 the spacing gaps read AppSpacing (240 -> 24); #3552 the service editor and its setup step use the kit's gaps (242 -> 240); #2557 C4 the finances card uses padding; #2575 the room offer line uses the token; #2286 and #2291 use spacing tokens; #2383 the legacy conversation list left lib/; #3599 the finances summary uses the token; #3587 the open-invoice card left lib/; #3587 the old month list left lib/.
const int _fallbackCeiling =
    0; // 2026-10-11 #2388: the last 493 went with the files the VAT and MCP branches had held; before that -5 810, strings read context.l10n (never null), the English lives in the ARB only; what is left sits in files an open branch was changing. 2026-10-11 the help buttons open the guide site: -34. 2026-10-10 #2383: -15, the legacy conversation list left lib/. 2026-10-10 #2405: +4, the consent text's two new sections — its English fallback is the text of record the version pin hashes, so it cannot read the catalogue. 2026-10-10 #2357: the VAT return screen drops the transmit snacks. 2026-10-10 #2327: the demo persona labels read the catalogue. 2026-10-10 #2328: the deletion request reads the catalogue; 2026-10-09 #2313: the scenario tips read the catalogue, not inline English.
const int _emailWithoutAutofillCeiling = 0;

Iterable<File> _lib() => handWrittenDartFiles('lib');

bool _isKit(String path) => path.startsWith('lib/core/ui/');

bool _isPresentation(String path) =>
    path.contains('/presentation/') || path.startsWith('lib/app/');

final _rawField = RegExp(r'\b(TextField|TextFormField)\(');

/// #4704 -- a raw platform dropdown: a form picks through the kit's AppDropdownField.
final _rawDropdown = RegExp(r'\b(DropdownButtonFormField|DropdownButton)\s*(<[^(]*>)?\(');
final _literalGap = RegExp(r'SizedBox\(\s*height:\s*\d');

/// One `l10n?.key ?? '…'` (or `l10n?.key(arg) ?? '…'`), wherever the
/// formatter breaks the line: counted per fallback, not per line, so
/// reformatting moved code cannot move the number either way.
final _fallback = RegExp(r"l10n\??\.\w+(?:\([^()]*\))?\s*\?\?\s*'");

/// Every match of [pattern] in [files], comment lines left out.
int _matches(Iterable<File> files, RegExp pattern) {
  var n = 0;
  for (final f in files) {
    final code = f
        .readAsLinesSync()
        .where((line) => !line.trimLeft().startsWith('//'))
        .join('\n');
    n += pattern.allMatches(code).length;
  }
  return n;
}

int _count(Iterable<File> files, RegExp pattern) =>
    scanLines(files, pattern.hasMatch).length;

/// E-mail fields whose call (the next 12 lines) names no autofill hint.
int _emailWithoutAutofill(Iterable<File> files) {
  var n = 0;
  for (final f in files) {
    final lines = f.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      if (!lines[i].contains('TextInputType.emailAddress')) continue;
      final from = (i - 12).clamp(0, lines.length);
      final to = (i + 12).clamp(0, lines.length);
      final window = lines.sublist(from, to).join('\n');
      // A hint passed straight (`autofillHints:`) or through a form's own
      // helper parameter (`AutofillHints.email`) both count.
      if (!window.contains('autofillHints') &&
          !window.contains('AutofillHints.')) {
        n++;
      }
    }
  }
  return n;
}

void _ratchet(String what, int count, int ceiling) {
  expect(
    count,
    lessThanOrEqualTo(ceiling),
    reason:
        '$what grew to $count (ceiling $ceiling). Build the form with '
        'the form kit (lib/core/ui/form_kit.dart) instead.',
  );
  expect(
    count,
    ceiling,
    reason:
        '$what fell to $count — lower the ceiling to $count in this '
        'commit, so the next change cannot win the ground back.',
  );
}

void main() {
  final files = _lib().toList();
  final outsideKit = files.where((f) => !_isKit(f.path)).toList();
  final presentation = files.where((f) => _isPresentation(f.path)).toList();

  test('raw text fields outside the form kit only ever decrease', () {
    _ratchet(
      'Raw TextField/TextFormField',
      _count(outsideKit, _rawField),
      _rawFieldCeiling,
    );
  });

  test('#4704 raw dropdowns outside the form kit only ever decrease', () {
    _ratchet(
      'Raw DropdownButton/DropdownButtonFormField',
      _count(outsideKit, _rawDropdown),
      _rawDropdownCeiling,
    );
  });

  test('literal vertical gaps in presentation code only ever decrease', () {
    _ratchet(
      'SizedBox(height: <number>)',
      _count(presentation, _literalGap),
      _literalGapCeiling,
    );
  });

  test('inline English fallbacks only ever decrease', () {
    _ratchet(
      "l10n?.key ?? '<English>'",
      _matches(outsideKit, _fallback),
      _fallbackCeiling,
    );
  });

  test('e-mail fields without autofill hints only ever decrease', () {
    _ratchet(
      'E-mail field without autofillHints',
      _emailWithoutAutofill(outsideKit),
      _emailWithoutAutofillCeiling,
    );
  });
}
