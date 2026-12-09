// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #719 -- whose calendar: me first, then every other member by name. #4746 -- apart from the hub's state.
import 'package:flutter/material.dart';

import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/text/collation.dart';
import '../../../../../core/ui/app_sheet.dart';
import '../../../../workspace/presentation/widgets/conversation_avatar.dart';

/// The member picked: [myId] for me, another member's id, or null when the sheet was dismissed (or when I have
/// no member id).
Future<String?> pickCalendarMember(BuildContext context, Map<String, String> names, String? myId) {
  final l10n = context.l10n;
  final entries = names.entries.toList()..sort((a, b) => compareNames(a.value, b.value));
  return showAppSheet<String?>(
    context: context,
    builder: (_) => SafeArea(
      child: ListView(children: [
        ListTile(
          key: const ValueKey('calendar-member-me'),
          leading: const Icon(Icons.person_outline),
          title: Text(l10n.calendarMemberMe),
          onTap: () => Navigator.of(context).pop(myId),
        ),
        for (final e in entries)
          if (e.key != myId)
            ListTile(
              key: ValueKey('calendar-member-${e.key}'),
              leading: MemberAvatarByMember(memberId: e.key, name: e.value),
              title: Text(e.value),
              onTap: () => Navigator.of(context).pop(e.key),
            ),
      ]),
    ),
  );
}
