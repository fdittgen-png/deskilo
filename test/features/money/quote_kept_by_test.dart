// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The refusal to set a quote aside: typed from the server's code, and in words that name what comes first.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/data/quote_refusals.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/quote_kept_by.dart';
import 'package:deskilo/features/money/presentation/quotes/quote_text.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  test('every reason of the server has its own sentence', () async {
    final l10n = AppLocalizationsEn();
    final said = <String>{};
    for (final kept in QuoteKeptBy.values) {
      final refusal = await asQuoteRefusal<void>(
        () async => throw PostgrestException(
          message: 'kept',
          code: DkCode.dkq26,
          details: '{"reason": "${kept.wire}", "number": "R-1"${kept.idKey == null ? '' : ', "${kept.idKey}": "x-1"'}}',
        ),
      ).then<QuoteRefusal?>((_) => null, onError: (Object e) => e as QuoteRefusal);
      expect(refusal!.kind, QuoteRefusalKind.kept);
      expect(refusal.missing, isEmpty);
      expect(refusal.keptId, kept.idKey == null ? null : 'x-1', reason: 'the page to open for ${kept.wire}');
      said.add(quoteRefusalText(l10n, refusal));
    }
    expect(said, hasLength(QuoteKeptBy.values.length));
    expect(said, contains(l10n.quoteKeptByOrder));
    expect(said, isNot(contains(l10n.quoteStateRefused)));
  });

  test('a reason this app does not know is the general refusal', () {
    expect(QuoteKeptBy.of('something_new'), isNull);
    final l10n = AppLocalizationsEn();
    expect(quoteRefusalText(l10n, const QuoteRefusal(QuoteRefusalKind.kept)), l10n.quoteStateRefused);
  });
}
