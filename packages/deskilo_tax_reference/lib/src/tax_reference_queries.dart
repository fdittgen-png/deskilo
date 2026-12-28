// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3401 -- the pure questions asked of a tax reference set. They read the set
// they are called on; the installed snapshot is the application's.
import 'tax_reference.dart';

/// The questions the VAT code asks of a snapshot. `asOf` is an ISO day: the
/// versions in force on it. Without it the newest version of each value
/// answers (the open-ended one) -- an issued document passes its own day, so
/// a later change of the data never reaches it. A newest version that nobody
/// confirmed and that closed its predecessor is a PROPOSAL (a planned change
/// of law, #2539): without a day the predecessor keeps answering until the
/// proposal is confirmed.
/// #3637 -- the key of the issuing gate that says whether an appointment's deposit is invoiced in a country.
const _depositGateKey = 'appointment_deposit';

/// The key of the issuing gate a deposit on a quote is asked under.
const _quoteDepositGateKey = 'quote_deposit';

/// The gate that says the part paid in advance keeps the rate it was paid with.
const _depositRateKeptGateKey = 'quote_deposit_rate_kept';

/// The key of the issuing gate of a country that has a deposit invoice only for money received on an order.
const _receivedDepositGateKey = 'order_deposit_received';

/// The issuing gate of a country where the VAT of a deposit invoice falls due with its money.
const _depositVatOnReceiptGateKey = 'quote_deposit_vat_on_receipt';

/// The issuing gate of a country where a new VAT rate applies to the whole sale, also to what was paid in advance.
const _depositNewRateWholeGateKey = 'quote_deposit_new_rate_whole';

/// The key of the issuing gate that says an appointment's deposit is arrhes in a country: named Arrhes on the document,
/// lost by the person who cancels, returned with as much again by the business that cancels.
const _arrhesGateKey = 'appointment_deposit_arrhes';

/// #3637 -- the issuing gates that name the treatment a country suggests for a paid deposit kept on a late
/// cancellation or a no-show, by the treatment's wire name.
const _keptDepositGateKeys = {
  'appointment_deposit_kept_invoiced': 'kept_invoiced',
  'appointment_deposit_kept_indemnity': 'indemnity',
};

extension TaxReferenceQueries on TaxReferenceSet {
  TaxReferenceSet resolved(String? asOf) {
    if (asOf != null) return on(asOf);
    String identity(TaxReferenceRow r) =>
        '${r.domain.wire}|${r.country}|${r.key}';
    final closedOn = <String, TaxReferenceRow>{
      for (final row in rows)
        if (row.validTo != null) '${identity(row)}|${row.validTo}': row,
    };
    return TaxReferenceSet([
      for (final row in rows)
        if (row.validTo == null)
          if (!row.confirmed && closedOn['${identity(row)}|${row.validFrom}'] != null)
            closedOn['${identity(row)}|${row.validFrom}']!
          else
            row,
    ], origin: origin);
  }

  /// The rows of [domain] that belong to [country] itself (no `*` rows).
  List<TaxReferenceRow> ownRows(TaxDomain domain, String country,
      {String? asOf}) {
    final c = country.trim().toUpperCase();
    return [
      for (final row in resolved(asOf).rows)
        if (row.domain == domain && row.country == c) row,
    ];
  }

  /// The member states of the EU (aliases such as `EL` are not members).
  Set<String> euMembers({String? asOf}) => {
        for (final row in resolved(asOf).where(TaxDomain.euMember))
          if (!(row.value as EuMemberValue).isAlias) row.country,
      };

  /// The alias rows of the EU domain, alias -> canonical code (`EL` -> `GR`):
  /// the codes a VAT-number prefix may carry that are not ISO member codes.
  Map<String, String> euAliases({String? asOf}) => {
        for (final row in resolved(asOf).where(TaxDomain.euMember))
          if ((row.value as EuMemberValue).isAlias)
            row.country: (row.value as EuMemberValue).aliasOf,
      };

  /// The canonical code for [code]: trimmed, upper case, an alias row
  /// (`EL` -> `GR`) resolved.
  String euCode(String code, {String? asOf}) {
    final c = code.trim().toUpperCase();
    for (final row in resolved(asOf).where(TaxDomain.euMember, country: c)) {
      final v = row.value as EuMemberValue;
      if (row.country == c && v.isAlias) return v.aliasOf;
    }
    return c;
  }

  bool isEu(String code, {String? asOf}) =>
      euMembers(asOf: asOf).contains(euCode(code, asOf: asOf));

  /// The statutory text of [regime] for [country], the shared `*` text when
  /// the country has none of its own; null when the data holds neither.
  String? mentionFor(String regime, String country, {String? asOf}) {
    final row = resolved(asOf).lookup(TaxDomain.mention, country, regime);
    return (row?.value as ExemptionTextValue?)?.text;
  }

  /// The statutory text of [regime] in the words of [country] itself; null where only the shared text answers.
  String? ownMentionFor(String regime, String country, {String? asOf}) {
    final row = resolved(asOf).lookup(TaxDomain.mention, country, regime);
    return row == null || row.country == taxReferenceAnyCountry ? null : (row.value as ExemptionTextValue).text;
  }

  /// The identifier body a VAT number of [prefix] must have, if one is known.
  String? vatIdBody(String prefix, {String? asOf}) {
    final row = resolved(asOf).lookup(TaxDomain.vatIdPattern, prefix, 'vat_id');
    if (row == null || row.country != prefix.trim().toUpperCase()) return null;
    return (row.value as VatIdPatternValue).pattern;
  }

  /// The issuing terms of a seller in [country] (an alias such as `EL`
  /// resolved); null where the data holds no row, and then the app refuses.
  IssuingGateValue? gateOf(String country, {String? asOf}) {
    final code = euCode(country, asOf: asOf);
    final row = resolved(asOf).lookup(TaxDomain.issuingGate, code, 'gate');
    return row == null || row.country != code ? null : row.value as IssuingGateValue;
  }

  /// #3850 -- the document languages of a seller in [country]; null where
  /// the data holds no row.
  DocumentLanguageValue? documentLanguagesOf(String country, {String? asOf}) {
    final code = country.trim().toUpperCase();
    final row = resolved(asOf).lookup(TaxDomain.documentLanguage, code, 'document');
    return row == null || row.country != code ? null : row.value as DocumentLanguageValue;
  }

  /// Whether the app issues for a seller in [country].
  bool issuesFor(String country, {String? asOf}) =>
      gateOf(country, asOf: asOf)?.issues ?? false;

  /// The countries whose law routes every invoice through a national channel
  /// the app does not speak yet.
  Set<String> nationalChannelCountries({String? asOf}) => {
        for (final row in resolved(asOf).where(TaxDomain.issuingGate))
          if ((row.value as IssuingGateValue).nationalChannelRequired) row.country,
      };

  /// The export default of [role] in [format] for [country] (its own row, the
  /// shared `*` row otherwise): an account number, or with [tax] a tax code.
  /// A missing row is a defect of the data, never a blank account.
  String accountOf(String format, String role, String country,
      {bool tax = false, String? asOf}) {
    // A chart lists its accounts in order under `coa/NN-<role>`: the first
    // account of the role is the one an export proposes.
    final v = format == 'coa'
        ? chartOf(country, asOf: asOf).where((a) => a.role == role).firstOrNull
        : resolved(asOf).lookup(TaxDomain.accountMap, country, '$format/$role')?.value
            as AccountMapValue?;
    final text = tax ? v?.taxCode : v?.account;
    if (text == null || text.isEmpty) {
      throw TaxReferenceUnavailable(
          'no account_map row "$format/$role" for $country');
    }
    return text;
  }

  /// The accounts of [country]'s suggested chart in order, the `chart` row
  /// (code and name) first; the shared chart where the country has none.
  List<AccountMapValue> chartOf(String country, {String? asOf}) {
    final c = country.trim().toUpperCase();
    List<AccountMapValue> of(String code) => [
          for (final r in [
            for (final r in resolved(asOf).rows)
              if (r.domain == TaxDomain.accountMap &&
                  r.country == code &&
                  r.key.startsWith('coa/'))
                r,
          ]..sort((a, b) => a.key.compareTo(b.key)))
            r.value as AccountMapValue,
        ];
    final own = of(c);
    return own.isNotEmpty ? own : of(taxReferenceAnyCountry);
  }

  /// The fiscal group (`VatGroup.wire`) of the rate [percent] / [category]
  /// in [country]: the version in force on [asOf] first, any other version
  /// after it; '' where no rate row has it.
  String groupOfRate(String country, double percent, String category,
      {String? asOf}) {
    final c = country.trim().toUpperCase();
    final rows = [
      for (final r in this.rows)
        if (r.domain == TaxDomain.rate && r.country == c) r,
    ]..sort((a, b) {
        final aIn = asOf != null && a.isInForceOn(asOf) ? 0 : 1;
        final bIn = asOf != null && b.isInForceOn(asOf) ? 0 : 1;
        return aIn != bIn ? aIn - bIn : b.validFrom.compareTo(a.validFrom);
      });
    for (final r in rows) {
      // A proposal (#2539: unconfirmed, and it closed the version before it)
      // is not law yet and classifies nothing.
      if (!r.confirmed &&
          this.rows.any((p) =>
              p.domain == r.domain &&
              p.country == r.country &&
              p.key == r.key &&
              p.validTo == r.validFrom)) {
        continue;
      }
      final rate = r.value as RateValue;
      if (rate.category == category && (rate.percent - percent).abs() < 1e-9) {
        return rate.group;
      }
    }
    return '';
  }

  /// #3637 -- whether an appointment's deposit is invoiced in [country]: its
  /// own issuing gate keyed `appointment_deposit` says so. A country with no
  /// such row asks no deposit (the server refuses one, `deposit_unsupported`).
  bool depositInvoiceSupported(String country, {String? asOf}) => ownRows(TaxDomain.issuingGate, country, asOf: asOf)
      .any((r) => r.key == _depositGateKey && (r.value as IssuingGateValue).supported);

  /// Whether a deposit on an accepted quote is invoiced in [country]: its own issuing gate keyed `quote_deposit` says so;
  /// elsewhere the server refuses one.
  bool quoteDepositSupported(String country, {String? asOf}) => ownRows(TaxDomain.issuingGate, country, asOf: asOf)
      .any((r) => r.key == _quoteDepositGateKey && (r.value as IssuingGateValue).supported);

  /// Whether money received on an order gets a deposit invoice in [country]: where a deposit may be asked, and where the
  /// issuing gate keyed `order_deposit_received` allows that one alone. The server's rule is `received_deposit_supported`.
  bool receivedDepositSupported(String country, {String? asOf}) =>
      quoteDepositSupported(country, asOf: asOf) ||
      ownRows(TaxDomain.issuingGate, country, asOf: asOf)
          .any((r) => r.key == _receivedDepositGateKey && (r.value as IssuingGateValue).supported);

  /// Whether [country] has a deposit invoice for money received and none that asks for the money.
  bool depositOnlyReceived(String country, {String? asOf}) =>
      !quoteDepositSupported(country, asOf: asOf) && receivedDepositSupported(country, asOf: asOf);

  /// Whether what was paid in advance keeps the rate of VAT it was paid with in [country] once the rate has changed: its
  /// own issuing gate keyed `quote_deposit_rate_kept` says so; elsewhere the final invoice is refused.
  bool depositRateKept(String country, {String? asOf}) => ownRows(TaxDomain.issuingGate, country, asOf: asOf)
      .any((r) => r.key == _depositRateKeptGateKey && (r.value as IssuingGateValue).supported);

  /// Whether the VAT of a deposit invoice falls due in [country] on the day of its money and not with the invoice: its own
  /// issuing gate keyed `quote_deposit_vat_on_receipt` says so.
  bool depositVatOnReceipt(String country, {String? asOf}) => ownRows(TaxDomain.issuingGate, country, asOf: asOf)
      .any((r) => r.key == _depositVatOnReceiptGateKey && (r.value as IssuingGateValue).supported);

  /// Whether the rate of the supply applies in [country] to the whole sale once it changed, also to what was paid in
  /// advance: its own issuing gate keyed `quote_deposit_new_rate_whole` says so. The opposite of [depositRateKept].
  bool depositNewRateWhole(String country, {String? asOf}) => ownRows(TaxDomain.issuingGate, country, asOf: asOf)
      .any((r) => r.key == _depositNewRateWholeGateKey && (r.value as IssuingGateValue).supported);

  /// Whether an appointment's deposit is arrhes in [country]: its own issuing gate keyed `appointment_deposit_arrhes`
  /// says so (France). The deposit line then reads "Arrhes", and the business that cancels is offered a compensation
  /// equal to the deposit; elsewhere the deposit keeps its ordinary name and is only returned.
  bool depositIsArrhes(String country, {String? asOf}) => ownRows(TaxDomain.issuingGate, country, asOf: asOf)
      .any((r) => r.key == _arrhesGateKey && (r.value as IssuingGateValue).supported);

  /// #3637 -- the treatment [country] suggests for a paid appointment deposit kept on a late cancellation or a no-show:
  /// `kept_invoiced` or `indemnity` where an issuing gate in force names it, `returned` everywhere else. Only a
  /// suggestion: the owner chooses, and until then the deposit is returned.
  String keptDepositSuggestion(String country, {String? asOf}) =>
      ownRows(TaxDomain.issuingGate, country, asOf: asOf)
          .where((r) => _keptDepositGateKeys.containsKey(r.key) && (r.value as IssuingGateValue).supported)
          .map((r) => _keptDepositGateKeys[r.key]!)
          .firstOrNull ??
      'returned';

  /// #5117 -- the key of another value of [country] that splits the same combined [percent] differently and is in
  /// force on [validFrom] or later, or null: the twin of the server's `rate_component_conflict` (1226), which refuses
  /// such a write with DKL02 `rate_component_conflict`. The split is chosen by country and rate only, so two splits of
  /// one rate on a common day would leave the precedence undefined. Versions of [key] itself never compete (a new one
  /// closes its predecessor), the same split under another key is no conflict, and a value that ended on or before
  /// [validFrom] is history: an effective-date change starts the new split the day the old one ends.
  String? rateComponentConflict({
    required String country,
    required String key,
    required double percent,
    required List<RateComponent> components,
    required String validFrom,
  }) {
    final c = country.trim().toUpperCase();
    final k = key.trim();
    String split(List<RateComponent> parts) => [for (final p in parts) '${p.scheme}|${p.authority}|${p.percent}'].join(';');
    final keys = [
      for (final row in rows)
        if (row.domain == TaxDomain.rateComponent && row.country == c && row.key != k)
          if (row.value case final RateComponentValue v
              when (v.percent - percent).abs() < 1e-9 &&
                  split(v.components) != split(components) &&
                  (row.validTo == null || row.validTo!.compareTo(validFrom) > 0))
            row.key,
    ]..sort();
    return keys.firstOrNull;
  }
}
