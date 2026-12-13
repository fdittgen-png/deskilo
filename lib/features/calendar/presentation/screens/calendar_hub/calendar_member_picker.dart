// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #719 -- whose calendar: me first, then every other member by name. #4746 -- apart from the hub's state.
// #4795 slice 7 -- a menu under the member chip at the desk, a sheet on a phone.
import 'package:flutter/material.dart';

import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/text/collation.dart';
import '../../../../../core/ui/kit/choice_menu.dart';
import '../../../../workspace/presentation/widgets/conversation_avatar.dart';

/// The member picked: [myId] for me, another member's id, or null when the menu was dismissed (or when I have
/// no member id). [context] is the chip that asked: the desk's menu opens under it.
Future<String?> pickCalendarMember(BuildContext context, Map<String, String> names, String? myId) {
  final l10n = context.l10n;
  final entries = names.entries.toList()..sort((a, b) => compareNames(a.value, b.value));
  return showChoiceMenu<String>(context, [
    MenuChoice<String>(
      key: const ValueKey('calendar-member-me'),
      label: l10n.calendarMemberMe,
      value: myId,
      leading: const Icon(Icons.person_outline),
    ),
    for (final e in entries)
      if (e.key != myId)
        MenuChoice<String>(
          key: ValueKey('calendar-member-${e.key}'),
          label: e.value,
          value: e.key,
          leading: MemberAvatarByMember(memberId: e.key, name: e.value),
        ),
  ]);
}
