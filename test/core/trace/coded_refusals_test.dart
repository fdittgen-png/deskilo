// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3811 (part of #3657) -- the invoicing refusals of 0740 and the
// installation's DKR01 are read by their code, never their sentence: each
// code says what it means in the five languages, a reworded server message
// changes nothing, and the invoice runner reads DKI01 and DKI07 by code.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/trace/refusal_text.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_issue_runner.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _languages = ['en', 'fr', 'de', 'es', 'it'];

/// The codes of a refused connection with a business on another server.
const _otherServerCodes = {
  DkCode.dkr06, DkCode.dkr07, DkCode.dkr08, DkCode.dkr09, DkCode.dkr10, DkCode.dkr11,
  DkCode.dkr12, DkCode.dkr13, DkCode.dkr14, DkCode.dkr15, DkCode.dkr16, DkCode.dkr17,
  DkCode.dkr18, DkCode.dkr19, DkCode.dkr20, DkCode.dkr21, DkCode.dkr22, DkCode.dkr23, //
};

PostgrestException _refused(String code, {String? details}) =>
    PostgrestException(
      message: 'a sentence nobody pinned',
      code: code,
      details: details,
    );

void main() {
  test('each code is its family, whatever the sentence says', () {
    for (final code in [DkCode.dki03, DkCode.dki04, DkCode.dki05, DkCode.dki06]) {
      expect(
        knownRefusalOf(_refused(code)),
        KnownRefusal.changedMeanwhile,
        reason: code,
      );
    }
    expect(knownRefusalOf(_refused(DkCode.dkd01)), KnownRefusal.alreadyDecided);
    expect(
      knownRefusalOf(_refused(DkCode.dkr01)),
      KnownRefusal.personalHomeHostsNoWorkspace,
    );
    // #5287 -- a new workspace in a withdrawn currency (1218).
    expect(knownRefusalOf(_refused(DkCode.dkr04)), KnownRefusal.currencyWithdrawn);
    expect(knownRefusalOf(_refused(DkCode.dkr05)), KnownRefusal.serverTakesNoBusiness);
    // A payout of a credit note on which nothing is to be paid back.
    expect(knownRefusalOf(_refused(DkCode.dki11)), KnownRefusal.creditNoteNothingToRefund);
    // An e-invoicing account another business is connected with.
    expect(knownRefusalOf(_refused(DkCode.dki15)), KnownRefusal.einvoiceAccountTaken);
  });

  test('a change to a business at rest is refused with its own sentence, and an older view with look again', () {
    for (final language in _languages) {
      final l10n = lookupAppLocalizations(Locale(language));
      expect(knownRefusalText(l10n, _refused(DkCode.dkr24, details: '{"reason": "at_rest"}')), l10n.refusalBusinessAtRest, reason: language);
      expect(knownRefusalText(l10n, _refused(DkCode.dkr25, details: '{"reason": "older_view"}')), l10n.refusalChangedMeanwhile, reason: language);
    }
  });

  test('a refused connection with a business on another server has a sentence of its own for each reason', () {
    for (final language in _languages) {
      final l10n = lookupAppLocalizations(Locale(language));
      final said = {for (final code in _otherServerCodes) code: knownRefusalText(l10n, _refused(code))};
      expect(said.values, everyElement(isNotEmpty), reason: language);
      expect(said.values.toSet(), hasLength(_otherServerCodes.length), reason: language);
      String? list(String reason) => knownRefusalText(l10n, _refused(DkCode.dks02, details: '{"reason": "$reason"}'));
      expect(list('server_address'), l10n.refusalLinkedServersAddress, reason: language);
      expect(list('own_server'), l10n.refusalLinkedServersOwn, reason: language);
      expect(list('too_many'), l10n.refusalLinkedServersTooMany, reason: language);
      expect(list('preset'), l10n.refusalChangedMeanwhile, reason: language);
    }
    expect(_otherServerCodes.map((code) => knownRefusalOf(_refused(code))), everyElement(KnownRefusal.otherServer));
  });

  test('they say what they mean in the five languages', () {
    for (final language in _languages) {
      final l10n = lookupAppLocalizations(Locale(language));
      expect(
        knownRefusalText(l10n, _refused(DkCode.dki03)),
        l10n.refusalChangedMeanwhile,
        reason: language,
      );
      expect(
        knownRefusalText(l10n, _refused(DkCode.dkd01)),
        l10n.refusalAlreadyDecided,
        reason: language,
      );
      final home = knownRefusalText(l10n, _refused(DkCode.dkr01));
      expect(home, l10n.refusalPersonalHomeHostsNoWorkspace, reason: language);
      expect(home, isNotEmpty, reason: language);
      final withdrawn = knownRefusalText(l10n, _refused(DkCode.dkr04));
      expect(withdrawn, l10n.refusalCurrencyWithdrawn, reason: language);
      expect(withdrawn, isNotEmpty, reason: language);
      final nothing = knownRefusalText(l10n, _refused(DkCode.dki11));
      expect(nothing, l10n.refusalNothingToRefund, reason: language);
      expect(nothing, isNotEmpty, reason: language);
      final taken = knownRefusalText(l10n, _refused(DkCode.dki15, details: 'account_taken'));
      expect(taken, l10n.refusalEinvoiceAccountTaken, reason: language);
      expect(taken, isNotEmpty, reason: language);
      final waits = knownRefusalText(l10n, _refused(DkCode.dki12));
      expect(waits, l10n.refusalCreditAwaitsApproval, reason: language);
      final used = knownRefusalText(l10n, _refused(DkCode.dki13, details: '{"number": "INV-7"}'));
      expect(used, l10n.refusalCreditAlreadyUsed('INV-7'), reason: language);
      expect(used, contains('INV-7'), reason: language);
      // Without the number there is no sentence to say: the caller keeps its own.
      expect(knownRefusalText(l10n, _refused(DkCode.dki13)), isNull, reason: language);
    }
  });

  test('the invoice runner reads DKI07 and DKI01 by code', () {
    for (final language in _languages) {
      final l10n = lookupAppLocalizations(Locale(language));
      expect(
        invoiceRefusalText(l10n, _refused(DkCode.dki07)),
        l10n.invoiceAlreadyInvoiced,
        reason: language,
      );
      expect(
        invoiceRefusalText(
          l10n,
          _refused(DkCode.dki01, details: 'invoice_feature_disabled'),
        ),
        l10n.invoiceFeatureDisabled,
        reason: language,
      );
      expect(
        invoiceRefusalText(l10n, _refused(DkCode.dki01, details: 'seller_address')),
        l10n.invoiceEssentialsRefused,
        reason: language,
      );
      // #3994 — a correction of another kind than the invoice it replaces.
      expect(
        invoiceRefusalText(l10n, _refused(DkCode.dki08)),
        l10n.invoiceCorrectionKeepsKind,
        reason: language,
      );
    }
    final en = lookupAppLocalizations(const Locale('en'));
    expect(
      invoiceRefusalText(en, _refused('XX000'), fallback: 'fb'),
      'fb',
      reason: 'another code is not read as an invoicing refusal',
    );
  });
}
