// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/trace/trace_logger.dart';
import '../domain/whatsapp_handover.dart';
import 'messenger_providers.dart';

/// Whether the two of a conversation can go on in WhatsApp; null while nobody can say, and then nothing is offered.
final whatsappHandoverProvider = FutureProvider.autoDispose.family<WhatsappHandover?, WhatsappPlace>((ref, place) async {
  try {
    return await ref.watch(messengerRepositoryProvider(source: place.source)).whatsappHandover(place.kind, place.id);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('messages', 'whatsapp handover not answered', error: e, stackTrace: st);
    return null;
  }
}, name: 'whatsappHandoverProvider');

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

/// With whom the person shares the own WhatsApp number, on this server.
final whatsappSharesProvider = FutureProvider.autoDispose<List<WhatsappShare>>(
  (ref) => ref.watch(messengerRepositoryProvider()).whatsappShares(),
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
