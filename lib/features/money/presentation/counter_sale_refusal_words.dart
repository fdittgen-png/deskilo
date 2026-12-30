// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why a sale cannot be made, finished or given back, in the words of the reason the server gives with it. The codes have
// a general sentence of their own; here is what each reason means for the person at the till and what to do today. The
// check before the card, the sale after it and the page of receipts all read these words.
import 'dart:convert';

import '../../../core/codes/dk_code.dart';
import '../../../core/trace/feature_refusals.dart';
import '../../../l10n/app_localizations.dart';

/// Registers the words of a refused sale.
void registerCounterSaleRefusals() => FeatureRefusals.register(counterSaleRefusalWords);

/// The sentence for the refusal [code] with its [details], or null when the general words of the code say enough.
String? counterSaleRefusalWords(AppLocalizations l10n, String code, String? details) {
  final said = _Detail.of(details);
  return switch ((code, said.reason)) {
    (DkCode.dkl01, 'tse_unsigned') => l10n.refusalSaleTseUnsigned,
    (DkCode.dkl02, 'total_not_positive') => l10n.refusalSaleZero,
    (DkCode.dkl02, 'tax_beyond_total') => l10n.refusalSaleTaxBeyond,
    (DkCode.dkl02, 'give_back_reference') => l10n.refusalSaleReference,
    (DkCode.dkl02, final missing) => _lineWords(l10n, missing),
    (DkCode.dkl03, 'tse_closing') => l10n.refusalSaleTseClosing,
    (DkCode.dkl03, 'tse_final') => _signedWords(l10n, said.waitsFor),
    (DkCode.dkl04, 'ended') => l10n.refusalSaleEnded,
    (DkCode.dkl04, 'not_hanging') => l10n.refusalSaleNotHanging,
    (DkCode.dkl04, _) when said.number != null => l10n.refusalSaleReceiptIssued(said.number!),
    (DkCode.dkl06, 'tender_open') => l10n.refusalSaleTenderOpen,
    (DkCode.dkl11, 'nothing_to_give_back') => l10n.refusalSaleNothingBack,
    _ => null,
  };
}

/// The first basket line a list of missing essentials names (`line_2_item`), or null when it names none.
String? _lineWords(AppLocalizations l10n, String missing) {
  final line = RegExp(r'line_([0-9]+)').firstMatch(missing)?.group(1);
  return line == null ? null : l10n.refusalSaleLine(line);
}

/// A signed sale is finished first; what stops the finish now ([waitsFor], a code) is said with it.
String _signedWords(AppLocalizations l10n, String? waitsFor) {
  final stops = switch (waitsFor) {
    DkCode.dkl12 => l10n.tillDrawerRefusalOpenFirst,
    DkCode.dkl06 => l10n.refusalSaleTenderOpen,
    DkCode.dkl01 => l10n.refusalCounterUnsupported,
    _ => null,
  };
  return [l10n.refusalSaleTseFinal, ?stops].join(' ');
}

/// What a refusal's detail says: its reason, plain or as the JSON's `reason`, and the keys the words use.
class _Detail {
  const _Detail(this.reason, {this.number, this.waitsFor});

  /// Reads [details]; text that is not a JSON object is the reason itself.
  factory _Detail.of(String? details) {
    final raw = (details ?? '').trim();
    if (!raw.startsWith('{')) return _Detail(raw);
    try {
      final json = jsonDecode(raw) as Map;
      return _Detail('${json['reason'] ?? ''}', number: json['number'] as String?, waitsFor: json['waits_for'] as String?);
    } on FormatException {
      // cut or foreign text names no reason: the code's general words stand
      return const _Detail('');
    }
  }

  final String reason;

  /// The receipt already issued for the same sale.
  final String? number;

  /// The code of what stops the finish of a signed sale.
  final String? waitsFor;
}
