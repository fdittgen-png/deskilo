// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The national channel of the business in hand, as its setup page reads it.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/instance/national_channels.dart';
import '../../workspace/providers/workspace_providers.dart';
import 'money_providers.dart';

/// The issuers of the current business; empty while there is none.
final businessNationalChannelsProvider = FutureProvider.autoDispose<List<NationalChannelIssuer>>((ref) async {
  final workspace = await ref.watch(currentWorkspaceProvider.future);
  return workspace == null ? const [] : ref.watch(eInvoiceTransmissionsProvider).fetchNationalChannels(workspace.id);
});
