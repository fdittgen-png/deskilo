// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The French platforms behind the standard interface: SUPER PDP, whose addresses the app knows, and any other, whose
// addresses its business enters. Both are the same connector (EInvoiceProvider.frPa); what tells them apart is where
// the stored access leads.
import 'einvoice_providers.dart';

/// Which French platform a business connects.
enum FrenchPlatform {
  /// One address for test and live: the account decides which it is.
  superPdp({
    EInvoiceField.baseUrl: 'https://api.superpdp.tech/afnor-flow',
    EInvoiceField.tokenUrl: 'https://api.superpdp.tech/oauth2/token',
  }),

  /// Any other platform that speaks the standard interface.
  other({});

  const FrenchPlatform(this.preset);

  /// The addresses the app fills in by itself. They are the live ones, so they are no sandbox of the connector.
  final Map<EInvoiceField, String> preset;

  /// The fields a person fills in.
  List<EInvoiceField> get asked => [
    for (final field in EInvoiceProvider.frPa.fields)
      if (!preset.containsKey(field)) field,
  ];

  /// The platform a stored access leads to, by its addresses; without any address SUPER PDP, the first offered.
  static FrenchPlatform of(Map<String, String> stored) {
    bool leadsTo(MapEntry<EInvoiceField, String> address) =>
        platformAddress(stored[address.key.wire] ?? '') == platformAddress(address.value);
    final none = superPdp.preset.keys.every((f) => (stored[f.wire] ?? '').trim().isEmpty);
    return none || superPdp.preset.entries.every(leadsTo) ? superPdp : other;
  }
}

/// An address in one spelling, to compare two: the host in small letters, without https's own port and without a slash
/// at the end. What cannot be read as an address stays as it is.
String platformAddress(String address) {
  final typed = address.trim();
  final uri = Uri.tryParse(typed);
  if (uri == null || uri.host.isEmpty) return typed;
  return uri.toString().replaceFirst(RegExp(r'/+$'), '');
}

/// Whether a business of [countryCode] still lacks what France asks of it since September 2026: a platform its
/// suppliers' electronic invoices can reach it through.
bool receivingDutyUnmet({required String countryCode, required bool platformConfigured}) =>
    EInvoiceProvider.nationalOf(countryCode.trim().toUpperCase()) == EInvoiceProvider.frPa && !platformConfigured;

/// The name of SUPER PDP, the same in every language.
const superPdpName = 'SUPER PDP';

/// Where a business opens its account at SUPER PDP.
final superPdpSite = Uri.parse('https://www.superpdp.tech/');

/// What SUPER PDP asks for its service, in cents of a euro, as it published it on [readOn]: said before the way there.
abstract final class SuperPdpPrices {
  static const currency = 'EUR';
  static const perInvoice = 1;
  static const perYearAtLeast = 1000;
  static const identityCheck = 200;
  static final readOn = DateTime(2026, 12, 22);
}

/// What keeps an access to a French platform from being saved.
enum FrenchPlatformProblem {
  /// The platform's address is not entered.
  addressMissing,

  /// The access moves to other addresses: the stored secret does not go with it.
  secretAgain,
}

/// The problems of an access to [platform] before it is saved, by field. [values] is what would be saved;
/// [secretStored] says a client secret is stored, and [addressesKept] that it stays at its addresses.
Map<EInvoiceField, FrenchPlatformProblem> frenchPlatformProblems({
  required FrenchPlatform platform,
  required Map<String, String> values,
  required bool secretStored,
  required bool addressesKept,
}) {
  bool blank(EInvoiceField field) => (values[field.wire] ?? '').trim().isEmpty;
  return {
    // a blank address would keep the stored one, and with it the platform the person just left
    if (platform == FrenchPlatform.other)
      for (final field in FrenchPlatform.superPdp.preset.keys)
        if (blank(field)) field: FrenchPlatformProblem.addressMissing,
    if (secretStored && !addressesKept && blank(EInvoiceField.clientSecret))
      EInvoiceField.clientSecret: FrenchPlatformProblem.secretAgain,
  };
}
