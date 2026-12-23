// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/context_client_providers.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../data/class_directory.dart';
import 'recorded_session_providers.dart';
import 'recorded_sessions.dart';

export '../data/class_directory.dart'
    show
        ClassAudience,
        ClassBuyOffer,
        ClassBuyOutcome,
        ClassDirectory,
        ClassFeed,
        ClassListing,
        ClassPassOption,
        ClassPurchase,
        ClassPurchaseState,
        ClassTeacherOptIn;

final classDirectoryProvider = Provider.family<ClassDirectory, String?>((ref, workspace) {
  final client = workspace == null ? ref.watch(personalClientProvider) : ref.watch(selectedWorkspaceClientProvider);
  return HostedClassDirectory(client, workspace);
});

/// Reads a page of the class directory as pages show it: the server's own words, and invented teachers while the app is
/// being filmed. Booking and buying go to [classDirectoryProvider].
final classFeedReaderProvider = Provider.family<Future<ClassFeed> Function(int offset, {String? booking}), String?>((
  ref,
  workspace,
) {
  final directory = ref.watch(classDirectoryProvider(workspace));
  if (!ref.watch(recordingPrivacyProvider)) return directory.read;
  return (offset, {booking}) async {
    final feed = await directory.read(offset, booking: booking);
    final keys = await practitionerKeysOf(ref, {
      for (final t in feed.teachers) t.workspace,
      for (final c in feed.items) c.workspace,
    });
    return recordingClassFeed(feed, (id) => keys[id] ?? noPractitionerKeys);
  };
});
