// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/context_client_providers.dart';
import '../../workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../data/class_directory.dart';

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
