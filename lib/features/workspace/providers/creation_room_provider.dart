// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/trace/trace_logger.dart';
import '../domain/creation_room.dart';
import 'workspace_core_providers.dart';

/// Whether the server the next business is created on (this one, or the host chosen) takes one: asked once while a creation
/// is open. A question that fails is [CreationRoom.unknown]: nobody is kept from creating by it.
final creationRoomProvider = FutureProvider.autoDispose<CreationRoom>(
  (ref) async {
    final start = ref.watch(workspaceStartProvider);
    try {
      return await start.room();
    } on Object catch (e, st) {
      TraceLogger.instance.warn('workspace', 'whether the server takes a new business was not answered', error: e, stackTrace: st);
      return CreationRoom.unknown;
    }
  },
  retry: (_, _) => null,
  name: 'creationRoomProvider',
);
