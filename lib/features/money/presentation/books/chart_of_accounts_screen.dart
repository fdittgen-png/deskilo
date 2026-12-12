// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4645 -- the chart of accounts is a page of its own, one site at a time (a picker in the bar when the business has
// more than one): its accounts as a table, each opened as a task beside it at the desk; an empty chart offers the
// suggested one, read before it is taken; and the entry kinds as a table, the required ones marked, each with the
// account it books to, since when, and a dated change. Loading, a failed read with Try again, and a refusal are
// three pictures (AsyncReadBody).
import 'dart:async';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/app_tab_bar.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/page_back_button.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/page_title.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/book_chart.dart';
import '../../providers/book_profile_providers.dart';
import 'book_account_task.dart';
import 'book_chart_words.dart';
import 'book_mapping_task.dart';
import 'suggested_chart_task.dart';

/// The chart of accounts of one site, [siteId] or the business's first.
class ChartOfAccountsScreen extends ConsumerStatefulWidget {
  const ChartOfAccountsScreen({super.key, this.siteId});

  /// The query parameter that names the site.
  static const siteQuery = 'site';

  final String? siteId;

  @override
  ConsumerState<ChartOfAccountsScreen> createState() => _ChartOfAccountsScreenState();
}

class _ChartOfAccountsScreenState extends ConsumerState<ChartOfAccountsScreen> {
  String? _siteId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final sites = ref.watch(sitesProvider);
    final chart = ref.watch(bookChartProvider);
    final all = sites.value ?? const []; // empty-ok: no site read names no picker; the body says the failure
    // the site asked for; else one whose chart exists, the default site, the first
    final booked = {for (final a in chart.value?.accounts ?? const <BookAccount>[]) a.issuerSiteId}; // empty-ok: no chart read yet prefers none
    final site =
        all.where((s) => s.id == (_siteId ?? widget.siteId)).firstOrNull ??
        all.where((s) => booked.contains(s.id)).firstOrNull ??
        all.where((s) => s.isDefault).firstOrNull ??
        all.firstOrNull;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          leading: PageBackButton.fallback(context),
          title: PageTitle(l10n.bookChartPageTitle),
          actions: [
            if (all.length > 1 && site != null)
              DropdownButton<String>(
                key: const ValueKey('book-chart-site'),
                value: site.id,
                underline: const SizedBox.shrink(),
                items: [for (final s in all) DropdownMenuItem(value: s.id, child: Text(s.name))],
                onChanged: (id) => setState(() => _siteId = id),
              ),
            // the bar's action is always there; it waits for the chart and a site
            pageBarAction(
              key: const ValueKey('book-account-add'),
              label: l10n.bookAccountAdd,
              onPressed: workspace == null || site == null || !chart.hasValue
                  ? null
                  : () => BookAccountTask(
                      workspaceId: workspace.id,
                      issuerSiteId: site.id,
                      mappings: chart.requireValue.mappings,
                    ).open(context),
            ),
          ],
          bottom: AppTabBar.bottom(
            context,
            barKey: const ValueKey('book-chart-tabs'),
            tabs: [
              AppTab(l10n.bookChartTabAccounts, key: const ValueKey('book-chart-tab-accounts')),
              AppTab(l10n.bookChartTabEntries, key: const ValueKey('book-chart-tab-entries')),
            ],
          ),
        ),
        body: Padding(
          padding: AppSpacing.gutterAll,
          child: AsyncReadBody<({List<BookAccount> accounts, List<BookMapping> mappings})>(
            value: chart,
            onRetry: () => ref.invalidate(bookChartProvider),
            retryKey: const ValueKey('book-chart-retry'),
            data: (c) => workspace == null || site == null
                ? const SizedBox.shrink()
                : _Chart(
                    scope: (
                      workspaceId: workspace.id,
                      siteId: site.id,
                      country: site.countryCode.isEmpty ? workspace.countryCode : site.countryCode,
                      vatRegime: workspace.vatRegime,
                    ),
                    accounts: c.accounts,
                    mappings: c.mappings,
                  ),
          ),
        ),
      ),
    );
  }
}

class _Chart extends ConsumerWidget {
  const _Chart({required this.scope, required this.accounts, required this.mappings});

  /// The business and the site whose chart this is.
  final ({String workspaceId, String siteId, String country, String? vatRegime}) scope;
  final List<BookAccount> accounts;
  final List<BookMapping> mappings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final own = [
      for (final a in accounts)
        if (a.issuerSiteId == scope.siteId) a,
    ]..sort((a, b) => a.code.compareTo(b.code));
    final suggested = suggestedAccounts(
      workspaceId: scope.workspaceId,
      issuerSiteId: scope.siteId,
      countryCode: scope.country,
      regime: vatRegimeFromWire(scope.vatRegime),
    );
    final missing = missingSuggested(suggested, own, mappings);
    final today = ref.watch(businessDateOfProvider)(ref.watch(clockProvider).now());
    return TabBarView(
      children: [
        _Accounts(
          workspaceId: scope.workspaceId,
          siteId: scope.siteId,
          accounts: own,
          mappings: mappings,
          today: today,
          suggested: suggested,
          missing: missing,
        ),
        _Entries(siteId: scope.siteId, accounts: own, mappings: mappings, today: today, suggested: suggested),
      ],
    );
  }
}

/// The accounts of the site as a table; an empty chart offers the suggested one.
class _Accounts extends ConsumerWidget {
  const _Accounts({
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
  final List<SuggestedAccount> suggested;
  final List<SuggestedAccount> missing;

  void _suggest(BuildContext context) =>
      unawaited(SuggestedChartTask(missing: missing, accounts: accounts, mappings: mappings, today: today).open(context));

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
    String usedBy(BookAccount a) =>
        bookMappingsUsing(a, mappings, today).map((m) => bookKindLabel(l10n, m.role, m.qualifier)).join(', ');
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
                flex: 2,
                hideable: false,
                sortKey: (a) => a.code,
                cell: (_, a) => Text(a.code, key: ValueKey('book-account-${a.code}')),
              ),
              RecordColumn(
                id: 'name',
                label: l10n.bookAccountName,
                flex: 4,
                hideable: false,
                sortKey: (a) => a.name.toLowerCase(),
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
class _Entries extends ConsumerWidget {
  const _Entries({
    required this.siteId,
    required this.accounts,
    required this.mappings,
    required this.today,
    required this.suggested,
  });

  final String siteId;
  final List<BookAccount> accounts;
  final List<BookMapping> mappings;
  final DateTime today;
  final List<SuggestedAccount> suggested;

  /// Every role, each followed by the rate groups the site maps or the suggested chart proposes.
  List<BookKind> _kinds() => [
    for (final role in BookRole.values) ...[
      (role: role, qualifier: null),
      for (final q in {
        for (final m in mappings)
          if (m.issuerSiteId == siteId && m.role == role && m.qualifier != null) m.qualifier!,
        for (final s in suggested)
          if (s.role == role && s.qualifier != null) s.qualifier!,
      })
        (role: role, qualifier: q),
    ],
  ];

  static String _wire(BookKind k) => k.qualifier == null ? k.role.wire : '${k.role.wire}:${k.qualifier}';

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
    unawaited(BookMappingTask(issuerSiteId: siteId, kind: k, accounts: accounts, mappings: mappings, today: today).open(context));
  }

  Widget _kindCell(AppLocalizations l10n, BookKind k) => Row(
    children: [
      Flexible(
        child: Padding(
          padding: EdgeInsetsDirectional.only(start: k.qualifier == null ? 0 : AppSpacing.lg),
          child: Text(bookKindLabel(l10n, k.role, k.qualifier), overflow: TextOverflow.ellipsis),
        ),
      ),
      if (k.qualifier == null && bookRoleRequired(k.role)) ...[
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
    return RecordsTable<BookKind>(
      tableId: 'book-entry-kinds',
      rows: _kinds(),
      keyOf: _wire,
      searchText: (k) => bookKindLabel(l10n, k.role, k.qualifier),
      onOpen: (k) => _change(context, k),
      empty: const SizedBox.shrink(),
      cardBuilder: (context, k) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: _kindCell(l10n, k),
        subtitle: Text(_accountOf(l10n, k)),
        trailing: _changeCell(context, ref, k),
      ),
      columns: [
        RecordColumn(id: 'kind', label: l10n.bookMappingsTitle, flex: 4, hideable: false, cell: (_, k) => _kindCell(l10n, k)),
        RecordColumn(
          id: 'account',
          label: l10n.bookMappingColumnAccount,
          flex: 4,
          cell: (_, k) => Text(_accountOf(l10n, k), key: ValueKey('book-role-account-${_wire(k)}'), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'since',
          label: l10n.bookMappingColumnSince,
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
