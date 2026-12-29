// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of the yes: the typed name of the business, then the second factor.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/form_kit.dart';
import '../../providers/business_move_providers.dart';
import '../../providers/old_records_providers.dart';
import 'second_factor_sheet.dart';

/// The form's field, by its key.
const _nameField = 'name';

/// Says yes to the deletion of the old records of the business called [business].
class OldRecordsYesForm extends ConsumerStatefulWidget {
  const OldRecordsYesForm(this.of, {required this.business, super.key});

  /// The question the form was opened on: the answer goes to its server and its business, whatever is selected meanwhile.
  final OldRecordsRead of;
  final String business;

  @override
  ConsumerState<OldRecordsYesForm> createState() => _OldRecordsYesFormState();
}

class _OldRecordsYesFormState extends ConsumerState<OldRecordsYesForm> {
  final _fields = FormControllers({_nameField: ''});

  @override
  void dispose() {
    _fields.dispose();
    super.dispose();
  }

  /// Asks for the second factor and sends the yes; the sentence to show when it was not taken.
  Future<String?> _send() async {
    final l10n = context.l10n;
    final (of, name) = (widget.of, _fields.text(_nameField));
    if (ref.read(moveAsksSecondFactorProvider) && !await SecondFactorSheet.ask(context, ref)) return l10n.refusalMoveSecondFactor;
    if (!mounted) return null;
    return guardSave(
      domain: 'instance',
      message: 'yes to the deletion of old records not sent',
      action: () => ref.read(oldRecordsCommandsProvider).yes(of, name),
      problem: (error) => knownRefusalText(l10n, error) ?? l10n.oldRecordsNotDone,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppFormSheet(
      title: l10n.oldRecordsYes,
      submitLabel: l10n.oldRecordsYes,
      submitKey: const ValueKey('old-records-yes-send'),
      validate: () => {
        if (_fields.text(_nameField).trim() != widget.business.trim()) _nameField: l10n.oldRecordsNameWrong(widget.business),
      },
      onSubmit: _send,
      builder: (context, _) => [
        Text(l10n.oldRecordsYesText),
        const FormGap(),
        Text(l10n.oldRecordsHere(widget.business, shownServerName(ref, widget.of)), key: const ValueKey('old-records-form-here')),
        const FormGap(),
        Text(l10n.oldRecordsNameWrong(widget.business)),
        const FormGap(),
        AppTextField(
          key: const ValueKey('old-records-name'),
          controller: _fields[_nameField],
          fieldKey: _nameField,
          label: l10n.oldRecordsName,
          autocorrect: false,
        ),
      ],
    );
  }
}
