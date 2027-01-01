// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which month an invoice counts in is one rule (`invoice_month`, read through
// `invoiced_in`). A figure function that compares `invoices.period` itself
// misses every invoice without a billing month, and two pages then say two
// amounts for "Invoiced". This lint refuses that comparison in the functions
// that make figures, read as they stand (`supabase/schema/functions`).
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The functions that make figures, by the start of their name.
final _figure = RegExp(r'^(kpi_|workspace_status|site_figures|organisation_overview)');

/// The table with the name it is read by, if any.
final _invoices = RegExp(r'\b(?:from|join)\s+(?:public\.)?invoices\b(?:\s+(?:as\s+)?([a-z_][a-z0-9_]*))?', caseSensitive: false);

/// Words that can follow the table and are no name for it.
const _words = {'where', 'on', 'join', 'left', 'right', 'inner', 'cross', 'full', 'group', 'order', 'limit', 'using', 'union'};

/// The comparisons of [sql] with the month column of the invoices, on the left or the right side of the sign.
List<String> comparisonsOfTheMonth(String sql) {
  final code = sql.replaceAll(RegExp(r'--[^\n]*'), '');
  final names = <String>{};
  for (final m in _invoices.allMatches(code)) {
    final name = m[1]?.toLowerCase();
    names.add(name == null || _words.contains(name) ? '' : name);
  }
  const sign = r'(?:<=|>=|<>|!=|=|<|>|\bnot\s+between\b|\bbetween\b|\bnot\s+in\b|\bin\b|\blike\b|\bis\s+(?:not\s+)?distinct\s+from\b)';
  final found = <String>[];
  for (final name in names) {
    final column = name.isEmpty ? r'(?<![\w.])(?:invoices\.)?period\b' : '(?<![\\w.])$name\\.period\\b';
    // a call around the column, as in coalesce(i.period, ''), closes before the sign
    for (final pattern in [
      RegExp('$column(?:\\s*(?:,[^()]*)?\\))*\\s*$sign', caseSensitive: false),
      RegExp('$sign\\s*(?:[a-z_.]+\\s*\\(\\s*)*$column', caseSensitive: false),
    ]) {
      found.addAll(pattern.allMatches(code).map((m) => m[0]!.replaceAll(RegExp(r'\s+'), ' ')));
    }
  }
  return found;
}

void main() {
  test('no figure function compares the billing month of invoices itself', () {
    final offenders = <String>[];
    var read = 0;
    for (final f in sqlFiles('supabase/schema/functions')) {
      final name = f.uri.pathSegments.last;
      if (!_figure.hasMatch(name)) continue;
      read++;
      offenders.addAll(comparisonsOfTheMonth(f.readAsStringSync()).map((c) => '$name: $c'));
    }
    expect(read, greaterThan(20), reason: 'the figure functions are read');
    expect(
      offenders,
      isEmpty,
      reason: 'read the invoices through public.invoiced_in(workspace, from, to): it knows the month of an '
          'invoice without a billing month and of a credit note',
    );
  });

  test('a planted comparison is found, whatever its form', () {
    for (final planted in [
      'select 1 from public.invoices i where i.period between p_from and p_to',
      'select 1 from invoices as doc where doc.period >= p_from',
      'select 1 from public.invoices i where p_from <= i.period',
      "select 1 from public.invoices i where coalesce(i.period, '') = p_month",
      "select 1 from public.members m join public.invoices x on x.member_id = m.id and x.period in ('2026-05')",
      'select 1 from public.invoices where workspace_id = w and period = p_month',
    ]) {
      expect(comparisonsOfTheMonth(planted), isNotEmpty, reason: planted);
    }
  });

  test('the month given out, and the month of another table, are no comparison', () {
    for (final fine in [
      'select public.invoice_month(i.period, i.credit_of_invoice_id, i.issued_at, v_tz) from public.invoices i',
      'select 1 from public.invoices i join public.ledger_entries le on le.id = i.id where le.period between a and b',
      'select 1 from public.invoiced_in(w, a, b) i -- i.period between a and b',
    ]) {
      expect(comparisonsOfTheMonth(fine), isEmpty, reason: fine);
    }
  });
}
