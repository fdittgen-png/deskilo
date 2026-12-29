// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The part of the card for an order both businesses have: how the two documents stand, what differs, what one asks the
// other to change, and the answers. A change that waits comes before a difference, so one filled button stands at most.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../application/counterpart_commands.dart';
import '../../domain/counterpart.dart';
import '../../domain/purchase_order.dart';
import '../../providers/counterpart_providers.dart';
import 'counterpart_answer.dart';
import 'counterpart_change_words.dart';
import 'counterpart_send_back.dart';
import 'counterpart_sync_words.dart';
import 'counterpart_terms_view.dart';
import 'counterpart_wish_sheet.dart';
import 'link_limit_words.dart';

/// The narrowest width at which the two documents stand side by side.
// content-fit: two columns of a line's words, quantity and price
const double _sideBySide = 600;

/// How the shared [order] stands and what can be answered. Nothing where the server does not compare the two documents.
class CounterpartSyncPart extends ConsumerStatefulWidget {
  /// The part for [order], shared with the business called [name]. [draftOpen]: a draft of the own document waits to be
  /// confirmed. [purchase]: the own purchase order, of which a change can be asked.
  const CounterpartSyncPart({
    required this.workspaceId,
    required this.order,
    required this.name,
    required this.draftOpen,
    this.purchase,
    super.key,
  });

  final String workspaceId;
  final Counterpart order;
  final String name;
  final bool draftOpen;
  final PurchaseOrder? purchase;

  @override
  ConsumerState<CounterpartSyncPart> createState() => _CounterpartSyncPartState();
}

/// Holds what the last answer said, and rests the buttons while one is on its way.
class _CounterpartSyncPartState extends ConsumerState<CounterpartSyncPart> {
  bool _busy = false;
  String? _said;

  /// Runs [command], reads everything again and says what came of it.
  Future<void> _run(Future<CommandOutcome<Object?>?> Function(CounterpartCommands commands) command) async {
    setState(() {
      _busy = true;
      _said = null;
    });
    final outcome = await command(ref.read(counterpartCommandProvider));
    if (!mounted) return;
    if (outcome != null) await readCounterpartsAgain(ref);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _said = outcome == null ? null : counterpartSaid(context.l10n, outcome);
    });
  }

  @override
  Widget build(BuildContext context) {
    final (l10n, order) = (context.l10n, widget.order);
    final sync = order.sync;
    final words = counterpartSyncWords(l10n, order, widget.name);
    if (sync == null || words == null) return const SizedBox.shrink();
    final held = counterpartHeldWords(l10n, sync);
    final refused = sync.answered.where((a) => a.side == order.side && !a.applied && a.reason.isNotEmpty).firstOrNull;
    final byItself = order.automatic || sync.answered.any((a) => a.automatic);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        const SizedBox.shrink(),
        Text(words, key: const ValueKey('counterpart-sync')),
        if (held != null) Text(held),
        if (byItself) Text(_taken(sync), key: const ValueKey('counterpart-by-itself')),
        if (refused != null && sync.asks.isEmpty) Text(l10n.counterpartRefusedOurs(widget.name, refused.reason)),
        for (final ask in sync.asks) ..._asked(sync, ask),
        if (sync.state == CounterpartSyncState.diverged) ..._differs(sync),
        if (widget.purchase case final purchase? when takesCounterpartWish(order, purchase))
          OutlinedButton(
            key: const ValueKey('counterpart-wish'),
            onPressed: _busy ? null : () => _run((_) => _ask(purchase)),
            child: Text(l10n.counterpartWish),
          ),
        if (_said case final said?)
          Semantics(
            liveRegion: true,
            child: Text(
              said,
              key: const ValueKey('counterpart-said'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    );
  }

  /// That the last change was taken over by itself, and within which limit where one was looked at.
  String _taken(CounterpartSync sync) {
    final limit = sync.answered.where((a) => a.automatic).firstOrNull?.weighed?.limit;
    if (limit == null || limit.isEmpty) return context.l10n.counterpartTakenByItself;
    return context.l10n.counterpartTakenWithin(
      linkLimitWords(context.l10n, appFormatOf(context), limit, currency: widget.order.terms.currency),
    );
  }

  /// Opens the form that asks for a change of [purchase].
  Future<CommandOutcome<void>?> _ask(PurchaseOrder purchase) => showCounterpartWish(
    context,
    workspaceId: widget.workspaceId,
    order: widget.order,
    purchase: purchase,
    name: widget.name,
  );

  /// What the change [ask] is about, why, and its two answers where the open business is asked.
  List<Widget> _asked(CounterpartSync sync, CounterpartAsk ask) {
    final (l10n, name, ours) = (context.l10n, widget.name, ask.side == widget.order.side);
    final cancels = ask.kind == CounterpartAskKind.cancel;
    // agreed to, it stands in the seller's draft; once that is gone it can be accepted again
    final inDraft = !ours && ask.agreedAt != null && widget.draftOpen;
    return [
      if (cancels)
        Text(ours ? l10n.counterpartAskedCancel(name) : l10n.counterpartAsksCancel(name))
      else
        for (final words in _changes(sync, ask, ours: ours)) Text(words),
      if (ask.weighed case final weighed? when ask.agreedAt == null)
        if (limitReasonWords(l10n, appFormatOf(context), weighed, currency: widget.order.terms.currency) case final why?)
          Text(why, key: const ValueKey('counterpart-why')),
      if (ask.reason.isNotEmpty) Text(ours ? l10n.counterpartAskReasonOurs(ask.reason) : l10n.counterpartAskReason(name, ask.reason)),
      if (ours && ask.agreedAt != null) Text(l10n.counterpartAgreedThere(name)),
      if (inDraft) Text(l10n.counterpartAgreedDraft, key: const ValueKey('counterpart-agreed')),
      if (ask.canAnswer) ...[
        if (!cancels && !inDraft) Text(_effect),
        _buttons([
          if (!inDraft)
            FilledButton(
              key: const ValueKey('counterpart-change-accept'),
              onPressed: _busy ? null : () => _run((c) => c.acceptChange(widget.workspaceId, ask)),
              child: Text(cancels ? l10n.counterpartCancelMine : l10n.counterpartAccept),
            ),
          OutlinedButton(
            key: const ValueKey('counterpart-change-back'),
            onPressed: _busy
                ? null
                : () => _run((_) => askChangeRefusal(context, workspaceId: widget.workspaceId, ask: ask, name: name)),
            child: Text(l10n.counterpartSendBack),
          ),
        ]),
      ],
    ];
  }

  /// What the change [ask] makes different: a change of the other business against the own document, an own one against
  /// what it was made for.
  List<String> _changes(CounterpartSync sync, CounterpartAsk ask, {required bool ours}) {
    final asked = ask.terms;
    // the seller asks for what its own document says already: what differs is the other document
    final other = ours && ask.side == CounterpartSide.seller ? sync.theirs?.terms : null;
    final was = other == null ? sync.mine.terms : counterpartOnOwnLines(other);
    if (asked == null || was == null || was.currency != asked.currency) return const [];
    final now = counterpartOnOwnLines(asked);
    return counterpartTermsWords(context.l10n, appFormatOf(context), was, now, counterpartDifference(was, now));
  }

  /// What taking the other business's terms does to the own document.
  String get _effect => widget.order.side == CounterpartSide.buyer
      ? context.l10n.counterpartTakeBuys
      : context.l10n.counterpartTakeSells;

  /// The two documents beside each other, and the ways to make them equal that the server would take.
  List<Widget> _differs(CounterpartSync sync) {
    final (l10n, order, theirs) = (context.l10n, widget.order, sync.theirs);
    if (theirs == null) return const [];
    final cancelsMine = theirs.state == CounterpartDocumentState.cancelled;
    final cancelsTheirs = sync.mine.state == CounterpartDocumentState.cancelled;
    void send() => _run((c) => c.sendMine(widget.workspaceId, order.id));
    final sendWords = Text(cancelsTheirs ? l10n.counterpartAskThemToCancel(widget.name) : l10n.counterpartSendMine);
    const sendKey = ValueKey('counterpart-send-mine');
    return [
      _BothDocuments(mine: sync.mine, theirs: theirs, name: widget.name, key: const ValueKey('counterpart-differs')),
      if (sync.canTake && !cancelsMine) Text(_effect),
      if (sync.canTake || sync.canSend)
        _buttons([
          if (sync.canTake)
            FilledButton(
              key: const ValueKey('counterpart-take'),
              onPressed: _busy ? null : () => _run((c) => c.takeTheirs(widget.workspaceId, order)),
              child: Text(cancelsMine ? l10n.counterpartCancelMine : l10n.counterpartTakeTheirs),
            ),
          if (sync.canSend)
            if (sync.canTake)
              OutlinedButton(key: sendKey, onPressed: _busy ? null : send, child: sendWords)
            else
              FilledButton(key: sendKey, onPressed: _busy ? null : send, child: sendWords),
        ]),
    ];
  }

  /// The [buttons] in a row that breaks where it is narrow.
  Widget _buttons(List<Widget> buttons) =>
      Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.sm, children: buttons);
}

/// What the own document states and what the one of [name] does: one below the other, side by side where there is room.
class _BothDocuments extends StatelessWidget {
  const _BothDocuments({required this.mine, required this.theirs, required this.name, super.key});

  final CounterpartStatement mine;
  final CounterpartStatement theirs;
  final String name;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, space) {
      final own = _document(context, context.l10n.counterpartMine, mine, const ValueKey('counterpart-mine'));
      final other = _document(context, name, theirs, const ValueKey('counterpart-theirs'));
      if (space.maxWidth < _sideBySide) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpacing.md, children: [own, other]);
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.lg,
        children: [Expanded(child: own), Expanded(child: other)],
      );
    },
  );

  /// The document [of] under its [title]; a cancelled one says so before its terms.
  Widget _document(BuildContext context, String title, CounterpartStatement of, Key key) => Column(
    key: key,
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: AppSpacing.xs,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleSmall),
      if (of.state == CounterpartDocumentState.cancelled) Text(context.l10n.counterpartCancelledDocument),
      if (of.terms case final terms?) CounterpartTermsLines(terms: terms),
    ],
  );
}
