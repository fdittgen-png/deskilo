// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 P4 -- the till key of a carnet or a day package: the till item that sells it. Chosen in a dialog from the
// business's items; a finalized sale of that item at the till writes the carnet or the month's extension for the customer
// (1123). One item sells one pass; a refusal is said.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/service_item.dart';
import '../../providers/money_providers.dart' show allServicesProvider;
import '../../providers/use_catalogue_providers.dart';

/// The button that names the till item selling [entry] of [workspaceId]; [afterChange] after a change.
class TillKeyButton extends ConsumerWidget {
  const TillKeyButton({
    super.key,
    required this.workspaceId,
    required this.entry,
    required this.afterChange,
  });

  final String workspaceId;
  final CatalogueEntry entry;
  final Future<void> Function() afterChange;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return IconButton(
      key: ValueKey('use-catalogue-till-${entry.id}'),
      tooltip: l10n.useCatalogueTillKey,
      icon: Icon(
        entry.catalogueItemId == null
            ? Icons.point_of_sale_outlined
            : Icons.point_of_sale,
      ),
      onPressed: () => _choose(context, ref, l10n),
    );
  }

  Future<void> _choose(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final chosen = await showAppDialog<({String? item})>(
      context: context,
      builder: (_) => _TillKeyDialog(entry: entry),
    );
    if (chosen == null || chosen.item == entry.catalogueItemId) return;
    final refusal = await ref
        .read(tillKeyCommandsProvider)
        .set(workspaceId, entry, chosen.item);
    await afterChange();
    if (refusal == null || !context.mounted) return;
    AppSnack.error(context, switch (refusal) {
      TillKeyRefusal.itemTaken => l10n.useCatalogueTillItemTaken,
      TillKeyRefusal.notAllowed ||
      TillKeyRefusal.failed => l10n.useCatalogueTillKeyFailed,
    });
  }
}

class _TillKeyDialog extends ConsumerStatefulWidget {
  const _TillKeyDialog({required this.entry});

  final CatalogueEntry entry;

  @override
  ConsumerState<_TillKeyDialog> createState() => _TillKeyDialogState();
}

class _TillKeyDialogState extends ConsumerState<_TillKeyDialog> {
  late String? _item = widget.entry.catalogueItemId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final material = MaterialLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.useCatalogueTillKeyTitle(widget.entry.name)),
      content: AppDropdownField<String?>(
        key: const ValueKey('use-catalogue-till-item'),
        label: l10n.useCatalogueTillKey,
        value: _item,
        items: [
          (null, l10n.useCatalogueTillKeyNone),
          // a picker offers nothing while its list loads; the pass's own item is kept as it is
          for (final ServiceItem s
              in ref.watch(allServicesProvider).value ??
                  const []) // empty-ok: loading picker
            if (s.active || s.id == _item) (s.id, s.name),
        ],
        onChanged: (v) => setState(() => _item = v),
      ),
      actions: [
        TextButton(
          key: const ValueKey('use-catalogue-till-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(material.cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('use-catalogue-till-save'),
          onPressed: () => Navigator.of(context).pop((item: _item)),
          child: Text(material.saveButtonLabel),
        ),
      ],
    );
  }
}
