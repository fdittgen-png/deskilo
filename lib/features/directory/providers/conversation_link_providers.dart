// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../../../core/backend/connected_installation_providers.dart';
import '../../workspace/providers/operation_context_providers.dart';

/// The id of the installation that this device reaches as the given source, '' for the one the person is signed in to; null
/// where the app knows none. In a link it means the same on every device.
final conversationInstallationProvider = FutureProvider.autoDispose.family<String?, String>((ref, source) async {
  if (source.isEmpty) return (await ref.watch(personalContextProvider.future))?.homeInstallationId;
  final connected = await ref.watch(connectedSourcesProvider.future);
  return connected.where((c) => c.endpoint.url == source).firstOrNull?.installationId;
}, name: 'conversationInstallationProvider');

/// The source as which this device reaches the installation with the given id; null where the person is neither signed in to
/// it nor connected with it.
final conversationSourceProvider = FutureProvider.autoDispose.family<String?, String>((ref, installation) async {
  final wanted = installation.toLowerCase();
  if ((await ref.watch(personalContextProvider.future))?.homeInstallationId.toLowerCase() == wanted) return '';
  final connected = await ref.watch(connectedSourcesProvider.future);
  return connected.where((c) => c.installationId.toLowerCase() == wanted).firstOrNull?.endpoint.url;
}, name: 'conversationSourceProvider');

/// The answer of [provider] for one tap: it is held until it is there, since nothing on the screen watches it. An answer that
/// takes longer than a person waits for a tap is an error.
Future<T> readForTap<T>(WidgetRef ref, ProviderListenable<Future<T>> provider) async {
  final held = ref.listenManual(provider, (_, _) {});
  try {
    return await held.read().timeout(const Duration(seconds: 5));
  } finally {
    held.close();
  }
}
