// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 SO3 -- invoicing a confirmed order, on the sheet every agreed document
// is invoiced with (invoice_from_document_sheet.dart): the invoice is made from
// the revision in force, checked against the total the order froze, issued
// once, and a lost answer is looked up in the order.
import 'package:flutter/widgets.dart';

import '../../domain/customer_order.dart';
import '../../domain/previewed_document.dart';
import '../../providers/customer_order_providers.dart';
import '../standalone/invoice_from_document_sheet.dart';
import 'order_text.dart';

/// The invoicing sheet of a confirmed order.
abstract final class OrderInvoicing {
  /// Opens the sheet over [order]; true when the order was invoiced.
  static Future<bool> show(
    BuildContext context, {
    required String workspaceId,
    required CustomerOrder order,
  }) {
    final frozen = order.current?.frozen ?? const [];
    return showInvoiceFromDocument(
      context,
      InvoiceFromDocument(
        keys: 'order-invoice',
        terms: (workspaceId: workspaceId, profileId: order.current?.paymentTermProfileId, memberId: order.subjectId),
        words: (l10n) => InvoiceFromDocumentWords(
          title: l10n.orderInvoice,
          intro: l10n.orderInvoiceIntro,
          agreed: l10n.orderInvoiceConfirmed,
          differs: l10n.orderInvoiceDiffers,
          unreached: l10n.orderUnreached,
        ),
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
        refusalText: (l10n, cause) =>
            cause is OrderRefusal ? orderRefusalText(l10n, cause) : null,
        settled: (ref) => ref
          ..invalidate(customerOrdersProvider(workspaceId))
          ..invalidate(
            customerOrderProvider((
              workspaceId: workspaceId,
              orderId: order.id,
            )),
          ),
      ),
    );
  }
}
