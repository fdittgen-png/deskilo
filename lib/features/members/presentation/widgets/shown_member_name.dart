// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The name of a member as their page and the record beside the members' table
// show it, known or still read.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';

/// The name the page of [memberId] shows, out of the [names] of the business,
/// or null while they are still read: right after a new profile was saved, the
/// names read before do not have it. Somebody whose name is missing or could
/// not be read is called a member.
String? shownMemberName(BuildContext context, AsyncValue<Map<String, String>> names, String memberId) {
  final name = (names.settled?[memberId] ?? '').trim();
  if (name.isNotEmpty) return name;
  return names.isLoading ? null : context.l10n.memberRoleMember;
}
