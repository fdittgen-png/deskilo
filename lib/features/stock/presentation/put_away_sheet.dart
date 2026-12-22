// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet that puts away what remains of a recorded delivery.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../../money/domain/purchase_order.dart';
import '../../money/domain/purchase_order_receipt.dart';
import '../../money/presentation/widgets/purchase_labels.dart' show purchaseOrderNumberText;
import '../domain/put_away_progress.dart';
import 'purchase_order_putaway.dart';
import 'put_away_form.dart';

/// "Put away what remains" of one delivery, in its own sheet; true when a put-away was recorded.
Future<bool> showPutAwaySheet(
  BuildContext context,
  PutAwayServices services, {
  required String workspaceId,
  required PurchaseOrder order,
  required PurchaseOrderReceipt receipt,
  required List<DeliveredLineProgress> lines,
}) async {
  final l10n = context.l10n;
  final loaded = await loadPutAwayContext(context, services, workspaceId: workspaceId, lines: lines);
  if (loaded == null || !context.mounted) return false;
  final draft = PutAwayDraft(loaded, order, lines, format: appFormatOf(context));
  if (draft.isEmpty) {
    AppSnack.info(context, l10n.stockPutAwayNothing);
    return false;
  }
  draft.listen(ProviderScope.containerOf(context), workspaceId: workspaceId, places: loaded.places);
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.stockPutAwayTitle(purchaseOrderNumberText(l10n, order)),
      submitLabel: l10n.stockPutAwayAction,
      submitKey: const ValueKey('putaway-confirm'),
      onDispose: draft.dispose,
      validate: () => draft.validate(l10n),
      onSubmit: () => draft.submit(l10n, services, workspaceId: workspaceId, receiptId: receipt.id),
      builder: draft.build,
    ),
  );
}
