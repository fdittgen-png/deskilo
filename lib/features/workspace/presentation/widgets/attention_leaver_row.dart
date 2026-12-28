// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line of What needs you that asks to take somebody out of a WhatsApp group. It ends here, with one tap.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/attention.dart';
import '../../providers/attention_providers.dart';
import '../../providers/member_display_providers.dart';

/// What the line about [leaver] asks, with the [name] the pages give the person; a softer question where a class, a course or an
/// activity ended, because the person may come back.
String leaverSentence(AppLocalizations l10n, AttentionLeaver? leaver, String name) => switch (leaver) {
  null => '',
  (:final group, place: final place?, memberId: _) => l10n.whatsappTakeOutPlace(name, place, group),
  (:final group, place: null, memberId: _) => l10n.whatsappTakeOut(name, group),
};

/// The line for [item]: a tap opens the groups ([onOpen]), the button says that it is done.
class AttentionLeaverRow extends ConsumerWidget {
  const AttentionLeaverRow({super.key, required this.item, required this.onOpen});

  final Attention item;
  final VoidCallback onOpen;

  /// Says that the person was taken out, and reads the list again.
  Future<void> _done(BuildContext context, WidgetRef ref) async {
    final ran = await runGuarded(
      context,
      domain: 'members',
      message: 'WhatsApp group entry not ended',
      errorText: context.l10n.whatsappGroupFailed,
      action: () async => await item.done?.call(),
    );
    if (ran && context.mounted) ref.invalidate(attentionProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // the names every page shows, so an invented one while the screen is filmed
    final name = ref.watch(memberNamesProvider).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value?[item.leaver?.memberId] ?? l10n.whatsappTakeOutSomebody;
    return ListTile(
      key: ValueKey('attention-leaver-${item.record}'), // recorder-key: one for each person and group
      contentPadding: EdgeInsets.zero,
      leading: Icon(Icons.person_outline, semanticLabel: l10n.attentionKindPerson),
      title: Text(leaverSentence(l10n, item.leaver, name), style: Theme.of(context).textTheme.bodyLarge),
      subtitle: Text(l10n.whatsappTakeOutHint),
      trailing: TextButton(
        key: ValueKey('attention-leaver-done-${item.record}'), // recorder-key: one for each person and group
        onPressed: () => _done(context, ref),
        child: Text(l10n.whatsappTakeOutDone),
      ),
      onTap: onOpen,
    );
  }
}
