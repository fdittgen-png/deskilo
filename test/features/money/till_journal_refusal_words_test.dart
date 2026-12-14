// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4371 -- the French till journal's refusals say what happened and what to do: the journal is kept; with it off under
// the register obligation the till says where to turn it on; a period not closed says why. Any other reason of the
// same codes keeps the counter's own words. (The feature tables are registered by test/flutter_test_config.dart.)
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/trace/refusal_text.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

final _en = AppLocalizationsEn();

PostgrestException _refused(String code, String details) =>
    PostgrestException(message: 'refused', code: code, details: details);

void main() {
  test('the journal is kept as written', () {
    expect(
      knownRefusalText(
        _en,
        _refused(
          DkCode.dkl17,
          '{"reason": "immutable", "table": "counter_journal_entries"}',
        ),
      ),
      _en.tillJournalKept,
    );
  });

  test('with the journal off, a till action and a period close say where to turn it on', () {
    expect(
      knownRefusalText(
        _en,
        _refused(
          DkCode.dkl01,
          '{"reason": "adapter_off", "country": "FR", "operation": "issue_receipt"}',
        ),
      ),
      _en.tillJournalOff,
    );
    expect(
      knownRefusalText(
        _en,
        _refused(DkCode.dkl14, '{"reason": "journal_off"}'),
      ),
      _en.tillJournalOff,
    );
  });

  test('a period not closed says why', () {
    expect(
      knownRefusalText(
        _en,
        _refused(DkCode.dkl14, '{"reason": "unsigned", "entries": 3}'),
      ),
      _en.tillJournalUnsigned(3),
    );
    expect(
      knownRefusalText(_en, _refused(DkCode.dkl14, '{"reason": "period"}')),
      _en.tillJournalPeriodInvalid,
    );
  });

  test('a month or a year not complete, or a year overlapping one closed, says why (#4929)', () {
    expect(
      knownRefusalText(_en, _refused(DkCode.dkl14, '{"reason": "day_open", "sessions": 2}')),
      _en.tillJournalDayOpen(2),
    );
    expect(
      knownRefusalText(_en, _refused(DkCode.dkl14, '{"reason": "months_open", "months": 12}')),
      _en.tillJournalMonthsOpen(12),
    );
    expect(
      knownRefusalText(_en, _refused(DkCode.dkl14, '{"reason": "year_overlap"}')),
      _en.tillJournalYearOverlap,
    );
  });

  test("the counter's other reasons keep their own words", () {
    expect(
      knownRefusalText(
        _en,
        _refused(DkCode.dkl01, '{"reason": "unavailable"}'),
      ),
      _en.refusalCounterUnsupported,
    );
    expect(
      knownRefusalText(_en, _refused(DkCode.dkl14, 'not json')),
      isNot(_en.tillJournalOff),
    );
  });
}
