// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a page says under a request that waits: what it would change, for whom it waits, and what the reader can do with
// their own: take it back, or decide it where nobody else can. One widget for the alerts, the pinned decisions and the
// prices of a member, so the same request reads the same everywhere.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/l10n/decision_waits_labels.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart' show clockProvider;
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/event_payload_from_json.dart';
import '../../domain/request_waits_from_json.dart';
import '../../domain/workspace_event.dart';
import '../../providers/event_providers.dart';
import '../event_lines.dart';
import '../request_proposal_words.dart';
import 'own_request_dialogs.dart';

/// The waiting record of [event]; nothing for a request that is decided.
class WaitingRequest extends ConsumerStatefulWidget {
  const WaitingRequest({
    required this.event,
    required this.line,
    this.decidedHere = false,
    this.showSince = false,
    this.onDone,
    super.key,
  });

  final WorkspaceEvent event;

  /// The request in one sentence, for the notice that says what became of it.
  final String line;

  /// The place already offers Accept and Decline on this request: it then says why the reader may decide their own, and
  /// neither names people nor offers the decision a second time.
  final bool decidedHere;

  /// Whether to say since when it waits; not where the row says the moment already.
  final bool showSince;

  /// Called once the request was taken back or decided here.
  final VoidCallback? onDone;

  @override
  ConsumerState<WaitingRequest> createState() => _WaitingRequestState();
}

class _WaitingRequestState extends ConsumerState<WaitingRequest> {
  /// Keeps the id of a withdrawal whose answer was lost, so trying again is the same step.
  final _intent = SameIntent();

  /// A step of this record is on its way: the buttons wait for it.
  bool _busy = false;

  WorkspaceEvent get _event => widget.event;

  /// Asks once, then takes the request back. Whatever the answer, the lists are read again: a refusal usually means that
  /// somebody decided it meanwhile.
  Future<void> _withdraw() async {
    final l10n = context.l10n;
    final yes = await showAppDialog<bool>(
      context: context,
      id: ('withdraw', _event.id),
      builder: (_) => const WithdrawRequestDialog(),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    final done = await runGuarded(
      context,
      domain: 'events',
      message: 'withdraw request failed',
      requestId: _intent.idFor(_event.id),
      errorText: l10n.requestWithdrawFailed,
      action: () => withdrawEvent(
        ref,
        workspaceId: _event.workspaceId,
        eventId: _event.id,
        requestId: _intent.idFor(_event.id),
      ),
    );
    if (!mounted) return;
    if (done) AppSnack.success(context, l10n.requestWithdrawn(widget.line));
    _finish(done: done);
  }

  /// Who would decide the request on the live side, when the owner may only because this is the test side; null where
  /// nobody else could anyway.
  String? _liveText(AppLocalizations l10n, RequestWaits? waits) {
    if (waits == null || !waits.testSide) return null;
    final who = decisionPeople(l10n, waits.waits, filming: ref.watch(recordingPrivacyProvider));
    return who.isEmpty ? null : l10n.testSideLiveDecides(who);
  }

  /// The owner decides the request nobody else can decide, or their own on the test side: a yes or a no, or neither.
  Future<void> _decide(String? proposal, String? live) async {
    final l10n = context.l10n;
    final answer = await showAppDialog<OwnAnswer>(
      context: context,
      id: ('decide-own', _event.id),
      builder: (_) => DecideOwnRequestDialog(line: widget.line, proposal: proposal, live: live),
    );
    if (answer == null || !mounted) return;
    final (:accept, :reason) = answer;
    setState(() => _busy = true);
    var now = true;
    final done = await runGuarded(
      context,
      domain: 'events',
      message: 'decide own request failed',
      errorText: l10n.requestDecideFailed,
      action: () async => now = await answerEvent(ref, _event.id, accept: accept, reason: reason),
    );
    if (!mounted) return;
    if (done && !now) {
      // done, though perhaps not by this person or not this way: what was asked for is not claimed
      AppSnack.info(context, l10n.refusalAlreadyDecided);
    } else if (done) {
      AppSnack.success(context, accept ? l10n.eventDecidedAccepted(widget.line) : l10n.eventDecidedDeclined(widget.line));
    }
    _finish(done: done);
  }

  /// The plan the person who asks to join would be on, with its price; null for any other request and while it is not known.
  String? _joinPlan(AppLocalizations l10n, MoneyFormat currency, AppFormat format) {
    if (_event.type != EventType.memberJoin) return null;
    final ask = (memberId: _event.subjectMemberId, again: _event.joinsAgain, kept: _event.payload['claimed'] == true);
    // what cannot be read is left out: the request can be decided without it, as before
    final plan = ref.watch(joinPlanProvider(ask)).settled;
    if (plan == null) return null;
    final share = format.ratePercent(plan.share);
    return switch (plan.monthMinor) {
      final fee? => l10n.joinRequestPlanMonth(share, currency.formatMinor(fee)),
      null => l10n.joinRequestPlanAgreed(share),
    };
  }

  /// Frees the buttons and reads the lists again.
  void _finish({required bool done}) {
    setState(() => _busy = false);
    invalidateDecisionData(ref);
    if (done) widget.onDone?.call();
  }

  /// The sentences about who decides: alone, for whom it waits, that this person is not active, and a rule that asks for
  /// more than there are.
  List<String> _who(AppLocalizations l10n, RequestWaits waits, {required bool ownAlone}) => [
    if (ownAlone)
      _liveText(l10n, waits) ?? l10n.requestDecideYourselfHint
    else if (!widget.decidedHere)
      decisionWaitingText(l10n, waits.waits, filming: ref.watch(recordingPrivacyProvider)),
    if (waits.away) l10n.requestPersonAway,
    if (waits.short)
      // enough people and still stuck: the yes the rule names (the owner's, the person's own) cannot be given
      if (waits.able < waits.required)
        l10n.setupApprovalsRuleShort(waits.required, waits.able)
      else
        l10n.requestRuleStuck,
  ];

  @override
  Widget build(BuildContext context) {
    if (!_event.isPending) return const SizedBox.shrink();
    final l10n = context.l10n;
    final format = ref.watch(appFormatProvider);
    final currency = appFormatOf(context).moneyIn(ref.watch(requestReaderProvider).currency);
    final overview = ref.watch(decisionOverviewProvider);
    final waits = overview.value?.requests[_event.id];
    final me = ref.watch(requestReaderProvider);
    final mine = me.memberId == _event.actorMemberId;
    final ownAlone = mine && me.isOwner && (waits?.alone ?? false);
    final proposal = requestProposalText(l10n, _event, currency, format) ?? _joinPlan(l10n, currency, format);
    final lines = [
      ?proposal,
      if (widget.showSince)
        l10n.requestSince(format.stamp(_event.createdAt, now: ref.read(clockProvider).now())),
      if (waits != null) ..._who(l10n, waits, ownAlone: ownAlone),
    ];
    final withdraws = waits?.canWithdraw ?? false;
    final decides = ownAlone && !widget.decidedHere;
    final live = _liveText(l10n, waits);
    return Column(
      key: ValueKey('waiting-request-${_event.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final line in lines) Text(line, style: Theme.of(context).textTheme.bodySmall),
        // the reader's own request without an answer to "who decides": said, never left out
        if (mine && waits == null && overview.hasError)
          ReadFailureBanner(error: overview.error!, onRetry: () => ref.invalidate(decisionOverviewProvider)),
        if (withdraws || decides)
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              if (decides)
                FilledButton.tonal(
                  key: ValueKey('request-decide-${_event.id}'),
                  onPressed: _busy ? null : () => _decide(proposal, live),
                  child: Text(live == null ? l10n.requestDecideYourself : l10n.testSideDecide),
                ),
              if (withdraws)
                TextButton(
                  key: ValueKey('request-withdraw-${_event.id}'),
                  onPressed: _busy ? null : _withdraw,
                  child: Text(l10n.requestWithdraw),
                ),
            ],
          ),
      ],
    );
  }
}

/// The waiting record of the price deal proposed for [memberId], on the member's prices and in the proposal sheet;
/// nothing while no request for one is in the feed the reader receives.
class WaitingPriceDeal extends ConsumerWidget {
  const WaitingPriceDeal({
    required this.memberId,
    required this.currency,
    this.proposed = true,
    this.onDone,
    super.key,
  });

  final String memberId;
  final MoneyFormat currency;

  /// Whether the member's prices, as read, have a deal that waits; without one there is no request to look for.
  final bool proposed;

  /// Called once the request was taken back or decided here.
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!proposed) return const SizedBox.shrink();
    // the page has said that prices wait: a feed that cannot be read adds nothing to it
    final event = ref
        .watch(eventsProvider)
        .settled
        ?.where((e) => e.isPending && e.type == EventType.priceNegotiation && e.subjectMemberId == memberId)
        .firstOrNull;
    if (event == null) return const SizedBox.shrink();
    final names = ref.watch(eventNamesProvider).settled ?? const {}; // empty-ok: a name not read is said as unknown
    return WaitingRequest(
      event: event,
      line: eventLine(context.l10n, event, names, const {}, currency, format: ref.watch(appFormatProvider)),
      showSince: true,
      onDone: onDone,
    );
  }
}
