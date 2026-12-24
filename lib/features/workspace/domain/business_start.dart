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

/// Whether a new business is registered for VAT, as its owner answered.
@immutable
class BusinessStartTax {
  /// Registered for VAT, with the [rates] it charges; exactly one of them is the default.
  const BusinessStartTax.registered(this.rates) : regime = VatRegime.vatRegistered;

  /// Not registered: no rate anywhere.
  const BusinessStartTax.notRegistered() : regime = VatRegime.notSubject, rates = const [];

  /// The place in VAT that is stored, confirmed by its owner.
  final VatRegime regime;

  /// The rates, empty for a business that is not registered.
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
  const BusinessStart({required this.kind, required this.flags, this.shopType, this.setup, this.tax});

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

  /// The kind and its functions as the server takes them.
  Map<String, Object?> kindJson() => {
    'kind': kind.kind,
    'more_kinds': kind.moreKinds.join(','),
    'shop_type': shopType,
    'profile_version': kind.version,
    'profile_digest': kind.digest,
    'flags': flags,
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
