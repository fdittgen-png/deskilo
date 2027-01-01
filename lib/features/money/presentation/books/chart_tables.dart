// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two tables of a chart of accounts: the accounts, with the offer of the
// suggested ones, and the kinds of entry with the account each books to.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/book_chart.dart';
import '../../domain/cash_reason.dart';
import 'book_account_task.dart';
import 'book_cash_reasons.dart';
import 'book_chart_words.dart';
import 'book_mapping_task.dart';
import 'suggested_chart_task.dart';

/// The accounts of the site as a table; an empty chart offers the suggested one.
class ChartAccounts extends ConsumerWidget {
  const ChartAccounts({
    super.key,
    required this.start,
    required this.workspaceId,
    required this.siteId,
    required this.accounts,
    required this.mappings,
    required this.today,
    required this.suggested,
    required this.missing,
  });

  final String workspaceId;
  final String siteId;
  final List<BookAccount> accounts;
  final List<BookMapping> mappings;
  final DateTime today;

  /// The day the suggested accounts apply from.
  final DateTime start;
  final List<SuggestedAccount> suggested;
  final List<SuggestedAccount> missing;

  void _suggest(BuildContext context) =>
      unawaited(SuggestedChartTask(missing: missing, accounts: accounts, mappings: mappings, start: start).open(context));

  void _open(BuildContext context, BookAccount a) => unawaited(
    BookAccountTask(workspaceId: workspaceId, issuerSiteId: siteId, mappings: mappings, account: a).open(context),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    if (accounts.isEmpty) {
      return ListView(
        children: [
          Text(l10n.bookChartEmpty, key: const ValueKey('book-chart-empty')),
          const FormGap(),
          if (suggested.isEmpty)
            Text(l10n.bookChartSuggestedNone)
          else
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton(
                key: const ValueKey('book-chart-suggest'),
                onPressed: () => _suggest(context),
                child: Text(l10n.bookChartSuggest),
              ),
            ),
        ],
      );
    }
    final startedSuggested = accounts.any((a) => a.origin == AccountOrigin.suggested);
    final reasons = bookCashReasons(ref, mappings);
    String usedBy(BookAccount a) =>
        bookMappingsUsing(a, mappings, today).map((m) => bookKindLabel(l10n, m.role, m.qualifier, reasons: reasons)).join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (startedSuggested && missing.isNotEmpty) ...[
          InlineBanner(
            key: const ValueKey('book-chart-finish'),
            icon: Icons.playlist_add_outlined,
            severity: InlineBannerSeverity.info,
            text: l10n.bookChartSuggestedFinish({for (final s in missing) s.account.code}.length),
            actionLabel: l10n.bookChartSuggest,
            actionKey: const ValueKey('book-chart-suggest'),
            onAction: () => _suggest(context),
          ),
          const FormGap(),
        ],
        Expanded(
          child: RecordsTable<BookAccount>(
            tableId: 'book-accounts',
            rows: accounts,
            keyOf: (a) => a.id,
            searchText: (a) => '${a.code} ${a.name}',
            onOpen: (a) => _open(context, a),
            empty: Text(l10n.bookChartEmpty),
            initialQuery: const RecordsQuery(sortColumn: 'code'),
            cardBuilder: (context, a) => ListTile(
              key: ValueKey('book-account-${a.code}'),
              contentPadding: EdgeInsets.zero,
              title: Text('${a.code} · ${a.name}'),
              subtitle: Text([bookAccountTypeLabel(l10n, a.type), usedBy(a)].where((t) => t.isNotEmpty).join(' · ')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _open(context, a),
            ),
            columns: [
              RecordColumn(
                id: 'code',
                label: l10n.bookAccountCode,
                kind: RecordColumnKind.documentNumber,
                flex: 2,
                hideable: false,
                sortKey: (a) => a.code,
                sortsAsWritten: true,
                cell: (_, a) => Text(a.code, key: ValueKey('book-account-${a.code}')),
              ),
              RecordColumn(
                id: 'name',
                label: l10n.bookAccountName,
                flex: 4,
                hideable: false,
                sortKey: (a) => a.name,
                cell: (_, a) => Text(a.name, overflow: TextOverflow.ellipsis),
              ),
              RecordColumn(
                id: 'type',
                label: l10n.bookAccountType,
                flex: 2,
                sortKey: (a) => a.type.index,
                cell: (_, a) => Text(bookAccountTypeLabel(l10n, a.type), overflow: TextOverflow.ellipsis),
              ),
              RecordColumn(
                id: 'posting',
                label: l10n.bookAccountPosting,
                flex: 2,
                shownFrom: WindowClass.expanded,
                cell: (_, a) => a.isPosting ? const Icon(Icons.check, size: 18) : const SizedBox.shrink(),
              ),
              RecordColumn(
                id: 'used',
                label: l10n.bookAccountColumnUsedBy,
                flex: 4,
                cell: (_, a) => Text(usedBy(a), key: ValueKey('book-account-used-${a.code}'), overflow: TextOverflow.ellipsis),
              ),
              RecordColumn(
                id: 'origin',
                label: l10n.bookAccountColumnOrigin,
                flex: 2,
                shownFrom: WindowClass.large,
                cell: (_, a) => Text(
                  a.origin == AccountOrigin.suggested ? l10n.bookAccountOriginSuggested : l10n.bookAccountOriginManual,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The entry kinds of the site as a table: each kind, the rate groups under it, the required ones marked.
class ChartEntries extends ConsumerWidget {
  const ChartEntries({
    super.key,
    required this.siteId,
    required this.accounts,
    required this.mappings,
    required this.today,
    required this.start,
    required this.suggested,
    this.without = const [],
  });

  final String siteId;
  final List<BookAccount> accounts;
  final List<BookMapping> mappings;
  final DateTime today;

  /// The first day of the books.
  final DateTime start;
  final List<SuggestedAccount> suggested;

  /// The kinds the year holds entries of without an account, as they are written: they stand first and are marked.
  final List<String> without;

  /// What the books write beside a kind on lines of their own, so each can have an account: the ways own money goes, and
  /// the charges of the bank, which are booked with all other costs until they have one.
  static const _own = {
    BookRole.ownMoney: ['in', 'out'],
    BookRole.fees: ['bank'],
  };

  /// Every role, each followed by the rate groups the site maps or the suggested chart proposes.
  List<BookKind> _kinds() => [
    for (final role in BookRole.values) ...[
      // a cash reason has its account as one reason, never as all of them
      if (role != BookRole.cashReason) (role: role, qualifier: null),
      for (final q in {
        ...?_own[role],
        for (final m in mappings)
          if (m.issuerSiteId == siteId && m.role == role && m.qualifier != null) m.qualifier!,
        for (final s in suggested)
          if (s.role == role && s.qualifier != null) s.qualifier!,
      })
        (role: role, qualifier: q),
    ],
  ];

  static String _wire(BookKind k) => k.qualifier == null ? k.role.wire : '${k.role.wire}:${k.qualifier}';

  bool _isWithout(BookKind k) => without.contains(_wire(k));

  BookMapping? _current(BookKind k) => bookMappingInForce(mappings, siteId, k, today);

  /// Whether this version reads the account [k] books to (#3884): one it cannot is not offered for a change.
  bool _readable(BookKind k) => switch (_current(k)) {
    null => true,
    final m => accounts.any((a) => a.id == m.accountId),
  };

  String _accountOf(AppLocalizations l10n, BookKind k) => switch (_current(k)) {
    null => l10n.bookMappingNone,
    final m =>
      accounts.where((a) => a.id == m.accountId).map((a) => '${a.code} · ${a.name}').firstOrNull ??
          l10n.bookRoleMappedUnreadable,
  };

  void _change(BuildContext context, BookKind k) {
    if (!_readable(k)) return;
    unawaited(BookMappingTask(issuerSiteId: siteId, kind: k, accounts: accounts, mappings: mappings, today: today, start: start).open(context));
  }

  /// The name of the kind [k], with the mark of one the books need.
  Widget _kindCell(AppLocalizations l10n, BookKind k, List<CashReason> reasons) => Row(
    children: [
      Flexible(
        child: Padding(
          padding: k.qualifier == null ? EdgeInsetsDirectional.zero : const EdgeInsetsDirectional.only(start: AppSpacing.lg),
          child: Text(bookKindLabel(l10n, k.role, k.qualifier, reasons: reasons), overflow: TextOverflow.ellipsis),
        ),
      ),
      if (_isWithout(k)) ...[
        const SizedBox(width: AppSpacing.sm),
        StatusChip(label: l10n.booksStepOpen, tone: StatusTone.warn, key: ValueKey('book-role-open-${_wire(k)}')),
      ] else if (k.qualifier == null && bookRoleRequired(k.role)) ...[
        const SizedBox(width: AppSpacing.sm),
        StatusChip(label: l10n.bookMappingRequired, tone: StatusTone.info, key: ValueKey('book-role-required-${k.role.wire}')),
      ],
    ],
  );

  Widget _changeCell(BuildContext context, WidgetRef ref, BookKind k) => _readable(k)
      ? TextButton(
          key: ValueKey('book-role-${_wire(k)}'),
          onPressed: () => _change(context, k),
          child: Text(context.l10n.bookMappingChange),
        )
      : const SizedBox.shrink();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final reasons = bookCashReasons(ref, mappings);
    final kinds = _kinds();
    return RecordsTable<BookKind>(
      tableId: 'book-entry-kinds',
      rows: [...kinds.where(_isWithout), ...kinds.where((k) => !_isWithout(k))],
      keyOf: _wire,
      searchText: (k) => bookKindLabel(l10n, k.role, k.qualifier, reasons: reasons),
      onOpen: (k) => _change(context, k),
      empty: const SizedBox.shrink(),
      cardBuilder: (context, k) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: _kindCell(l10n, k, reasons),
        subtitle: Text(_accountOf(l10n, k)),
        trailing: _changeCell(context, ref, k),
      ),
      columns: [
        RecordColumn(id: 'kind', label: l10n.bookMappingsTitle, flex: 4, hideable: false, cell: (_, k) => _kindCell(l10n, k, reasons)),
        RecordColumn(
          id: 'account',
          label: l10n.bookMappingColumnAccount,
          rank: 0,
          flex: 4,
          cell: (_, k) => Text(_accountOf(l10n, k), key: ValueKey('book-role-account-${_wire(k)}'), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'since',
          label: l10n.bookMappingColumnSince,
          kind: RecordColumnKind.date,
          rank: 1,
          flex: 2,
          cell: (_, k) => Text(switch (_current(k)) {
            final m? => format.shortDate(m.effectiveFrom),
            null => '',
          }),
        ),
        RecordColumn(id: 'change', label: '', flex: 2, hideable: false, cell: (context, k) => _changeCell(context, ref, k)),
      ],
    );
  }
}
