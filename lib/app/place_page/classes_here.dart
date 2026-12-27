// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The class rooms at a place, in it or around it, and the form that makes the place a class room.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/place_seams.dart';
import '../../core/navigation/routes.dart';
import '../../core/places/plan_places.dart';
import '../../features/sessions/presentation/session_rooms_screen.dart' show openSessionRoomEditor;
import '../../features/sessions/providers/session_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'place_form.dart';
import 'place_reach.dart';

/// The class rooms in use that are the place, lie in it or take it in.
final _classesSaid = FutureProvider.autoDispose.family<PlaceUseSaid?, PlaceRef>((ref, place) async {
  final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
  if (workspaceId == null) return null;
  final read = ref.watch(sessionRoomsProvider(workspaceId).future);
  final reachRead = placeReachOf(ref, place);
  await Future.wait<Object?>([read, reachRead]);
  final reach = await reachRead;
  final here = [
    for (final room in await read)
      if (!room.retired && reach != null && reach.meets(room.place?.id)) room,
  ];
  if (here.isEmpty) return null;
  final above = reach?.around([for (final room in here) room.place?.id]);
  return PlaceUseSaid(
    text: (context) => saidAround(
      context,
      here.length == 1
          ? context.l10n.placeClassRoom(here.single.name, here.single.capacity)
          : context.l10n.placeClassRooms(here.length),
      above,
    ),
    open: (context, _) => unawaited(context.push(Routes.sessionRooms)),
  );
}, retry: (_, _) => null, name: '_classesSaid');

/// The classes of a place.
final PlaceUse classesHere = PlaceUse(said: _classesSaid.call, again: (ref) => ref.invalidate(sessionRoomsProvider));

/// Gives classes in a place: the form of its class room, a new one only where it has none.
final PlaceUseAdd addClassesHere = PlaceUseAdd(
  name: 'classes',
  icon: Icons.self_improvement,
  label: (l10n) => l10n.placeAddClasses,
  offers: (place) => place.kind != PlaceKind.site,
  open: (context, ref, place) => withRead(context, ref, sessionRoomsProvider.call, (workspace, rooms) {
    final there = rooms.where((room) => !room.retired && room.place == place.ref).firstOrNull;
    return openSessionRoomEditor(context, ref, workspace.id, there, at: place);
  }),
);
