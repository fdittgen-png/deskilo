// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of the books: who keeps them, the accounts, the files. It opens at
// the first step still open and always says what is missing, never nothing.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/adaptive/page_measure.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/generic_journal_export.dart';
import '../../domain/book_chart.dart';
import '../../domain/book_start.dart';
import '../../providers/book_profile_providers.dart';
import '../../providers/books_page_providers.dart';
import '../../providers/provider_fee_providers.dart';
import '../accounting_export_refusals.dart';
import 'book_account_task.dart';
import 'book_accounts_step.dart';
import 'book_export_step.dart';
import 'book_fees_step.dart';
import 'book_keeper_step.dart';
import 'book_steps.dart';
import 'suggested_chart_task.dart';

/// The books of one site, [siteId] or the business's own.
class ChartOfAccountsScreen extends ConsumerStatefulWidget {
  const ChartOfAccountsScreen({super.key, this.siteId, this.step});

  /// The step the page opens at; null opens the first one still open.
  final BookStep? step;

  /// The query parameter that names the step.
  static const stepQuery = 'step';

  /// The query parameter that names the site.
  static const siteQuery = 'site';

  final String? siteId;

  @override
  ConsumerState<ChartOfAccountsScreen> createState() => _ChartOfAccountsScreenState();
}

class _ChartOfAccountsScreenState extends ConsumerState<ChartOfAccountsScreen> {
  String? _siteId;

  /// The step the person chose; null follows the first one still open.
  BookStep? _step;

  @override
  void initState() {
    super.initState();
    // a link to a site's chart means its accounts
    _step = widget.step ?? (widget.siteId == null ? null : BookStep.accounts);
  }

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
    return Scaffold(
        appBar: pageBar(context,
          title: l10n.bookChartPageTitle,
          actions: [
            if (all.length > 1 && site != null)
              AppCompactDropdown<String>(
                key: const ValueKey('book-chart-site'),
                value: site.id,
                items: [for (final s in all) (s.id, s.name)],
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
        ),
        body: Padding(
          padding: AppSpacing.gutterAll,
          child: AsyncReadBody<({List<BookAccount> accounts, List<BookMapping> mappings})>(
            value: chart,
            onRetry: () => ref.invalidate(bookChartProvider),
            retryKey: const ValueKey('book-chart-retry'),
            data: (c) => site == null || workspace == null
                ? (readsStandIn(ref, [sitesProvider, currentWorkspaceProvider]) ??
                      InlineBanner(
                        key: const ValueKey('books-no-site'),
                        icon: Icons.info_outline,
                        severity: InlineBannerSeverity.info,
                        text: l10n.booksNoSite,
                        actionLabel: l10n.commonRetry,
                        actionKey: const ValueKey('books-no-site-retry'),
                        onAction: () => ref.invalidate(sitesProvider),
                      ))
                : _Steps(
                    key: ValueKey(site.id),
                    scope: (
                      workspaceId: workspace.id,
                      siteId: site.id,
                      country: site.countryCode.isEmpty ? workspace.countryCode : site.countryCode,
                      vatRegime: workspace.vatRegime,
                      currency: workspace.currencyCode,
                      name: site.name,
                      homeCountry: workspace.countryCode.toUpperCase(),
                      legalForm: InvoiceLegal.fromJson(workspace.invoiceLegal).legalFormCode,
                    ),
                    accounts: c.accounts,
                    mappings: c.mappings,
                    step: _step,
                    onStep: (s) => setState(() => _step = s),
                  ),
          ),
        ),
    );
  }
}

/// How a step stands that this business may not need.
BookStepState _stateOf({required bool notNeeded, required bool done}) => notNeeded
    ? BookStepState.notNeeded
    : done
    ? BookStepState.done
    : BookStepState.open;

/// The steps of one site's books and the body of the one that is shown.
class _Steps extends ConsumerWidget {
  const _Steps({
    super.key,
    required this.scope,
    required this.accounts,
    required this.mappings,
    required this.step,
    required this.onStep,
  });

  /// The business and the site whose books these are.
  final ({
    String workspaceId,
    String siteId,
    String country,
    String? vatRegime,
    String currency,
    String name,
    String homeCountry,
    String legalForm,
  })
  scope;
  final List<BookAccount> accounts;
  final List<BookMapping> mappings;

  /// The step chosen; null shows the first one still open.
  final BookStep? step;

  /// Shows a step, or with null the first one still open.
  final ValueChanged<BookStep?> onStep;

  /// A step of words and answers stands in a form's column, from the top; the
  /// accounts take the whole room for their table.
  static Widget _toRead(Widget body) =>
      FormColumn(child: Align(alignment: AlignmentDirectional.topStart, child: body));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(businessDateOfProvider)(ref.watch(clockProvider).now());
    // the day alone: a time in it would ask again at every build
    final today = DateTime(day.year, day.month, day.day);
    final start = bookStartProvider((workspaceId: scope.workspaceId, today: today));
    // Only the profiles wait for the open business's own: the start is read again
    // after each answer, and waiting for it would close the form being filled.
    final standIn = readsStandIn(ref, [bookProfilesProvider], settled: true) ?? readsStandIn(ref, [start]);
    if (standIn != null) return standIn;
    final begin = ref.watch(start).requireValue;
    final own = [for (final a in accounts) if (a.issuerSiteId == scope.siteId) a]
      ..sort((a, b) => a.code.compareTo(b.code));
    final suggested = suggestedAccounts(
      workspaceId: scope.workspaceId,
      issuerSiteId: scope.siteId,
      countryCode: scope.country,
      regime: vatRegimeFromWire(scope.vatRegime),
      // a form is one of the business's own country: the chart of another names its forms otherwise
      legalForm: scope.country.toUpperCase() == scope.homeCountry ? scope.legalForm : '',
    );
    final missing = missingSuggested(suggested, own, mappings);
    final current = ([
      for (final p in ref.watch(bookProfilesProvider).settled!)
        if (p.issuerSiteId == scope.siteId) p,
    ]..sort((a, b) => b.effectiveFrom.compareTo(a.effectiveFrom))).firstOrNull;
    final elsewhere = current != null && current.authority != BookAuthority.localBook;
    final check = ref.watch(bookYearCheckProvider(scope.workspaceId)).settled;
    final fees = ref.watch(providerFeesProvider(scope.workspaceId)).settled;
    // what this year's entries still lack an account for, which the accounts every book needs do not tell
    final without = check is JournalBlocked ? check.roles : const <String>[];
    final needed = missingForLocalBook(mappings, scope.siteId, begin.start).isEmpty;
    final states = {
      BookStep.keeper: current == null ? BookStepState.open : BookStepState.done,
      BookStep.accounts: _stateOf(notNeeded: elsewhere, done: needed && without.isEmpty),
      if (fees != null) BookStep.fees: _stateOf(notNeeded: fees.providers.isEmpty, done: fees.allChosen),
      BookStep.export: elsewhere || check is JournalPosted ? BookStepState.done : BookStepState.open,
    };
    // the fees never open by themselves, nor the accounts for an entry without one: both are read after the page, and the
    // step would jump
    bool opens(BookStep s) => s != BookStep.fees && (s != BookStep.accounts || !needed) && states[s] == BookStepState.open;
    final shown = step ??
        BookStep.values.where(opens).firstOrNull ??
        BookStep.export;
    return BookStepsLayout(
      key: const ValueKey('books-steps'),
      states: states,
      selected: shown,
      onSelected: onStep,
      child: switch (shown) {
        BookStep.keeper => _toRead(BookKeeperStep(
          draft: BookProfile(
            id: '',
            workspaceId: scope.workspaceId,
            issuerSiteId: scope.siteId,
            authority: BookAuthority.localBook,
            externalSystem: '',
            functionalCurrency: scope.currency,
            fiscalYearStartMonth: 1,
            fiscalYearStartDay: 1,
            basis: AccountingBasis.accrual,
            effectiveFrom: begin.start,
            revision: 0,
          ),
          issuerName: scope.name,
          current: current,
          accounts: own,
          mappings: mappings,
          missing: missing,
          onAnswered: () => onStep(null),
        )),
        BookStep.accounts => BookAccountsStep(
          workspaceId: scope.workspaceId,
          siteId: scope.siteId,
          accounts: own,
          mappings: mappings,
          suggested: suggested,
          missing: missing,
          without: without,
          today: today,
          start: begin.start,
          leftOut: documentsBeforeAccounts(
            mappings: mappings,
            siteId: scope.siteId,
            start: begin.start,
            documentDays: begin.documentDays,
          ),
        ),
        BookStep.fees => _toRead(BookFeesStep(
          workspaceId: scope.workspaceId,
          chargesVat: vatRegimeFromWire(scope.vatRegime) == VatRegime.vatRegistered,
        )),
        BookStep.export => _toRead(BookExportStep(
          workspaceId: scope.workspaceId,
          country: scope.homeCountry,
          onFix: onStep,
        )),
      },
    );
  }
}
