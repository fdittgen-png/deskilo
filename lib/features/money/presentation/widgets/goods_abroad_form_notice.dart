// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the form of a quote or an order says of its goods before it is saved: the notice of the document's page, worked out
// here from the customer, the lines and the addresses as they are chosen.
import 'dart:convert';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show euCountryCode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/settings/active_settings.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../workspace/providers/workspace_providers.dart' show myWorkspacesProvider;
import '../../domain/document_handover.dart';
import '../../domain/goods_abroad.dart';
import '../../domain/goods_going.dart';
import '../../domain/sales_policy_setting.dart';
import '../../domain/standalone_line.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/customer_address_providers.dart';
import '../../providers/customer_order_providers.dart';
import '../../providers/customer_quote_providers.dart';
import '../../providers/goods_abroad_providers.dart';
import '../../providers/vat_declaration_providers.dart' show businessTaxesProvider;
import '../screens/money_view_data.dart';
import 'goods_abroad_notice.dart';
import 'goods_way_field.dart';

/// The notice of the document being written; nothing before it has a customer and a goods line, and while its answer is on
/// the way. It stops no save: a draft may lack all it names.
class GoodsAbroadFormNotice extends ConsumerWidget {
  const GoodsAbroadFormNotice({
    super.key,
    required this.workspaceId,
    required this.subjectId,
    required this.lines,
    required this.handover,
    required this.isOrder,
    required this.isNew,
    required this.said,
    required this.documentId,
    required this.onHandover,
    this.retail = false,
  });

  /// The id of the document, null before its first save: the server's answer is shown while the form stands as it was saved.
  final String? documentId;

  /// Takes the handover with another sender or another country; null locks the choices.
  final ValueChanged<DocumentHandover>? onHandover;

  final String workspaceId;

  /// The document's customer; null before one is chosen, and for a customer entered on the order itself, whom the server
  /// knows after the first save.
  final String? subjectId;

  /// The lines as they stand.
  final List<StandaloneLine> lines;

  /// How the goods change hands and where they go, as chosen so far.
  final DocumentHandover handover;
  final bool isOrder;

  /// Whether the document was never saved: what it does not say of the handover, its first save decides.
  final bool isNew;

  /// A retail order, whose goods are handed over at the counter when it says nothing.
  final bool retail;

  /// What was said about the home VAT of the document when it was read last.
  final List<GoodsHomeVatSaid> said;

  /// How the goods will change hands: what the document says, or what its first save writes.
  DeliveryMode? _mode(WidgetRef ref) {
    if (handover.mode case final said?) return said;
    if (!isNew || !MoneyViewData.gates(ref).goodsDeliveryOn) return null;
    return retail ? DeliveryMode.counter : defaultDeliveryModeOf(ref.watch(activeSettingsProvider));
  }

  /// The server's answer to what is saved, while the goods, the customer and the handover in the form are the saved ones.
  GoodsAbroad? _saved(WidgetRef ref) {
    final id = documentId;
    if (id == null) return null;
    if (isOrder) {
      final order = ref.watch(customerOrderProvider((workspaceId: workspaceId, orderId: id))).settled;
      final draft = order?.draft;
      if (order == null || draft == null) return null;
      return _asSaved(order.subjectId, order.draftHeader.handover, draft.lines) ? draft.goodsAbroad : null;
    }
    final quote = ref.watch(customerQuoteProvider((workspaceId: workspaceId, quoteId: id))).settled;
    final draft = quote?.draft;
    if (quote == null || draft == null) return null;
    return _asSaved(quote.subjectId, draft.header.handover, draft.lines) ? draft.goodsAbroad : null;
  }

  /// Whether the form holds the customer, the handover and the goods that were saved.
  bool _asSaved(String savedSubject, DocumentHandover savedHandover, List<StandaloneLine> savedLines) =>
      _print(savedSubject, savedHandover, savedLines) == _print(subjectId, handover, lines);

  /// What the answer for goods depends on, to compare.
  static String _print(String? subject, DocumentHandover handover, List<StandaloneLine> lines) => jsonEncode([
    subject,
    handover.modeWord,
    handover.delivery?.addressId,
    handover.delivery?.place,
    handover.term?.toWire(),
    handover.chosenSender?.wire,
    handover.collectedTo,
    for (final l in lines)
      if (l.suppliesGoods) [l.lineId, l.deliveryAddress?.addressId, l.deliveryAddress?.place],
  ]);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subject = subjectId;
    if (subject == null || !lines.any((l) => l.suppliesGoods)) return const SizedBox.shrink();
    final mode = _mode(ref);
    final customer = (workspaceId: workspaceId, subjectId: subject);
    // asked by the customer and the way of the handover: an answer for an earlier choice has nobody left to read it
    final reads = goodsFormReadsProvider((customer: customer, delivered: mode == DeliveryMode.delivered));
    final read = ref.watch(reads);
    if (read.hasError) {
      final failed = ReadFailureBanner(
        error: read.error!,
        retryKey: const ValueKey('goods-abroad-retry'),
        onRetry: () => ref
          // the business's own details too: its country and its postal code decide the answer as well
          ..invalidate(myWorkspacesProvider)
          ..invalidate(businessTaxesProvider)
          ..invalidate(goodsAbroadFactsProvider(customer))
          ..invalidate(billingCustomersWithOneTimeProvider(workspaceId))
          ..invalidate(customerAddressesProvider(customer))
          ..invalidate(reads),
      );
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          // what is not known comes first, then why the read failed
          children: [
            Text(context.l10n.goodsAbroadUnread, key: const ValueKey('goods-abroad-unread')),
            failed,
          ],
        ),
      );
    }
    final known = read.settled;
    if (known == null) return const SizedBox.shrink();
    final answer = _saved(ref) ?? known.facts.ofForm(
      goodsGoing(lines, handover: handover, mode: mode, addresses: known.addresses, facts: known.facts),
      said: said,
      codeOf: (code) => euCountryCode(code, reference: known.taxes),
      abroad: (taxes: known.taxes, regime: known.regime, sale: null),
    );
    // asked where the sender counts: the customer is abroad, or the goods go to another country
    final crosses =
        (answer.customerCountry.isNotEmpty && answer.customerCountry != answer.sellerCountry) ||
        answer.lines.any((l) => l.to.isNotEmpty && l.to != l.from);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (crosses)
          GoodsWayField(
            handover: handover,
            collected: mode != DeliveryMode.delivered,
            home: known.facts.fromCountry,
            // recorder-key-exempt: hands the callback on; the fields inside carry their keys
            onChanged: onHandover,
          ),
        GoodsAbroadNotice(
          document: (workspaceId: workspaceId, subjectId: subject, isOrder: isOrder, id: ''),
          answer: answer,
          inForm: true,
          // the customers and the facts are read again with the answer; the saved addresses are this form's to refresh
          onAnswered: () => ref.invalidate(customerAddressesProvider(customer)),
        ),
        if (answer.has(GoodsAbroadAnswer.unknown))
          Text(context.l10n.goodsAbroadAddressGone, key: const ValueKey('goods-abroad-address-gone')),
      ],
    );
  }
}
