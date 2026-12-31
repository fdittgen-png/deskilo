// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form that records that refused status messages were settled with the operator of the other server. It says what that means,
// asks with whom and how, and sends nothing.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../workspace/domain/stopped_outside.dart';
import '../../../workspace/providers/stopped_outside_providers.dart';

/// The form's field, by its key.
const _noteField = 'note';

/// The form for the messages of one server.
class SettleStatusesForm extends ConsumerStatefulWidget {
  const SettleStatusesForm({required this.server, required this.onSettled, super.key});

  final RefusedStatuses server;

  /// Told how many the server recorded: none where somebody else had settled them before.
  final ValueChanged<int> onSettled;

  @override
  ConsumerState<SettleStatusesForm> createState() => _SettleStatusesFormState();
}

class _SettleStatusesFormState extends ConsumerState<SettleStatusesForm> {
  final _fields = FormControllers({_noteField: ''});

  /// The note without the blanks around it, as the server keeps it.
  String get _note => _fields.text(_noteField).trim();

  @override
  void dispose() {
    _fields.dispose();
    super.dispose();
  }

  /// Records the messages that were shown as settled.
  Future<String?> _settle() {
    final l10n = context.l10n;
    return guardSave(
      domain: 'instance',
      message: 'status messages not settled',
      action: () async => widget.onSettled(await ref.read(settleStatusesProvider)(widget.server.messages, _note)),
      problem: (error) => knownRefusalText(l10n, error) ?? l10n.settledStatusesNotDone,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppFormSheet(
      title: l10n.settledStatusesSettle,
      submitLabel: l10n.settledStatusesSettle,
      submitKey: const ValueKey('settle-statuses-save'),
      validate: () => {if (_note.isEmpty) _noteField: l10n.settledStatusesNoteMissing},
      onSubmit: _settle,
      builder: (context, _) => [
        Text(
          widget.server.kind == ServerMessageKind.membership
              ? l10n.settledMembershipsMeaning(widget.server.server)
              : l10n.settledStatusesMeaning(widget.server.server),
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('settle-statuses-note'),
          controller: _fields[_noteField],
          fieldKey: _noteField,
          label: l10n.settledStatusesNote,
          helper: l10n.settledStatusesNoteHelp,
          maxLength: settledNoteLength,
          minLines: 1,
          maxLines: 4,
        ),
      ],
    );
  }
}
