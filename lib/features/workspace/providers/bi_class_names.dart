// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a filter on the figures of the classes may be set to, by name: the services, rooms and teachers a business has
// now. The app hands the lists in, from the reads their own pages make.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/kpi_sessions.dart';
import '../domain/workspace_permission.dart';
import 'workspace_providers.dart';

/// Whose names: the business, and a service, a room or a teacher.
typedef BiClassNamesKey = ({String workspaceId, SessionKpiDimension of});

/// The names of what stands now, by id; the app overrides it with its own reads.
final biClassNamesReaderProvider = FutureProvider.autoDispose.family<Map<String, String>, BiClassNamesKey>(
  (ref, key) async => const {},
  name: 'biClassNamesReaderProvider',
);

/// The names a reader may see, by id. A teacher is asked for by nobody without the right to people.
final biClassNamesProvider = FutureProvider.autoDispose.family<Map<String, String>, BiClassNamesKey>((ref, key) async {
  final hidden = key.of == SessionKpiDimension.practitioner &&
      !ref.watch(myPermissionsProvider).contains(WorkspacePermission.viewPersonalData);
  return hidden ? const {} : ref.watch(biClassNamesReaderProvider(key).future);
}, name: 'biClassNamesProvider');
