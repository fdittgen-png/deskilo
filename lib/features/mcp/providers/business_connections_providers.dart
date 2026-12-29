// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a business that moves connects again, read from the server its owner is signed in to.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/trace/trace_logger.dart';
import '../../workspace/domain/business_connections.dart';
import 'business_move_providers.dart';

/// The list of the business; null when this server keeps none. While the app is filmed the number of a payment is an invented one.
final businessConnectionsProvider = FutureProvider.autoDispose.family<BusinessConnections?, String>(
  (ref, workspaceId) async {
    final filmed = ref.watch(recordingPrivacyProvider);
    try {
      final read = await ref.watch(businessMoveRepositoryProvider).connections(workspaceId);
      return filmed ? read.withNumbers(recordingReference) : read;
    } on Object catch (error, st) {
      if (serverErrorCode(error) != PgCode.pgrstFunctionNotFound) rethrow;
      TraceLogger.instance.log(TraceLevel.info, 'instance', 'this server does not tell what is connected again', error: error, stackTrace: st);
      return null;
    }
  },
  retry: (_, _) => null,
  name: 'businessConnectionsProvider',
);

/// Reads the list once more: after a page where something may have been connected.
final readConnectionsAgainProvider = Provider<void Function(String workspaceId)>(
  (ref) => (workspaceId) => ref.invalidate(businessConnectionsProvider(workspaceId)),
);
