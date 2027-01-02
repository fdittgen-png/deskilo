// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the operator of the server reads and does about businesses at rest, and about those of them that visitors may look at. While
// the app is filmed the names and the notes are invented ones. After each act, done or refused, both lists are read again.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../workspace/domain/instance_responsibles.dart';
import '../../workspace/providers/instance_providers.dart';
import 'mcp_providers.dart';

/// What [read] answers. The server refuses it to a session without the second factor: then it is [locked], and the page offers the
/// way to it; any other failure is said.
Future<T> _orLocked<T>(Ref ref, Future<T> Function() read, T locked) async {
  try {
    return await read();
  } on Object {
    if (!ref.mounted) rethrow;
    final review = await ref.read(verifiedEligibilityReviewProvider.future);
    if ((await review.secondFactor()).aal2) rethrow;
    return locked;
  }
}

/// What rests on this server; locked while the session has no second factor, null from a server that does not say it yet.
final businessesAtRestProvider = FutureProvider.autoDispose<BusinessesAtRest?>(
  (ref) {
    final filmed = ref.watch(recordingPrivacyProvider);
    final repository = ref.watch(instanceRepositoryProvider);
    return _orLocked<BusinessesAtRest?>(ref, () async {
      final resting = await repository.businessesAtRest();
      if (resting == null) return null;
      if (!filmed) return BusinessesAtRest(resting);
      return BusinessesAtRest([for (final b in resting) b.named(recordingName(b.id, b.name), recordingReference(b.note))]);
    }, const BusinessesAtRest.locked());
  },
  retry: (_, _) => null,
  name: 'businessesAtRestProvider',
);

/// The examples for visitors; locked while the session has no second factor, null from a server that does not know them yet.
final shownBusinessesProvider = FutureProvider.autoDispose<ShownBusinesses?>(
  (ref) {
    final filmed = ref.watch(recordingPrivacyProvider);
    final repository = ref.watch(instanceRepositoryProvider);
    return _orLocked<ShownBusinesses?>(ref, () async {
      final now = await repository.shownBusinesses();
      return filmed ? now?.named(recordingName) : now;
    }, const ShownBusinesses.locked());
  },
  retry: (_, _) => null,
  name: 'shownBusinessesProvider',
);

/// Reads both lists once more.
final readRestingAgainProvider = Provider<void Function()>(
  (ref) =>
      () => ref
        ..invalidate(businessesAtRestProvider)
        ..invalidate(shownBusinessesProvider),
);

/// Does [act] and reads both lists once more, done or refused.
Future<void> _thenRead(Ref ref, Future<void> Function(InstanceRepository repository) act) async {
  try {
    await act(ref.read(instanceRepositoryProvider));
  } finally {
    ref.read(readRestingAgainProvider)();
  }
}

/// Keeps the file of a scenario.
final saveLookScenarioProvider = Provider<Future<void> Function(Map<String, Object?> file)>(
  (ref) => (file) => _thenRead(ref, (repository) => repository.saveLookScenario(file)),
);

/// Lets visitors look at a business as a part of a scenario.
final showBusinessProvider = Provider<Future<void> Function(String id, String scenario)>(
  (ref) => (id, scenario) => _thenRead(ref, (repository) => repository.showBusiness(id, scenario)),
);

/// Takes a business away from the visitors.
final hideBusinessProvider = Provider<Future<void> Function(String id)>(
  (ref) => (id) => _thenRead(ref, (repository) => repository.hideBusiness(id)),
);

/// Reads one business by its number before it is put to rest.
final lookAtBusinessProvider = Provider<Future<BusinessLook?> Function(String business)>(
  (ref) => (business) async {
    final look = await ref.read(instanceRepositoryProvider).lookAtBusiness(business);
    return look != null && ref.read(recordingPrivacyProvider) ? look.named(recordingName(look.id, look.name)) : look;
  },
);

/// Puts a business and its test room to rest.
final restBusinessProvider = Provider<Future<void> Function(String id, {required RestReason reason, required String note})>(
  (ref) => (id, {required reason, required note}) =>
      _thenRead(ref, (repository) => repository.restBusiness(id, reason: reason, note: note)),
);

/// Wakes a business and its test room.
final wakeBusinessProvider = Provider<Future<void> Function(String id)>(
  (ref) => (id) => _thenRead(ref, (repository) => repository.wakeBusiness(id)),
);

/// Takes a pass with which the tool on the command line acts for the operator.
final movePassProvider = Provider<Future<String> Function()>((ref) => () => ref.read(instanceRepositoryProvider).movePass());
