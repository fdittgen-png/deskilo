// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:deskilo_document_model/paper.dart';

import 'country_seed.g.dart';

/// How a country's banks identify an account — the shape the payment
/// instructions take (#711).
enum BankingScheme {
  /// IBAN (+ BIC): the euro area, Switzerland, Norway and the UK's IBAN
  /// form. One field, checksummed.
  sepa,

  /// Sort code + account number.
  uk,

  /// ABA routing number + account number.
  us,

  /// Transit number + institution number + account number.
  ca,

  /// #2360 — Switzerland: an IBAN, and a QR-IBAN for the QR-bill's QRR
  /// reference.
  ch,
}

/// One country the app knows how to bill in (spec §3).
class Country {
  const Country(
    this.code,
    this.currencyCode,
    this.defaultTimezone, {
    this.scheme = BankingScheme.sepa,
    this.paper = Paper.a4,
    this.papers = Paper.sheets,
    this.wallets = const [],
  });

  /// ISO 3166-1 alpha-2.
  final String code;

  /// The ISO 4217 code a workspace here bills in by default.
  final String currencyCode;

  /// The IANA zone a workspace here keeps time in by default — the
  /// capital's. A country spanning several (US, CA, AU) gets the one
  /// most of its coworkings sit in; the owner picks another if not.
  final String defaultTimezone;

  final BankingScheme scheme;

  /// #3852 — the usual paper of its documents, the one a business here
  /// prints on unless it chooses another of [papers].
  final Paper paper;

  /// #3852 — the papers its documents may use.
  final List<Paper> papers;

  /// #4648 — the phone wallets payers here use (`lydia`, `wero`): the payment
  /// instructions offer a field only for these.
  final List<String> wallets;
}

/// The countries a workspace may be in (#711 -- 32, aligned with the VAT
/// catalogue so every country the app can DECLARE tax for is a country
/// it can be BASED in).
///
/// #2488 -- the catalogue is reference data: the `country` rows of the tax
/// reference store, edited by the platform administrator. This class keeps
/// its API and reads them: the installed rows once the app has read the
/// store ([install]), else the compile-time copy of the seed
/// (`bundledCountries`), so a form never waits on the network and a server
/// that is away still answers. A country added in the store appears in the
/// workspace creation form and sets its currency and time zone.
abstract final class CountryCatalog {
  static List<Country>? _installed;
  static Set<String> _unsupported = const {};

  /// The countries in catalogue order.
  static List<Country> get countries => _installed ?? bundledCountries;

  /// Replaces the bundled copy with the store's rows. An empty list is
  /// refused (a store that answers nothing must not empty every form).
  /// #5115 -- [unsupported] names the store's countries whose banking scheme
  /// this app has no form for (an older app reading newer reference data).
  static void install(Iterable<Country> rows, {Set<String> unsupported = const {}}) {
    final list = List<Country>.unmodifiable(rows);
    if (list.isEmpty) return;
    _installed = list;
    _unsupported = Set.unmodifiable({for (final c in unsupported) c.toUpperCase()});
  }

  /// Back to the bundled copy (tests).
  static void reset() {
    _installed = null;
    _unsupported = const {};
  }

  /// #5115 -- what [code] is to this app, and nothing more: no code is ever
  /// read as another country. A business fact (its banking, wallets,
  /// currency, paper) is taken only from a [CountryKnown]; the raw value of
  /// any other answer is kept as it was stored.
  static CountryLookup resolve(String? code) {
    final raw = code?.trim() ?? '';
    if (raw.isEmpty) return const CountryMissing();
    final upper = raw.toUpperCase();
    for (final c in countries) {
      if (c.code == upper) return CountryKnown(c);
    }
    return _unsupported.contains(upper) ? CountryUnsupported(raw) : CountryUnknown(raw);
  }

  /// The catalogue entry for [code], or null when the catalogue does not
  /// list it ([resolve] says why).
  static Country? lookup(String? code) => switch (resolve(code)) {
        CountryKnown(:final country) => country,
        _ => null,
      };

  static bool isKnown(String code) =>
      countries.any((c) => c.code == code.toUpperCase());

  /// The codes a postal address may choose: this catalogue, and [stored]
  /// ahead of it when the catalogue does not offer it. The catalogue lists
  /// where a workspace may be based; a person or a supplier lives where they
  /// live, so a country already stored stays selectable and is saved as it
  /// was read unless the person picks another.
  static List<String> addressCodes({String? stored}) => [
    if (stored != null &&
        stored.isNotEmpty &&
        !countries.any((c) => c.code == stored))
      stored,
    for (final c in countries) c.code,
  ];
}

/// #5115 -- the answer of [CountryCatalog.resolve].
sealed class CountryLookup {
  const CountryLookup();
}

/// No code: the workspace is still loading, is missing, or stores none.
final class CountryMissing extends CountryLookup {
  const CountryMissing();
}

/// A country the catalogue lists.
final class CountryKnown extends CountryLookup {
  const CountryKnown(this.country);
  final Country country;
}

/// A country the reference store lists with a banking scheme this version of
/// the app has no form for: an update brings it.
final class CountryUnsupported extends CountryLookup {
  const CountryUnsupported(this.raw);

  /// The code as stored.
  final String raw;
}

/// A code no list holds (a legacy row, a hand-typed import).
final class CountryUnknown extends CountryLookup {
  const CountryUnknown(this.raw);

  /// The code as stored.
  final String raw;
}
