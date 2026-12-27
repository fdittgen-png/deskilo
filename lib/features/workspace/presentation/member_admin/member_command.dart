// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #825 — how every admin action on a member runs its write: guarded, traced
// under the workspace's domain with what failed, and answered with the one
// generic sentence when the server refuses. True when the write went through.
import 'package:flutter/widgets.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/guarded.dart';

/// Runs [action]; [message] names what failed in the trace.
Future<bool> runMemberCommand(
  BuildContext context, {
  required String message,
  required Future<void> Function() action,
  String? errorText,
}) => runGuarded(
  context,
  domain: 'workspace',
  message: message,
  errorText: errorText ?? context.l10n.workspaceGenericError,
  action: action,
);
