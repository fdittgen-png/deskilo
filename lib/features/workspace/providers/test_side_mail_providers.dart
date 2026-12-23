// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether the mails of the open business come to whoever sends them: it is on its test side, and its server replaces the
// address. The pages that send say it before the tap.
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/workspace.dart';
import 'workspace_core_providers.dart';
import 'workspace_schema_providers.dart';

/// The schema from which a server sends a mail of the test side to whoever sends it.
@visibleForTesting
const int testSideMailsSince = 1329;

/// Whether a mail sent from the open business now goes to the signed-in person. An older server, or one not heard from
/// yet, is not claimed to replace the address.
final mailsComeToSenderProvider = Provider.autoDispose<bool>((ref) {
  if (!(ref.watch(currentWorkspaceProvider).value?.isDevelopment ?? false)) return false;
  final schema = ref.watch(currentWorkspaceSchemaProvider);
  return schema != null && schema >= testSideMailsSince;
});
