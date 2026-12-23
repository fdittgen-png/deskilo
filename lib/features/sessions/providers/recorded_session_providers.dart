// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the reads of the sessions hand their people to the pages while the app is being filmed.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/privacy/recording_providers.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/session_booking.dart';
import '../domain/session_resources.dart';
import 'recorded_sessions.dart';
import 'session_booking_providers.dart' show sessionBookingPortProvider;
import 'session_providers.dart' show sessionPractitionersProvider, sessionResourceRepositoryProvider;

/// What the invented name of each practitioner of a business is made from, for every record that names one. It never
/// fails: somebody who may not read the list, or no list at all, leaves each record the key it carries itself.
final _recordedPractitionerKeysProvider = FutureProvider.autoDispose.family<PractitionerKeys, String>((ref, workspaceId) async {
  // the true names are read again whenever the pages read theirs: a practitioner may have been renamed
  ref.watch(sessionPractitionersProvider(workspaceId).future).ignore();
  final practitioners = _orNone(
    () => ref.watch(sessionResourceRepositoryProvider).practitioners(workspaceId),
    const <SessionPractitioner>[],
  );
  final teachers = _orNone(
    () => ref.watch(sessionBookingPortProvider).teachers(workspaceId),
    const <String, SessionTeacher>{},
  );
  return recordingPractitionerKeys(await practitioners, await teachers);
});

/// What [read] answers, or [none] when it fails, which is traced.
Future<T> _orNone<T>(Future<T> Function() read, T none) async {
  try {
    return await read();
  } on Object catch (e, st) {
    TraceLogger.instance.warn('sessions', 'practitioners not read while filming', error: e, stackTrace: st);
    return none;
  }
}

/// [read] as a page of [workspaceId] shows it: the server's own words, and while the app is being filmed what [invent]
/// makes of them with the keys of the practitioners. A read that fails fails here with the same error.
Future<T> shownWithPractitioners<T>(
  Ref ref,
  String workspaceId,
  Future<T> read,
  T Function(T sent, PractitionerKeys keys) invent,
) {
  if (!ref.watch(recordingPrivacyProvider)) return read;
  final keys = ref.watch(_recordedPractitionerKeysProvider(workspaceId).future);
  return read.then((sent) async => invent(sent, await keys));
}

/// [read] as a page shows it where every person carries the id of a member: [invent] is asked only while filming.
Future<T> shownWithClients<T>(Ref ref, Future<T> read, T Function(T sent) invent) =>
    ref.watch(recordingPrivacyProvider) ? read.then(invent) : read;

/// The keys of the practitioners of each of [workspaces], for a read that spans several businesses. Asked after the
/// read, so [ref] may be gone: whoever asked is then gone too, and the records keep the keys they carry.
Future<Map<String, PractitionerKeys>> practitionerKeysOf(Ref ref, Set<String> workspaces) async {
  if (!ref.mounted) return const {};
  // held until they answered: a list nobody listens to is dropped before that, and one held longer outlives its pages
  final held = [for (final id in workspaces) ref.listen(_recordedPractitionerKeysProvider(id).future, (_, _) {})];
  try {
    return Map.fromIterables(workspaces, await Future.wait([for (final keys in held) keys.read()]));
  } finally {
    for (final keys in held) {
      keys.close();
    }
  }
}
