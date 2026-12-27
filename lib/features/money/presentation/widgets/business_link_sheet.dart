// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question behind "Confirm" on a link another business asked: whether that business is also added to the suppliers or
// customers of this one. One decision confirms the link and the opposite direction. What came of it is said in the same
// task, and what was not made can be tried again with another choice.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/business_link.dart';
import '../../domain/party_link.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/supplier_providers.dart';
import '../screens/money_view_data.dart';
import '../was_member_text.dart';
import 'billing_party_link_texts.dart';

/// Sends the decision with what it asks of the opposite direction.
typedef DecideLink = Future<CommandOutcome<MirrorOutcome>> Function(MirrorChoice mirror);

/// A link that waits for a yes: [business] asks, and would become a [record] here. [match] is the record the server
/// found by the tax number.
typedef LinkQuestion = ({String linkId, String business, OppositeRecord record, LinkMatch? match});

/// Asks whether [question] is confirmed and what is added here with it; [decide] sends the answer.
Future<void> showBusinessLinkSheet(
  BuildContext context, {
  required String workspaceId,
  required LinkQuestion question,
  required DecideLink decide,
}) => showTask<void>(
  context,
  size: TaskSize.question,
  sessionKey: ('business-link', question.linkId),
  builder: (_) => _BusinessLinkSheet(workspaceId: workspaceId, question: question, decide: decide),
);

/// The choices of the question.
enum _Pick { match, fresh, other, none }

/// A supplier or customer of this business as the search shows it.
typedef _Record = ({String id, String name, bool linked, ({DateTime? until})? wasMember});

/// The body of the question: the sentence, one choice, and after the decision what came of it.
class _BusinessLinkSheet extends ConsumerStatefulWidget {
  const _BusinessLinkSheet({required this.workspaceId, required this.question, required this.decide});

  final String workspaceId;
  final LinkQuestion question;
  final DecideLink decide;

  @override
  ConsumerState<_BusinessLinkSheet> createState() => _BusinessLinkSheetState();
}

class _BusinessLinkSheetState extends ConsumerState<_BusinessLinkSheet> {
  final _search = TextEditingController();
  late _Pick _pick = widget.question.match == null ? _Pick.fresh : _Pick.match;

  /// The record found by name.
  _Record? _found;
  bool _busy = false;

  /// The answer to the last decision; null before the first.
  MirrorOutcome? _outcome;

  /// Why the last decision was not taken, or what is still to choose.
  String? _problem;

  LinkQuestion get _question => widget.question;
  bool get _supplier => _question.record == OppositeRecord.supplier;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// What the decision asks of the opposite direction; null while another record is wanted and none is chosen.
  MirrorChoice? _mirror({required bool mayAdd}) => !mayAdd
      ? const MirrorChoice.none()
      : switch (_pick) {
          _Pick.match => MirrorChoice.record(_question.match!.id),
          _Pick.fresh => const MirrorChoice.newRecord(),
          _Pick.other => _found == null ? null : MirrorChoice.record(_found!.id),
          _Pick.none => const MirrorChoice.none(),
        };

  /// Sends the decision and keeps what came of it on the page.
  Future<void> _confirm({required bool mayAdd}) async {
    final mirror = _mirror(mayAdd: mayAdd);
    if (mirror == null) {
      setState(() => _problem = context.l10n.linkedBusinessPick);
      return;
    }
    setState(() {
      _busy = true;
      _problem = null;
    });
    final outcome = await widget.decide(mirror);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (outcome case CommandDone(:final value)) {
        _outcome = value;
        // the link is confirmed: nothing chosen here is left to lose
        TaskSession.maybeOf(context)?.completed();
      } else {
        _problem = billingPartyLinkProblemText(context.l10n, outcome);
      }
    });
    _reload();
  }

  /// Reads again every list the decision may have changed.
  void _reload() {
    final id = widget.workspaceId;
    if (_supplier) {
      ref
        ..invalidate(askedBillingPartyLinksProvider(id))
        ..invalidate(suppliersProvider(id))
        ..invalidate(partyLinksProvider((id, PartyLinkKind.supplier)));
    } else {
      ref
        ..invalidate(askedPartyLinksProvider(id))
        ..invalidate(billingCustomersProvider(id))
        ..invalidate(billingPartyLinksProvider(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final mayAdd = _supplier ? MoneyViewData.mayManagePurchases(ref) : MoneyViewData.mayManageBillingCustomers(ref);
    final business = filmedName(ref, _question.linkId, _question.business);
    final outcome = _outcome;
    final open = outcome == null || outcome.state == MirrorState.notMade;
    return TaskChoice(
      key: const ValueKey('business-link-sheet'),
      title: l10n.linkedBusinessTitle,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (outcome == null)
            Text.rich(
              _bold(
                _supplier ? l10n.linkedBusinessAskSupplier(business) : l10n.linkedBusinessAskCustomer(business),
                business,
                theme.textTheme.titleMedium,
              ),
              key: const ValueKey('business-link-question'),
            )
          else
            Semantics(
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l10n.linkedBusinessConfirmed(business), key: const ValueKey('business-link-confirmed')),
                  const FormGap.small(),
                  Text(
                    mirrorOutcomeText(l10n, _question.record, business, outcome),
                    key: const ValueKey('business-link-outcome'),
                  ),
                ],
              ),
            ),
          if (open) ...[
            const FormGap(),
            if (mayAdd)
              _choices(context, business)
            else
              Text(
                _supplier ? l10n.linkedBusinessOnlySupplier : l10n.linkedBusinessOnlyCustomer,
                key: const ValueKey('business-link-only'),
              ),
          ],
          if (_problem case final problem?)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  problem,
                  key: const ValueKey('business-link-problem'),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('business-link-close'),
          onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
          child: Text(outcome == null ? l10n.commonCancel : MaterialLocalizations.of(context).closeButtonLabel),
        ),
        if (open)
          FilledButton(
            key: const ValueKey('business-link-confirm'),
            onPressed: _busy ? null : () => _confirm(mayAdd: mayAdd),
            child: Text(outcome == null ? l10n.businessLinkConfirm : l10n.linkedBusinessAgain),
          ),
      ],
    );
  }

  /// The choices, one of them always set; the search stands under the choice it belongs to.
  Widget _choices(BuildContext context, String business) {
    final l10n = context.l10n;
    final match = _question.match;
    return AppRadioRows<_Pick>(
      key: const ValueKey('business-link-choices'),
      selected: _pick,
      onSelected: _busy
          ? null
          : (pick) => setState(() {
              _pick = pick;
              _problem = null;
            }),
      rows: [
        if (match != null)
          AppRadioRow(
            value: _Pick.match,
            key: const ValueKey('business-link-match'),
            title: _matchNames(context, match),
            subtitle: Text(l10n.linkedBusinessMatchNote),
          ),
        AppRadioRow(
          value: _Pick.fresh,
          key: const ValueKey('business-link-new'),
          title: Text(_supplier ? l10n.projectsNewSupplier : l10n.documentCustomerNew),
        ),
        AppRadioRow(
          value: _Pick.other,
          key: const ValueKey('business-link-other'),
          title: Text(_supplier ? l10n.linkedBusinessOtherSupplier : l10n.linkedBusinessOtherCustomer),
          subtitle: _found == null ? null : Text(_found!.name, key: const ValueKey('business-link-found')),
          below: _pick == _Pick.other ? _finder(context) : null,
        ),
        AppRadioRow(
          value: _Pick.none,
          key: const ValueKey('business-link-none'),
          title: Text(l10n.linkedBusinessNone),
        ),
      ],
    );
  }

  /// The name this business has and the one the other gives itself, side by side where there is room.
  Widget _matchNames(BuildContext context, LinkMatch match) {
    final l10n = context.l10n;
    final mine = filmedName(ref, match.id, match.name);
    final theirs = filmedName(ref, _question.linkId, match.business);
    return Wrap(
      spacing: AppSpacing.lg,
      runSpacing: AppSpacing.xs,
      children: [
        Text(_supplier ? l10n.linkedBusinessMineSupplier(mine) : l10n.linkedBusinessMineCustomer(mine)),
        Text(l10n.linkedBusinessTheirName(theirs)),
      ],
    );
  }

  /// The records of this business, by name. One that is linked says so and cannot be taken; links that cannot be read
  /// leave that to the server's answer.
  AsyncValue<List<_Record>> _records() {
    final id = widget.workspaceId;
    final keep = ref.watch(keepsShownPeopleProvider);
    if (_supplier) {
      final links = ref.watch(partyLinksProvider((id, PartyLinkKind.supplier))).value;
      bool linked(String record) => links?.any((l) => l.isLive && l.subjectId == record) ?? false;
      return ref.watch(suppliersProvider(id)).shownRead(keep: keep).whenData((all) => [
        for (final s in all)
          if (s.status == SupplierStatus.active) (id: s.id, name: s.name, linked: linked(s.id), wasMember: null),
      ]);
    }
    final links = ref.watch(billingPartyLinksProvider(id)).value;
    bool linked(String record) => links?.any((l) => l.isLive && l.subjectId == record) ?? false;
    return ref.watch(billingCustomersProvider(id)).shownRead(keep: keep).whenData((all) => [
      for (final c in all)
        if (!c.archived && !c.oneTime)
          (id: c.subjectId, name: c.displayName, linked: linked(c.subjectId), wasMember: c.wasMember),
    ]);
  }

  /// The search by name and what it finds.
  Widget _finder(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            key: const ValueKey('business-link-search'),
            controller: _search,
            label: l10n.linkedBusinessSearch,
          ),
          const FormGap.small(),
          AsyncReadBody.part(
            value: _records(),
            retryKey: const ValueKey('business-link-records-retry'),
            onRetry: () => ref.invalidate(
              _supplier ? suppliersProvider(widget.workspaceId) : billingCustomersProvider(widget.workspaceId),
            ),
            data: (all) => ListenableBuilder(
              listenable: _search,
              builder: (context, _) => _hits(context, all),
            ),
          ),
        ],
      ),
    );
  }

  /// The records of [all] whose name holds what is typed; nothing before anything is.
  Widget _hits(BuildContext context, List<_Record> all) {
    final wanted = foldForSearch(_search.text.trim());
    if (wanted.isEmpty) return const SizedBox.shrink();
    final hits = [for (final r in all) if (foldForSearch(r.name).contains(wanted)) r];
    if (hits.isEmpty) return Text(context.l10n.linkedBusinessNoHit, key: const ValueKey('business-link-no-hit'));
    // a list of its own: a business with hundreds of records draws only the rows in sight
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: _hitsHeight),
      child: ListView.builder(
        shrinkWrap: true,
        itemCount: hits.length,
        itemBuilder: (context, i) => _hit(context, hits[i]),
      ),
    );
  }

  /// One record found: a tap chooses it, unless it is linked.
  Widget _hit(BuildContext context, _Record record) => ListTile(
    key: ValueKey('business-link-record-${record.id}'),
    title: Text(record.name),
    subtitle: switch ([?wasMemberText(context, record.wasMember), if (record.linked) context.l10n.linkedBusinessTaken]) {
      [] => null,
      final said => Text(said.join(' · ')),
    },
    enabled: !record.linked && !_busy,
    selected: _found?.id == record.id,
    trailing: _found?.id == record.id ? const Icon(Icons.check) : null,
    onTap: () => setState(() {
      _found = record;
      _problem = null;
    }),
  );
}

/// How much of the page the records found by name take before they scroll.
const double _hitsHeight = 240;

/// [sentence] with the name in it set in [strong].
TextSpan _bold(String sentence, String name, TextStyle? strong) {
  final at = name.isEmpty ? -1 : sentence.indexOf(name);
  if (at < 0) return TextSpan(text: sentence);
  return TextSpan(
    children: [
      TextSpan(text: sentence.substring(0, at)),
      TextSpan(text: name, style: strong),
      TextSpan(text: sentence.substring(at + name.length)),
    ],
  );
}
