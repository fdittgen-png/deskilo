// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The item of this business that a line of a linked supplier stands for: named when there is one, made with one tap
// when there is none, so that the next order finds it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../domain/counterpart.dart';
import '../../providers/counterpart_providers.dart';
import '../../providers/money_providers.dart';
import 'counterpart_answer.dart';

/// Under one line of a proposal the open business buys from; nothing under a service.
class CounterpartLineItemPart extends ConsumerStatefulWidget {
  /// The item of [line]; [onAnswer] hears what the server said when the line was added.
  const CounterpartLineItemPart({
    required this.workspaceId,
    required this.proposal,
    required this.line,
    required this.onAnswer,
    super.key,
  });

  final String workspaceId;
  final Counterpart proposal;
  final CounterpartLine line;

  /// Reads the proposal again after an answer.
  final Future<void> Function(CommandOutcome<Object?> outcome) onAnswer;

  @override
  ConsumerState<CounterpartLineItemPart> createState() => _CounterpartLineItemPartState();
}

/// Holds what the server answered, and rests the button while it is asked.
class _CounterpartLineItemPartState extends ConsumerState<CounterpartLineItemPart> {
  bool _busy = false;
  AddedItem? _added;
  String? _refused;

  /// Makes the line an item.
  Future<void> _add() async {
    setState(() {
      _busy = true;
      _refused = null;
    });
    final outcome = await ref
        .read(counterpartCommandProvider)
        .addItem(widget.workspaceId, widget.proposal, widget.line.id);
    if (!mounted) return;
    await widget.onAnswer(outcome);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _refused = counterpartSaid(context.l10n, outcome);
      if (outcome case CommandDone(:final value)) _added = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final item = widget.proposal.items[widget.line.id];
    final mapped = item?.state == CounterpartLineItem.mapped;
    final offered = item?.state == CounterpartLineItem.unmapped && widget.proposal.canAddItems;
    if (!mapped && !offered) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final finds = _added?.nextOrderFindsIt ?? widget.line.articleCode.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final words in [
          if (mapped) _named(item?.itemId),
          if (!finds) l10n.counterpartNoCode,
          ...switch (_added?.orderLine) {
            AddedOrderLine.changed => [l10n.counterpartItemLineChanged],
            AddedOrderLine.asSent => [l10n.counterpartItemAsSent],
            AddedOrderLine.named || null => const <String>[],
          },
        ])
          Text(words, style: theme.textTheme.bodySmall),
        if (_refused case final words?)
          Semantics(
            liveRegion: true,
            child: Text(words, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
          ),
        if (offered)
          TextButton(
            key: ValueKey('counterpart-add-item-${widget.line.id}'),
            onPressed: _busy ? null : _add,
            child: Text(l10n.counterpartAddItem),
          ),
      ],
    );
  }

  /// The words that name the item [id].
  String _named(String? id) {
    final items = ref.watch(allServicesProvider).settled;
    final name = items?.where((s) => s.id == id).firstOrNull?.name;
    return name == null ? context.l10n.counterpartInItems : context.l10n.counterpartIsItem(name);
  }
}
