// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The national channel of the business in hand, as its setup page reads it.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/instance/national_channels.dart';
import 'money_providers.dart';
import 'money_workspace_seam.dart';

/// The issuers of the current business; empty while there is none.
final businessNationalChannelsProvider = FutureProvider.autoDispose<List<NationalChannelIssuer>>((ref) async {
  final transmissions = ref.watch(eInvoiceTransmissionsProvider);
  final workspaceId = await currentWorkspaceId(ref);
  return workspaceId == null ? const [] : transmissions.fetchNationalChannels(workspaceId);
}, name: 'businessNationalChannelsProvider');
