// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a page names a business to My finances: with the id of its server in front of its own id. Two servers can hold an
// equal business id, so the page that knows where it stands makes the id whole before it sends a person there.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'finance_overview_provider.dart';
import 'invoice_group_providers.dart' show financeHomeInstallationProvider;

/// The whole id of a business, as the documents of My finances carry it, for a page that knows its own id (workspaceId)
/// and whether it read the business on the person's home server (atHome) or is a page of the business that is open.
/// While the server is not known yet it is the business's own id, which My finances complete from what they read.
final financeBusinessKeyProvider = Provider.autoDispose.family<String, ({String workspaceId, bool atHome})>((ref, business) {
  final (:workspaceId, :atHome) = business;
  if (workspaceId.isEmpty || workspaceId.contains(':')) return workspaceId;
  if (!atHome) {
    final open = ref.watch(financeCurrentTargetProvider);
    return open?.workspaceId == workspaceId ? open!.financeKey : workspaceId;
  }
  final home = ref.watch(financeHomeInstallationProvider).value;
  return home == null ? workspaceId : '$home:$workspaceId';
}, name: 'financeBusinessKeyProvider');
