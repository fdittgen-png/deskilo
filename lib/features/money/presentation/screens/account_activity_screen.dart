// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 -- a sectioned page: what this server holds of my account as a records table (a table at the desk, cards on
// a phone), my preferred online payment beside the payments, and the history every connected server holds.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show DocumentNumber;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../auth/providers/auth_providers.dart';
import '../../domain/account_activity.dart';
import '../../providers/account_activity_providers.dart';
import '../../providers/finance_host_providers.dart';
import '../widgets/host_activity.dart';
import '../widgets/personal_payment_provider.dart';

/// Personal history is independent of whichever workspace happens to be open.
class AccountActivityScreen extends ConsumerStatefulWidget {
  const AccountActivityScreen({super.key});
  @override
  ConsumerState<AccountActivityScreen> createState() => _ActivityState();
}

class _ActivityState extends ConsumerState<AccountActivityScreen> {
  var _kind = AccountActivityKind.invoices;
  String? _account;
  final _pages = <ActivityCursor>[];
  @override
  Widget build(BuildContext context) {
    final account = ref.watch(authStateProvider).value;
    if (_account != account) {
      _account = account;
      _pages.clear();
    }
    final l10n = context.l10n;
    final provider = accountActivityProvider(_kind, before: _pages.lastOrNull);
    final rows = ref.watch(provider);
    // a server of my own beside this one has a section; none, no empty card
    final hosts = ref.watch(financeHostsProvider);
    final elsewhere = hosts.value?.any((h) => !h.hostedHere) ?? true;
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.accountActivityTitle,
        actions: [
          IconButton(
            key: const ValueKey('account-activity-portal-connections'),
            tooltip: l10n.portalConnections,
            onPressed: () => context.push(Routes.connections),
            icon: const Icon(Icons.dns_outlined),
          ),
        ],
      ),
      body: account == null
          ? const SizedBox.shrink()
          : RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(provider);
                await ref.read(provider.future);
              },
              child: SectionedPage(
                id: 'account-activity',
                header: [
                  AppCompactDropdown<AccountActivityKind>(
                    key: const ValueKey('account-activity-invoices-title'),
                    expanded: true,
                    value: _kind,
                    items: [for (final kind in AccountActivityKind.values) (kind, _kindName(kind))],
                    onChanged: (value) => setState(() {
                      _kind = value;
                      _pages.clear();
                    }),
                  ),
                ],
                sections: [
                  PageSection(
                    id: 'here',
                    title: l10n.createHostHere,
                    description: l10n.accountActivityScope,
                    padded: true,
                    children: [
                      switch (rows) {
                        AsyncData(value: final entries) => _entries(context, entries),
                        AsyncError(:final error) => ReadFailureBanner(
                          error: error,
                          retryKey: const ValueKey('account-activity-failed'),
                          onRetry: () => ref.invalidate(provider),
                        ),
                        _ => const LoadingView(),
                      },
                    ],
                  ),
                  if (_kind == AccountActivityKind.payments)
                    PageSection(
                      id: 'provider',
                      title: l10n.accountPaymentPreference,
                      padded: true,
                      children: const [PersonalPaymentProvider()],
                    ),
                  if (elsewhere)
                    PageSection(
                      id: 'hosts',
                      title: l10n.portalConnections,
                      card: false,
                      children: [HostActivity(key: ValueKey(account), kind: _kind)],
                    ),
                ],
              ),
            ),
    );
  }

  String _kindName(AccountActivityKind kind) => switch (kind) {
    AccountActivityKind.invoices => context.l10n.featureInvoicing,
    AccountActivityKind.payments => context.l10n.invoicePdfPayments,
    AccountActivityKind.usage => context.l10n.usageTitle,
  };

  /// This server's page of entries as a table, then the pages before and after it.
  Widget _entries(BuildContext context, List<AccountActivity> entries) {
    final l10n = context.l10n;
    final format = personalFormatOf(context);
    final date = format.dates(DateShape.date);
    String amount(AccountActivity e) => [
      if (e.amountCents case final cents?) format.moneyNamed(e.currency).formatMinor(cents),
      if (e.minutes case final minutes?) l10n.accountUsageMinutes(minutes),
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (entries.isEmpty)
          Text(l10n.accountActivityEmpty)
        else
          RecordsTable<AccountActivity>(
            tableId: 'account-activity',
            rows: entries,
            keyOf: (e) => '${e.workspaceId}-${e.id}',
            searchText: (e) => '${e.workspaceName} ${e.reference} ${activityDescription(l10n, e, format)}',
            onOpen: (_) {},
            empty: Center(child: Text(l10n.accountActivityEmpty)),
            initialQuery: const RecordsQuery(sortColumn: 'date', ascending: false),
            columns: [
              RecordColumn(
                id: 'workspace',
                label: l10n.applicationsColumnWorkspace,
                flex: 3,
                hideable: false,
                sortKey: (e) => e.workspaceName,
                cell: (_, e) => Text(e.workspaceName, overflow: TextOverflow.ellipsis),
              ),
              RecordColumn(
                id: 'reference',
                label: l10n.dataReportColumnReference,
                kind: RecordColumnKind.documentNumber,
                rank: 2,
                flex: 2,
                shownFrom: WindowClass.medium,
                sortKey: (e) => DocumentNumber(e.reference),
                cell: (_, e) => Text(e.reference),
              ),
              RecordColumn(
                id: 'description',
                label: l10n.moneyDescriptionLabel,
                rank: 3,
                flex: 3,
                staysBeside: false,
                shownFrom: WindowClass.expanded,
                cell: (_, e) => Text(activityDescription(l10n, e, format), overflow: TextOverflow.ellipsis),
              ),
              RecordColumn(
                id: 'state',
                label: l10n.masterListState,
                kind: RecordColumnKind.state,
                flex: 2,
                // a reversed payment or a voided invoice is not a paid one: the status stays at every width
                hideable: false,
                cell: (_, e) => Text(activityStateText(l10n, e, format)),
              ),
              RecordColumn(
                id: 'date',
                label: l10n.numberSequenceDatePart,
                kind: RecordColumnKind.date,
                rank: 1,
                flex: 2,
                sortKey: (e) => e.occurredAt,
                cell: (_, e) => Text(date.format(format.wall(e.occurredAt))),
              ),
              RecordColumn(
                id: 'amount',
                label: l10n.moneyAmountLabel,
                kind: RecordColumnKind.number,
                rank: 0,
                flex: 2,
                sortKey: (e) => e.amountCents ?? e.minutes ?? 0,
                cell: (_, e) => Text(amount(e)),
              ),
            ],
            cardBuilder: (context, e) => RecordCard<AccountActivity>(
              key: ValueKey('account-activity-${e.id}'),
              row: e,
              title: e.workspaceName,
              subtitle: activityLine(context, l10n, e),
            ),
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              key: const ValueKey('account-activity-chevron-left'),
              tooltip: MaterialLocalizations.of(context).previousPageTooltip,
              onPressed: _pages.isEmpty ? null : () => setState(_pages.removeLast),
              icon: const Icon(Icons.chevron_left),
            ),
            IconButton(
              key: const ValueKey('account-activity-chevron-right'),
              tooltip: MaterialLocalizations.of(context).nextPageTooltip,
              onPressed: entries.length < activityPageSize
                  ? null
                  : () => setState(() => _pages.add(entries.last.cursor)),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ],
    );
  }
}
