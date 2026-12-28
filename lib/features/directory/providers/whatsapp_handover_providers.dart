// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/connected_installation_providers.dart';
import '../domain/whatsapp_handover.dart';
import 'messenger_providers.dart';

/// Whether the two of a conversation can go on in WhatsApp; null while nobody can say, and then nothing is offered.
final whatsappHandoverProvider = FutureProvider.autoDispose.family<WhatsappHandover?, WhatsappPlace>(
  (ref, place) => ref.watch(messengerActionsProvider(source: place.source)).whatsappHandover(place.kind, place.id),
  name: 'whatsappHandoverProvider',
);

/// The conversations somebody went on from in WhatsApp and has not come back to yet: each offers one time to write down what
/// was agreed.
class WhatsappReturns extends Notifier<Set<WhatsappPlace>> {
  @override
  Set<WhatsappPlace> build() => const {};

  /// Remembers that WhatsApp was opened from [place].
  void left(WhatsappPlace place) => state = {...state, place};

  /// The offer was taken or put away.
  void done(WhatsappPlace place) => state = {...state}..remove(place);
}

/// An installation whose shares the person has: how this device reaches it ('' is the one they are signed in to), and its host.
typedef WhatsappSharesSource = ({String source, String host});

/// Every installation that may hold shares of the own WhatsApp number: the one the person is signed in to and each connected.
final _sharesSources = FutureProvider.autoDispose<List<WhatsappSharesSource>>(
  (ref) async => [
    (source: '', host: ''),
    for (final s in await ref.watch(connectedSourcesProvider.future)) (source: s.endpoint.url, host: s.endpoint.host),
  ],
  name: 'whatsappSharesSourcesProvider',
);

/// One share and the installation that holds it.
typedef WhatsappShareAt = ({WhatsappSharesSource at, WhatsappShare share});

/// An installation of which nobody can say now with whom the number is shared there, and why.
typedef WhatsappSharesUnread = ({WhatsappSharesSource at, Object error});

/// The shares on every installation of the person, and the installations that did not answer. One that does not answer hides
/// nothing of the others. Where the connections themselves cannot be read, that counts for the own installation.
final whatsappSharesEverywhereProvider =
    Provider.autoDispose<({List<WhatsappShareAt> shares, List<WhatsappSharesUnread> unread})>((ref) {
  const WhatsappSharesSource home = (source: '', host: '');
  final connections = ref.watch(_sharesSources);
  final shares = <WhatsappShareAt>[];
  final unread = <WhatsappSharesUnread>[
    if (connections case AsyncValue(hasValue: false, :final error?)) (at: home, error: error),
  ];
  final sources = switch (connections) { AsyncValue(:final value?) => value, _ => const [home] };
  for (final at in sources) {
    final read = ref.watch(whatsappSharesProvider(at.source));
    if (read case AsyncValue(hasValue: true, :final value?)) {
      shares.addAll([for (final share in value) (at: at, share: share)]);
    } else if (read case AsyncValue(:final error?)) {
      unread.add((at: at, error: error));
    }
  }
  return (shares: shares, unread: unread);
}, name: 'whatsappSharesEverywhereProvider');

/// Reads again whether the two of a conversation can go on in WhatsApp and with whom the own number is shared, after a share
/// was given or taken back.
void readWhatsappAgain(WidgetRef ref) => ref
  ..invalidate(whatsappHandoverProvider)
  ..invalidate(_sharesSources)
  ..invalidate(whatsappSharesProvider);

/// With whom the person shares the own WhatsApp number on the installation reached as the given source.
final whatsappSharesProvider = FutureProvider.autoDispose.family<List<WhatsappShare>, String>(
  (ref, source) => ref.watch(messengerRepositoryProvider(source: source)).whatsappShares(),
  name: 'whatsappSharesProvider',
);

/// The conversations in which the person answered the question for the own number with "Not now". It holds until the app
/// starts again; a question older than a week is no longer shown by the server either.
class WhatsappNotNow extends Notifier<Set<WhatsappPlace>> {
  @override
  Set<WhatsappPlace> build() => const {};

  /// Puts the question of [place] away.
  void put(WhatsappPlace place) => state = {...state, place};
}

/// See [WhatsappNotNow].
final whatsappNotNowProvider = NotifierProvider<WhatsappNotNow, Set<WhatsappPlace>>(WhatsappNotNow.new);

/// See [WhatsappReturns].
final whatsappReturnsProvider = NotifierProvider<WhatsappReturns, Set<WhatsappPlace>>(WhatsappReturns.new);
