// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The disposal of client records in the selected business: the door, the preview of a day, and where the disposal a
// person confirmed stands. The clients' names are as the server gave them; the page shows them through
// [recordingName] while the app is filmed.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderListenableSelect;
import 'package:flutter_riverpod/misc.dart' show KeepAliveLink;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/realtime/saved_to.dart';
import '../../../core/session/session_source.dart';
import '../application/client_record_disposal_commands.dart';
import '../domain/client_record_disposal.dart';

part 'client_record_disposal_providers.g.dart';

/// The door to the disposal: the app wires the live one on the selected business's client, the Demo its own.
@riverpod
ClientRecordDisposalRepository clientRecordDisposalRepository(Ref ref) =>
    throw UnimplementedError('the disposal of client records is wired by the app');

/// What is due and what is to review on [day], or today without one. A failure is shown with its retry.
@Riverpod(retry: _noRetry)
Future<DisposalPreview> clientRecordDisposalPreview(Ref ref, String workspaceId, DateTime? day) =>
    ref.watch(clientRecordDisposalRepositoryProvider).preview(workspaceId, day: day);

/// Where the disposal stands that a person confirmed.
sealed class DisposalStage {
  const DisposalStage();
}

/// The person chooses; [refusal] says why the last disposal did nothing.
final class DisposalChoosing extends DisposalStage {
  const DisposalChoosing({this.refusal});

  final DisposalRefusal? refusal;
}

/// [intent] is with the server.
final class DisposalRunning extends DisposalStage {
  const DisposalRunning(this.intent);

  final DisposalIntent intent;
}

/// The answer to [intent] did not come; [closed] when it is no longer the person's to have.
final class DisposalUnanswered extends DisposalStage {
  const DisposalUnanswered(this.intent, {required this.closed});

  final DisposalIntent intent;
  final bool closed;
}

/// The server said what became of each record of [intent].
final class DisposalSettled extends DisposalStage {
  const DisposalSettled(this.intent, this.answer);

  final DisposalIntent intent;
  final DisposalAnswer answer;
}

/// The disposal of one business. While an answer is out it is kept, so that whoever leaves the page and comes back finds
/// it there; it belongs to the person signed in and goes with them.
@riverpod
class ClientRecordDisposal extends _$ClientRecordDisposal {
  /// Keeps the disposal while its answer is out, also without a page that shows it.
  KeepAliveLink? _kept;

  @override
  DisposalStage build(String workspaceId) {
    _kept = null; // what a build held is let go with it
    final session = ref.watch(sessionSourceProvider);
    ref.watch(sessionStateProvider.select((id) => id.hasValue ? id.value : session.currentUserId));
    return const DisposalChoosing();
  }

  /// Disposes of [records], which the person chose and confirmed; nothing while another disposal is out. What shows the
  /// tables of [saved] is read again once the answer is there, also when the page was left meanwhile.
  Future<void> disposeOf(List<DueRecord> records, {required SavedTables saved}) async {
    if (records.isEmpty || state is DisposalRunning || state is DisposalUnanswered) return;
    await _send(DisposalIntent(records), saved);
  }

  /// Sends the disposal whose answer did not come again, as the same one.
  Future<void> askAgain({required SavedTables saved}) async {
    if (state case DisposalUnanswered(:final intent)) await _send(intent, saved);
  }

  /// Leaves the outcome, or an answer that does not come: the page then reads what is due now.
  void leave() {
    if (state is DisposalRunning) return;
    state = const DisposalChoosing();
    _letGo();
  }

  /// Lets the disposal end with its page again.
  void _letGo() {
    _kept?.close();
    _kept = null;
  }

  /// Sends [intent] and puts its outcome in place.
  Future<void> _send(DisposalIntent intent, SavedTables saved) async {
    final running = DisposalRunning(intent);
    state = running;
    _kept ??= ref.keepAlive();
    final sent = await ClientRecordDisposalCommands(ref.read(clientRecordDisposalRepositoryProvider)).run(workspaceId, intent);
    // before the next stage is shown, which reads the list for itself
    unawaited(saved.refresh());
    // another person signed in meanwhile: the outcome is not theirs
    if (!ref.mounted || !identical(state, running)) return;
    state = switch (sent) {
      DisposalAnswered(:final answer) => DisposalSettled(intent, answer),
      DisposalRefused(:final refusal) => DisposalChoosing(refusal: refusal),
      DisposalOpen(:final closed) => DisposalUnanswered(intent, closed: closed),
    };
    // unanswered, it stays when the page is left
    if (sent is! DisposalOpen) _letGo();
  }
}

/// A failed read waits for the person, who sees it with its retry.
Duration? _noRetry(int retryCount, Object error) => null;
