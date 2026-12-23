// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A refusal about a freelance teacher's fees says what to do, for every reason the server's functions write.
import 'dart:io';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/problem_report.dart';
import 'package:deskilo/core/trace/feature_refusals.dart';
import 'package:deskilo/features/sessions/domain/session_fee_refusal.dart';
import 'package:deskilo/features/sessions/presentation/session_refusal_words.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(registerSessionRefusals);
  final l10n = AppLocalizationsEn();

  /// What a person reads for the server's [detail].
  String words(String? detail) =>
      FeatureRefusals.wordsFor(l10n, DkCode.dko18, detail) ?? '';

  test(
    'every reason a fee function refuses with is known, and none is left over',
    () {
      final raised = <String>{};
      for (final f in Directory(
        'supabase/schema/functions',
      ).listSync().whereType<File>()) {
        if (!f.path.split('/').last.startsWith('session_fee_')) continue;
        final refusals = RegExp(
          "refuse\\('${DkCode.dko18}',[^;]*?reason[\\W]+(\\w+)",
        );
        raised.addAll(
          refusals.allMatches(f.readAsStringSync()).map((m) => m.group(1)!),
        );
      }
      final known = {
        for (final r in SessionFeeRefusalReason.values)
          if (r != SessionFeeRefusalReason.other) r.wire,
      };
      expect(raised, known);
    },
  );

  test('the words say what to do', () {
    expect(
      words('{"reason": "to_settle", "count": 2}'),
      startsWith('Some sessions of this period are not closed yet'),
    );
    expect(
      words('{"reason": "two_payables"}'),
      contains('credit note of the supplier'),
    );
    expect(
      words('{"reason": "invoice_linked"}'),
      words('{"reason": "invoice_currency"}'),
    );
  });

  test('a reason this app does not know, or none, is said as such', () {
    final unknown = causeUnknown(l10n, l10n.refusalSessionFeeOther);
    expect(words('{"reason": "something_new"}'), unknown);
    expect(words('not a detail'), unknown);
    expect(words(null), unknown);
  });
}
