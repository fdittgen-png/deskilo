// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Everything a new owner said before the business exists: what it does, which functions come on, the answers of the
// setup and its place in VAT. It is sent with the creation, so that a business is never made with half of it.
//
// Pure Dart.
library;

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:meta/meta.dart';

import '../../../core/failure/app_failure.dart';
import 'business_kind.dart';
import 'setup_journey.dart';

/// Whether a new business charges VAT, as its owner answered.
@immutable
class BusinessStartTax {
  /// Charges VAT at the [rates]; exactly one of them is the default.
  const BusinessStartTax.registered(this.rates) : regime = VatRegime.vatRegistered;

  /// Charges none, because it is a small business under its country's limit. Its invoices print the sentence of that
  /// scheme; the step for the legal details shows it before the first invoice, where another reason can be given.
  const BusinessStartTax.smallBusiness() : regime = VatRegime.exempt, rates = const [];

  /// Charges none, because what it does is outside VAT, as an association usually is.
  const BusinessStartTax.outsideVat() : regime = VatRegime.notSubject, rates = const [];

  /// The place in VAT that is stored, confirmed by its owner.
  final VatRegime regime;

  /// The rates, empty for a business that charges no VAT.
  final List<VatRate> rates;

  /// The answer as the server takes it.
  Map<String, Object?> toJson() => {
    'regime': vatRegimeWire(regime),
    if (regime == VatRegime.vatRegistered) 'rates': [for (final rate in rates) rate.toJson()],
  };
}

/// What a business is created with, beside its name and its place.
@immutable
class BusinessStart {
  const BusinessStart({required this.kind, required this.flags, this.shopType, this.setup, this.tax, this.language});

  /// The kind, the further kinds, and the version and digest of the profile the owner read.
  final ReviewedKind kind;

  /// The functions the owner agreed to switch on or off, by their key.
  final Map<String, bool> flags;

  /// The type of shop; null where the kind asks none.
  final String? shopType;

  /// The answers with their levels and where each came from; null when no question was asked.
  final SetupProfile? setup;

  /// The answer about VAT; null when it was not asked.
  final BusinessStartTax? tax;

  /// The language the creation was filled in: the words of a configuration are written in it. Null when nobody knows.
  final String? language;

  /// The same start, filled in in [language].
  BusinessStart inLanguage(String? language) =>
      BusinessStart(kind: kind, flags: flags, shopType: shopType, setup: setup, tax: tax, language: language);

  /// The kind and its functions as the server takes them. An older server reads past the language.
  Map<String, Object?> kindJson() => {
    'kind': kind.kind,
    'more_kinds': kind.moreKinds.join(','),
    'shop_type': shopType,
    'profile_version': kind.version,
    'profile_digest': kind.digest,
    'flags': flags,
    'language': ?language,
  };

  /// The answers as the server takes them, or null.
  Map<String, Object?>? setupJson() => switch (setup) {
    null => null,
    final s => {
      'answers': s.answers.toJson(),
      'levels': {for (final MapEntry(:key, :value) in s.levels.entries) key.name: value},
      'answer_sources': s.provenance.storedAnswerSources,
      'level_sources': s.provenance.storedLevelSources,
      'undecided': s.provenance.undecided.toList()..sort(),
      'catalogue_version': s.provenance.catalogueVersion ?? setupCatalogueVersion,
    },
  };
}

/// The profile of the chosen kind changed after the owner read it: nothing was created, and the kinds are read again.
class BusinessStartProfileChanged implements TypedRefusal {
  const BusinessStartProfileChanged();

  @override
  String toString() => 'BusinessStartProfileChanged';
}
