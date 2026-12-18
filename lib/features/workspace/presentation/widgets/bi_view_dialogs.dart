// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rename of a saved view: one value, a dialog. Saving a view as a new one is a form (bi_save_task.dart).
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/bi_saved_view.dart';

class BiNameDialog extends StatefulWidget {
  const BiNameDialog({super.key, required this.initial});

  final String initial;

  @override
  State<BiNameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<BiNameDialog> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final material = MaterialLocalizations.of(context);
    return AlertDialog(
      content: AppTextField(
        key: const ValueKey('bi-views-name'),
        controller: _name,
        autofocus: true,
        maxLength: BiSavedView.maxName,
        label: l10n.biViewName,
      ),
      actions: [
        TextButton(
          key: const ValueKey('bi-view-save-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(material.cancelButtonLabel),
        ),
        TextButton(
          key: const ValueKey('bi-views-name-ok'),
          onPressed: () {
            final name = _name.text.trim();
            if (name.isNotEmpty) Navigator.of(context).pop(name);
          },
          child: Text(material.okButtonLabel),
        ),
      ],
    );
  }
}
