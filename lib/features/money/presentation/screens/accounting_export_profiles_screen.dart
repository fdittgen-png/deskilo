// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4532 -- Master data › Accounting export profiles: the numbers an accountant's file needs, kept once for each issuer instead of typed on
// every export. The owner adds one for an issuer (a site, or the business as a whole), changes its numbers, retires one and brings it back.
// Nothing is deleted; an export names the profile it started from.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/accounting_export_profile_commands.dart';
import '../../domain/accounting_export_profile.dart';
import '../../providers/accounting_export_profile_providers.dart';
import '../../providers/bank_statement_providers.dart' show currentWorkspaceProvider;
import '../../providers/book_profile_providers.dart' show accountingSystemsScopeProvider;
import '../widgets/ordered_names_table.dart';

/// What the refusal of a change says.
String _problemText(AppLocalizations l10n, AccountingExportProfileProblem problem) => switch (problem) {
  AccountingExportProfileProblem.consultantNumber => l10n.accountingExportProfileConsultantInvalid,
  AccountingExportProfileProblem.clientNumber => l10n.accountingExportProfileClientInvalid,
  AccountingExportProfileProblem.accountLength => l10n.accountingExportProfileAccountLengthInvalid,
  AccountingExportProfileProblem.accountBase => l10n.accountingExportProfileAccountBaseInvalid,
  AccountingExportProfileProblem.costCentre => l10n.accountingExportProfileCostCentreInvalid,
  AccountingExportProfileProblem.taken => l10n.accountingExportProfileTaken,
  AccountingExportProfileProblem.failed => l10n.accountingExportProfileSaveFailed,
};

class AccountingExportProfilesScreen extends ConsumerWidget {
  const AccountingExportProfilesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    // #4795 slice 3 -- a Records page: a profile per issuer in a table, the worded "New profile" in the bar
    return MasterListPage(
      title: l10n.accountingExportProfilesTitle,
      intro: l10n.accountingExportProfilesSubtitle,
      create: ListNew(
        key: const ValueKey('export-profile-add'),
        label: l10n.accountingExportProfileAdd,
        onPressed: workspace == null ? null : () => _Editor.open(context, ref, workspace.id, null),
      ),
      actions: [HelpDot(l10n.accountingExportProfilesTitle, anchor: MoneyHelpAnchor.moneyAccountingExportProfiles)],
      table: workspace == null
          ? const LoadingView()
          : _Profiles(workspaceId: workspace.id, workspaceName: workspace.name),
    );
  }
}

/// The issuer of a profile as the owner reads it: its site, or the business as a whole.
Map<String?, String> _issuerNames(WidgetRef ref, AppLocalizations l10n) => {
  null: l10n.accountingExportProfileWholeBusiness,
  ...ref.watch(accountingSystemsScopeProvider).issuers,
};

const _fConsultant = 'consultant';
const _fClient = 'client';
const _fLength = 'length';
const _fDebtor = 'debtor';
const _fCreditor = 'creditor';
const _fCost = 'cost';

/// What the page does: the sheet of a profile, and what the server refused of a change.
abstract final class _Editor {
  static Future<void> done(BuildContext context, WidgetRef ref, String workspaceId, AccountingExportProfileProblem? problem) async {
    ref.invalidate(accountingExportProfilesProvider(workspaceId));
    if (problem != null && context.mounted) AppSnack.error(context, _problemText(context.l10n, problem));
  }

  static Future<void> open(BuildContext context, WidgetRef ref, String workspaceId, AccountingExportProfile? profile) async {
    final l10n = context.l10n;
    final commands = ref.read(accountingExportProfileCommandsProvider);
    final names = _issuerNames(ref, l10n);
    final settings = profile?.settings ?? const DatevProfileSettings();
    final fields = FormControllers({
      _fConsultant: settings.consultantNumber,
      _fClient: settings.clientNumber,
      _fLength: '${settings.accountLength}',
      _fDebtor: '${settings.debtorBase}',
      _fCreditor: '${settings.creditorBase}',
      _fCost: settings.costCentre,
    });
    var issuer = profile?.siteId;
    var links = settings.voucherLinks;
    DatevProfileSettings read() => DatevProfileSettings(
      consultantNumber: fields.text(_fConsultant).trim(),
      clientNumber: fields.text(_fClient).trim(),
      accountLength: int.tryParse(fields.text(_fLength).trim()) ?? 0,
      debtorBase: int.tryParse(fields.text(_fDebtor).trim()) ?? -1,
      creditorBase: int.tryParse(fields.text(_fCreditor).trim()) ?? -1,
      costCentre: fields.text(_fCost).trim(),
      voucherLinks: links,
    );
    await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: profile == null ? l10n.accountingExportProfileNewTitle : l10n.accountingExportProfileEditTitle,
        submitLabel: MaterialLocalizations.of(ref.context).saveButtonLabel,
        submitKey: const ValueKey('export-profile-save'),
        onDispose: fields.dispose,
        onSubmit: () async {
          final problem = await commands.save(workspaceId, id: profile?.id, siteId: issuer, settings: read());
          ref.invalidate(accountingExportProfilesProvider(workspaceId));
          return problem == null ? null : _problemText(l10n, problem);
        },
        builder: (context, refresh) => [
          if (profile == null)
            AppDropdownField<String>(
              key: const ValueKey('export-profile-issuer'),
              label: l10n.accountingExportProfileIssuer,
              value: issuer ?? '',
              items: [for (final e in names.entries) (e.key ?? '', e.value)],
              onChanged: (v) {
                issuer = (v == null || v.isEmpty) ? null : v;
                refresh();
              },
            )
          else
            Text(l10n.labelWithValue(l10n.accountingExportProfileIssuer, names[profile.siteId] ?? l10n.accountingExportProfileWholeBusiness)),
          const FormGap(),
          AppTextField(key: const ValueKey('export-profile-consultant'), controller: fields[_fConsultant], label: l10n.datevConsultantNumber, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly]),
          AppTextField(key: const ValueKey('export-profile-client'), controller: fields[_fClient], label: l10n.datevClientNumber, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly]),
          AppTextField(key: const ValueKey('export-profile-length'), controller: fields[_fLength], label: l10n.datevAccountLength, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly]),
          AppTextField(key: const ValueKey('export-profile-debtor'), controller: fields[_fDebtor], label: l10n.datevDebtorBase, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly]),
          AppTextField(key: const ValueKey('export-profile-creditor'), controller: fields[_fCreditor], label: l10n.datevCreditorBase, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly]),
          AppTextField(key: const ValueKey('export-profile-cost'), controller: fields[_fCost], label: l10n.datevCostCentre),
          AppSwitchRow(
            key: const ValueKey('export-profile-links'),
            title: l10n.datevVoucherLinks,
            value: links,
            onChanged: (v) {
              links = v;
              refresh();
            },
          ),
        ],
      ),
    );
  }
}

/// The profiles as a records table: the issuer, its two numbers and whether retired; a row opens its profile.
class _Profiles extends ConsumerWidget {
  const _Profiles({required this.workspaceId, required this.workspaceName});

  final String workspaceId;
  final String workspaceName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final commands = ref.read(accountingExportProfileCommandsProvider);
    final names = _issuerNames(ref, l10n);
    final read = ref.watch(accountingExportProfilesProvider(workspaceId));
    String issuer(AccountingExportProfile p) => names[p.siteId] ?? workspaceName;
    Future<void> retire(AccountingExportProfile p, {required bool retired}) async {
      final problem = await commands.setRetired(workspaceId, p.id, retired: retired);
      if (context.mounted) await _Editor.done(context, ref, workspaceId, problem);
    }

    List<RecordAction<AccountingExportProfile>> actions(AccountingExportProfile p) =>
        retireActions(l10n, retired: p.retired, run: retire);
    return RecordsTable<AccountingExportProfile>(
      tableId: 'export-profiles',
      rows: read.recordRows,
      state: read.recordsState,
      error: read.error,
      onRetry: () => ref.invalidate(accountingExportProfilesProvider(workspaceId)),
      keyOf: (p) => p.id,
      searchText: (p) => '${issuer(p)} ${p.settings.consultantNumber} ${p.settings.clientNumber}',
      onOpen: (p) {
        if (!p.retired) unawaited(_Editor.open(context, ref, workspaceId, p));
      },
      empty: Center(child: Text(l10n.accountingExportProfilesEmpty, key: const ValueKey('export-profiles-none'))),
      chips: retiredChips(l10n, (p) => p.retired),
      columns: [
        RecordColumn(
          id: 'issuer',
          label: l10n.accountingExportProfileIssuer,
          flex: 3,
          hideable: false,
          sortKey: (p) => issuer(p).toLowerCase(),
          cell: (_, p) => Text(issuer(p), key: ValueKey('export-profile-open-${p.id}'), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'consultant',
          label: l10n.datevConsultantNumber,
          flex: 2,
          sortKey: (p) => p.settings.consultantNumber,
          cell: (_, p) => Text(p.settings.consultantNumber),
        ),
        RecordColumn(
          id: 'client',
          label: l10n.datevClientNumber,
          flex: 2,
          sortKey: (p) => p.settings.clientNumber,
          cell: (_, p) => Text(p.settings.clientNumber),
        ),
        RecordColumn(
          id: 'state',
          label: l10n.masterListState,
          staysBeside: false,
          cell: (_, p) => Text(p.retired ? l10n.expenseCategoryRetiredMark : ''),
        ),
      ],
      rowActions: actions,
      cardBuilder: (context, p) => RecordCard<AccountingExportProfile>(
        key: ValueKey('export-profile-open-${p.id}'),
        row: p,
        title: issuer(p),
        subtitle: p.retired
            ? l10n.expenseCategoryRetiredMark
            : l10n.accountingExportProfileSummary(p.settings.consultantNumber, p.settings.clientNumber),
        actions: actions(p),
        keyOf: (a) => ValueKey('export-profile-${a.id}-${p.id}'),
      ),
    );
  }
}
