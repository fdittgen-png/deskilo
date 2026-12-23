// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the goods of a quote or an order change hands and where they go, in words: the lines of its page, and the same
// words for its printed confirmation.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/country_names.dart';
import '../../../../core/jurisdiction/installed_postal_layouts.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/customer_address.dart';
import '../../domain/document_handover.dart';
import '../../domain/standalone_invoice.dart' show StandaloneLine;
import '../../providers/recorded_billing_customers.dart';

/// The name of [mode]; a word this app does not know is shown as the server sent it ([word]).
String deliveryModeLabel(AppLocalizations l10n, DeliveryMode mode, {String word = ''}) => switch (mode) {
  DeliveryMode.asIs => l10n.handoverModeAsIs,
  DeliveryMode.counter => l10n.handoverModeCounter,
  DeliveryMode.pickup => l10n.handoverModePickup,
  DeliveryMode.delivered => l10n.handoverModeDelivered,
  DeliveryMode.unknown => word,
};

/// The address [d] in one line, as its country writes it: who takes the goods, the street, the place and the country.
String handoverAddressText(AppLocalizations l10n, CustomerAddressDraft d) => [
  d.recipient,
  d.street,
  ...postalLayoutOf(d.countryCode).render(postalCode: d.postalCode, city: d.city, region: d.subdivision),
  if (d.countryCode.isNotEmpty) localizedCountryName(l10n, d.countryCode),
].where((part) => part.trim().isNotEmpty).join(', ');

/// What the address of a document says in words of its own.
typedef HandoverAddressWords = CustomerAddressDraft Function(HandoverAddress address);

/// The address as the server took it.
CustomerAddressDraft _asTaken(HandoverAddress address) => address.draft;

/// What a page says of an address of a document of the customer [subjectId]: as it was taken, and invented while the app
/// is filmed. The paper always takes the address itself.
HandoverAddressWords shownHandoverAddress(WidgetRef ref, {String? subjectId}) => ref.watch(recordingPrivacyProvider)
    ? (address) => recordingHandoverAddress(address, subjectId: subjectId)
    : _asTaken;

/// What the paper says of [handover], worded: how the goods change hands and where they go, each empty when the document
/// does not say it. A line of [lines] that goes elsewhere is named with its address after the document's. A page passes
/// [wordsOf] to say an address as [shownHandoverAddress] does.
({String mode, String address}) handoverPrintWords(
  AppLocalizations l10n,
  DocumentHandover handover, [
  Iterable<StandaloneLine> lines = const [],
  HandoverAddressWords wordsOf = _asTaken,
]) => (
  mode: switch (handover.mode) {
    final mode? => l10n.handoverLine(deliveryModeLabel(l10n, mode, word: handover.modeWord)),
    null => '',
  },
  address: [
    if (handover.mode == DeliveryMode.delivered) ...[
      if (handover.delivery case final address? when address.taken)
        l10n.handoverAddressLine(handoverAddressText(l10n, wordsOf(address))),
      for (final line in lines)
        if (line.deliveryAddress case final own? when own.taken && own.place != handover.delivery?.place)
          l10n.lineAddressLine(line.description, handoverAddressText(l10n, wordsOf(own))),
    ],
  ].join(' · '),
);

/// The lines of a document's page: how the goods change hands, where they go or that no address is there yet, and the
/// warning of a delivery to another country. Nothing for a document that says none of it.
class DocumentHandoverLines extends ConsumerWidget {
  const DocumentHandoverLines({
    super.key,
    required this.subjectId,
    required this.handover,
    required this.taxPlaceWarning,
    required this.lines,
    this.style,
  });

  /// The document's customer.
  final String subjectId;
  final DocumentHandover handover;

  /// The goods go to another country than the customer's, as the server says.
  final bool taxPlaceWarning;

  /// The document's lines; without goods among them, nothing changes hands.
  final List<StandaloneLine> lines;
  final TextStyle? style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final words = handoverPrintWords(l10n, handover, lines, shownHandoverAddress(ref, subjectId: subjectId));
    if (!lines.any((line) => line.suppliesGoods) || words.mode.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(words.mode, key: const ValueKey('document-handover'), style: style),
        if (words.address.isNotEmpty)
          Text(words.address, key: const ValueKey('document-handover-address'), style: style)
        else if (handover.mode == DeliveryMode.delivered)
          Text(l10n.handoverAddressMissing, key: const ValueKey('document-handover-no-address'), style: style),
        if (taxPlaceWarning)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.warning_amber_outlined),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(l10n.handoverTaxPlaceWarning, key: const ValueKey('document-handover-tax-warning')),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
