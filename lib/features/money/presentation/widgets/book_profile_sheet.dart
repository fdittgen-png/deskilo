// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceSet;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/currency_field.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/save_book_profile.dart';
import '../../domain/book_chart.dart';
import '../../providers/book_profile_providers.dart';
import '../books/book_chart_words.dart';
import '../books/chart_of_accounts_screen.dart' show ChartOfAccountsScreen;
import '../invoice_actions.dart' show watchWorkspaceTaxReference;
import 'book_software_field.dart';
import 'records_location_tile.dart';
import 'retention_clocks_tile.dart';

String _bookAuthorityLabel(AppLocalizations l10n, BookAuthority a) =>
    switch (a) {
      BookAuthority.preAccounting => l10n.bookAuthorityPre,
      BookAuthority.localBook =>
        l10n.bookAuthorityLocal,
      BookAuthority.externalBook =>
        l10n.bookAuthorityExternal,
    };

String _bookProblemLabel(AppLocalizations l10n, BookProfileProblem p) =>
    switch (p) {
      BookProfileProblem.externalSystemMissing =>
        l10n.bookProblemExternal,
      BookProfileProblem.unsupportedCurrency =>
        l10n.bookProblemCurrency,
      BookProfileProblem.invalidFiscalStart =>
        l10n.bookProblemFiscal,
    };

/// #1869 — set who keeps the official books of one issuer: preview the
/// fiscal year the choice gives, then save it as a version from a date.
/// True when something was saved.
Future<bool> _showBookProfileSheet(
  BuildContext context, {
  BookProfile? editing,
}) async {
  // #4645 — a task: a side panel beside the page at the desk, a sheet on a phone
  final saved = await showTask<bool>(
    context,
    size: TaskSize.standard,
    builder: (_) => _BookProfileSheet(editing: editing),
  );
  return saved ?? false;
}

class _BookProfileSheet extends ConsumerStatefulWidget {
  const _BookProfileSheet({this.editing});

  final BookProfile? editing;

  @override
  ConsumerState<_BookProfileSheet> createState() => _BookProfileSheetState();
}

class _BookProfileSheetState extends ConsumerState<_BookProfileSheet> {
  String? _issuer;
  var _authority = BookAuthority.preAccounting;
  final _external = TextEditingController();

  /// The person chose "Other…": the software is typed, not picked.
  bool _otherSoftware = false;

  /// A stored software the list does not offer in this country (kept from
  /// an earlier choice or another country) is shown as "Other…" with its
  /// name in the text field, never appended to the list.
  bool _unlisted(String country, TaxReferenceSet reference) =>
      _external.text.isNotEmpty &&
      !BookSoftwareField.isListed(
        country,
        _external.text,
        reference: reference,
      );

  /// The software picked from the list, or null for "Other…", which
  /// starts the typed field empty; typing into it keeps the choice.
  void _software(String? picked) => setState(() {
        if (picked == null && !_otherSoftware) _external.clear();
        _otherSoftware = picked == null;
        if (picked != null) _external.text = picked;
      });

  /// The external book's software: the list, and the typed field after
  /// "Other…".
  List<Widget> _softwareFields(AppLocalizations l10n, String country) {
    final reference = watchWorkspaceTaxReference(ref);
    if (reference == null) return const [];
    return [
        BookSoftwareField(
          key: const ValueKey('book-external-field'),
          country: country,
          reference: reference,
          value: _external.text,
          other: _otherSoftware || _unlisted(country, reference),
          onChanged: _software,
        ),
        if (_otherSoftware || _unlisted(country, reference))
          AppTextField(
            key: const ValueKey('book-external-other'),
            controller: _external,
            label: l10n.bookExternalSystem,
            onChanged: (_) => _software(null),
          ),
    ];
  }
  final _currency = TextEditingController();
  var _month = 1;
  var _day = 1;
  var _basis = AccountingBasis.accrual;
  DateTime? _from;

  /// The typed start date could not be read: nothing is saved.
  var _fromUnread = false;
  var _saving = false;
  List<BookMapping> _mappings = const [];

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    if (e != null) {
      _issuer = e.issuerSiteId;
      _authority = e.authority;
      _external.text = e.externalSystem;
      _currency.text = e.functionalCurrency;
      _month = e.fiscalYearStartMonth;
      _day = e.fiscalYearStartDay;
      _basis = e.basis;
      _from = e.effectiveFrom;
    }
  }

  @override
  void dispose() {
    _external.dispose();
    _currency.dispose();
    super.dispose();
  }

  BookProfile? _draft(String workspaceId, String currency, DateTime today) {
    final issuer = _issuer;
    if (issuer == null || _fromUnread) return null;
    return BookProfile(
      id: widget.editing?.id ?? '',
      workspaceId: workspaceId,
      issuerSiteId: issuer,
      authority: _authority,
      externalSystem: _external.text,
      functionalCurrency: (_currency.text.isEmpty ? currency : _currency.text)
          .toUpperCase(),
      fiscalYearStartMonth: _month,
      fiscalYearStartDay: _day,
      basis: _basis,
      effectiveFrom: _from ?? today,
      revision: widget.editing?.revision ?? 0,
    );
  }

  Future<void> _save(BookProfile draft) async {
    final l10n = context.l10n;
    setState(() => _saving = true);
    var outcome = BookSaveOutcome.invalid;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'save book profile failed',
      errorText:
          l10n.bookSaveFailed,
      action: () async => outcome = await ref
          .read(bookProfileCommandsProvider)
          .save(draft, mappings: _mappings),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (outcome == BookSaveOutcome.stale) {
      AppSnack.info(
        context,
        l10n.bookStale,
      );
      return;
    }
    if (!ok || outcome != BookSaveOutcome.saved) return;
    ref.invalidate(bookProfilesProvider);
    AppSnack.success(context, l10n.bookSaved);
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final today = ref.watch(clockProvider).now();
    if (workspace == null) return const SizedBox.shrink();
    // #3680 — the sites a profile is for, as read.
    final sitesStandIn = readsStandIn(ref, [sitesProvider]);
    if (sitesStandIn != null) return sitesStandIn;
    final sites = ref.watch(sitesProvider).requireValue;
    final draft = _draft(workspace.id, workspace.currencyCode, today);
    final problems = draft == null
        ? const <BookProfileProblem>[]
        : validateBookProfile(draft);
    _mappings = ref.watch(bookChartProvider).value?.mappings ?? const [];
    // #1869 B — a local book waits for its required roles to be mapped.
    final unmapped = draft == null || draft.authority != BookAuthority.localBook
        ? const <BookRole>[]
        : missingForLocalBook(
            _mappings,
            draft.issuerSiteId,
            draft.effectiveFrom,
          );
    final dates = appFormatOf(context).dates(DateShape.date);
    final year = draft == null || problems.isNotEmpty
        ? null
        : fiscalYearOf(draft, draft.effectiveFrom);
    final yearText = year == null
        ? null
        : (l10n.bookFiscalPreview(
                year.label,
                dates.format(year.start),
                dates.format(year.end),
              ));
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.bookSheetTitle,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                CloseButton(
                  key: const ValueKey('book-close'),
                  onPressed: () => Navigator.of(context).pop(false),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<String>(
              key: const ValueKey('book-issuer'),
              initialValue: _issuer,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: l10n.bookIssuer,
              ),
              items: [
                for (final s in sites)
                  DropdownMenuItem(
                    value: s.id,
                    // Two issuers may share a name; the registration
                    // tells them apart.
                    child: Text(
                      s.legalId.isEmpty ? s.name : '${s.name} · ${s.legalId}',
                    ),
                  ),
              ],
              onChanged: widget.editing == null
                  ? (v) => setState(() => _issuer = v)
                  : null,
            ),
            const SizedBox(height: AppSpacing.sm),
            RadioGroup<BookAuthority>(
              key: const ValueKey('book-profile-sheet-radio-group'),
              groupValue: _authority,
              onChanged: (v) => setState(() => _authority = v!),
              child: Column(
                children: [
                  for (final a in BookAuthority.values)
                    RadioListTile<BookAuthority>(
                      key: ValueKey('book-authority-${a.wire}'),
                      contentPadding: EdgeInsets.zero,
                      value: a,
                      title: Text(_bookAuthorityLabel(l10n, a)),
                    ),
                ],
              ),
            ),
            if (_authority == BookAuthority.externalBook)
              ..._softwareFields(l10n, workspace.countryCode),
            CurrencyField(
              textKey: const ValueKey('book-currency'),
              controller: _currency,
              onChanged: (_) => setState(() {}),
              label: l10n.bookCurrency,
              helper: workspace.currencyCode,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(l10n.bookFiscalStart),
            // #4645 — the month first, then only the days it has
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: AppDropdownField<int>(
                    key: const ValueKey('book-fiscal-month'),
                    label: l10n.reserveMonthView,
                    value: _month,
                    items: [
                      for (var m = 1; m <= 12; m++)
                        (m, appFormatOf(context).dates(DateShape.month).format(DateTime(2026, m))),
                    ],
                    onChanged: (v) => setState(() {
                      _month = v ?? _month;
                      _day = _day.clamp(1, fiscalStartDaysIn(_month));
                    }),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: AppDropdownField<int>(
                    key: const ValueKey('book-fiscal-day'),
                    label: l10n.calendarDay,
                    value: _day,
                    items: [for (var d = 1; d <= fiscalStartDaysIn(_month); d++) (d, '$d')],
                    onChanged: (v) => setState(() => _day = v ?? _day),
                  ),
                ),
              ],
            ),
            SegmentedButton<AccountingBasis>(
              key: const ValueKey('book-basis'),
              segments: [
                ButtonSegment(
                  value: AccountingBasis.accrual,
                  label: Text(l10n.bookBasisAccrual),
                ),
                ButtonSegment(
                  value: AccountingBasis.cash,
                  label: Text(l10n.bookBasisCash),
                ),
              ],
              selected: {_basis},
              onSelectionChanged: (v) => setState(() => _basis = v.first),
            ),
            AppDateField(
              key: const ValueKey('book-from'),
              label: l10n.bookEffectiveFromLabel,
              value: _from ?? today,
              enabled: widget.editing == null,
              first: DateTime(2000),
              last: DateTime(2100),
              isRequired: true,
              onChanged: (read) => setState(() {
                _fromUnread = read.date == null;
                if (read.date case final date?) _from = date;
              }),
            ),
            if (yearText != null)
              Text(yearText, key: const ValueKey('book-preview')),
            for (final p in problems)
              Text(
                _bookProblemLabel(l10n, p),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (unmapped.isNotEmpty) ...[
              Text(
                l10n.bookProblemUnmapped(
                      unmapped.map((r) => bookRoleLabel(l10n, r)).join(', '),
                    ),
                key: const ValueKey('book-unmapped'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              // #4645 — the chart opens over the task: back from it, what was typed is still here
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  key: const ValueKey('book-open-chart'),
                  onPressed: () => context.push(
                    '${Routes.bookChart}?${ChartOfAccountsScreen.siteQuery}=${draft!.issuerSiteId}',
                  ),
                  child: Text(l10n.bookOpenChart),
                ),
              ),
            ],
            // #4645 — a Save that cannot be pressed says why beside it
            if (_issuer == null)
              Text(l10n.bookPickIssuer, key: const ValueKey('book-save-why')),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
              key: const ValueKey('book-save'),
              onPressed:
                  draft == null ||
                      problems.isNotEmpty ||
                      unmapped.isNotEmpty ||
                      _saving
                  ? null
                  : () => _save(draft),
              child: Text(l10n.commonSave),
            ),
          ],
        ),
      ),
    );
  }
}

/// #1869 — the books on the legal-identity screen: each saved version
/// (issuer, authority, fiscal year, from when), one tap to correct it,
/// and a new version. With no profile, the sentence says what DesKilo
/// then is: pre-accounting.
class BookProfileSection extends ConsumerWidget {
  const BookProfileSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // #3680 — the profiles as read, or their failure: never "none".
    final standIn = readsStandIn(ref, [bookProfilesProvider, sitesProvider]);
    if (standIn != null) return standIn;
    final profiles = ref.watch(bookProfilesProvider).requireValue;
    final sites = {for (final s in ref.watch(sitesProvider).requireValue) s.id: s};
    final dates = appFormatOf(context).dates(DateShape.date);
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // #3913 — the profiles this version could not read, counted.
        if (workspaceId != null)
          UnreadableRowsNotice.area(booksProfilesArea(workspaceId)),
        ListTile(
          key: const ValueKey('legal-identity-book'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.menu_book_outlined),
          title: Text(l10n.bookSheetTitle),
          subtitle: profiles.isEmpty
              ? Text(
                  l10n.bookTileEmpty,
                )
              : null,
          trailing: const Icon(Icons.add),
          onTap: () => _showBookProfileSheet(context),
        ),
        RetentionClocksTile(
          country: ref.watch(currentWorkspaceProvider).value?.countryCode,
          workspaceId: ref.watch(currentWorkspaceProvider).value?.id,
        ),
        RecordsLocationTile(country: ref.watch(currentWorkspaceProvider).value?.countryCode),
        for (final site in sites.values)
          ListTile(
            key: ValueKey('book-chart-${site.id}'),
            dense: true,
            contentPadding: const EdgeInsets.only(left: AppSpacing.lg),
            leading: const Icon(Icons.account_tree_outlined),
            title: Text(
              l10n.bookChartTitle(site.name),
            ),
            trailing: const Icon(Icons.chevron_right),
            // #4645 — the chart is a page of its own
            onTap: () => context.push('${Routes.bookChart}?${ChartOfAccountsScreen.siteQuery}=${site.id}'),
          ),
        for (final p in profiles)
          ListTile(
            key: ValueKey(
              'book-version-${p.issuerSiteId}-${p.toJson()['effective_from']}',
            ),
            dense: true,
            contentPadding: const EdgeInsets.only(left: AppSpacing.lg),
            title: Text(
              '${sites[p.issuerSiteId]?.name ?? p.issuerSiteId} · '
              '${_bookAuthorityLabel(l10n, p.authority)}'
              '${p.authority == BookAuthority.externalBook ? ' (${p.externalSystem})' : ''}',
            ),
            subtitle: Text(
              '${l10n.bookEffectiveFrom(dates.format(p.effectiveFrom))}'
              ' · ${p.functionalCurrency} · '
              '${fiscalYearOf(p, p.effectiveFrom).label}',
            ),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => _showBookProfileSheet(context, editing: p),
          ),
      ],
    );
  }
}
