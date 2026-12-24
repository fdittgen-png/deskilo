// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question the planner answers when a class leaves its teacher less time to get there than the business set: go on and
// say why, or go back to the draft. It says that the time is short and nothing of the other place.
import 'package:flutter/material.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/text/text_limits.dart';
import '../../core/ui/app_text_field.dart';
import '../../core/ui/open_modal.dart';

/// The detail of the server's refusal while a change carries no reason.
const String travelShortDetail = 'travel_short';

/// Asks why the change named [change] goes on over a short way; null when the planner goes back to the draft.
Future<String?> askTravelReason(BuildContext context, {required String change}) =>
    showAppDialog<String>(context: context, builder: (_) => _TravelReasonDialog(change: change));

/// The dialog of [askTravelReason]: the button works once a reason is written.
class _TravelReasonDialog extends StatefulWidget {
  const _TravelReasonDialog({required this.change});

  /// The change in the words of the draft's list.
  final String change;

  @override
  State<_TravelReasonDialog> createState() => _TravelReasonDialogState();
}

/// Holds the reason while it is typed.
class _TravelReasonDialogState extends State<_TravelReasonDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      key: const ValueKey('planner-travel-short'),
      scrollable: true,
      title: Text(l10n.sessionPlannerTravelTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.change),
          Text(l10n.sessionPlannerTravelShort),
          AppTextField(
            key: const ValueKey('planner-travel-reason'),
            controller: _reason,
            autofocus: true,
            maxLength: TextLimits.closureReason,
            label: l10n.reservationDeleteReasonLabel,
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('planner-travel-back'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.sessionPlannerBackToDraft),
        ),
        ValueListenableBuilder(
          valueListenable: _reason,
          builder: (context, typed, _) => FilledButton(
            key: const ValueKey('planner-travel-go-on'),
            onPressed: typed.text.trim().isEmpty ? null : () => Navigator.of(context).pop(typed.text.trim()),
            child: Text(l10n.sessionPlannerTravelGoOn),
          ),
        ),
      ],
    );
  }
}
