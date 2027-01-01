// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The employees of the business, for whoever reads the pay: a table at the desk and a list on the phone, a total for each
// currency, and each person's employment beside it or on a page of its own. Whoever changes the pay adds a person here.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/help/help_anchors.dart';
import '../../core/help/help_dot.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/list_detail_route.dart';
import '../../core/navigation/routes.dart';
import '../../core/privacy/recording_providers.dart';
import '../../core/state/keeps_shown_people.dart';
import '../../core/state/settled_value.dart';
import '../../core/storage/pane_width_store.dart';
import '../../core/text/collation.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/trace/guarded.dart';
import '../../core/ui/kit/bar_title.dart';
import '../../core/ui/kit/choice_menu.dart';
import '../../core/ui/kit/list_detail_scaffold.dart';
import '../../core/ui/kit/page_bar.dart';
import '../../core/ui/kit/record_pane_bar.dart';
import '../../core/ui/kit/records_table.dart';
import '../../features/members/domain/employment.dart';
import '../../features/members/domain/employment_overview.dart';
import '../../features/members/presentation/employment_words.dart';
import '../../features/members/presentation/widgets/employment_section.dart';
import '../../features/members/presentation/widgets/shown_member_name.dart';
import '../../features/members/providers/employment_providers.dart';
import '../../features/workspace/domain/member.dart';
import '../../features/workspace/providers/workspace_providers.dart';

/// The page of the employees.
class EmployeesScreen extends ConsumerWidget {
  const EmployeesScreen({super.key});

  /// Lets the reader choose a member and opens their employment, also of somebody who has none yet.
  Future<void> _add(BuildContext context, WidgetRef ref) async {
    var people = const <(String, String)>[];
    final unnamed = context.l10n.memberRoleMember;
    final read = await runGuarded(
      context,
      domain: 'members',
      message: 'read the members to employ failed',
      errorText: context.l10n.readStateFailed,
      action: () async {
        final names = await ref.read(memberNamesProvider.future);
        final members = await ref.read(workspaceMembersProvider.future);
        people = [
          for (final m in members)
            if (!m.isKiosk && m.status == MemberStatus.active) (m.id, names[m.id] ?? unnamed),
        ]..sort((a, b) => compareNames(a.$2, b.$2));
      },
    );
    if (!read || !context.mounted) return;
    final chosen = await showChoiceMenu<String>(context, [
      for (final (id, name) in people) MenuChoice<String>(key: ValueKey('employees-add-$id'), label: name, value: id),
    ]);
    if (chosen != null && context.mounted) openRecord(context, Routes.membersEmployees, chosen);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.featureEmployeesTitle,
        actions: [
          if (ref.watch(changesEmploymentProvider))
            IconButton(
              key: const ValueKey('employees-add'),
              icon: const Icon(Icons.person_add_alt_outlined),
              tooltip: l10n.employeesAdd,
              onPressed: () => unawaited(_add(context, ref)),
            ),
          HelpDot(l10n.featureEmployeesTitle, anchor: HelpAnchor.employment),
        ],
      ),
      body: workspace == null
          ? const SizedBox.shrink()
          : OpenRecord(
              listPath: Routes.membersEmployees,
              builder: (context, id) => ListDetailScaffold(
                id: 'employees',
                paneStore: ref.watch(paneWidthStoreProvider),
                list: _Employees(workspaceId: workspace.id),
                selected: recordBesideList(context) ? id : null,
                onClose: () => closeRecord(context, Routes.membersEmployees),
                onMove: (id) => moveToRecord(context, Routes.membersEmployees, id),
                detail: (context, id) => EmployeeRecord(
                  key: ValueKey('employee-panel-$id'),
                  memberId: id,
                  onClose: () => closeRecord(context, Routes.membersEmployees),
                ),
              ),
            ),
    );
  }
}

/// One line of the table: the employment and the name it is shown under.
typedef _Row = ({Employment employment, String name});

/// Everybody who has terms or an account, with the totals under them.
class _Employees extends ConsumerWidget {
  const _Employees({required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final keep = ref.watch(keepsShownPeopleProvider);
    final read = ref.watch(employeesProvider(workspaceId)).shownRead(keep: keep);
    final names = ref.watch(memberNamesProvider).shownRead(keep: keep);
    final words = EmploymentWords(context, filmed: ref.watch(recordingPrivacyProvider));
    final rows = [
      for (final e in read.value ?? const <Employment>[]) // empty-ok: the table says loading or failed until it is read
        (employment: e, name: shownMemberName(context, names, e.memberId) ?? ''),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: RecordsTable<_Row>(
            tableId: 'employees',
            rows: rows,
            state: switch (read) {
              AsyncData() => RecordsState.ready,
              AsyncError() => RecordsState.failed,
              _ => RecordsState.loading,
            },
            error: read.error,
            onRetry: () => ref.invalidate(employeesProvider(workspaceId)),
            keyOf: (r) => r.employment.memberId,
            searchText: (r) => r.name,
            nameOf: (r) => r.name,
            onOpen: (r) => openRecord(context, Routes.membersEmployees, r.employment.memberId),
            empty: Center(child: Text(l10n.employeesNone, key: const ValueKey('employees-none'))),
            initialQuery: const RecordsQuery(sortColumn: 'person'),
            columns: _columns(context, words),
            cardBuilder: (context, r) => _card(context, words, r),
          ),
        ),
        if (read is AsyncData && rows.isNotEmpty) _Totals(rows: rows, words: words),
      ],
    );
  }

  /// The terms a line speaks of: those of today, else the ones to come, else the last ones.
  static EmploymentTerm? _term(Employment e) =>
      e.inForce ??
      e.terms?.where((t) => t.standing == EmploymentStanding.coming).firstOrNull ??
      e.terms?.lastOrNull;

  /// Since when somebody is employed, or that they are not today.
  static String _since(BuildContext context, EmploymentWords words, Employment e) => switch (_term(e)) {
    null => context.l10n.employmentNotToday,
    final term => words.period(term),
  };

  /// The amount of a line, or that it is not given.
  static String _amount(EmploymentWords words, Employment e) => switch (_term(e)) {
    null => '',
    final term => words.amount(term.pay),
  };

  static List<RecordColumn<_Row>> _columns(BuildContext context, EmploymentWords words) {
    final l10n = context.l10n;
    return [
      RecordColumn(
        id: 'person',
        label: l10n.refFacetPerson,
        flex: 3,
        hideable: false,
        sortKey: (r) => r.name,
        cell: (_, r) => Text(r.name),
      ),
      RecordColumn(id: 'since', label: l10n.employeesColSince, kind: RecordColumnKind.date, rank: 1, flex: 3, cell: (context, r) => Text(_since(context, words, r.employment))),
      RecordColumn(id: 'amount', label: l10n.employmentAmount, kind: RecordColumnKind.number, rank: 0, flex: 3, cell: (_, r) => Text(_amount(words, r.employment))),
      RecordColumn(id: 'basis', label: l10n.employmentBasis, rank: 3, flex: 2, cell: (_, r) => Text(_term(r.employment)?.pay.basis ?? '')),
      RecordColumn(id: 'due', label: l10n.employeesColDue, kind: RecordColumnKind.number, rank: 2, cell: (_, r) => Text('${_term(r.employment)?.pay.dueDay ?? ''}')),
      RecordColumn(
        id: 'account',
        label: l10n.bankPreviewAccount,
        rank: 4,
        flex: 2,
        cell: (_, r) => Text(r.employment.accountGiven ? l10n.employeesGiven : l10n.employeesMissing),
      ),
      RecordColumn(id: 'next', label: l10n.employmentNext, rank: 5, flex: 4, cell: (_, r) => Text(words.next(r.employment.nextChange))),
    ];
  }

  /// The same line on a phone.
  static Widget _card(BuildContext context, EmploymentWords words, _Row r) {
    final l10n = context.l10n;
    final e = r.employment;
    final pay = _term(e)?.pay;
    return ListTile(
      title: Text(r.name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_since(context, words, e)),
          if (pay != null) Text(words.amount(pay)),
          if (pay != null && pay.basis.isNotEmpty) Text(l10n.employmentBasisIs(pay.basis)),
          if (pay?.dueDay case final day?) Text(l10n.employmentDueOn(day)),
          Text(e.accountGiven ? l10n.employmentAccountGiven : l10n.employmentAccountMissing),
          if (e.nextChange case final next?) Text(words.next(next)),
        ],
      ),
    );
  }
}

/// What the terms of today come to a month: a line for each currency, and who is not in it.
class _Totals extends StatelessWidget {
  const _Totals({required this.rows, required this.words});

  final List<_Row> rows;
  final EmploymentWords words;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final totals = EmploymentTotals.of(rows.map((r) => r.employment));
    final without = [
      for (final r in rows)
        if (totals.withoutAmount.contains(r.employment.memberId)) r.name,
    ];
    return Padding(
      key: const ValueKey('employees-totals'),
      padding: AppSpacing.mdAll,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final MapEntry(key: currency, value: minor) in totals.byCurrency.entries)
            Text(
              l10n.employeesTotal(words.sum(minor, currency)),
              key: ValueKey('employees-total-$currency'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          if (without.isNotEmpty)
            Text(l10n.employeesWithoutAmount(without.join(', ')), key: const ValueKey('employees-without-amount')),
        ],
      ),
    );
  }
}

/// The employment of one person at its address.
class EmployeeRecord extends ConsumerWidget {
  const EmployeeRecord({super.key, required this.memberId, this.onClose});

  final String memberId;

  /// Set when the record stands beside the table: its close button.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(memberNamesProvider).shownRead(keep: ref.watch(keepsShownPeopleProvider));
    final name = shownMemberName(context, names, memberId);
    final workspace = ref.watch(currentWorkspaceProvider).value;
    return Scaffold(
      key: const ValueKey('employee-record'),
      appBar: titledRecordPaneBar(
        context,
        title: name == null ? const BarTitle.loading() : BarTitle(name),
        onClose: onClose,
        closeKey: const ValueKey('employee-close'),
      ),
      body: workspace == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              padding: AppSpacing.lgAll,
              child: EmploymentSection(
                workspaceId: workspace.id,
                memberId: memberId,
                nameOf: (writer) => shownMemberName(context, names, writer),
              ),
            ),
    );
  }
}
