// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../features/money/domain/purchase.dart';

/// The exchange rates of the demonstration's purchases in another currency,
/// kept as the server keeps them: one per document, corrected while the
/// document awaits its approval, fixed once it is approved.
mixin DemoPurchaseExchangeRates implements PurchaseRepository {
  /// The demo space's currency, which the books are kept in.
  static const spaceCurrency = 'EUR';
  String get functionalCurrency => spaceCurrency;

  /// The rate sources the demonstration offers (the server reads them from
  /// its reference list).
  static const sources = ['tax_authority', 'bank', 'manual'];

  final Map<String, DocumentExchangeRate> exchangeRates = {};

  /// Who acts in the Demo, and so records a rate.
  String Function() get actor;

  /// Who recorded the rate each document has, by purchase: a limit measures a person only by a rate of somebody else.
  final Map<String, String> rateRecorder = {};

  @override
  Future<DocumentExchangeRate?> fetchExchangeRate(
    String workspaceId,
    String purchaseId,
  ) async => exchangeRates[purchaseId];

  @override
  Future<DocumentExchangeRate> recordExchangeRate(
    String workspaceId,
    String purchaseId,
    ExchangeRateEntry entry,
  ) async {
    final s = (await fetchDetail(workspaceId, purchaseId)).summary;
    final recorded = rememberRate(s, entry);
    // who states a rate is its recorder, also when it is the one already there
    rateRecorder[purchaseId] = actor();
    return recorded;
  }

  /// [entry] recorded for [s], under the server's rules: the recorder goes with the value, so a rate saved again as it is
  /// keeps the person who recorded it.
  DocumentExchangeRate rememberRate(
    PurchaseSummary s,
    ExchangeRateEntry entry,
  ) {
    if (s.currency.isEmpty || s.currency == functionalCurrency) {
      throw StateError('the purchase is in the currency of the space');
    }
    if (!sources.contains(entry.source)) {
      throw StateError('unknown rate source');
    }
    final held = exchangeRates[s.id];
    if (held != null && s.state == PurchaseState.approved) {
      throw StateError('the rate of an approved purchase is fixed');
    }
    if (held != null && held.currency == s.currency && held.entry == entry) return held;
    rateRecorder[s.id] = actor();
    return exchangeRates[s.id] = DocumentExchangeRate(
      documentId: s.id,
      currency: s.currency,
      functionalCurrency: functionalCurrency,
      entry: entry,
      revision: (held?.revision ?? 0) + 1,
    );
  }

  @override
  Future<List<String>> fetchExchangeRateSources() async => sources;
}
