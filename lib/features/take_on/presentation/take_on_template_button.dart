// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/files/file_delivery.dart';
import '../../../core/files/file_delivery_notice.dart';
import '../../../core/files/file_names.dart';
import '../../../core/files/file_saver.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/kit/kit_action_button.dart';
import '../../stock/providers/workspace_units_providers.dart';
import '../domain/take_on_kind.dart';
import '../domain/take_on_workbook.dart';
import 'take_on_texts.dart';

/// "Get the template": saves the empty table of one [kind], on its card and beside a file that cannot be read.
class TakeOnTemplateButton extends ConsumerWidget {
  /// The button for [kind] in the business [workspaceId].
  const TakeOnTemplateButton({required this.kind, required this.workspaceId, this.onDelivered, super.key});

  /// What a file brings.
  final TakeOnKind kind;

  /// The id of the business, whose units the template names.
  final String workspaceId;

  /// Told what became of the template, in the place of a notice: a notice lies behind an open task. Null for a notice.
  final void Function(FileDelivery delivery)? onDelivered;

  @override
  Widget build(BuildContext context, WidgetRef ref) => KitActionButton(
    key: ValueKey('take-on-template-${kind.wire}'),
    label: context.l10n.takeOnTemplateGet,
    tonal: true,
    onPressed: () => _saveTemplate(context, ref),
  );

  /// Saves the empty table for this kind, in the person's language and format and with the units of the business.
  Future<void> _saveTemplate(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final locale = appFormatOf(context).locale;
    final told = onDelivered;
    final done = await runGuarded(
      context,
      domain: 'take_on',
      message: 'the template was not saved',
      errorText: told == null ? l10n.takeOnTemplateFailed : null,
      action: () async {
        final columns = await takeOnWords(l10n, locale: locale, units: await pickableUnitsOf(ref, workspaceId));
        final bytes = Uint8List.fromList(takeOnTemplate(kind, takeOnFileWords(l10n, kind, columns)));
        final name = '${safeFileSlug(l10n.takeOnTemplateFile(takeOnKindText(l10n, kind)))}.xlsx';
        Future<void> deliver() async {
          if (!context.mounted) return;
          final delivery = await deliverFile(context, ref, bytes: bytes, fileName: name);
          if (!context.mounted) return;
          told == null ? announceFileDelivery(context, delivery, retry: deliver) : told(delivery);
        }

        await deliver();
      },
    );
    if (!done && context.mounted) told?.call(const DeliveryFailed(SaveFailure.unknown));
  }
}
