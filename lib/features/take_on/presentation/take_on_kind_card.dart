// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:file_selector/file_selector.dart' show XFile;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/files/file_drop.dart';
import '../../../core/files/file_picker.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/kit/kit_action_button.dart';
import '../../../core/ui/kit/kit_card.dart';
import '../../../l10n/app_localizations.dart';
import '../../stock/providers/workspace_units_providers.dart';
import '../application/take_on_choice.dart';
import '../domain/take_on_kind.dart';
import '../providers/take_on_providers.dart';
import 'take_on_file_task.dart';
import 'take_on_template_button.dart';
import 'take_on_texts.dart';

/// One [kind] a person may bring into a business: its name, what a file of it holds, the choice of a file and
/// the template. A file can also be dropped on the card.
class TakeOnKindCard extends ConsumerWidget {
  /// The card of [kind] for the business [workspaceId].
  const TakeOnKindCard({required this.kind, required this.workspaceId, super.key});

  /// What a file brings.
  final TakeOnKind kind;

  /// The id of the business, whose units the template names.
  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return FileDropZone(
      typeGroup: takeOnFileTypes,
      wrongKindMessage: l10n.takeOnNoTable,
      onFile: (file) => _bring(context, ref, _read(context, ref, file)),
      child: KitCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(header: true, child: Text(takeOnKindText(l10n, kind), style: theme.textTheme.titleMedium)),
            const SizedBox(height: AppSpacing.xs),
            Text(_holds(l10n), style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                KitActionButton(
                  key: ValueKey('take-on-choose-${kind.wire}'),
                  label: l10n.takeOnChoose,
                  // the button waits for the person, in the picker and in the task
                  showProgress: false,
                  onPressed: () => _bring(context, ref, _pick(context, ref)),
                ),
                TakeOnTemplateButton(kind: kind, workspaceId: workspaceId),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// What a file of this kind holds, in one sentence.
  String _holds(AppLocalizations l10n) => switch (kind) {
    TakeOnKind.customers => l10n.takeOnHoldsCustomers,
    TakeOnKind.suppliers => l10n.takeOnHoldsSuppliers,
    TakeOnKind.items => l10n.takeOnHoldsItems,
    TakeOnKind.stock => l10n.takeOnHoldsStock,
  };

  /// Lets the person choose a file of this kind, and reads it. Null when none was chosen.
  Future<TakeOnChoice?> _pick(BuildContext context, WidgetRef ref) async {
    final file = await ref.read(filePickerProvider)(takeOnFileTypes);
    return file == null || !context.mounted ? null : _read(context, ref, file);
  }

  /// Reads [file], picked or dropped, in the person's language and format and with the units of the business. Null when
  /// the page is gone, or when something other than the file went wrong, which is said.
  Future<TakeOnChoice?> _read(BuildContext context, WidgetRef ref, XFile file) async {
    final l10n = context.l10n;
    final locale = appFormatOf(context).locale;
    final chooser = ref.read(takeOnChooserProvider);
    TakeOnChoice? choice;
    await runGuarded(
      context,
      domain: 'take_on',
      message: 'a chosen file was not read',
      errorText: l10n.fileReadRefusedUnreadable,
      action: () async {
        final words = await takeOnWords(l10n, locale: locale, units: await pickableUnitsOf(ref, workspaceId));
        choice = await chooser.read(file, kind, words);
      },
    );
    return context.mounted ? choice : null;
  }

  /// Shows what [reading] answers about the chosen file. Once the file is handed over the task closes over the list of
  /// files with it.
  Future<void> _bring(BuildContext context, WidgetRef ref, Future<TakeOnChoice?> reading) async {
    final choice = await reading;
    if (choice == null || !context.mounted) return;
    await showTakeOnFileTask(
      context,
      kind: kind,
      workspaceId: workspaceId,
      first: choice,
      chooseOther: () async => context.mounted ? _pick(context, ref) : null,
    );
  }
}
