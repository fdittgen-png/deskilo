// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Choosing the record that is the same person or company as the one whose page is open: every member, former member and
// customer, found by name, company, number or city. The record itself and joined ones are left out.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/state/keeps_shown_people.dart';
import '../../core/state/settled_value.dart';
import '../../core/text/search_match.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/form_kit.dart';
import '../../core/ui/kit/search_field.dart';
import '../../core/ui/loading_view.dart';
import '../../features/money/domain/billing_customer.dart';
import '../../features/money/presentation/customer_name_text.dart';
import '../../features/money/providers/billing_customer_providers.dart';
import '../../features/workspace/domain/member.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'record_join_words.dart';
import 'record_joining_providers.dart';

/// How many records are listed at once; the others are counted under the list and found by typing.
const _listed = 30;

/// One record that can be chosen, with what it is and what tells it from another of the same name.
typedef _Choice = ({String id, String name, String about, List<String> words});

/// The list of records that can be joined with [id], called [name], with its search.
class RecordJoinChoices extends ConsumerStatefulWidget {
  const RecordJoinChoices({required this.workspaceId, required this.id, required this.name, required this.onChosen, super.key});

  final String workspaceId;
  final String id;
  final String name;

  /// Told the id of the record that was chosen.
  final ValueChanged<String> onChosen;

  @override
  ConsumerState<RecordJoinChoices> createState() => _RecordJoinChoicesState();
}

class _RecordJoinChoicesState extends ConsumerState<RecordJoinChoices> {
  String _query = '';

  /// Every record that can be chosen, by its id: the members, then the customers who are no member.
  List<_Choice> _choices(List<Member> members, List<BillingParty> parties, Map<String, String> names, Set<String> joined) {
    final l10n = context.l10n;
    final byId = {for (final p in parties) p.subjectId: p};
    final numbers = {for (final m in members.onlyCustomers) m.id: m.memberNumber};
    _Choice choice(String id, String name, String what, String? number, BillingParty? party) {
      final words = [name, ?number, if (party != null) ...[party.draft.company, party.draft.city, party.draft.email]];
      return (id: id, name: name, about: [what, recordTag(l10n, '', number), party?.draft.city ?? ''].where((t) => t.isNotEmpty).join(' · '), words: words);
    }

    bool free(String id) => id != widget.id && !joined.contains(id);
    return [
      for (final m in members)
        if (free(m.id) && !m.isKiosk)
          choice(
            m.id,
            customerNameText(l10n, names[m.id] ?? byId[m.id]?.displayName ?? ''),
            m.status == MemberStatus.exited ? l10n.recordJoinFormerMember : l10n.personRoleMember,
            m.memberNumber,
            byId[m.id],
          ),
      for (final p in parties)
        if (free(p.subjectId) && !members.any((m) => m.id == p.subjectId))
          choice(p.subjectId, billingPartyNameText(l10n, p), l10n.personRoleCustomer, numbers[p.subjectId], p),
    ];
  }

  /// The choices the search finds. Before anything is typed, those who share a word of the name come first.
  List<_Choice> _found(List<_Choice> all) {
    if (_query.trim().isNotEmpty) return [for (final c in all) if (searchMatches(_query, c.words)) c];
    final own = widget.name.split(RegExp(r'\s+')).where((w) => w.length > 1).toList();
    bool alike(_Choice c) => own.any((word) => searchMatches(word, [c.name]));
    return [...all.where(alike), ...all.where((c) => !alike(c))];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final open = openRecordJoiningsProvider(widget.workspaceId);
    final customers = billingCustomersWithOneTimeProvider(widget.workspaceId);
    final named = ref.watch(memberNamesProvider).shownRead(keep: ref.watch(keepsShownPeopleProvider));
    final reads = [ref.watch(workspaceMembersProvider), ref.watch(customers), named, ref.watch(open)];
    // all four are needed: a list without the joinings would offer a joined record
    // #4414 kept: the shared banner says it, once for all four
    if (reads.where((r) => r.hasError && !r.isLoading).firstOrNull case final failed?) {
      return ReadFailureBanner(
        error: failed.error!,
        retryKey: const ValueKey('record-join-choices-retry'),
        onRetry: () => ref
          ..invalidate(workspaceMembersProvider)
          ..invalidate(customers)
          ..invalidate(memberNamesProvider)
          ..invalidate(open),
      );
    }
    final members = ref.watch(workspaceMembersProvider).settled;
    final parties = ref.watch(customers).settled;
    final names = named.settled;
    final joinings = ref.watch(open).settled;
    if (members == null || parties == null || names == null || joinings == null) return const LoadingView();
    final found = _found(_choices(members, parties, names, {for (final j in joinings) j.goes}));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSearchField(
          fieldKey: const ValueKey('record-join-search'),
          label: l10n.recordJoinSearch,
          onChanged: (text) => setState(() => _query = text),
        ),
        const FormGap.small(),
        if (found.isEmpty) Text(l10n.recordJoinNoMatch),
        for (final choice in found.take(_listed))
          ListTile(
            key: ValueKey('record-join-choice-${choice.id}'),
            contentPadding: EdgeInsets.zero,
            title: Text(choice.name),
            subtitle: Text(choice.about),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => widget.onChosen(choice.id),
          ),
        if (found.length > _listed) Text(l10n.recordJoinMore(found.length - _listed)),
      ],
    );
  }
}
