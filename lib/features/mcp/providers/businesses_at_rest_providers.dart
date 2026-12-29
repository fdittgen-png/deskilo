// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the operator of the server reads and does about businesses at rest. While the app is filmed the names and the notes are
// invented ones. After each act, done or refused, the list is read again.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../workspace/domain/instance_responsibles.dart';
import '../../workspace/providers/instance_providers.dart';
import 'mcp_providers.dart';

/// What rests on this server; locked while the session has no second factor, null from a server that does not say it yet.
final businessesAtRestProvider = FutureProvider.autoDispose<BusinessesAtRest?>(
  (ref) async {
    final filmed = ref.watch(recordingPrivacyProvider);
    final repository = ref.watch(instanceRepositoryProvider);
    try {
      final resting = await repository.businessesAtRest();
      if (resting == null) return null;
      if (!filmed) return BusinessesAtRest(resting);
      return BusinessesAtRest([for (final b in resting) b.named(recordingName(b.id, b.name), recordingReference(b.note))]);
    } on Object {
      if (!ref.mounted) rethrow;
      // the server refuses the list without the second factor: then the page offers the way to it, any other failure is said
      final review = await ref.read(verifiedEligibilityReviewProvider.future);
      if ((await review.secondFactor()).aal2) rethrow;
      return const BusinessesAtRest.locked();
    }
  },
  retry: (_, _) => null,
  name: 'businessesAtRestProvider',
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
  (ref) => (id, {required reason, required note}) async {
    try {
      await ref.read(instanceRepositoryProvider).restBusiness(id, reason: reason, note: note);
    } finally {
      ref.invalidate(businessesAtRestProvider);
    }
  },
);

/// Wakes a business and its test room.
final wakeBusinessProvider = Provider<Future<void> Function(String id)>(
  (ref) => (id) async {
    try {
      await ref.read(instanceRepositoryProvider).wakeBusiness(id);
    } finally {
      ref.invalidate(businessesAtRestProvider);
    }
  },
);

/// Takes a pass with which the tool on the command line acts for the operator.
final movePassProvider = Provider<Future<String> Function()>((ref) => () => ref.read(instanceRepositoryProvider).movePass());
