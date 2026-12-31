// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert' show utf8;

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/files/file_saver.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/calendar_days.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/long_task_page.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../core/ui/print_or_retry.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/jurisdiction/installed_vat_filings.dart';
import '../../application/vat_declaration_rows.dart';
import '../../domain/vat_declaration_report.dart';
import '../../providers/money_providers.dart';
import '../../providers/vat_declaration_providers.dart';
import '../invoice_actions.dart' show requireWorkspaceTaxReference, salesTaxModeOn, watchWorkspaceTaxReference, workspaceTaxReference;
import '../invoice_documents.dart';
import '../recapitulative_actions.dart';
import '../report_actions.dart';
import '../sales_tax_worksheet_actions.dart';
import '../vat_filing_file_actions.dart';
import '../vat_register_actions.dart';
import '../vat_report_actions.dart';
import '../vat_tax_point_labels.dart';
import '../widgets/hmrc_submit_sheet.dart';
import '../widgets/sales_tax_return_body.dart';
import '../widgets/till_in_return_section.dart';
import '../widgets/vat_declaration_card.dart';
import '../widgets/vat_declaration_period_field.dart';
import '../widgets/vat_filing_coverage_notice.dart';
import '../widgets/vat_left_out_section.dart';
import '../widgets/vat_mark_filed_dialog.dart';
import '../widgets/vat_regime_gate.dart';
import '../widgets/vat_tax_point_notice.dart';

/// Preparation of the VAT return (#534/0107, #2357/0402): the owner
/// picks a filing period (month or quarter), the SERVER computes the
/// return from the invoices, payments and tax points
/// (`compute_vat_return`), the app maps it onto the country's official
/// form boxes (CA3 / UStVA / generic) and produces the PDF and the
/// machine-readable XML. The owner files it with the authority (EFI,
/// ELSTER, an accountant) and records the receipt reference: draft →
/// prepared → filed. Nothing in the app transmits a return.
class VatDeclarationsScreen extends ConsumerStatefulWidget {
  const VatDeclarationsScreen({super.key});

  @override
  ConsumerState<VatDeclarationsScreen> createState() =>
      _VatDeclarationsScreenState();
}

class _VatDeclarationsScreenState
    extends ConsumerState<VatDeclarationsScreen> {
  int _periodIndex = 0;

  Future<void> _generate(VatFilingPeriod period) async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    await runGuarded(
      context,
      domain: 'money',
      message: 'vat declaration generate failed',
      errorText: l10n.workspaceGenericError,
      action: () async {
        // #2357 — the server computes the return (0402: the tax points
        // of the accountant's view, settlements allocated to their
        // sources); the screen then shows the stored figures.
        await ref.read(vatDeclarationCommandProvider).declare(
              workspaceId: workspace.id,
              periodStart: period.start,
              periodEnd: period.end,
            );
      },
    );
    ref.invalidate(vatDeclarationsProvider);
  }

  /// #896 — one sentence naming the basis this workspace declares on.
  String _basisNote(AppLocalizations l10n, TaxReferenceSet reference) {
    final workspace = ref.read(currentWorkspaceProvider).value;
    return vatTaxPointBasisNote(
      l10n,
      workspaceTaxPointBasis(
        workspace?.invoiceLegal ?? const {},
        workspace?.countryCode ?? '',
        reference: reference,
      ),
      goodsApart: vatGoodsTaxPoint(workspace?.countryCode ?? '',
          asOf: isoDay(ref.read(clockProvider).now()), reference: reference) != null,
    );
  }

  Map<String, Object?> _reportData(VatDeclaration declaration) {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    final dateFormat = appFormatOf(context).dates(DateShape.date);
    final reference = requireWorkspaceTaxReference(ref);
    return vatDeclarationReportData(
      declaration: declaration,
      reference: reference,
      workspaceName: workspace?.name ?? '',
      vatId: workspace?.vatId ?? '',
      countryCode: workspace?.countryCode ?? '',
      disclaimer: vatPrintNote(l10n, appFormatOf(context), declaration, l10n.vatDeclDisclaimerWithBasis(_basisNote(l10n, reference))),
      statusLabel: _statusLabel(l10n, declaration),
      rate: appFormatOf(context).ratePercent,
      lineNote: (line) => _lineNote(l10n, line),
      money: appFormatOf(context).moneyIn(declaration.currency).formatMinor,
      date: dateFormat.format,
    );
  }

  /// The letter that states [declaration], for the view and the file alike.
  PreparedLetter _letter(VatDeclaration declaration) => prepareLetter(context, ref,
      letter: PrintedLetter(kind: 'vat_declaration', title: context.l10n.vatDeclTitle),
      data: _reportData(declaration));

  Future<void> _exportXml(VatDeclaration declaration) async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    // Read once, before the guarded action: the export states this reference.
    final reference = workspaceTaxReference(ref);
    if (reference == null) {
      AppSnack.error(context, l10n.workspaceTaxContextNotReady);
      return;
    }
    await runGuarded(
      context,
      domain: 'money',
      message: 'vat declaration xml export failed',
      errorText: l10n.workspaceGenericError,
      action: () async {
        final xml = vatDeclarationXml(
          declaration: declaration,
          workspaceName: workspace?.name ?? '',
          vatId: workspace?.vatId ?? '',
          countryCode: workspace?.countryCode ?? '',
          reference: reference,
        );
        final start =
            declaration.periodStart.toIso8601String().substring(0, 10);
        final path = await ref.read(fileSaverProvider)(
          bytes: utf8.encode(xml),
          fileName: 'vat-declaration-$start.xml',
        );
        if (!mounted) return;
        AppSnack.success(
          context,
          l10n.commonSavedTo(path ?? ''),
          replace: true,
        );
      },
    );
  }

  /// #2357 — what a line is beside its rate: « Deductible VAT » for an
  /// expense's VAT, « Acquisition tax » for the tax owed on services bought
  /// from abroad, « Correction of September 2026 » for a correction of a
  /// filed return; '' for the period's own sales.
  String _lineNote(AppLocalizations l10n, VatDeclarationLine line) {
    final words = vatWords(l10n);
    final start = line.correctsStart;
    final end = line.correctsEnd;
    final correction = !line.isCorrection
        ? ''
        : words.vatDeclCorrectionOf(start == null || end == null
            ? line.corrects
            : vatFilingPeriodLabel(l10n, (start: start, end: end), appFormatOf(context)));
    return [
      if (line.isInput) words.vatDeclInputVat,
      if (line.isAcquisition) words.vatDeclAcquisitionTax,
      if (correction.isNotEmpty) correction,
    ].join(' · ');
  }

  String _statusLabel(AppLocalizations l10n, VatDeclaration declaration) =>
      switch (VatDeclarationRow(declaration).stage) {
        VatDeclarationStage.filed => l10n.vatDeclFiled,
        VatDeclarationStage.prepared => l10n.vatDeclPrepared,
        VatDeclarationStage.draft => l10n.purchasesStateDraft,
      };

  /// Whether [declaration] may be filed: at once, or after the person agreed to the bills it leaves out.
  Future<bool> _mayFile(VatDeclaration d) => VatFilingQuestion(ref).mayFile(context, ref.read(currentWorkspaceProvider).value?.id ?? '', d.periodStart, d.periodEnd);

  Future<void> _markFiled(VatDeclaration declaration) async {
    final l10n = context.l10n;
    if (!await _mayFile(declaration) || !mounted) return;
    // #2357 — filed with the authority's receipt reference, or not at all.
    final receipt = await showAppDialog<String>(
      context: context,
      builder: (dialogContext) => VatMarkFiledDialog(l10n: l10n),
    );
    if (receipt == null || receipt.trim().isEmpty || !mounted) return;
    await runGuarded(
      context,
      domain: 'money',
      message: 'vat declaration mark filed failed',
      errorText: l10n.workspaceGenericError,
      action: () => ref
          .read(vatDeclarationCommandProvider)
          .fileByHand(declaration.id, receipt: receipt.trim()),
    );
    ref.invalidate(vatDeclarationsProvider);
  }

  /// #4655 — the owner (or an active co-owner) prepares and files; the server refuses anyone else.
  bool get _files => ref.watch(myMemberProvider).value?.actsAsOwner ?? false;

  Widget _periodRow(
    AppLocalizations l10n,
    List<VatFilingPeriod> periods,
    VatFilingPeriod period,
  ) {
    // New declaration: period + generate.
    return Row(
    children: [
      Expanded(
        child: AppDropdownField<int>(
          key: const ValueKey('vat-decl-period'),
          label: l10n.vatDeclPeriod,
          value: _periodIndex,
          items: [
            for (final (index, p) in periods.indexed) (index, vatFilingPeriodLabel(l10n, p, appFormatOf(context))),
          ],
          onChanged: (value) => setState(
              () => _periodIndex = value ?? 0),
        ),
      ),
      HelpDot(l10n.helpTopicVat,
        anchor: MoneyHelpAnchor.moneyVatDeclaration,
      ),
      const SizedBox(width: AppSpacing.sm),
      if (_files)
        FilledButton.icon(
          key: const ValueKey('vat-decl-generate'),
          onPressed: () => _generate(period),
          icon: const Icon(Icons.calculate_outlined),
          label: Text(l10n.vatDeclGenerate),
        )
      else
        Flexible(child: Text(l10n.vatDeclOwnerFiles, key: const ValueKey('vat-decl-owner-files'))),
    ],
  );
  }

  /// The period's side exports, each behind its own feature.
  List<Widget> _exportButtons(BuildContext context, VatFilingPeriod period) {
    final l10n = context.l10n;
    final enabled = ref.watch(enabledFeaturesSyncProvider);
    return [
    // #878 — the period's positions for the accountant, as
    // the letter and as a CSV, beside the declaration.
    if (enabled.contains(WorkspaceFeature.vatReport)) ...[
      const SizedBox(height: AppSpacing.sm),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          OutlinedButton.icon(
            key: const ValueKey('vat-report-pdf'),
            onPressed: () => showVatReport(context, ref,
                start: period.start, end: period.end),
            icon: const Icon(Icons.summarize_outlined),
            label: Text(l10n.vatReportPdf),
          ),
          OutlinedButton.icon(
            key: const ValueKey('vat-report-csv'),
            onPressed: () => saveVatReportCsv(context, ref,
                start: period.start, end: period.end),
            icon: const Icon(Icons.table_view_outlined),
            label: Text(l10n.vatReportCsv),
          ),
        ],
      ),
    ],
    // #2354 — the EU sales list (DES, ZM, 349) of the period.
    if (enabled.contains(WorkspaceFeature.recapitulativeStatement))
      Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            key: const ValueKey('vat-recap-csv'),
            // No workspace, no currency, no file (#2488).
            onPressed: ref.read(currentWorkspaceProvider).value == null
                ? null
                : () => saveRecapitulativeCsv(context, ref,
                    start: period.start,
                    // the period's last day, included
                    end: addCalendarDays(period.end, 1),
                    currency: ref.read(currentWorkspaceProvider).value!.currencyCode),
            icon: const Icon(Icons.public_outlined),
            label: Text(l10n
                .recapCsv),
          ),
        ),
      ),
    ];
  }

  Widget _declarationActions(BuildContext context, VatDeclaration declaration) {
    final l10n = context.l10n;
    return Wrap(
  spacing: 8,
  runSpacing: 4,
  children: [
    // #3616 — the return with the documents behind each box.
    FilledButton.tonalIcon(
      key: ValueKey('vat-decl-open-${declaration.id}'),
      icon: const Icon(Icons.fact_check_outlined, size: 18), label: Text(l10n.vatReturnOpen),
      onPressed: () => showLongTask<void>(context, address: '/vat-declarations/${declaration.id}'),
    ),
    OutlinedButton.icon(
      key: ValueKey(
          'vat-decl-pdf-${declaration.id}'),
      icon: const Icon(
          Icons.picture_as_pdf_outlined,
          size: 18),
      label: Text(
          l10n.vatDeclPdf),
      onPressed: () => printOrRetry(context, 'vat declaration', () async {
        await readDocumentPolicies(ref); // #3742 — the template and rules, read
        await warmLetterDocProviders(ref, 'vat_declaration');
        if (!context.mounted) return;
        // prepared by the first of the two that asks
        late final letter = _letter(declaration);
        await runReportActions(
        context,
        ref,
        keyPrefix: 'vat-decl',
        document: SheetDocument(
          view: () => letter,
          file: () => preparedLetterPdf(ref, letter,
              fileName: 'vat-declaration-${isoDay(declaration.periodStart)}.pdf'),
        ),
        logMessage:
            'vat declaration pdf failed',
        );
      }),
    ),
    OutlinedButton.icon(
      key: ValueKey(
          'vat-decl-xml-${declaration.id}'),
      icon: const Icon(
          Icons.code_outlined,
          size: 18),
      label: Text(l10n.vatDeclXml),
      onPressed: () =>
          _exportXml(declaration),
    ),
    // #2357 — the file the channel files.
    if (vatFilingFileLabel(l10n, ref.watch(saveVatFilingFileProvider).country) case final label?)
      OutlinedButton.icon(
        key: ValueKey('vat-decl-filing-${declaration.id}'),
        icon: const Icon(Icons.upload_file_outlined, size: 18),
        label: Text(label),
        onPressed: () async => !await _mayFile(declaration) ? null : ref.read(vatFilerSourcesProvider).read().then((filer) => context.mounted ? exportVatFilingFile(context, ref.read(saveVatFilingFileProvider), declaration, filer: filer) : null),
      ),
    // #2470 — the same nine boxes, submitted to HMRC (web build; the sheet
    // says so elsewhere).
    if ((vatFilingOf(ref.watch(saveVatFilingFileProvider).country)?.directSubmission ?? false) &&
        ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.mtdSubmission) && _files &&
        VatDeclarationRow(declaration).canMarkFiled)
      hmrcSubmitButton(context, declaration, mayFile: () => _mayFile(declaration),
          issuerSiteId: ref.watch(sitesProvider).value?.firstOrNull?.id),
    if (_files && VatDeclarationRow(declaration).canMarkFiled)
      OutlinedButton.icon(
        key: ValueKey('vat-decl-filed-${declaration.id}'),
        icon: const Icon(Icons.task_alt_outlined, size: 18),
        label: Text(l10n.vatDeclMarkFiled),
        onPressed: () => _markFiled(declaration),
      ),
  ],
);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final regime = vatRegimeFromWire(workspace?.vatRegime ?? '');
    final declarationsAsync = ref.watch(vatDeclarationsProvider);
    final now = ref.watch(clockProvider).now();
    // #2357 — only periods of the length the workspace files.
    final filing = InvoiceLegal.fromJson(
            workspace?.invoiceLegal ?? const <String, dynamic>{})
        .filingPeriod;
    final periods = vatFilingPeriodsOf(now, filing);
    final period = periods[_periodIndex.clamp(0, periods.length - 1)];

    return Scaffold(
      appBar: pageBar(context,
        title: l10n.vatDeclScreenTitle,
        leading: BackButton(key: const ValueKey('vat-declarations-back-button'), onPressed: () => context.go('/money')),
      ),
      body: regime != VatRegime.vatRegistered
          // a business that collects sales tax charges no VAT and still prepares its return here
          ? (salesTaxModeOn(ref) ? SalesTaxReturnBody(workspaceId: workspace?.id ?? '', periods: periods) : VatRegimeGate(setsRegime: _files))
          : ListView(
              padding: AppSpacing.lgAll,
              children: [
                // #896 — which period a declaration covers depends on
                // the basis, so the basis is said before it is used.
                if (watchWorkspaceTaxReference(ref) case final reference?)
                  InlineBanner(
                    key: const ValueKey('vat-decl-basis'),
                    icon: Icons.event_available_outlined, severity: InlineBannerSeverity.info,
                    text: _basisNote(l10n, reference),
                  ),
                VatTaxPointNotice(
                  eligible: workspace != null &&
                      needsVatTaxPointNotice(
                        country: workspace.countryCode,
                        vatRegime: workspace.vatRegime,
                        invoiceLegal: workspace.invoiceLegal,
                      ),
                ),
                if (watchWorkspaceTaxReference(ref) case final reference? when workspace != null) // #5116
                  VatFilingCoverageNotice(country: workspace.countryCode, reference: reference, day: now.toIso8601String().substring(0, 10)),
                InlineBanner(
                  key: const ValueKey('vat-decl-period-note'),
                  icon: Icons.date_range_outlined, severity: InlineBannerSeverity.info,
                  text: vatWords(l10n).vatDeclPeriodNote(
                      vatDeclarationPeriodName(l10n, filing)),
                ),
                const SizedBox(height: AppSpacing.sm),
                // New declaration: period + generate.
                _periodRow(l10n, periods, period),
                ReturnTillLeftOut(period: (workspaceId: workspace?.id ?? '', from: period.start, to: period.end, issuerSiteId: null)),
                TillInReturnSection(period: (workspaceId: workspace?.id ?? '', from: period.start, to: period.end)),
                ..._exportButtons(context, period),
                VatCountryRegisters(
                  start: period.start,
                  end: period.end,
                  registers: ref
                      .watch(enabledFeaturesSyncProvider)
                      .contains(WorkspaceFeature.vatReport),
                ),
                SalesTaxWorksheetButton(start: period.start, end: period.end),
                const SizedBox(height: AppSpacing.lg),
                switch (declarationsAsync) {
                  AsyncData(value: final declarations)
                      when declarations.isEmpty =>
                    EmptyState(
                      icon: Icons.receipt_long_outlined,
                      title: l10n.vatDeclEmpty,
                    ),
                  AsyncData(value: final declarations) => Column(
                      children: [
                        for (final row in VatDeclarationRows.of(declarations))
                          VatDeclarationCard(
                            row: row,
                            statusLabel: _statusLabel(l10n, row.declaration),
                            lineNote: (line) => _lineNote(l10n, line),
                            actions:
                                _declarationActions(context, row.declaration),
                          ),
                      ],
                    ),
                  AsyncError(:final error) => ReadFailureBanner(
                      error: error,
                      onRetry: () => ref.invalidate(vatDeclarationsProvider),
                    ),
                  _ => const LoadingView(),
                },
              ],
            ),
    );
  }
}
