// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the server refused of a purchase order, said at the field it names.
import '../../../../core/failure/problem_report.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/purchase_order_refused.dart';
import '../../domain/purchase_order_refusal.dart';

/// The problem of each field [error] names, by the field keys of the purchase order form; empty where it names none.
FieldErrors purchaseOrderRefusedFields(AppLocalizations l10n, Object error) {
  final refused = purchaseOrderRefusedOf(error);
  final i = refused?.line;
  return switch (refused?.field) {
    PurchaseOrderRefusedField.item => {'item-$i': l10n.masterDataUnlisted},
    PurchaseOrderRefusedField.variant => {'variant-$i': l10n.purchaseOrderVariantUnknown},
    PurchaseOrderRefusedField.description => {'desc-$i': l10n.purchaseOrderNeedsDescription},
    PurchaseOrderRefusedField.quantity => {'qty-$i': l10n.purchaseOrderNeedsQuantity},
    PurchaseOrderRefusedField.price => {'price-$i': l10n.purchaseOrderNeedsPrice},
    // a price with VAT in it is refused where the line has no rate
    PurchaseOrderRefusedField.priceGross => {'vat-$i': l10n.purchaseOrderVatUndecided},
    PurchaseOrderRefusedField.unit => {'unit-$i': l10n.masterDataUnlisted},
    PurchaseOrderRefusedField.vatRate || PurchaseOrderRefusedField.vatPercent => {'vat-$i': l10n.masterDataUnlisted},
    PurchaseOrderRefusedField.supplier => {'supplier': l10n.purchaseOrderNeedsSupplier},
    PurchaseOrderRefusedField.email => {'email': l10n.purchaseOrderBadEmail},
    PurchaseOrderRefusedField.project => {
      'project': switch (refused?.reason) {
        PurchaseOrderRefusalReason.closed => l10n.projectsClosedNow,
        PurchaseOrderRefusalReason.projectBook => l10n.refusalPermission,
        PurchaseOrderRefusalReason.missing => l10n.projectsGone,
        _ => causeUnknown(l10n, l10n.purchaseOrderRefused),
      },
    },
    PurchaseOrderRefusedField.order || PurchaseOrderRefusedField.unknown || null => const {},
  };
}

/// Whether [error] says that the order is no draft any more, or is gone: no field of the form helps with that.
bool purchaseOrderOvertaken(Object error) {
  final refused = purchaseOrderRefusedOf(error);
  return refused?.reason == PurchaseOrderRefusalReason.notDraft ||
      refused?.field == PurchaseOrderRefusedField.order;
}
