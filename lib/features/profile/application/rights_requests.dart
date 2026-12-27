// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1915 — filing a rights request and previewing an erasure. The clock,
// the controller and the outcome are the server's; this is the one door
// the screens use.
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/trace/trace_logger.dart';
import '../../calendar/providers/calendar_providers.dart';
import '../domain/rights_request.dart';
import '../providers/erasure_beside_seam.dart';
import '../providers/profile_providers.dart';

/// A random v4 UUID for one submission: a retry after a lost answer
/// sends the same id and gets the same request back.
String newClientRequestId([Random? random]) {
  final r = random ?? Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  String hex(int from, int to) =>
      [for (final x in b.sublist(from, to)) x.toRadixString(16).padLeft(2, '0')]
          .join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}

/// Files a request about the person's rights with the business [workspaceId], whichever one is open.
Future<RightsRequest> submitRightsRequest(
  WidgetRef ref, {
  required String workspaceId,
  required String kind,
  required String details,
  required String clientRequestId,
}) async {
  // #2564 — the request is addressed to a space's controller: it goes to the
  // host that holds the space, not to the root session.
  final request = await ref
      .read(profileRepositoryOfProvider(workspaceId))
      .submitRightsRequest(
        workspaceId: workspaceId,
        kind: kind,
        details: details,
        clientRequestId: clientRequestId,
      );
  ref.invalidate(myRightsRequestsProvider);
  return request;
}

/// What the server's preview names, and beside it what the features of the app know of.
Future<ErasurePreview> _previewErasure(WidgetRef ref, String workspaceId) async {
  final beside = ref.read(erasureBesideProvider)?.call(ref, workspaceId);
  final named = await ref.read(profileRepositoryOfProvider(workspaceId)).previewMyErasure(workspaceId);
  return beside == null ? named : named.and(await beside);
}

/// The preview, or null when the server cannot give one (an older
/// server, a membership already left): erasure then asks as it always did.
Future<ErasurePreview?> previewErasureOrNull(
  WidgetRef ref,
  String workspaceId,
) async {
  try {
    return await _previewErasure(ref, workspaceId);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('privacy', 'erasure preview unavailable',
        error: e, stackTrace: st);
    return null;
  }
}

/// What the business [workspaceId] holds of the person, as one file's content.
Future<Map<String, Object?>> exportMyDataOf(WidgetRef ref, String workspaceId) =>
    ref.read(calendarRepositoryOfProvider(workspaceId)).exportMyData(workspaceId);

/// Prepares erasing the person's data in the business [workspaceId], on the server that holds it and then on this device.
/// The device follows the server at once, whether or not the page is still open by then.
Future<void> Function() prepareErasure(WidgetRef ref, String workspaceId) {
  final server = ref.read(calendarRepositoryOfProvider(workspaceId)), eraseHere = _prepareDeviceErasure(ref, workspaceId);
  return () async {
    await server.eraseMyMembership(workspaceId);
    await eraseHere();
  };
}

/// Prepares taking the person's work in the business [workspaceId] out of this device, for when the server has erased their
/// data there. What it needs is read now, while the page lives. A device that cannot do it leaves a line and holds nobody up.
ErasureOnDevice _prepareDeviceErasure(WidgetRef ref, String workspaceId) {
  final ErasureOnDevice? erase;
  try {
    erase = ref.read(erasureOnDeviceProvider(workspaceId));
  } on Object catch (e, st) {
    TraceLogger.instance.warn('privacy', 'nothing on the device could be prepared to go', error: e, stackTrace: st);
    return () async {};
  }
  return () async {
    try {
      await erase?.call();
    } on Object catch (e, st) {
      TraceLogger.instance.warn('privacy', 'the device kept work of an erased membership', error: e, stackTrace: st);
    }
  };
}
