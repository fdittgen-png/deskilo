// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet that says who carries a delivery and the code to follow it by, once the goods have left. A blank field takes
// the word away. The carrier is a name typed here; nothing is asked of the carrier itself. A linked customer who reads the
// word is named above the fields.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../providers/goods_delivery_providers.dart';
import 'orders/order_shipment_reader.dart';

/// The two fields of the sheet.
const _carrier = 'carrier';
const _code = 'code';

/// Opens the sheet over [delivery], one of [document].
Future<void> showDeliveryTrackingSheet(
  BuildContext context, {
  required ({String workspaceId, GoodsDeliverySource source, String sourceId}) document,
  required GoodsDelivery delivery,
}) async {
  final l10n = context.l10n;
  final fields = FormControllers();
  fields[_carrier].text = delivery.carriage.carrier;
  fields[_code].text = delivery.carriage.trackingCode;
  final done = await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.deliveryTrackingTitle,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('delivery-tracking-submit'),
      onDispose: fields.dispose,
      onSubmit: () async {
        try {
          await ref
              .read(goodsDeliveryPortProvider)
              .track(
                document.workspaceId,
                delivery.id,
                DeliveryCarriage(carrier: fields[_carrier].text.trim(), trackingCode: fields[_code].text.trim()),
              );
          await SavedTables(ref, const ['goods_deliveries']).readAgain();
          return null;
        } on Object catch (e, st) {
          TraceLogger.instance.warn('money', 'the carrier of a delivery was not saved', error: e, stackTrace: st);
          return knownRefusalText(l10n, e) ?? l10n.deliveryTrackingNotSaved;
        }
      },
      builder: (context, refresh) => [
        ?OrderShipmentReader.ofDelivery(
          workspaceId: document.workspaceId,
          source: document.source,
          sourceId: document.sourceId,
        ),
        AppTextField(
          key: const ValueKey('delivery-tracking-carrier'),
          controller: fields[_carrier],
          label: l10n.deliveryCarrierField,
          maxLength: DeliveryCarriage.carrierMaxLength,
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('delivery-tracking-code'),
          controller: fields[_code],
          label: l10n.deliveryTrackingField,
          maxLength: DeliveryCarriage.trackingCodeMaxLength,
        ),
      ],
    ),
  );
  if (done && context.mounted) AppSnack.success(context, l10n.deliveryTrackingSaved);
}
