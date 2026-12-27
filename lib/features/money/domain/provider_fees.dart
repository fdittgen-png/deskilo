// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the fee a payment provider keeps is taxed, as the business says it for each provider from a day on. The server posts the
// fee by it; the app shows the choices and proposes the first day a new one can hold from.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'payment_provider.dart';

/// How the fee of a provider is taxed.
enum ProviderFeeKind {
  /// A service from abroad: the business owes the VAT and deducts it.
  reverseCharge('reverse_charge'),

  /// The provider's invoice shows VAT, which is contained in the fee.
  vatOnInvoice('vat_on_invoice'),

  /// The fee carries no VAT.
  vatFree('vat_free');

  const ProviderFeeKind(this.wire);

  /// The server's name of the kind.
  final String wire;

  /// The kind named [wire]; null for one this build does not know.
  static ProviderFeeKind? of(String? wire) => values.where((k) => k.wire == wire).firstOrNull;
}

/// One choice for a provider: its [kind], null where this build does not know it, and the day it holds from.
typedef ProviderFeeChoice = ({ProviderFeeKind? kind, DateTime from});

/// A provider of the business with what was chosen for it, the latest day first.
class ProviderFees {
  const ProviderFees({required this.wire, this.choices = const []});

  /// The server's name of the provider, which [provider] reads.
  final String wire;
  final List<ProviderFeeChoice> choices;

  /// The provider; null for one this build does not know, which is shown by its name and not changed here.
  PaymentProvider? get provider => PaymentProvider.fromWire(wire);
}

/// What the accounting setup shows about the fees.
class ProviderFeeSetup {
  const ProviderFeeSetup({required this.firstOpenDay, this.providers = const []});

  /// Reads the answer of the server; without the day nothing can be proposed, and the read fails.
  factory ProviderFeeSetup.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'provider_fee_kinds_v1');
    return ProviderFeeSetup(
      firstOpenDay: DateTime.parse(r.string('first_open_day')),
      providers: [
        for (final p in r.list('providers').map((p) => JsonReader.of(p, context: 'provider_fee_kinds_v1.provider')))
          ProviderFees(
            wire: p.string('provider'),
            choices: [
              for (final c in p.list('choices').map((c) => JsonReader.of(c, context: 'provider_fee_kinds_v1.choice')))
                (kind: ProviderFeeKind.of(c.stringOrNull('kind')), from: DateTime.parse(c.string('effective_from'))),
            ],
          ),
      ],
    );
  }

  /// The first day a new choice can hold from without touching a month that was closed or handed out.
  final DateTime firstOpenDay;

  /// The providers the business is connected to or was charged by.
  final List<ProviderFees> providers;

  /// Whether every provider has a choice.
  bool get allChosen => providers.every((p) => p.choices.isNotEmpty);
}

/// A choice was refused because its day lies in a closed period or before one.
class ProviderFeeDayClosed implements Exception {
  const ProviderFeeDayClosed(this.closedTo);

  /// The last closed day; null when the server did not say it in a form this build reads.
  final DateTime? closedTo;
}

/// Reads and writes how the fees of the providers are taxed.
abstract interface class ProviderFeeRepository {
  /// The providers of [workspaceId] with their choices.
  Future<ProviderFeeSetup> fetch(String workspaceId);

  /// Chooses [kind] for [provider] from the day [from] on. The same [requestId] is written once. Throws
  /// [ProviderFeeDayClosed] for a day that would reach a closed period.
  Future<void> choose(
    String workspaceId, {
    required PaymentProvider provider,
    required ProviderFeeKind kind,
    required DateTime from,
    required String requestId,
  });
}
