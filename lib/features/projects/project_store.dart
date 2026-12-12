// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../workspace/providers/operation_context_providers.dart';

typedef ProjectRow = Map<String, dynamic>;
typedef ProjectCommand =
    Future<ProjectRow> Function(
      String workspace,
      String operation,
      ProjectRow data,
    );
final projectCommandProvider = Provider<ProjectCommand>((ref) {
  final client = ref.watch(selectedWorkspaceClientProvider);
  return (w, op, data) async => await client.rpc<ProjectRow>(
    'project_work_v1',
    params: {'w': w, 'op': op, 'data': data},
  );
});
