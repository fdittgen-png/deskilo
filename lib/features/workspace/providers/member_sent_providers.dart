// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The members as the server sent them, for what is no page: a printed document, an export, a note that is stored. While
// the app is not being filmed these are the very reads the pages use, so nothing is asked twice.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

import '../../../core/privacy/recording_providers.dart';
import '../../profile/domain/profile.dart';
import 'member_display_providers.dart';

/// The members' names as sent, read only while the app is being filmed.
final _filmedNamesProvider = FutureProvider.autoDispose<Map<String, String>>((ref) {
  // a document reads it once and listens to nothing: it stays until filming ends
  if (ref.watch(recordingPrivacyProvider)) ref.keepAlive();
  return readMemberNames(ref);
});

/// The members' profiles as sent, read only while the app is being filmed.
final _filmedProfilesProvider = FutureProvider.autoDispose<Map<String, Profile>>((ref) {
  // as the names above
  if (ref.watch(recordingPrivacyProvider)) ref.keepAlive();
  return readMemberProfiles(ref);
});

/// The reads of the members' names, those of the pages and those as sent. An action that asks for the names again, a
/// Retry or a member just added, invalidates them all: each keeps its answer, a failure too.
final memberNameReads = <ProviderOrFamily>[memberNamesProvider, _filmedNamesProvider];

/// The same for the members' profiles.
final memberProfileReads = <ProviderOrFamily>[memberProfilesProvider, _filmedProfilesProvider];

/// member id -> true name, for a document, an export or a stored note.
final memberNamesAsSentProvider = Provider.autoDispose<Future<Map<String, String>>>(
  (ref) => ref.watch(ref.watch(recordingPrivacyProvider) ? _filmedNamesProvider.future : memberNamesProvider.future),
);

/// user id -> true profile, awaited before a document is drawn.
final memberProfilesAsSentProvider = Provider.autoDispose<Future<Map<String, Profile>>>(
  (ref) =>
      ref.watch(ref.watch(recordingPrivacyProvider) ? _filmedProfilesProvider.future : memberProfilesProvider.future),
);

/// The same profiles as far as they are read, for a document drawn after [memberProfilesAsSentProvider] answered.
final memberProfilesReadAsSentProvider = Provider.autoDispose<AsyncValue<Map<String, Profile>>>(
  // an answer kept from before recording was switched is not the true one: it is left out until the new one is there
  (ref) => ref.watch(recordingPrivacyProvider)
      ? ref.watch(_filmedProfilesProvider)
      : ref.watch(memberProfilesProvider).unwrapPrevious(),
);
