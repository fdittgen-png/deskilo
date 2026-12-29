// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the operator of the server reads and does about businesses that moved away and their old records. While the app is filmed the
// names and the addresses are invented ones.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../workspace/domain/instance_responsibles.dart';
import '../../workspace/providers/instance_providers.dart';

/// The businesses that moved away; null from a server that does not say it yet.
final operatorOldRecordsProvider = FutureProvider.autoDispose<List<OperatorOldRecords>?>(
  (ref) async {
    final filmed = ref.watch(recordingPrivacyProvider);
    final moved = await ref.watch(instanceRepositoryProvider).oldRecords();
    if (moved == null || !filmed) return moved;
    return [for (final m in moved) m.named(recordingName(m.id, m.name), recordingReference(m.livesAt), recordingReference)];
  },
  retry: (_, _) => null,
  name: 'operatorOldRecordsProvider',
);

/// Lets the question come now. Done or refused, the list is read again.
final askOldRecordsProvider = Provider<Future<void> Function(String id)>(
  (ref) => (id) async {
    try {
      await ref.read(instanceRepositoryProvider).askOldRecords(id);
    } finally {
      ref.invalidate(operatorOldRecordsProvider);
    }
  },
);

/// Reads the list once more.
final readOldRecordsAgainProvider = Provider<void Function()>((ref) => () => ref.invalidate(operatorOldRecordsProvider));
