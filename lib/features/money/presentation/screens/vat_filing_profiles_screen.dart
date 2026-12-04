// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4533 -- Master data › VAT filing profiles: who files the VAT returns of the business in a country, with the day each set of facts
// applies from (the tax office, the country's tax number, the period, the Italian declarant, the Spanish flags). A row is never changed:
// opening one starts a new row from its facts and a day of its own; a row is retired and brought back. A return keeps the row it was
// prepared under.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/adaptive/page_measures.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_back_button.dart';
import '../../../../core/ui/kit/page_title.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/jurisdiction/installed_vat_filings.dart';
import '../../application/vat_filing_profile_commands.dart';
import '../../domain/vat_filing_profile.dart';
import '../../providers/bank_statement_providers.dart' show currentWorkspaceProvider;
import '../../providers/vat_filing_profile_providers.dart';

/// What the refusal of a change says.
String _problemText(AppLocalizations l10n, VatFilingProfileProblem problem) => switch (problem) {
  VatFilingProfileProblem.malformed => l10n.vatFilingProfileMalformed,
  VatFilingProfileProblem.facts => l10n.vatFilingProfileFactsInvalid,
  VatFilingProfileProblem.taken => l10n.vatFilingProfileTaken,
  VatFilingProfileProblem.failed => l10n.vatFilingProfileSaveFailed,
};

class VatFilingProfilesScreen extends ConsumerWidget {
  const VatFilingProfilesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    return Scaffold(
      appBar: AppBar(
        // #4618 -- a page reached by a link has a way back
        leading: PageBackButton.fallback(context),
        title: PageTitle(l10n.featureVatFilingProfilesTitle),
        actions: [HelpDot(l10n.featureVatFilingProfilesTitle, anchor: HelpAnchor.moneyVatFilingProfiles)],
      ),
      floatingActionButton: workspace == null
          ? null
          : FloatingActionButton.extended(
              key: const ValueKey('vat-filer-add'),
              onPressed: () => _Editor.open(context, ref, workspace.id, workspace.countryCode, null),
              icon: const Icon(Icons.add),
              label: Text(l10n.vatFilingProfileAdd),
            ),
      body: workspace == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              padding: AppSpacing.gutterAll,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: kFormColumnWidth),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(l10n.vatFilingProfilesSubtitle),
                      const FormGap(),
                      AsyncReadBody<List<VatFilingProfile>>.part(
                        value: ref.watch(vatFilingProfilesProvider(workspace.id)),
                        onRetry: () => ref.invalidate(vatFilingProfilesProvider(workspace.id)),
                        data: (all) => _Lists(workspaceId: workspace.id, businessCountry: workspace.countryCode, all: all),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

const _fOffice = 'office';
const _fOfficeCode = 'officeCode';
const _fTaxNumber = 'taxNumber';
const _fFiscalCode = 'fiscalCode';

/// The countries a VAT file exists for: the installed add-ons'.
List<String> _filingCountries() => [for (final f in installedVatFilings) f.descriptor.country];

/// What the sheet of a new row holds while it is open: from [from]'s facts when given, from [today].
class _Draft {
  _Draft({required String businessCountry, required DateTime today, VatFilerProfile? from, String? fromCountry})
    : country = fromCountry ?? (_filingCountries().contains(businessCountry) ? businessCountry : _filingCountries().first),
      validFrom = today,
      period = from?.period ?? '',
      role = from?.text(VatFilingFactKeys.declarantRole) ?? '',
      redeme = from?.flag(VatFilingFactKeys.monthlyRefund) ?? false,
      sii = from?.flag(VatFilingFactKeys.immediateSupply) ?? false,
      cash = from?.flag(VatFilingFactKeys.cashCriterionRecipient) ?? false,
      fields = FormControllers({
        _fOffice: from?.taxOffice ?? '',
        _fOfficeCode: from?.taxOfficeCode ?? '',
        _fTaxNumber: from?.taxNumber ?? '',
        _fFiscalCode: from?.text(VatFilingFactKeys.declarantFiscalCode) ?? '',
      });

  String country;
  DateTime validFrom;
  String period;
  String role;
  bool redeme;
  bool sii;
  bool cash;
  final FormControllers fields;

  /// What the country's file asks beyond the tax office and the period.
  Set<String> get asked => vatFilingOf(country)?.factsAsked ?? const <String>{};

  VatFilerProfile read() {
    final asked = this.asked;
    return VatFilerProfile(
      validFrom: DateTime(validFrom.year, validFrom.month, validFrom.day),
      taxOffice: fields.text(_fOffice).trim(),
      taxOfficeCode: fields.text(_fOfficeCode).trim(),
      taxNumber: asked.contains('taxNumber') ? fields.text(_fTaxNumber).trim() : '',
      period: period,
      facts: {
        if (asked.contains('italianDeclarant')) ...{
          VatFilingFactKeys.declarantFiscalCode: fields.text(_fFiscalCode).trim().toUpperCase(),
          VatFilingFactKeys.declarantRole: role,
        },
        if (asked.contains('spanishFacts')) ...{
          VatFilingFactKeys.monthlyRefund: redeme,
          VatFilingFactKeys.immediateSupply: sii,
          VatFilingFactKeys.cashCriterionRecipient: cash,
        },
      },
    );
  }
}

/// A switch of the sheet: [set] stores the answer, the sheet draws again.
Widget _switch(String key, String title, {required bool value, required ValueChanged<bool> set, required VoidCallback refresh}) => AppSwitchRow(
  key: ValueKey(key),
  title: title,
  value: value,
  onChanged: (v) {
    set(v);
    refresh();
  },
);

/// The fields of the sheet for [d]'s country: the tax office and the period always, the country's own facts beside them.
List<Widget> _draftFields(_Draft d, AppLocalizations l10n, VoidCallback refresh) {
  final asked = d.asked;
  final roles = vatFilingOf(d.country)?.factChoices['declarantRole'] ?? const <String>[];
  return [
    AppDropdownField<String>(
      key: const ValueKey('vat-filer-country'),
      label: l10n.workspaceCountryLabel,
      value: d.country,
      items: [for (final c in _filingCountries()) (c, c)],
      onChanged: (v) {
        d.country = v ?? d.country;
        refresh();
      },
    ),
    AppDateField(
      key: const ValueKey('vat-filer-from'),
      label: l10n.taxRefValidFrom,
      value: d.validFrom,
      onChanged: (r) {
        d.validFrom = r.date ?? d.validFrom;
        refresh();
      },
    ),
    AppTextField(key: const ValueKey('vat-filer-office'), controller: d.fields[_fOffice], label: l10n.vatFilingProfileTaxOffice),
    AppTextField(key: const ValueKey('vat-filer-office-code'), controller: d.fields[_fOfficeCode], label: l10n.vatFilingProfileTaxOfficeCode),
    AppDropdownField<String>(
      key: const ValueKey('vat-filer-period'),
      label: l10n.vatDeclPeriodField,
      value: d.period,
      items: [
        ('', l10n.vatFilingProfilePeriodBusiness),
        ('month', l10n.vatDeclPeriodMonth),
        ('quarter', l10n.vatDeclPeriodQuarter),
        ('annual', l10n.vatDeclPeriodAnnual),
      ],
      onChanged: (v) {
        d.period = v ?? '';
        refresh();
      },
    ),
    if (asked.contains('taxNumber'))
      AppTextField(key: const ValueKey('vat-filer-tax-number'), controller: d.fields[_fTaxNumber], label: l10n.vatDeclFilingTaxNumberField),
    if (asked.contains('italianDeclarant')) ...[
      AppTextField(key: const ValueKey('vat-filer-it-cf'), controller: d.fields[_fFiscalCode], label: l10n.vatDeclFilingItDeclarantCf),
      AppDropdownField<String>(
        key: const ValueKey('vat-filer-it-role'),
        label: l10n.vatDeclFilingItDeclarantRole,
        value: roles.contains(d.role) ? d.role : null,
        items: [for (final r in roles) (r, r)],
        onChanged: (v) {
          d.role = v ?? '';
          refresh();
        },
      ),
    ],
    if (asked.contains('spanishFacts')) ...[
      _switch('vat-filer-es-redeme', l10n.vatDeclFilingEsMonthlyRefund, value: d.redeme, set: (v) => d.redeme = v, refresh: refresh),
      _switch('vat-filer-es-sii', l10n.vatDeclFilingEsSii, value: d.sii, set: (v) => d.sii = v, refresh: refresh),
      _switch('vat-filer-es-cash', l10n.vatDeclFilingEsCashRecipient, value: d.cash, set: (v) => d.cash = v, refresh: refresh),
    ],
  ];
}

/// What the page does: the sheet of a new row, and the changes the cards make.
abstract final class _Editor {
  static Future<void> done(BuildContext context, WidgetRef ref, String workspaceId, VatFilingProfileProblem? problem) async {
    ref.invalidate(vatFilingProfilesProvider(workspaceId));
    if (problem != null && context.mounted) AppSnack.error(context, _problemText(context.l10n, problem));
  }

  /// A new row: from [from]'s facts when given (a row is never changed), from today.
  static Future<void> open(BuildContext context, WidgetRef ref, String workspaceId, String businessCountry, VatFilingProfile? from) async {
    final l10n = context.l10n;
    final commands = ref.read(vatFilingProfileCommandsProvider);
    final draft = _Draft(businessCountry: businessCountry, today: ref.read(clockProvider).now(), from: from?.facts, fromCountry: from?.countryCode);
    await showAppFormSheet(
      context,
      AppFormSheet(
        title: l10n.vatFilingProfileNewTitle,
        submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
        submitKey: const ValueKey('vat-filer-save'),
        onDispose: draft.fields.dispose,
        onSubmit: () async {
          final problem = await commands.save(workspaceId, countryCode: draft.country, facts: draft.read());
          ref.invalidate(vatFilingProfilesProvider(workspaceId));
          return problem == null ? null : _problemText(l10n, problem);
        },
        builder: (context, refresh) => _draftFields(draft, l10n, refresh),
      ),
    );
  }
}

class _Lists extends ConsumerWidget {
  const _Lists({required this.workspaceId, required this.businessCountry, required this.all});

  final String workspaceId;
  final String businessCountry;
  final List<VatFilingProfile> all;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final commands = ref.read(vatFilingProfileCommandsProvider);
    // the newest day first within a country
    final active = [for (final p in all) if (!p.retired) p]
      ..sort((a, b) => a.countryCode == b.countryCode ? b.facts.validFrom.compareTo(a.facts.validFrom) : a.countryCode.compareTo(b.countryCode));
    final retired = [for (final p in all) if (p.retired) p];
    if (active.isEmpty && retired.isEmpty) return Text(l10n.vatFilingProfilesEmpty, key: const ValueKey('vat-filers-none'));

    Future<void> retire(VatFilingProfile p, {required bool retired}) async {
      final problem = await commands.setRetired(workspaceId, p.id, retired: retired);
      if (context.mounted) await _Editor.done(context, ref, workspaceId, problem);
    }

    String title(VatFilingProfile p) => l10n.vatFilingProfileSummary(p.countryCode, format.date(p.facts.validFrom));
    String office(VatFilingProfile p) => p.facts.taxOffice.isEmpty ? l10n.vatFilingProfileNoOffice : p.facts.taxOffice;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final p in active)
          Card(
            key: ValueKey('vat-filer-${p.id}'),
            child: ListTile(
              key: ValueKey('vat-filer-open-${p.id}'),
              title: Text(title(p)),
              subtitle: Text(office(p)),
              onTap: () => _Editor.open(context, ref, workspaceId, businessCountry, p),
              trailing: IconButton(
                key: ValueKey('vat-filer-retire-${p.id}'),
                tooltip: l10n.expenseCategoryRetire,
                icon: const Icon(Icons.archive_outlined),
                onPressed: () => retire(p, retired: true),
              ),
            ),
          ),
        if (retired.isNotEmpty) ...[
          const FormGap.large(),
          Text(l10n.accountingExportProfileRetiredSection, style: Theme.of(context).textTheme.titleSmall),
          const FormGap.small(),
          for (final p in retired)
            Card(
              key: ValueKey('vat-filer-${p.id}'),
              child: ListTile(
                title: Text(title(p)),
                subtitle: Text(l10n.expenseCategoryRetiredMark),
                trailing: TextButton(
                  key: ValueKey('vat-filer-restore-${p.id}'),
                  onPressed: () => retire(p, retired: false),
                  child: Text(l10n.expenseCategoryRestore),
                ),
              ),
            ),
        ],
      ],
    );
  }
}
