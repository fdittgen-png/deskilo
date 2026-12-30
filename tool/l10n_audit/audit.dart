// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1365 — every user-facing literal the app could show, found by reading
// the source the way the rule is written.
//
// #1863 — the one localization scanner. `no_hardcoded_strings_test` pinned
// ONE shape, `Text('literal')` on one line; that rule now lives here as
// [displayedText]. The audit #1365 asked for is wider: a label, a hint, a
// tooltip, a semantic label, a snack, a dialog title, a chip — anywhere
// a string reaches a member's eyes. This finds those positions and
// reports what is NOT going through `AppLocalizations`.
//
// The repository's idiom is `context.l10n.someKey`: the localizations are
// never null (#2388). A literal that still follows a localized value (an
// old `?? 'fallback'`) is not what a member reads, so a literal counts only
// when nothing hands it a localized value first.
import 'dart:io';

/// Where a string becomes something a member reads.
const Map<String, String> uiPositions = {
  'label': 'label',
  'labelText': 'field label',
  'hintText': 'field hint',
  'helperText': 'field helper',
  'errorText': 'field error',
  'counterText': 'field counter',
  'prefixText': 'field prefix',
  'suffixText': 'field suffix',
  'tooltip': 'tooltip',
  'semanticLabel': 'accessibility label',
  'semanticsLabel': 'accessibility label',
  'title': 'title',
  'subtitle': 'subtitle',
  'confirmDismissLabel': 'dismiss label',
  // #3462 -- positions that take a LIST of strings, read item by item.
  'readmeLines': 'document lines',
  'bullets': 'bullet list',
  'paragraphs': 'paragraphs',
};

/// Widgets and calls whose next positional argument is displayed text.
/// `AppSnack.x(context, …)` takes the context first, so the literal it
/// shows is matched through its own shape below.
const List<String> textWidgets = ['Text', 'SelectableText', 'TextSpan'];

/// Positions written as a call rather than a named argument: a tooltip's
/// `message:` (the bare name is a trace message elsewhere) and the four
/// snack helpers, which are how the app talks back after an action.
final _callPositions = <RegExp, String>{
  RegExp(r'Tooltip\(\s*message:\s*'): 'tooltip',
  RegExp(r'AppSnack\.\w+\(\s*context,\s*'): 'snack',
  RegExp(r'SemanticsProperties\(\s*label:\s*'): 'accessibility label',
};

/// An interpolation that already carries a localized value: the literal
/// around it is punctuation and spacing, not wording.
final _localizedInterpolation = RegExp(r'\$\{?\w*([lL]10n|strings)\b');

/// A literal made only of interpolations, punctuation and short tokens:
/// the words come from what is interpolated, so there is nothing here to
/// translate. `'$stateLabel · $count'` is the shape.
bool _onlyInterpolations(String literal) {
  final withoutSlots = literal.replaceAll(RegExp(r'\$\{[^}]*\}|\$\w+'), '');
  return !RegExp(r'[A-Za-zÀ-ÿ]{3}').hasMatch(withoutSlots);
}

/// The report designer's placeholder syntax (`{{ member }}`): a template
/// token the engine substitutes, never prose.
final _placeholderOnly = RegExp(r'^[\s{}|\w.—-]*\{\{[^}]*\}\}[\s{}|\w.—-]*$');

/// A colour written as its own code (`#EBDCC9`): the example beside a
/// colour field, and a thing no language spells differently.
final _colourCode = RegExp(r'^#[0-9A-Fa-f]{3,8}$');

/// A literal that is a key, a path, a wire value or a format — never
/// prose. Judged on the literal alone, so the rule can be read.
final _technical = RegExp(
  r'''^([a-z][A-Za-z0-9_]*|[A-Za-z0-9_.:/\\-]*[/.][A-Za-z0-9_.:/\\-]*|[#$%(),:;|+*=<>\[\]{}\s.\-_/\\]*|[A-Z_]+|\d[\d\s.,:-]*)$''',
);

/// The positions a string may sit in and never be shown: keys, wire
/// values, log and trace text, asset names.
final _neverShown = RegExp(
  r'''(Key\(|ValueKey|Semantics\(\s*identifier|debugPrint|TraceLogger|'''
  r'''\.log\(|package:|assets/|http|mailto:|'''
  r'''RegExp\(|DateFormat\(|NumberFormat\(|\.parse\(|jsonDecode|'''
  r'''\.rpc\(|\.from\(|\.select\(|\.eq\(|\.order\(|\btest\(|expect\()''',
);

/// Why a file's literals are not going through `AppLocalizations`.
///
/// Each entry is a decision, not an amnesty: the reason says what would
/// break if the words were translated, and the count is a ratchet — a
/// new literal in one of these files fails the lint until somebody
/// writes down why it belongs to the same class.
const Map<String, ({int allowed, String reason})> classifiedLiterals = {
  // the names of the Demo's two kinds of delivery charge: data a business types itself, like the names of its services
  'lib/features/money/data/in_memory_charge_code_repository.dart': (
    allowed: 2,
    reason: 'names a business gives its charges, seeded for the Demo and the tests',
  ),
  // #3462 -- the archive add-ons' README lines: a verbatim English document
  // that cites the statute it rests on (ETA s.286, ITA s.230, § 146 AO); the
  // file is written for the tax authority's reader, not the interface's.
  'packages/deskilo_jurisdiction_ca/lib/src/ca_archive.dart': (
    allowed: 5,
    reason: 'a verbatim English README with its statutory citations',
  ),
  'packages/deskilo_jurisdiction_de/lib/src/de_archive.dart': (
    allowed: 4,
    reason: 'a verbatim English README with its statutory citations',
  ),
  // #3429 — the FEC's journal names: the regulatory file states them in
  // French whatever language the reader uses (the DGFiP's file, not interface
  // text), so they are not translated.
  'packages/deskilo_jurisdiction_fr/lib/src/fr_fec_format.dart': (
    allowed: 4,
    reason: 'the FEC journal labels (Ventes, Banque, Achats, Opérations '
        'diverses): statutory French names written into the file',
  ),
  // #4169 -- the Demo shop's dimension values (Red, Blue): invented stock
  // data stored as a business keeps it, read back by the same port.
  // #4479 -- the Demo's packaging units are the BUSINESS's own words for its own units (a box, a carton, a roll: master data a
  // business names itself), shown in the language they were given, as the Demo's colour and zone names are.
  // #4735 M3 -- the Demo persona's two seeded meetings: their titles are what their organiser typed, kept as typed, as a
  // business's own names are.
  'lib/core/demo/data/demo_me_meetings.dart': (
    allowed: 2,
    reason: 'the titles the Demo meetings\' organisers typed: a person\'s own words, not interface text',
  ),
  'lib/core/demo/data/demo_workspace_units.dart': (
    allowed: 4,
    reason: 'the Demo business\'s own names for its packaging units, master data and not interface text',
  ),
  'lib/core/demo/seed/demo_billing_customer_seed.dart': (
    allowed: 1,
    reason: 'the Demo business\'s own name for a customer\'s second address, typed by the business and not interface text',
  ),
  // #4522 -- the Demo business's own names for its payment-term profiles: master data a business names itself.
  'lib/features/money/data/in_memory_payment_term_profile_repository.dart': (
    allowed: 3, // #4051 net 10, net 30 and 45 days end of month
    reason: 'the Demo business\'s own names for its payment-term profiles, master data and not interface text',
  ),
  // #2313 — the demo session's own records: invented data stored as a
  // space would store it (a cleaning contract, its VAT rates, calendar
  // rows), never interface text; a real space's records are not
  // translated either.
  'lib/core/demo/seed/demo_calendar_seed.dart': (
    allowed: 4,
    reason: 'demo records: calendar rows as a space stores them, an event '
        'titled `type.action` as the server writes it',
  ),
  'lib/core/demo/seed/demo_people_seed.dart': (
    allowed: 8,
    reason: 'demo records: badge labels, document titles and a group '
        'name as a space stores them',
  ),
  'lib/core/demo/seed/demo_second_space_seed.dart': (
    allowed: 2,
    reason: 'demo records: the German space\'s document titles as it '
        'stores them',
  ),
  'lib/core/demo/seed/demo_second_space_money_seed.dart': (
    allowed: 1,
    reason: 'demo records: what the German space calls Bruno\'s half days '
        'on the invoice it stores, not an application label',
  ),
  'lib/core/demo/seed/demo_new_york_seed.dart': (
    allowed: 2,
    reason: 'demo records: the title and the line of the product New York '
        'sells, as an invoice stores them',
  ),
  'lib/core/demo/seed/demo_network_seed.dart': (
    allowed: 2,
    reason: 'demo records: the page titles of a saved report as a space '
        'stores them',
  ),
  'lib/core/demo/seed/demo_money_seed.dart': (
    allowed: 7,
    reason: 'demo records: VAT rate labels and an expense title as a '
        'space stores them, and the title of a contract the business pays (#5203)',
  ),
  'lib/core/demo/seed/demo_french_reporting_seed.dart': (
    allowed: 3,
    reason: 'demo records: the title and the two line labels of the goods '
        'invoice (#4163), as a space stores them',
  ),
  'lib/core/demo/seed/demo_london_seed.dart': (
    allowed: 3,
    reason: 'Demo records: the London space\'s VAT rate labels as the '
        'space stores them (#3290)',
  ),
  'lib/core/demo/seed/demo_city_money_seed.dart': (
    allowed: 2,
    reason: 'Demo records: English invoice descriptions as the London and '
        'New York businesses would store them, not application labels',
  ),
  'lib/core/demo/seed/demo_freelancer_seed.dart': (
    allowed: 1,
    reason: 'Demo records: the freelancer\'s one VAT rate as the fictional '
        'business names it (#4168), not an application label',
  ),
  'lib/core/demo/seed/demo_practice_seed.dart': (
    allowed: 1,
    reason: 'Demo records: the practice\'s invoice title as the fictional '
        'business stores it (#3863), not an application label',
  ),
  'lib/core/demo/seed/demo_city_purchase_seed.dart': (
    allowed: 1,
    reason: 'Demo records: an English supplier invoice title as the '
        'fictional business stores it, not an application label',
  ),
  'lib/core/demo/seed/demo_city_workflow_seed.dart': (
    allowed: 5,
    reason: 'Demo records: fictional expense, badge and document titles stored by '
        'the English-speaking spaces, not application interface labels',
  ),
  'lib/core/diagnostics/doctor_english.dart': (
    // 31: the five answers about the read and write rights, the three about
    // the jobs of the database and the one about a business that moved and is
    // here again are findings of the same kind, worded for the panel by
    // instanceDoctorGrants*, instanceDoctorJobs* and instanceDoctorMovedBack*
    allowed: 31,
    reason: "the operator's English: what the command line and the support "
        'bundle print for a typed doctor finding; the panel words the same '
        'findings from the ARB catalogue (instanceDoctor*) in the '
        "member's language (#3489, #3916).",
  ),
  'lib/core/instance/instance_builder.dart': (
    allowed: 13,
    reason: 'cloud region names as the provider spells them — a place '
        'name plus the identifier the console shows.',
  ),
  // #4481 -- the designer's sample receipt: invented fixture data a design previews against, as the rest of the sample.
  'lib/features/money/presentation/report_sample_data.dart': (
    allowed: 2,
    reason: 'the designer\'s sample receipt: invented fixture data, never interface text',
  ),
  'lib/features/money/presentation/widgets/report_texts_panel.dart': (
    allowed: 1,
    reason: 'the field label IS the placeholder the owner types into a '
        'layout (`text.<their key>`); translating the token would stop '
        'it matching.',
  ),
};

class Finding {
  Finding({
    required this.path,
    required this.line,
    required this.position,
    required this.literal,
  });

  final String path;
  final int line;
  final String position;
  final String literal;

  /// Where in the app it lives: `features/money`, `core/instance`, …
  String get surface => path.split('/').skip(1).take(2).join('/');
}

/// The literal in [line] at [start] (the opening quote), or null when it
/// is not a simple single-line literal.
String? _literalAt(String line, int start) {
  final quote = line[start];
  final buffer = StringBuffer();
  for (var i = start + 1; i < line.length; i++) {
    final c = line[i];
    if (c == r'\') {
      i++;
      continue;
    }
    // #1863 — `${…}` is code, and its own quotes do not end the literal.
    if (c == r'$' && i + 1 < line.length && line[i + 1] == '{') {
      var depth = 0;
      for (; i < line.length; i++) {
        final d = line[i];
        buffer.write(d);
        if (d == '{') depth++;
        if (d == '}' && --depth == 0) break;
        if (d == "'" || d == '"') {
          final close = line.indexOf(d, i + 1);
          if (close < 0) return null;
          buffer.write(line.substring(i + 1, close + 1));
          i = close;
        }
      }
      continue;
    }
    if (c == quote) return buffer.toString();
    buffer.write(c);
  }
  return null;
}

/// #3462 -- the string literals that are items of the list literal opening
/// at [col] on [lines]`[row]` (`lines: ['a', 'b']`, wrapped or not): the
/// positions `uiPositions` name accept a list as well as one string. Only
/// the list's own items count; a literal inside a call or a nested list in
/// it does not. Returns (line index, literal) pairs.
List<(int, String)> _listItems(List<String> lines, int row, int col) {
  final out = <(int, String)>[];
  var depth = 0;
  for (var r = row; r < lines.length && r < row + 60; r++) {
    final line = lines[r];
    var c = r == row ? col : 0;
    while (c < line.length) {
      final ch = line[c];
      if (ch == '/' && c + 1 < line.length && line[c + 1] == '/') break;
      if (ch == "'" || ch == '"') {
        final raw = c > 0 && line[c - 1] == 'r';
        final literal = _literalAt(line, c);
        if (literal == null) return out;
        if (depth == 1) {
          // an item only when the list's comma or bracket precedes it
          final before = line.substring(0, c).trimRight();
          final item = before.isEmpty ||
              before.endsWith(',') ||
              before.endsWith('[') ||
              (raw && before.endsWith('r'));
          if (item) out.add((r, literal));
        }
        // skip past the literal's closing quote on this line
        var end = c + 1;
        while (end < line.length && line[end] != ch) {
          if (line[end] == '\\') end++;
          end++;
        }
        c = end + 1;
        continue;
      }
      if (ch == '[' || ch == '(' || ch == '{') depth++;
      if (ch == ']' || ch == ')' || ch == '}') {
        depth--;
        if (depth == 0) return out;
      }
      c++;
    }
  }
  return out;
}

/// True when the literal at [index] is the fallback of a `??`, on this
/// line or continued from the previous one.
bool _isFallback(String line, int index, String? previous) {
  final before = line.substring(0, index).trimRight();
  if (before.endsWith('??')) return true;
  if (before.isEmpty && (previous?.trimRight().endsWith('??') ?? false)) {
    return true;
  }
  return false;
}

/// The position every `Text`-family literal reports. #1863 — it carries
/// HARD RULE #1 at its strictest, the rule `no_hardcoded_strings_test`
/// used to hold alone: a displayed-text widget takes words only from
/// AppLocalizations — the `??` fallback, or a literal built solely from
/// interpolated values. No key-like token, placeholder, `l10n-exempt`
/// marker, neighbouring `Key(` or file classification excuses it.
const String displayedText = 'displayed text';

/// Every finding in [source], which is [path]'s content.
List<Finding> auditSource(String path, String source) {
  final out = <Finding>[];
  final lines = source.split('\n');
  final positions = RegExp(
    '(${uiPositions.keys.join('|')}):\\s*|'
    // The widget's own name, never the tail of another identifier: a helper
    // named `_codeOrText(` takes a field key, not the words of a Text.
    '(?<![\\w\$])(${textWidgets.join('|')})\\(\\s*',
  );
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final trimmed = line.trimLeft();
    if (trimmed.startsWith('//')) continue;
    // A key, a log line or an explicit exemption hides the soft
    // positions; it never hides a displayed-text literal.
    final soft = !line.contains('l10n-exempt') && !_neverShown.hasMatch(line);
    for (final m in [
      ...positions.allMatches(line).map((m) => (
            m,
            m.group(2) != null
                ? displayedText
                : uiPositions[m.group(1)] ?? displayedText,
          )),
      for (final e in _callPositions.entries)
        ...e.key.allMatches(line).map((m) => (m, e.value)),
    ]) {
      final position = m.$2;
      final strict = position == displayedText;
      if (!strict && !soft) continue;
      // The literal may open on this line or, wrapped, on the next one;
      // a raw string (`r'…'`) is a literal too.
      var text = line;
      var at = m.$1.end;
      var lineNo = i;
      if (at >= text.length || text.substring(at).trim().isEmpty) {
        if (i + 1 >= lines.length) continue;
        text = lines[i + 1];
        at = text.length - text.trimLeft().length;
        lineNo = i + 1;
      }
      if (at < text.length - 1 && text[at] == 'r') at++;
      if (at >= text.length) continue;
      if (text[at] == '[' && !strict) {
        for (final (itemRow, literal) in _listItems(lines, lineNo, at)) {
          if (literal.trim().isEmpty ||
              _localizedInterpolation.hasMatch(literal) ||
              _onlyInterpolations(literal) ||
              _technical.hasMatch(literal) ||
              _colourCode.hasMatch(literal) ||
              _placeholderOnly.hasMatch(literal)) {
            continue;
          }
          out.add(Finding(
            path: path,
            line: itemRow + 1,
            position: '$position (list item)',
            literal: literal,
          ));
        }
        continue;
      }
      if (text[at] != "'" && text[at] != '"') continue;
      if (_isFallback(text, at, lineNo == 0 ? null : lines[lineNo - 1])) {
        continue;
      }
      final literal = _literalAt(text, at);
      if (literal == null || literal.trim().isEmpty) continue;
      // Words built only from interpolated values are already localized
      // wherever they are written — on the `Text(` line or wrapped below.
      if (_localizedInterpolation.hasMatch(literal)) continue;
      if (_onlyInterpolations(literal)) continue;
      if (!strict) {
        if (_technical.hasMatch(literal)) continue;
        if (_colourCode.hasMatch(literal)) continue;
        if (_placeholderOnly.hasMatch(literal)) continue;
      }
      out.add(Finding(
        path: path,
        line: lineNo + 1,
        position: position,
        literal: literal,
      ));
    }
  }
  return out;
}

/// Every finding under [roots], sorted by path then line.
List<Finding> auditTree(List<String> roots) {
  final out = <Finding>[];
  for (final root in roots) {
    final files = Directory(root)
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) =>
            !f.path.endsWith('.g.dart') &&
            !f.path.endsWith('.freezed.dart') &&
            !f.path.contains('lib/l10n/'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final file in files) {
      out.addAll(auditSource(file.path, file.readAsStringSync()));
    }
  }
  return out;
}
