// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3732 (K5) -- the providers of App availability: the receipts' repository
// on the installation the app is signed in to, what it answers, and the one
// command a screen gives it.
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../backend/context_client_providers.dart';
import 'app_availability.dart';
import 'data/app_availability_repository.dart';

/// The receipts' repository, on the signed-in installation (where
/// `is_platform_owner` is asked too); a test stands a fake in for it.
@visibleForTesting
final appAvailabilityRepositoryProvider = Provider<AppAvailabilityRepository>(
  (ref) => SupabaseAppAvailabilityRepository(ref.watch(personalClientProvider)),
);

/// The promised channels, the window and the receipts.
final appAvailabilityProvider = FutureProvider.autoDispose<AppAvailability>(
  (ref) => ref.watch(appAvailabilityRepositoryProvider).read(),
  retry: (_, _) => null,
  name: 'appAvailabilityProvider',
);

/// What the platform owner does to the receipts.
final appAvailabilityCommandsProvider = Provider<AppAvailabilityCommands>(
  (ref) =>
      AppAvailabilityCommands(ref.watch(appAvailabilityRepositoryProvider)),
);
