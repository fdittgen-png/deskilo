// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The operator's national channels: the repository on the installation the app
// is signed in to, and the issuers it lists.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../backend/context_client_providers.dart';
import 'data/national_channels_repository.dart';
import 'national_channels.dart';

/// Reads and records the operator's evidence.
final nationalChannelAuthorisationsProvider = Provider<NationalChannelAuthorisations>(
  (ref) => SupabaseNationalChannelAuthorisations(ref.watch(personalClientProvider)),
);

/// The issuers the operator is shown.
final nationalChannelIssuersProvider = FutureProvider.autoDispose<List<NationalChannelIssuer>>(
  (ref) => ref.watch(nationalChannelAuthorisationsProvider).issuers(),
  retry: (_, _) => null,
  name: 'nationalChannelIssuersProvider',
);
