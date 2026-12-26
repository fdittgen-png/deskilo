// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One quote or order that a linked business sent: its terms, and the two answers to it. The same sheet serves the
// buying and the selling side; accepted, it leads to the order that was made.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/codes/dk_code.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/fact_line.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../domain/counterpart.dart';
import '../../providers/counterpart_providers.dart';
import '../widgets/billing_party_link_texts.dart';
import 'counterpart_answer.dart';
import 'counterpart_line_item.dart';
import 'counterpart_terms_view.dart';

/// How the sheet was left: to the order at [address], or with something to say on the page below.
typedef _Left = ({String? address, String? said});

/// Opens [proposal], and then the order it became when the person asks for it. [onItsOrder] is set where that order is the
/// page the person comes from: no way leads there then.
Future<void> showCounterpartProposal(
  BuildContext context, {
  required String workspaceId,
  required Counterpart proposal,
  bool onItsOrder = false,
}) async {
  final left = await showTask<_Left>(
    context,
    size: TaskSize.standard,
    builder: (_) => _ProposalSheet(workspaceId: workspaceId, proposal: proposal, onItsOrder: onItsOrder),
  );
  if (left == null || !context.mounted) return;
  if (left.said case final words?) AppSnack.success(context, words);
  if (left.address case final address?) openRecordFrom(context, address);
}

/// The sheet of one proposal.
class _ProposalSheet extends ConsumerStatefulWidget {
  const _ProposalSheet({required this.workspaceId, required this.proposal, required this.onItsOrder});

  final String workspaceId;

  /// The proposal as the list showed it.
  final Counterpart proposal;
  final bool onItsOrder;

  @override
  ConsumerState<_ProposalSheet> createState() => _ProposalSheetState();
}

/// Holds the version the person is reading, what the last answer said, and rests the buttons while one is on its way.
class _ProposalSheetState extends ConsumerState<_ProposalSheet> {
  late Counterpart _read = widget.proposal;
  bool _busy = false;
  String? _said;

  /// The name of the business that sent it.
  String get _name => filmedName(ref, _read.id, _read.partner);

  /// The proposal as it was read last; null when it is gone or was not read.
  Counterpart? get _live => ref
      .read(counterpartsProvider(widget.workspaceId))
      .value
      ?.where((r) => r.id == _read.id)
      .firstOrNull;

  /// Accepts the version on the screen.
  Future<void> _accept() async {
    setState(() {
      _busy = true;
      _said = null;
    });
    final outcome = await ref.read(counterpartCommandProvider).accept(widget.workspaceId, _read);
    if (mounted) await _follow(outcome);
  }

  /// Asks for the reason and sends the version on the screen back; done, the sheet closes.
  Future<void> _sendBack() async {
    final (l10n, name, proposal) = (context.l10n, _name, _read);
    final reason = FormControllers();
    CommandOutcome<void>? answer;
    await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: _backLabel(proposal),
        submitLabel: _backLabel(proposal),
        submitKey: const ValueKey('counterpart-reason-send'),
        onDispose: reason.dispose,
        validate: () => reason.values[_reason]!.isEmpty ? {_reason: l10n.counterpartReasonMissing} : const {},
        onSubmit: () async {
          final outcome = await ref
              .read(counterpartCommandProvider)
              .refuse(widget.workspaceId, proposal, reason.values[_reason]!);
          answer = outcome;
          // a proposal that is another one by now is said on the proposal itself
          return _overtaken(outcome) ? null : counterpartSaid(l10n, outcome);
        },
        builder: (context, refresh) => [
          Text(l10n.counterpartReasonHint(name)),
          AppTextField(
            key: const ValueKey('counterpart-reason'),
            controller: reason[_reason],
            fieldKey: _reason,
            label: l10n.counterpartReason,
            maxLength: _reasonLength,
          ),
        ],
      ),
    );
    final outcome = answer;
    if (outcome == null || !mounted) return;
    await _follow(outcome);
    if (outcome is CommandDone<void> && mounted) {
      Navigator.of(context).pop<_Left>((address: null, said: l10n.counterpartReturned(name)));
    }
  }

  /// Whether the server answered that the version on the screen is no longer the one that waits.
  bool _overtaken(CommandOutcome<Object?> outcome) =>
      outcome is CommandRefused && outcome.refusal.code == DkCode.dkq20;

  /// Reads everything again after [outcome], and shows the proposal as it stands now with the words for it. [onLine]: the
  /// outcome is of one line, which says it by itself.
  Future<void> _follow(CommandOutcome<Object?> outcome, {bool onLine = false}) async {
    final l10n = context.l10n;
    await readCounterpartsAgain(ref);
    if (!mounted) return;
    final live = _live;
    setState(() {
      _busy = false;
      _said = switch (live) {
        final r? when r.version != _read.version => l10n.counterpartNewVersion(_name),
        // where it stands says it all: accepted after a lost answer, answered by somebody else, being changed
        final r? when !r.canAnswer => null,
        _ when onLine => _said,
        _ => counterpartSaid(l10n, outcome),
      };
      _read = live ?? _read;
    });
  }

  /// What the answer that is no acceptance is called: a quote is discussed, an order is sent back.
  String _backLabel(Counterpart proposal) =>
      proposal.origin == CounterpartKind.quote ? context.l10n.counterpartAskChange : context.l10n.counterpartSendBack;

  @override
  Widget build(BuildContext context) {
    // the same version read again brings its answer; another one waits until the person has answered this one, so that
    // no terms change under a finger
    final live = ref.watch(counterpartsProvider(widget.workspaceId)).value?.where((r) => r.id == _read.id).firstOrNull;
    if (live != null && live.version == _read.version) _read = live;
    final (l10n, theme) = (context.l10n, Theme.of(context));
    final said = _said;
    return SheetShell(
      title: factLine(l10n, [_read.terms.reference, _name]),
      children: [
        const FormGap(),
        if (said != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              said,
              key: const ValueKey('counterpart-proposal-said'),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
          const FormGap(),
        ],
        CounterpartTermsView(
          proposal: _read,
          under: (line) => _read.side == CounterpartSide.buyer
              ? CounterpartLineItemPart(
                  key: ValueKey((_read.version, line.id)),
                  workspaceId: widget.workspaceId,
                  proposal: _read,
                  line: line,
                  // a refusal is said at the line itself
                  onAnswer: (outcome) => _follow(outcome, onLine: true),
                )
              : const SizedBox.shrink(),
        ),
        const FormGap.large(),
        ..._answers(),
      ],
    );
  }

  /// The two answers with what the first one does, or where the proposal stands when there is nothing to answer.
  List<Widget> _answers() {
    final (l10n, format) = (context.l10n, appFormatOf(context));
    if (_read.canAnswer) {
      final amount = format.moneyIn(_read.terms.currency).formatMinor(_read.terms.netCents);
      return [
        Text(
          _read.side == CounterpartSide.buyer
              ? l10n.counterpartAcceptBuys(amount, _name)
              : l10n.counterpartAcceptSells(_name),
        ),
        const FormGap(),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            FilledButton(
              key: const ValueKey('counterpart-accept'),
              onPressed: _busy ? null : _accept,
              child: Text(l10n.counterpartAccept),
            ),
            OutlinedButton(
              key: const ValueKey('counterpart-send-back'),
              onPressed: _busy ? null : _sendBack,
              child: Text(_backLabel(_read)),
            ),
          ],
        ),
      ];
    }
    final order = widget.onItsOrder ? null : _orderAddress();
    final buys = _read.side == CounterpartSide.buyer;
    return [
      Text(switch (_read.state) {
        CounterpartState.linked => buys ? l10n.counterpartOrderMade : l10n.counterpartSalesOrderMade,
        CounterpartState.refused => l10n.counterpartSentBackByUs(_read.reason),
        CounterpartState.ended => l10n.counterpartEnded(_name),
        _ => l10n.counterpartBeingChanged(_name),
      }, key: const ValueKey('counterpart-stands')),
      if (order != null) ...[
        const FormGap(),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton(
            key: const ValueKey('counterpart-open'),
            onPressed: () => Navigator.of(context).pop<_Left>((address: order, said: null)),
            child: Text(buys ? l10n.counterpartOpenOrder : l10n.counterpartOpenSalesOrder),
          ),
        ),
      ],
    ];
  }

  /// Where the order made from the proposal stands; null while there is none.
  String? _orderAddress() {
    final documents = _read.documents;
    if (documents[CounterpartKind.purchaseOrder] case final id?) return Routes.purchaseOrder(id);
    if (documents[CounterpartKind.salesOrder] case final id?) return Routes.moneyOrder(id);
    return null;
  }
}

/// The one field of the reason's form.
const _reason = 'reason';

/// The longest reason the server keeps.
const _reasonLength = 500;
