// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A refusal whose cause the app does not know says what did not happen and that the cause is not known, in every
// family that words refusals; it names no reason and gives no advice. And an answer that was lost is not a refusal:
// nothing is then said to be unsaved.
import 'dart:io' show SocketException;

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/data/app_failure_from.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/failure/problem_report.dart';
import 'package:deskilo/core/trace/refusal_text.dart';
import 'package:deskilo/features/members/presentation/widgets/client_record_forms.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/billing_access.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/capability_state.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/hmrc_submission.dart';
import 'package:deskilo/features/money/domain/payment_claims.dart';
import 'package:deskilo/features/money/domain/till_layout_port.dart';
import 'package:deskilo/features/money/presentation/bank_account_words.dart';
import 'package:deskilo/features/money/presentation/claim_refusal_text.dart';
import 'package:deskilo/features/money/presentation/quotes/quote_text.dart';
import 'package:deskilo/features/money/presentation/till_layout/till_layout_words.dart';
import 'package:deskilo/features/money/presentation/widgets/accounting_capability_card.dart';
import 'package:deskilo/features/money/presentation/widgets/billing_access_texts.dart';
import 'package:deskilo/features/money/presentation/widgets/billing_customer_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/billing_party_link_texts.dart';
import 'package:deskilo/features/money/presentation/widgets/hmrc_submit_sheet.dart';
import 'package:deskilo/features/sessions/presentation/roster_refusal_text.dart';
import 'package:deskilo/features/sessions/presentation/session_refusal_words.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/presentation/stock_config_text.dart';
import 'package:deskilo/features/workspace/domain/organisation.dart';
import 'package:deskilo/features/workspace/presentation/widgets/organisation_sheet.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

final _en = AppLocalizationsEn();

/// The server refused with a code or a reason this build does not know.
const _unknown = PostgrestException(message: 'refused', code: 'not-a-code');

/// The connection dropped while the request was on its way.
const _lost = SocketException('connection reset');

CommandOutcome<String> _refused([Object cause = _unknown]) => CommandRefused(switch (appFailureFrom(cause)) {
  final Refusal r => r,
  final other => fail('not a refusal: $other'),
});

/// What the studio says of [code] with a reason of tomorrow.
String? _studio(String code) =>
    knownRefusalText(_en, PostgrestException(message: 'refused', code: code, details: '{"reason": "next_year"}'));

void main() {
  setUpAll(registerSessionRefusals);

  final said = <String, String? Function()>{
    'a bank account': () => bankAccountRefusalText(_en, const BankAccountRefused(BankAccountRefusal.other)),
    'the invoices of a payment': () => claimRefusalText(_en, ClaimRefusal.other),
    'a quote': () => quoteRefusalText(_en, const QuoteRefusal(QuoteRefusalKind.other)),
    'a customer, by its kind': () =>
        billingCustomerProblemText(_en, _refused(const BillingCustomerRefusal(BillingCustomerRefusalKind.other))),
    'a customer, by a code nobody words': () => billingCustomerProblemText(_en, _refused()),
    'an access, by its kind': () =>
        billingAccessProblemText(_en, _refused(const BillingAccessRefusal(BillingAccessRefusalKind.other))),
    'an access, by a code nobody words': () => billingAccessProblemText(_en, _refused()),
    'a link to a business': () => billingPartyLinkProblemText(_en, _refused()),
    'a client record': () => clientRecordOutcomeText(_en, _refused()),
    'the state of a connection': () => capabilityRefusalText(_en, CapabilityRefusal.other),
    'a VAT return': () => hmrcRefusalText(_en, HmrcRefusal.other),
    'a saved till layout': () =>
        tillLayoutRefusalText(_en, const TillLayoutRefused(TillLayoutRefusalKind.other), publish: false),
    'a published till layout': () =>
        tillLayoutRefusalText(_en, const TillLayoutRefused(TillLayoutRefusalKind.other), publish: true),
    'an organisation': () => organisationRefusalText(_en, OrganisationRefusal.other),
    'the stock, by a reason': () => stockProblemText(_en, const StockConfigRefused('x', StockRefusal.other)),
    'the stock, by a code nobody words': () => stockProblemText(_en, _unknown),
    'a roster command nobody words': () => sessionNotDoneText(_en, _unknown),
    'a booking of a session': () => _studio(DkCode.dko08),
    'a roster': () => _studio(DkCode.dko14),
    'a room': () => _studio(DkCode.dko17),
  };

  test('a refusal of unknown cause says what did not happen and that the cause is not known', () {
    final end = _en.failureCauseUnknown('', ProblemReport.issuesUrl, ProblemReport.contact);
    final wrong = [
      for (final MapEntry(key: what, value: text) in said.entries)
        if (text() case final t when t == null || !t.endsWith(end) || !t.substring(0, t.length - end.length).endsWith('.'))
          '$what: $t',
    ];
    expect(wrong, isEmpty, reason: wrong.join('\n'));
    for (final MapEntry(key: what, value: text) in said.entries) {
      final before = text()!.substring(0, text()!.length - end.length);
      expect(before, isNot(matches(RegExp('again|[Rr]etry|[Rr]efresh'))), reason: '$what: advice without a cause');
    }
  });

  test('a booking of a session that is not on the schedule keeps its reason', () {
    expect(
      knownRefusalText(
        _en,
        const PostgrestException(message: 'refused', code: DkCode.dko08, details: '{"reason": "not_bookable"}'),
      ),
      _en.refusalSessionBookingNotBookable,
    );
  });

  test('a second write refused for an unknown reason says what the first one left', () {
    const refused = StockConfigRefused('x', StockRefusal.other);
    final units = _en.stockEditUnitsNotSaved;
    expect(stockProblemText(_en, refused, notDone: units), causeUnknown(_en, units));
    expect(stockProblemText(_en, _unknown, notDone: units), causeUnknown(_en, units));
  });

  test('an answer that was lost is not known, never "nothing was saved"', () {
    final unreached = CommandUnreached<String>(appFailureFrom(_lost));
    expect(stockProblemText(_en, _lost), _en.failureServerNoAnswer);
    expect(sessionNotDoneText(_en, _lost), _en.failureServerNoAnswer);
    expect(billingCustomerProblemText(_en, unreached), _en.failureServerNoAnswer);
    expect(billingPartyLinkProblemText(_en, unreached), _en.failureServerNoAnswer);
    expect(billingAccessProblemText(_en, unreached), _en.billingAccessFailed);
  });

  test('a server that stopped and undid everything says so', () {
    const stopped = TransportFailure(_unknown, nothingDone: true);
    const unreached = CommandUnreached<String>(stopped);
    expect(stockProblemText(_en, stopped), _en.failureServerTooSlow);
    expect(sessionNotDoneText(_en, stopped), _en.failureServerTooSlow);
    expect(billingCustomerProblemText(_en, unreached), _en.failureServerTooSlow);
    expect(billingAccessProblemText(_en, unreached), _en.failureServerTooSlow);
    expect(billingPartyLinkProblemText(_en, unreached), _en.failureServerTooSlow);
  });
}
