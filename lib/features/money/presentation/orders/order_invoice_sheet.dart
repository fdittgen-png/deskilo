// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 SO3 -- invoicing a confirmed order, on the sheet every agreed document
// is invoiced with (invoice_from_document_sheet.dart): the invoice is made from
// the revision in force, checked against the total the order froze, issued
// once, and a lost answer is looked up in the order.
import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/settled_value.dart';
import '../../domain/customer_order.dart';
import '../../domain/order_next_step.dart';
import '../../domain/previewed_document.dart';
import '../../providers/customer_order_providers.dart';
import '../../providers/goods_delivery_providers.dart';
import '../standalone/invoice_from_document_sheet.dart';
import '../standalone/invoiced_goods.dart';
import 'order_text.dart';

/// The invoicing sheet of a confirmed order.
abstract final class OrderInvoicing {
  /// Whether every goods line of [order] left in full.
  static bool _allDelivered(CustomerOrder order) =>
      order.delivery?.lines.every((line) => line.left.isZero) ?? false;

  /// Opens the sheet over [order]; true when the order was invoiced. With [deliveriesOn] its check says what of the goods
  /// is still to deliver. [said] is what the sheet opens with in place of its usual words.
  static Future<bool> show(
    BuildContext context, {
    required String workspaceId,
    required CustomerOrder order,
    required bool deliveriesOn,
    String? said,
  }) {
    final frozen = order.current?.frozen ?? const [];
    return showInvoiceFromDocument(
      context,
      InvoiceFromDocument(
        keys: 'order-invoice',
        documentId: order.id,
        goods: goodsOfOrder(workspaceId: workspaceId, orderId: order.id, subjectId: order.subjectId),
        terms: (workspaceId: workspaceId, profileId: order.current?.paymentTermProfileId, memberId: order.subjectId),
        words: (l10n) => InvoiceFromDocumentWords(
          title: orderStepLabel(l10n, order, SalesStep.invoice, deliveriesOn: deliveriesOn),
          intro: said ?? l10n.orderInvoiceIntro,
          agreed: (amount) => [
            l10n.orderInvoiceConfirmed(amount),
            ?orderStillToDeliver(l10n, order, deliveriesOn: deliveriesOn),
          ].join('\n'),
          differs: l10n.orderInvoiceDiffers,
          unreached: l10n.orderUnreached,
        ),
        // while goods are left to deliver the service is not finished: today is proposed as before
        suppliedOn: deliveriesOn && _allDelivered(order)
            ? (ref) async => lastDeliveryDay(
                await ref.read(goodsDeliveryPortProvider).deliveries(workspaceId, GoodsDeliverySource.order, order.id),
              )
            : null,
        prepare: (ref, serviceDate, dueOn) => ref
            .read(customerOrderCommandProvider)
            .prepareInvoice(
              workspaceId,
              order.id,
              serviceDate: serviceDate,
              dueOn: dueOn,
            ),
        issue: (ref, prep, requestId) => ref
            .read(customerOrderCommandProvider)
            .invoice(
              workspaceId,
              order.id,
              draftRevision: prep.draftRevision,
              requestId: requestId,
              reviewedDigest: prep.contextChanged ? prep.reviewDigest : null,
            ),
        look: (ref, unknown) => ref
            .read(customerOrderCommandProvider)
            .lookInvoiced(workspaceId, order.id, unknown),
        documentOf: (prep) => prep.documentOfLines(frozen),
        deposit: (ref) =>
            ref.watch(customerOrderProvider((workspaceId: workspaceId, orderId: order.id))).settled?.deposit,
        refusalText: (l10n, cause) =>
            cause is OrderRefusal ? orderRefusalText(l10n, cause) : null,
        // the order, the list and its counts, and the invoice it became
        settled: (ref) => unawaited(savedTo(ref, const ['customer_orders', 'invoices'])),
      ),
    );
  }
}
