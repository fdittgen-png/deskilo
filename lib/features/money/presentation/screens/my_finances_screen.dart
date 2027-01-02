// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me › Finances — everything about MY money, from every workspace I belong
// to: what I still owe, what I paid, my payments and the reminders I got.
// Issuing and chasing invoices is the workspace's process (Invoicing); this
// screen never shows another member's document.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/page_spec.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/board/board_tools.dart';
import '../../../../core/ui/me_kit/me_narrow.dart';
import '../../../../core/ui/me_kit/me_page.dart';
import '../../../../core/ui/me_kit/me_peek.dart';
import '../../../../core/ui/me_kit/me_says.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../domain/account_activity.dart';
import '../../domain/business_payables.dart';
import '../../domain/business_receivables.dart';
import '../../domain/finance_filter.dart';
import '../../domain/finance_overview.dart';
import '../../domain/finance_selection.dart';
import '../../domain/invoice_groups.dart';
import '../../providers/account_activity_providers.dart';
import '../../providers/asked_invoice_provider.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/business_receivables_providers.dart';
import '../../providers/finance_overview_provider.dart';
import '../../providers/finance_selection_provider.dart';
import '../../providers/invoice_group_providers.dart';
import '../finance_paying.dart';
import '../my_finances_open.dart';
import '../own_finance_export.dart';
import '../widgets/billed_section.dart';
import '../widgets/billing_access_accept_sheet.dart';
import '../widgets/business_detail_sheet.dart';
import '../widgets/finance_invoice_peek.dart';
import '../widgets/finance_selection_bar.dart';
import '../widgets/finances_lists.dart';
import '../widgets/finances_narrowing.dart';
import '../widgets/finances_owed_summary.dart';
import '../widgets/invoice_group_header.dart';
import '../widgets/invoice_process_sheet.dart';
import '../widgets/my_businesses_face.dart';
import '../widgets/my_finances_parts.dart';
import '../widgets/personal_payment_provider.dart';
import '../widgets/session_holdings_button.dart' show offersSessionHoldings;
import 'account_activity_screen.dart';

class MyFinancesScreen extends ConsumerStatefulWidget {
  /// [workspaceId] narrows every list to one workspace — what a workspace's
  /// own screens link to ("my documents from this space").
  const MyFinancesScreen({super.key, this.workspaceId, this.viewOf});
  final String? workspaceId;

  /// What the page around it gives, where my finances are one view of several; null where they stand alone.
  final MeViewOf? viewOf;

  @override
  ConsumerState<MyFinancesScreen> createState() => _MyFinancesState();
}

class _MyFinancesState extends ConsumerState<MyFinancesScreen> with FinancePaying {
  late FinanceFilter _filter = FinanceFilter(workspaceId: widget.workspaceId);

  /// #3556 — one of my own groups, or none.
  String? _groupId;
  FinancesShown _shown = FinancesShown.outstanding;

  /// Whether the invoice another page asked for is none the person can open.
  bool _askedUnreadable = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_showAsked()));
  }

  /// Says that the invoice asked for can no longer be read, or takes the words back.
  void _sayUnreadable(bool unreadable) => setState(() => _askedUnreadable = unreadable);

  /// Shows the invoice another page asked for, from what is read now, or says that it can no longer be read. A read that fails
  /// is said by the page itself.
  Future<void> _showAsked() async {
    final asked = mounted ? ref.read(askedInvoiceProvider.notifier).take() : null;
    if (asked == null) return;
    _sayUnreadable(false);
    try {
      await refreshMyFinances(ref);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the invoice asked for was not read', error: e, stackTrace: st);
      return;
    }
    if (!mounted) return;
    final read = ref.read(financeOverviewProvider).settled;
    if (read == null) return;
    final invoice = [...read.billed, ...read.invoices]
        .where((i) => i.id == asked.invoiceId && i.workspaceId == asked.workspaceId)
        .firstOrNull;
    if (invoice == null) return _sayUnreadable(true);
    await MePeek.show<void>(context, builder: (_) => FinanceInvoicePeek(invoice: invoice));
  }

  @override
  void didUpdateWidget(MyFinancesScreen old) {
    super.didUpdateWidget(old);
    // the page is kept while another one is open: a link that names a business narrows the page that is already there
    if (widget.workspaceId != old.workspaceId) _filter = _filter.copyWith(workspaceId: () => widget.workspaceId);
  }

  /// What the page is narrowed to, its business named whole among [all] the documents.
  FinanceFilter _filterOn(FinanceOverview all) =>
      _filter.on(all, home: ref.watch(financeHomeInstallationProvider).value);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    ref.listen(askedInvoiceProvider, (_, asked) {
      if (asked != null) unawaited(_showAsked());
    });
    final overview = ref.watch(financeOverviewProvider);
    final all = overview.value ?? const FinanceOverview(); // empty-ok: the page shows it only on data; loading and a failure have their own faces (below)
    // Me is production. A development space's documents are test data:
    // shown apart, in the development colour, and never counted.
    final devIds = ref.watch(financeDevelopmentWorkspaceIdsProvider);
    final group = ref.watch(invoiceGroupViewsProvider)[_groupId];
    final filter = _filterOn(all);
    final kept = group == null ? filter.apply(all) : filter.apply(all).where(group.shows);
    final mine = kept.production(devIds), tests = kept.development(devIds);
    final groups = ref.watch(invoiceGroupsProvider);
    // #4167 — My businesses is reachable only for a person who may read at least
    // one business's finances; being a customer of a business grants nothing.
    final businesses = ref.watch(myBusinessReceivablesProvider).value ?? // empty-ok: each business says its own failure in the face; with no list the face is not offered
        const <BusinessReceivablesSource>[];
    final offersBusinesses = businesses.any((s) => s is BusinessReceivablesAnswered);
    final shown = _shown == FinancesShown.businesses && !offersBusinesses ? FinancesShown.outstanding : _shown;
    return MePage(
      title: widget.viewOf?.title ?? l10n.tabMoney,
      moreKey: const ValueKey('finances-page-more'),
      tools: _tools(all, loaded: overview.hasValue),
      narrowing: [
        FinancesNarrowing(
          views: widget.viewOf?.choice,
          shown: shown,
          offered: [
            for (final of in FinancesShown.values)
              if (of != FinancesShown.businesses || offersBusinesses) of,
          ],
          onShown: (to) => setState(() => _shown = to),
          counts: {
            FinancesShown.outstanding: mine.payable.length,
            FinancesShown.reminders: mine.invoices.where((i) => i.isOpen && i.reminderCount > 0).length,
          },
          years: financeYears(all),
          filter: filter,
          onFilter: (to) => setState(() => _filter = to),
          workspaces: {for (final (id, name) in all.workspaces) id: name},
          tests: devIds,
          groups: groups.value ?? const <InvoiceGroup>[], // empty-ok: groups that could not be read are said below
          group: group?.group.id,
          onGroup: (id) => setState(() => _groupId = id),
        ),
      ],
      said: [
        if (_askedUnreadable)
          MeNotice(key: const ValueKey('finances-asked-unreadable'), text: l10n.invoicePageUnreadable),
        if (FinancesSourceBanners.says(all)) FinancesSourceBanners(overview: all),
        // a failed read is said, with Try again: never an absence of groups
        if (groups case AsyncError(:final error) when !groups.hasValue)
          ReadFailureBanner(
            error: error,
            retryKey: const ValueKey('finances-groups-retry'),
            onRetry: () => ref.invalidate(invoiceGroupsProvider),
          ),
      ],
      // while the whole is read again the body shows its own line
      reading: overview.hasValue && !overview.isLoading && all.stillReading,
      child: shown == FinancesShown.businesses
          ? _businesses(businesses)
          : AsyncReadBody<FinanceOverview>(
              value: overview,
              retryKey: const ValueKey('finances-retry'),
              onRetry: () => ref.invalidate(financeOverviewProvider),
              data: (_) => LayoutBuilder(
                builder: (context, room) {
                  final roomy = WindowClass.ofWidth(room.maxWidth).atLeast(WindowClass.expanded);
                  final list = _list(context, shown, (all: all, mine: mine, tests: tests), group: group, roomy: roomy);
                  return roomy ? _beside(list, mine) : _over(list);
                },
              ),
            ),
    );
  }

  List<BoardTool> _tools(FinanceOverview all, {required bool loaded}) {
    final l10n = context.l10n;
    // A workspace I only paid in (no invoice) has its file too: its payments on a connected host, or on the personal home.
    final home = ref.watch(accountActivityProvider(AccountActivityKind.payments)).value;
    final workspaces = loaded ? all.workspacesWith(home ?? const []) : const <(String, String)>[];
    return [
      if (workspaces.isNotEmpty)
        BoardTool.keyed(
          key: const ValueKey('my-finances-export'),
          icon: Icons.download_outlined,
          label: l10n.myFinancesExport,
          place: BoardToolPlace.beside,
          onPressed: () => OwnFinanceExport.choose(context, ref, documents: all, workspaces: workspaces), // #2557 C3
        ),
      BoardTool.keyed(
        key: const ValueKey('personal-invoice-process'),
        icon: Icons.account_tree_outlined,
        label: l10n.journeyHowTitle,
        onPressed: () => showInvoiceProcessSheet(context, fromMe: true),
      ),
      if (offersSessionHoldings(ref)) // #3633
        BoardTool.keyed(
          key: const ValueKey('session-holdings-open'),
          icon: Icons.confirmation_number_outlined,
          label: l10n.sessionHoldingsTitle,
          onPressed: () => context.push(Routes.sessionHoldings),
        ),
      BoardTool.keyed(
        key: const ValueKey('billing-access-enter'), // #4164 B2
        icon: Icons.key_outlined,
        label: l10n.billingAccessEnter,
        onPressed: () => unawaited(_enterCode()),
      ),
    ];
  }

  Future<void> _enterCode() async {
    final accepted = await showBillingAccessAccept(context, commands: ref.read(billingAccessCommandProvider));
    if (accepted && mounted) ref.invalidate(financeOverviewProvider);
  }

  /// The documents of the view that is [shown]: from what was read, those the page keeps, the test data of development spaces
  /// apart.
  Widget _list(
    BuildContext context,
    FinancesShown shown,
    ({FinanceOverview all, FinanceOverview mine, FinanceOverview tests}) documents, {
    required InvoiceGroupView? group,
    required bool roomy,
  }) {
    final (:all, :mine, :tests) = documents;
    final nowOf = ref.watch(financeNowOfProvider), billed = mine.billedGroups;
    final entries = FinancesEntries(
      mine: mine,
      tests: tests,
      nowOf: nowOf,
      roomy: roomy,
      // #3682 — while a source has not answered, an empty list is not "none".
      partial: all.notAnswered.isNotEmpty,
      openReminder: (r, target) => unawaited(openMyInvoice(context, ref, target, r.invoiceId, r.workspaceName)),
      acts: (
        open: (i) => unawaited(openMyInvoice(context, ref, i.target, i.id, i.workspaceName)),
        export: (i) => unawaited(
          OwnFinanceExport.write(
            context,
            ref,
            documents: all.where((of) => of.id == i.id && of.networkId == i.networkId),
            label: '${i.workspaceName} ${i.number}',
          ),
        ),
        pay: payOnline,
        declare: declarePaid,
        busy: paying,
      ),
    );
    return FinancesList(
      key: ValueKey(shown),
      overview: all,
      onRefresh: () => Future.wait([
        refreshMyFinances(ref),
        if (shown == FinancesShown.payments) FinancesPayments.refresh(ref),
      ]),
      children: [
        if (group != null) InvoiceGroupHeader(view: group, hides: !roomy, onDeleted: () => setState(() => _groupId = null)),
        ...switch (shown) {
          FinancesShown.outstanding => [
            if (!roomy && FinancesOwedSummary.says(mine)) FinancesOwedSummary(data: mine, nowOf: nowOf, hides: true),
            ...entries.outstanding(context),
            // #4164 B2: invoiced to me as a customer, apart
            if (billed.isNotEmpty) BilledSection(groups: billed, nowOf: nowOf, roomy: roomy),
          ],
          FinancesShown.paid => entries.paid(context),
          FinancesShown.reminders => entries.reminders(context),
          FinancesShown.payments || FinancesShown.businesses => [
            if (!roomy) const PersonalPaymentProvider(),
            FinancesPayments(
              filter: _filterOn(all),
              devIds: ref.watch(financeDevelopmentWorkspaceIdsProvider),
              zones: financeZones(all),
              hostPayments: all.payments,
              roomy: roomy,
            ),
          ],
        },
      ],
    );
  }

  /// The list, and beside it the white of the calendar's panels: what I owe, what is selected, how I pay.
  Widget _beside(Widget list, FinanceOverview mine) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(flex: 3, child: list),
      Expanded(
        flex: 2,
        child: MePanel(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: MeSpace.s2),
            child: _MoneyBeside(mine: mine, busy: paying, onPay: payOnline, onDeclare: declarePaid),
          ),
        ),
      ),
    ],
  );

  /// The list of a phone, with what is selected over its end.
  Widget _over(Widget list) => Column(
    children: [
      Expanded(child: list),
      FinanceSelectionBar(floats: true, busy: paying, onPay: payOnline, onDeclare: declarePaid),
    ],
  );

  Widget _businesses(List<BusinessReceivablesSource> businesses) => MyBusinessesFace(
    sources: [
      for (final s in businesses)
        if (s is! BusinessReceivablesRefused) s,
    ],
    payables: ref.watch(myBusinessPayablesProvider).value ?? const <BusinessPayables>[], // empty-ok: each direction of each business says its own failure; nothing is invented for what was not read
    onRetry: () => ref
      ..invalidate(myBusinessReceivablesProvider)
      ..invalidate(myBusinessPayablesProvider),
    onDetail: (detail) => unawaited(showBusinessDetail(context, detail)),
    onOpen: (workspaceId) {
      final s = businesses.firstWhere((s) => s.workspaceId == workspaceId);
      unawaited(openMyInvoice(context, ref, s.target, null, s.name));
    },
  );
}

/// What stands beside my documents at the desk: the sums per currency, then the selection, or how one is made.
class _MoneyBeside extends ConsumerWidget {
  const _MoneyBeside({required this.mine, required this.busy, required this.onPay, required this.onDeclare});

  final FinanceOverview mine;
  final bool busy;
  final ValueChanged<FinanceSelection> onPay;
  final ValueChanged<FinanceSelection> onDeclare;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, sums = FinancesOwedSummary.says(mine);
    final selected = !ref.watch(financeSelectionProvider).isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (sums) ...[
          MeHeading(l10n.meMoneyTitle),
          FinancesOwedSummary(data: mine, nowOf: ref.watch(financeNowOfProvider)),
        ],
        if (selected)
          FinanceSelectionBar(busy: busy, onPay: onPay, onDeclare: onDeclare)
        else if (mine.outstanding.any(FinanceSelection.selectable))
          Padding(
            padding: const EdgeInsets.fromLTRB(MeSpace.s4, MeSpace.s2, MeSpace.s4, MeSpace.s2),
            child: Text(
              l10n.financesSelectionHint,
              key: const ValueKey('finances-selection-hint'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: MeTokens.of(context).secondaryText),
            ),
          ),
        const PersonalPaymentProvider(),
      ],
    );
  }
}

/// #2388 — the full account history as a page with a path.
final accountActivityPage = PageSpec<Null>(
  '/account-activity/history',
  (_) => const AccountActivityScreen(),
  fallback: '/account-activity',
);
