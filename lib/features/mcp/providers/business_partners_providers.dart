// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which partners of a moved business were told, for its owner. The new server does not know it; the old one does, and is asked when this
// app is still connected to it.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart' show visibleForTesting;

import '../../../core/backend/connected_installation_providers.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/trace/trace_logger.dart';
import '../../workspace/data/supabase_business_move_repository.dart';
import '../../workspace/domain/business_partners.dart';
import 'business_move_providers.dart';

/// Asks the installation a business came from for its partners; null when this app is not connected to it.
@visibleForTesting
final oldServerPartnersProvider = Provider<Future<BusinessPartners?> Function(String fromServer, String workspaceId)>(
  (ref) => (fromServer, workspaceId) async {
    final connections = ref.read(connectedInstallationsProvider);
    final old = (await connections.list()).where((c) => c.installationId == fromServer).firstOrNull;
    if (old == null) return null;
    return connections.use(old.endpoint.url, (client) => SupabaseBusinessMoveRepository(client).partners(workspaceId));
  },
);

/// The partners of the business; null when this server does not tell. While the app is filmed their names are invented ones.
final businessPartnersProvider = FutureProvider.autoDispose.family<BusinessPartners?, String>(
  (ref, workspaceId) async {
    final filmed = ref.watch(recordingPrivacyProvider);
    final askOld = ref.watch(oldServerPartnersProvider);
    try {
      var read = await ref.watch(businessMoveRepositoryProvider).partners(workspaceId);
      if (read.fromServer case final from? when !read.left && read.partners.any((p) => p.news == PartnerNews.waits)) {
        try {
          final there = await askOld(from, workspaceId);
          if (there != null) read = read.toldBy(there);
        } on Object catch (error, st) {
          // the old server is off, or signed out here: the page says that only it knows
          TraceLogger.instance.log(TraceLevel.info, 'instance', 'the old server does not say whom it told', error: error, stackTrace: st);
        }
      }
      return filmed ? read.named((p) => recordingName(p.partyId, p.name)) : read;
    } on Object catch (error, st) {
      if (serverErrorCode(error) != PgCode.pgrstFunctionNotFound) rethrow;
      TraceLogger.instance.log(TraceLevel.info, 'instance', 'this server does not tell of the partners', error: error, stackTrace: st);
      return null;
    }
  },
  retry: (_, _) => null,
  name: 'businessPartnersProvider',
);
