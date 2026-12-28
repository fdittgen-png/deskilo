// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a restored file or an applied template left out, said where the result is shown: one group per reason with the
// names of the rows, then what is still to be done here, each with the way to its page.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/configuration_refusal.dart';
import '../../domain/local_setup.dart';
import 'configuration_left_list.dart';

export 'configuration_left_list.dart' show ConfigurationOrigin;

/// Says what [refused] left out and which [needs] are still to be done here, and waits for the person to read it;
/// nothing when there is neither. Returns the page the person chose to go to, or null; without [open] no page is offered.
Future<String?> showConfigurationRefusals(
  BuildContext context,
  List<ConfigurationRefusal> refused,
  ConfigurationOrigin origin, {
  List<LocalSlot> needs = const [],
  bool open = true,
}) async {
  if (refused.isEmpty && needs.isEmpty) return null;
  return showAppDialog<String>(
    context: context,
    builder: (_) => _ConfigurationResultDialog(refused: refused, origin: origin, needs: needs, open: open),
  );
}

/// The answer after a configuration arrived: what stayed out by reason, and what is still to be done.
class _ConfigurationResultDialog extends StatelessWidget {
  const _ConfigurationResultDialog({required this.refused, required this.origin, required this.needs, required this.open});

  final List<ConfigurationRefusal> refused;
  final ConfigurationOrigin origin;
  final List<LocalSlot> needs;

  /// Whether the lines lead to their pages.
  final bool open;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      key: const Key('configurationRefusals'),
      scrollable: true,
      title: Text(refused.isEmpty ? l10n.configurationStillToDo : l10n.configurationRefusedTitle),
      content: ConfigurationLeftList(
        refused: refused,
        origin: origin,
        needs: needs,
        onOpen: open ? (route) => Navigator.of(context).pop(route) : null,
      ),
      actions: [
        TextButton(
          key: const Key('configurationRefusalsOk'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
        ),
      ],
    );
  }
}
