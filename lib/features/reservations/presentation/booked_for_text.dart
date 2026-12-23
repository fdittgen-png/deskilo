// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the app says after booking for somebody else.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/state/settled_value.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/member.dart';
import '../../workspace/providers/workspace_providers.dart';

/// Whether [memberId] is a person without an account, as far as the members
/// are read: nobody can write to them, and they cannot confirm anything.
bool hasNoAccount(WidgetRef ref, String memberId) =>
    (ref.read(workspaceMembersProvider).settled ?? const <Member>[])
        .any((m) => m.id == memberId && m.isManaged);

/// The notice after booking for [memberId]: reserved for a person without an
/// account, sent to anybody else for confirmation.
String bookedForText(AppLocalizations l10n, WidgetRef ref, String memberId) {
  // a missing name is blank, not invented
  final name = (ref.read(memberNamesProvider).settled ?? const <String, String>{})[memberId] ?? '';
  return hasNoAccount(ref, memberId) ? l10n.planBookedForDone(name) : l10n.planBookedForPending(name);
}
