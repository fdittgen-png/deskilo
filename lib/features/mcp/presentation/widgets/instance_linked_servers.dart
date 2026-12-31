// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The other servers whose businesses may connect with those of this server, on the operator's Diagnostics page: the list, one
// more, one less, each change after the second factor. A server that does not know its own address says where it is set.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/labeled_rows.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/linked_servers.dart';
import '../../../workspace/providers/instance_providers.dart';
import 'refused_statuses.dart';
import 'second_factor_sheet.dart';

/// The form's address of a server, by its key.
const _addressField = 'address';

/// The list of other servers under the figures of this one. Nothing on a server that has no such list.
class LinkedServersSection extends ConsumerWidget {
  const LinkedServersSection({super.key});

  /// Asks for the second factor when this session has none, then opens the form.
  Future<void> _add(BuildContext context, WidgetRef ref, LinkedServers known) async {
    if (!await SecondFactorSheet.ask(context, ref) || !context.mounted) return;
    await showTask<bool>(context, size: TaskSize.short, builder: (_) => LinkedServerForm(known: known));
  }

  /// Says what taking [server] off the list means, and does it.
  Future<void> _remove(BuildContext context, WidgetRef ref, LinkedServers known, String server) async {
    if (!await showRemoveLinkedServer(context, server) || !context.mounted) return;
    if (!await SecondFactorSheet.ask(context, ref) || !context.mounted) return;
    final problem = await _store(ref, context.l10n, [for (final s in known.servers) if (s != server) s]);
    if (problem != null && context.mounted) AppSnack.error(context, problem);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return AsyncReadBody<LinkedServers?>.part(
      value: ref.watch(linkedServersProvider),
      onRetry: () => ref.invalidate(linkedServersProvider),
      data: (known) => known == null
          ? const SizedBox.shrink()
          : Column(
              key: const ValueKey('linked-servers'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: AppSpacing.lg),
                SectionHeading(l10n.settingLabelInstanceLinkedServers),
                if (known.ownAddress == null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: Text(l10n.otherServerNoAddress, key: const ValueKey('linked-servers-no-address')),
                  ),
                if (known.servers.isEmpty) Text(l10n.otherServersEmpty, key: const ValueKey('linked-servers-empty')),
                for (final server in known.servers)
                  ListTile(
                    key: ValueKey('linked-server-$server'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(server),
                    trailing: IconButton(
                      key: ValueKey('linked-server-remove-$server'),
                      tooltip: l10n.otherServersRemove,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _remove(context, ref, known, server),
                    ),
                  ),
                const RefusedStatusesPart(),
                const SizedBox(height: AppSpacing.sm),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton(
                    key: const ValueKey('linked-server-add'),
                    onPressed: () => _add(context, ref, known),
                    child: Text(l10n.otherServersAdd),
                  ),
                ),
              ],
            ),
    );
  }
}

/// Says what taking [server] off the list means; true when the person wants it.
@visibleForTesting
Future<bool> showRemoveLinkedServer(BuildContext context, String server) async {
  final l10n = context.l10n;
  final sure = await showAppDialog<bool>(
    context: context,
    builder: (ask) => AlertDialog(
      key: const ValueKey('linked-server-remove-ask'),
      title: Text(l10n.otherServersRemove),
      content: Text(l10n.otherServersRemoveAsk(server)),
      actions: [
        TextButton(
          key: const ValueKey('linked-server-remove-cancel'),
          onPressed: () => Navigator.of(ask).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('linked-server-remove-confirm'),
          onPressed: () => Navigator.of(ask).pop(true),
          child: Text(l10n.otherServersRemove),
        ),
      ],
    ),
  );
  return sure ?? false;
}

/// Stores [servers] as the whole list; the sentence of a refusal, or null when it was stored.
Future<String?> _store(WidgetRef ref, AppLocalizations l10n, List<String> servers) {
  return guardSave(
    domain: 'instance',
    message: 'list of other servers not saved',
    action: () => ref.read(changeLinkedServersProvider)(servers),
    problem: (error) => knownRefusalText(l10n, error) ?? l10n.otherServersNotSaved,
  );
}

/// The form of one more server.
@visibleForTesting
class LinkedServerForm extends ConsumerStatefulWidget {
  const LinkedServerForm({required this.known, super.key});

  /// The list the server is added to.
  final LinkedServers known;

  @override
  ConsumerState<LinkedServerForm> createState() => _LinkedServerFormState();
}

class _LinkedServerFormState extends ConsumerState<LinkedServerForm> {
  final _fields = FormControllers({_addressField: ''});

  @override
  void dispose() {
    _fields.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppFormSheet(
      title: l10n.otherServersAdd,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('linked-server-save'),
      validate: () => {if (_fields.text(_addressField).trim().isEmpty) _addressField: l10n.refusalLinkedServersAddress},
      onSubmit: () => _store(ref, context.l10n, [...widget.known.servers, linkedServerTyped(_fields.text(_addressField))]),
      builder: (context, _) => [
        AppTextField(
          key: const ValueKey('linked-server-address'),
          controller: _fields[_addressField],
          fieldKey: _addressField,
          label: l10n.otherServersAddress,
          helper: l10n.refusalLinkedServersAddress,
          keyboardType: TextInputType.url,
          autocorrect: false,
        ),
      ],
    );
  }
}
