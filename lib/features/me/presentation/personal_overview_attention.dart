// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2554 C2 — the Overview's Needs attention section: my own unpaid
// documents, undecided requests and unread conversations, each read on its
// own and each record once. A source that cannot be read is said with its
// own Try again beside what the others answered; "nothing waits" is said
// only when every source answered in full. The legacy home's line of what
// I owe lives here too, so that one file of Me reads my documents.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/kit/copy_value.dart';
import '../../../core/ui/me_kit/me_card.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_face.dart';
import '../../../core/ui/me_kit/me_item_keys.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_stagger.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../core/ui/private_value.dart';
import '../../../l10n/app_localizations.dart';
import '../../directory/domain/inbox_composition.dart';
import '../../directory/domain/inbox_sources.dart';
import '../../directory/domain/messenger.dart';
import '../../directory/presentation/messenger/conversation_face.dart';
import '../../directory/presentation/messenger/open_inbox_entry.dart';
import '../../directory/providers/messenger_providers.dart';
import '../../money/presentation/my_finances_route.dart';
import '../../money/providers/finance_overview_provider.dart';
import '../application/personal_overview.dart';
import '../domain/personal_workspace_refs.dart';
import '../providers/me_providers.dart';
import '../providers/me_snooze_provider.dart' show meSnoozeProvider;
import 'me_money_card.dart';
import 'me_needs_actions.dart';
import 'me_needs_businesses.dart';
import 'personal_overview_sections.dart';

/// How many items Needs attention lists before it offers the others:
/// a composition choice of this page, not a limit on what is read.
const int _attentionPreview = 5;

/// The read of my documents for the first-visit decision, and whether a business is [missing] from it although all is read.
({AsyncValue<Object?> read, bool missing}) financesAnswer(WidgetRef ref) {
  final read = ref.watch(financeOverviewProvider), documents = read.value;
  return (read: read, missing: documents != null && documents.notAnswered.isNotEmpty && !documents.stillReading);
}

/// What waits for me, or null while a source is not read yet: the first visit
/// decides "nothing here" from the same sources the section shows.
List<AttentionItem>? attentionItemsOf(
  WidgetRef ref,
  PersonalWorkspaceRefs? refs,
) {
  final documents = ref.watch(financeOverviewProvider).value;
  final inbox = ref.watch(messengerInboxProvider).value;
  // #3682 — a host still reading or that did not answer leaves the
  // documents unread: nothing is decided from part of them.
  if (documents == null || documents.notAnswered.isNotEmpty || inbox == null || refs == null) return null;
  return attentionItems(documents: _owedDocuments(ref), refs: refs, inbox: inbox);
}

/// What I owe, each invoice late on its own business's day (#3659); null before it is read. Me is production: the test
/// documents of a development space never count.
List<OwedDocument>? _owedDocuments(WidgetRef ref) {
  final nowOf = ref.watch(financeNowOfProvider);
  final read = ref.watch(financeOverviewProvider).value;
  return read == null
      ? null
      : [
          for (final d in read.production(ref.watch(financeDevelopmentWorkspaceIdsProvider)).payable)
            OwedDocument(
              id: d.id,
              workspaceId: d.networkId,
              workspaceName: d.workspaceName,
              number: d.number,
              remainingCents: d.remainingCents,
              currency: d.currency,
              dueOn: d.dueOn,
              overdue: d.overdueAt(nowOf(d.networkId)),
              dueToday: d.dueTodayAt(nowOf(d.networkId)),
            ),
        ];
}

/// #3682 — whether a connected host is still being read, and whether, once
/// none is, a source of my documents did not answer (a host that failed or
/// an unread list of hosts): either keeps "nothing needs you" unsaid.
(bool, bool) _hostsCoverage(WidgetRef ref) {
  final read = ref.watch(financeOverviewProvider).value;
  if (read == null) return (false, false);
  final reading = read.stillReading;
  return (reading, !reading && read.notAnswered.isNotEmpty);
}

/// My own unpaid documents, undecided requests and unread conversations,
/// each read on its own; each record once.
class NeedsAttentionSection extends ConsumerStatefulWidget {
  const NeedsAttentionSection({super.key});

  @override
  ConsumerState<NeedsAttentionSection> createState() => _NeedsAttentionSectionState();
}

class _NeedsAttentionSectionState extends ConsumerState<NeedsAttentionSection> {
  /// Whether the person asked for all of them.
  bool _all = false;

  // #4414 kept: each source's failure is named in _unread (SourceUnavailable)
  static bool _failed(AsyncValue<Object?> a) => a.hasError && !a.isLoading;

  /// The sources that did not answer, each with its own Try again, and those that answered in part.
  List<Widget> _unread({required bool partialDocuments, required bool partialInbox}) {
    final l10n = context.l10n;
    return [
      if (_failed(ref.watch(financeOverviewProvider)))
        SourceUnavailable(
          key: const ValueKey('me-overview-documents-unavailable'),
          text: l10n.meOverviewAttentionDocumentsUnavailable,
          onRetry: () => ref.invalidate(financeOverviewProvider),
        )
      else if (partialDocuments)
        MeNotice(
          key: const ValueKey('me-overview-documents-partial'),
          text: l10n.meOverviewAttentionDocumentsPartial,
        ),
      if (_failed(ref.watch(personalWorkspaceRefsProvider)))
        SourceUnavailable(
          key: const ValueKey('me-overview-applications-unavailable'),
          text: l10n.meOverviewAttentionApplicationsUnavailable,
          onRetry: () => ref.invalidate(personalWorkspaceRefsProvider),
        ),
      if (_failed(ref.watch(messengerInboxProvider)))
        SourceUnavailable(
          key: const ValueKey('me-overview-messages-unavailable'),
          text: l10n.meOverviewAttentionMessagesUnavailable,
          onRetry: () => ref.invalidate(messengerInboxProvider),
        )
      else if (partialInbox)
        MeNotice(
          key: const ValueKey('me-overview-messages-partial'),
          text: l10n.meOverviewAttentionMessagesPartial,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final documents = ref.watch(financeOverviewProvider);
    final refs = ref.watch(personalWorkspaceRefsProvider);
    final inbox = ref.watch(messengerInboxProvider);
    // A refresh keeps what was read before; a failure says so beside it.
    final all = attentionItems(
      documents: _owedDocuments(ref),
      refs: refsOfCurrentAccount(refs),
      inbox: inbox.value,
    );
    // #4921 -- what the person moved to tomorrow leaves Today until then; it still waits where it lives.
    final items = _notSnoozed(ref, all);
    final businesses = meNeedsBusinessesOf(context, ref);
    final shown = items.take(_all ? items.length : _attentionPreview), more = items.length - shown.length;
    final businessLines = businesses.lines(shown.length);
    final sources = [documents, refs, inbox, ?businesses.read];
    final (hostsReading, partialDocuments) = _hostsCoverage(ref);
    final reading =
        hostsReading || sources.any((a) => !a.hasValue && !_failed(a));
    final settled = sources.every((a) => a.hasValue && !_failed(a));
    final read = inbox.value;
    // #2556 — a source that failed or cannot be reached is said beside the
    // others, never counted as nothing waiting.
    final partialInbox = (read?.unavailable.isNotEmpty ?? false) ||
        (read is ComposedInbox &&
            read.sources.any((s) =>
                s.state == InboxSlotState.failed ||
                s.state == InboxSlotState.unavailable));
    return OverviewSection(
      sectionKey: 'me-overview-attention',
      title: l10n.meOverviewAttentionTitle,
      children: [
        ..._unread(partialDocuments: partialDocuments, partialInbox: partialInbox),
        // #4921 S9 -- the rows arrive one after the other the first time
        for (final (i, item) in shown.indexed)
          MeStagger(key: ValueKey('me-stagger-${item.key}'), index: i, child: _AttentionRow(item: item)),
        if (more > 0)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              key: const ValueKey('me-overview-attention-more'),
              onPressed: () => setState(() => _all = true),
              child: Text(l10n.meOverviewAttentionMore(more)),
            ),
          ),
        // the businesses in which something waits for me, after my own things and never cut from the list
        ...businessLines,
        if (reading)
          const SectionLoading(key: ValueKey('me-overview-attention-loading'))
        else if (settled && items.isEmpty && businessLines.isEmpty && !partialDocuments && !partialInbox)
          OverviewWords(
            child: MeAllClear(
              l10n.meOverviewAttentionNone,
              key: const ValueKey('me-overview-attention-none'),
            ),
          ),
      ],
    );
  }
}

/// One thing that waits: an entry in the colour of its business that leads to it, with what it asks of the person as its
/// button. The amount of a document is private: masked until revealed, a target of its own under the words.
class _AttentionRow extends ConsumerWidget {
  const _AttentionRow({required this.item});

  final AttentionItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, t = MeTokens.of(context);
    final (entry, onTap, verb) = switch (item.kind) {
      PersonalAttentionKind.document => _document(context, ref, item),
      PersonalAttentionKind.application => _application(context, item.application!),
      PersonalAttentionKind.conversation => _conversation(context, ref, item.conversation!),
    };
    void snooze() => MeSnoozeButton.snooze(context, ref, item.key);
    return KeyedSubtree(
      key: ValueKey('me-overview-${item.key}'),
      // E does what the entry asks, S reminds tomorrow, wherever the keyboard is in it
      child: MeItemKeys(
        acts: {MeItemAct.main: onTap, MeItemAct.snooze: snooze},
        child: MeEntry(
          key: ValueKey('me-overview-action-${item.key}'),
          title: entry.title,
          said: entry.said,
          hue: entry.business == null ? null : t.sourceHueOf(entry.business!),
          standing: item.kind == PersonalAttentionKind.application ? MeStanding.waiting : MeStanding.settled,
          face: entry.face,
          lines: entry.lines,
          button: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              MeSnoozeButton(itemKey: item.key),
              MeNeedsVerb(
                buttonKey: ValueKey('me-overview-verb-${item.key}'),
                label: verb(l10n),
                onPressed: onTap,
              ),
            ],
          ),
          onTap: onTap,
        ),
      ),
    );
  }

  static _Waiting _document(BuildContext context, WidgetRef ref, AttentionItem item) {
    final l10n = context.l10n, t = MeTokens.of(context), states = t.states, d = item.document!;
    final due = d.dueOn == null ? null : l10n.meOverviewAttentionDue(ref.watch(personalFormatProvider).date(d.dueOn!));
    final (state, color) = d.overdue
        ? (l10n.meOverviewAttentionOverdue, states.danger)
        : d.dueToday
        ? (l10n.invoicingStatusDueToday, states.warning)
        : (l10n.meOverviewAttentionToPay, states.warning);
    return (
      (
        title: l10n.invoicePageTitle(d.number),
        said: [l10n.meOverviewAttentionDocumentTitle(d.number, d.workspaceName), state, ?due].join('. '),
        business: d.workspaceId,
        face: MeFace.sign(Icons.receipt_long_outlined, hue: t.sourceHueOf(d.workspaceId)),
        lines: [
          Text(d.workspaceName),
          Wrap(
            spacing: MeSpace.s2,
            children: [
              Text(state, style: TextStyle(color: color).meSelected),
              if (due != null) Text(due),
            ],
          ),
          _Amount(item: item, document: d),
        ],
      ),
      () => context.push(myFinancesRoute(workspaceId: d.workspaceId)),
      (l10n) => l10n.meNeedsVerbPay,
    );
  }

  static _Waiting _application(BuildContext context, PersonalWorkspaceRef ref) {
    final l10n = context.l10n, name = ref.label ?? l10n.meRefUnnamed, words = l10n.meOverviewAttentionApplication(name);
    return (
      (
        title: name,
        said: null,
        business: ref.networkId,
        face: MeFace.sign(Icons.hourglass_top_outlined, hue: MeTokens.of(context).sourceHueOf(ref.networkId)),
        lines: [Text(words)],
      ),
      () => context.push(Routes.applications),
      (l10n) => l10n.meNeedsVerbView,
    );
  }

  static _Waiting _conversation(BuildContext context, WidgetRef ref, InboxEntry entry) {
    final title = entry.title.isNotEmpty ? entry.title : entry.workspaceName;
    return (
      (
        title: title,
        said: null,
        business: entry.workspaceId,
        face: ConversationFace(
          kind: entry.kind,
          title: title,
          business: entry.workspaceId,
          here: entry.source.isEmpty,
        ),
        lines: [Text(context.l10n.meOverviewAttentionConversation(entry.unread))],
      ),
      () => unawaited(openInboxEntry(context, ref, entry)),
      (l10n) => l10n.meNeedsVerbReply,
    );
  }
}

/// What an entry of "Needs you" shows, what it opens, and the word on its button.
typedef _Waiting = (
  ({String title, String? said, String? business, Widget face, List<Widget> lines}),
  VoidCallback,
  String Function(AppLocalizations l10n),
);

/// [all] without what the person moved to tomorrow.
List<AttentionItem> _notSnoozed(WidgetRef ref, List<AttentionItem> all) {
  final snoozed = ref.watch(meSnoozeProvider).value;
  return snoozed == null ? all : [for (final i in all) if (!snoozed.containsKey(i.key)) i];
}

/// #4921 S2b -- Money on Me › Today, read from the same documents as Needs you: Me is production, so a development
/// space's test documents never count.
class MeMoneyCard extends ConsumerWidget {
  const MeMoneyCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final read = ref.watch(financeOverviewProvider);
    final data = read.value?.production(ref.watch(financeDevelopmentWorkspaceIdsProvider));
    return MeMoneyView(
      read: data == null
          ? null
          : (
              pay: data.owedByCurrency,
              receive: data.inMyFavourByCurrency,
              missing: data.notAnswered,
              stillReading: data.stillReading,
            ),
      // #4414 kept: the card says the read failed with its own Try again (SourceUnavailable), as every Today section
      failed: read.hasError && !read.isLoading,
      onRetry: () => ref.invalidate(financeOverviewProvider),
      onOpen: () => context.push(myFinancesRoute()),
    );
  }
}

/// A document's amount in its own currency, masked until revealed.
class _Amount extends ConsumerWidget implements MeEntryControl {
  const _Amount({required this.item, required this.document});

  final AttentionItem item;
  final OwedDocument document;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final d = document;
    final shown = ref
        .watch(personalFormatProvider)
        .moneyNamed(d.currency)
        .formatMinor(d.remainingCents);
    return PrivateValue(
      inLine: true,
      revealKey: ValueKey('me-overview-amount-${item.key}'),
      maskedText: l10n.financesAmountMasked(d.currency),
      hiddenLabel: l10n.financesAmountHidden,
      showLabel: l10n.financesShowAmount,
      hideLabel: l10n.financesHideAmount,
      // #3611 — the copy button is built inside the revealed subtree.
      child: CopyValue(value: shown, child: Text(shown)),
    );
  }
}

/// The legacy home's (shell off) line of what I owe, across every space,
/// and a way into Me › Finances; kept beside the Overview's Needs
/// attention so that one file reads my documents. Nothing at
/// all while there is nothing to pay (or the read fails): the home is not a
/// dashboard of empty states.
class FinanceGlance extends ConsumerWidget {
  const FinanceGlance({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // Me is production: a development space's test invoices never count.
    final data = ref
        .watch(financeOverviewProvider)
        .value
        ?.production(ref.watch(financeDevelopmentWorkspaceIdsProvider));
    // A credit a business holds for me is nothing to pay: the line shows
    // only while an invoice is owed (#3599).
    final owed = data?.owedByCurrency ?? const <String, int>{};
    if (data == null || owed.isEmpty) {
      return const SizedBox.shrink();
    }
    final nowOf = ref.watch(financeNowOfProvider);
    final overdue = data.payable.where((i) => i.overdueAt(nowOf(i.networkId))).length;
    final scheme = Theme.of(context).colorScheme;
    final tone = overdue > 0 ? scheme.error : scheme.primary;
    final strong = Theme.of(context).textTheme.titleSmall?.strong;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Material(
        key: const ValueKey('me-home-finance-glance'),
        color: tone.withValues(alpha: .10),
        borderRadius: AppRadius.xlAll,
        child: Semantics(
          // #3281/#3286: a named button into Me > Finances; each amount
          // stays its own node (and its own reveal) inside it.
          container: true,
          button: true,
          label: l10n.meFinanceGlanceSemantics,
          child: InkWell(
          key: const ValueKey('me-home-tab-finance-glance-owed'),
          borderRadius: AppRadius.xlAll,
          onTap: () => context.push(myFinancesRoute()),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            child: Row(
              children: [
                Icon(Icons.account_balance_wallet_outlined, color: tone),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // #2552: each amount is private, masked until
                      // revealed, as on the Overview and Finances.
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: AppSpacing.xs,
                        children: [
                          Text(l10n.meFinanceGlanceOwed, style: strong),
                          for (final e in owed.entries)
                            PrivateValue(
                              revealKey: ValueKey(
                                'me-home-finance-glance-amount-${e.key}',
                              ),
                              maskedText: l10n.financesAmountMasked(e.key),
                              hiddenLabel: l10n.financesAmountHidden,
                              showLabel: l10n.financesShowAmount,
                              hideLabel: l10n.financesHideAmount,
                              child: Text(
                                personalFormatOf(context)
                                    .moneyNamed(e.key)
                                    .formatMinor(e.value),
                                style: strong,
                              ),
                            ),
                        ],
                      ),
                      if (overdue > 0)
                        Text(
                          l10n.financesOverdueCount(overdue),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: scheme.error),
                        ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }
}
