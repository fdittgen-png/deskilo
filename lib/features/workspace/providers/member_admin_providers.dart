// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 — the admin commands on one member, over the workspace's repository.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/member_admin_commands.dart';
import 'workspace_providers.dart';

final memberAdminCommandsProvider = Provider<MemberAdminCommands>(
  (ref) => MemberAdminCommands(ref.watch(workspaceRepositoryProvider)),
);
