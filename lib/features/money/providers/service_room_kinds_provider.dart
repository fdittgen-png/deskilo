// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The seam through which a service reads the kinds of rooms: the rooms are the sessions', which know the services, so the
// app hands them over (app/session_wiring.dart).
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/service_room_kinds.dart';

/// The kinds of rooms of a business, by its id; none until the app wires the sessions.
final serviceRoomKindsProvider = FutureProvider.autoDispose.family<ServiceRoomKinds, String>(
  (ref, workspaceId) async => (listed: const <String>[], inUse: const <String>{}),
  name: 'serviceRoomKindsProvider',
);
