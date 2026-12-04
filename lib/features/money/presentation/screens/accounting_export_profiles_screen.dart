// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4532 -- Master data › Accounting export profiles: the numbers an accountant's file needs, kept once for each issuer instead of typed on
// every export. The owner adds one for an issuer (a site, or the business as a whole), changes its numbers, retires one and brings it back.
// Nothing is deleted; an export names the profile it started from.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/page_measures.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_back_button.dart';
import '../../../../core/ui/kit/page_title.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/accounting_export_profile_commands.dart';
import '../../domain/accounting_export_profile.dart';
import '../../providers/accounting_export_profile_providers.dart';
import '../../providers/bank_statement_providers.dart' show currentWorkspaceProvider;
import '../../providers/book_profile_providers.dart' show accountingSystemsScopeProvider;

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
    return Scaffold(
      appBar: AppBar(
        // #4618 -- a page reached by a link has a way back
        leading: PageBackButton.fallback(context),
        title: PageTitle(l10n.accountingExportProfilesTitle),
        actions: [HelpDot(l10n.accountingExportProfilesTitle, anchor: HelpAnchor.moneyAccountingExportProfiles)],
      ),
      floatingActionButton: workspace == null
          ? null
          : FloatingActionButton.extended(
              key: const ValueKey('export-profile-add'),
              onPressed: () => _Editor.open(context, ref, workspace.id, null),
              icon: const Icon(Icons.add),
              label: Text(l10n.accountingExportProfileAdd),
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
                      Text(l10n.accountingExportProfilesSubtitle),
                      const FormGap(),
                      AsyncReadBody<List<AccountingExportProfile>>.part(
                        value: ref.watch(accountingExportProfilesProvider(workspace.id)),
                        onRetry: () => ref.invalidate(accountingExportProfilesProvider(workspace.id)),
                        data: (all) => _Lists(workspaceId: workspace.id, workspaceName: workspace.name, all: all),
                      ),
                    ],
                  ),
                ),
              ),
            ),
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

/// What the page does: the sheet of a profile, and the changes the cards make.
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
    await showAppFormSheet(
      context,
      AppFormSheet(
        title: profile == null ? l10n.accountingExportProfileNewTitle : l10n.accountingExportProfileEditTitle,
        submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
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

class _Lists extends ConsumerWidget {
  const _Lists({required this.workspaceId, required this.workspaceName, required this.all});

  final String workspaceId;
  final String workspaceName;
  final List<AccountingExportProfile> all;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final commands = ref.read(accountingExportProfileCommandsProvider);
    final names = _issuerNames(ref, l10n);
    final active = [for (final p in all) if (!p.retired) p];
    final retired = [for (final p in all) if (p.retired) p];
    if (active.isEmpty && retired.isEmpty) return Text(l10n.accountingExportProfilesEmpty, key: const ValueKey('export-profiles-none'));

    Future<void> retire(AccountingExportProfile p, {required bool retired}) async {
      final problem = await commands.setRetired(workspaceId, p.id, retired: retired);
      if (context.mounted) await _Editor.done(context, ref, workspaceId, problem);
    }

    String summary(AccountingExportProfile p) =>
        l10n.accountingExportProfileSummary(p.settings.consultantNumber, p.settings.clientNumber);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final p in active)
          Card(
            key: ValueKey('export-profile-${p.id}'),
            child: ListTile(
              key: ValueKey('export-profile-open-${p.id}'),
              title: Text(names[p.siteId] ?? workspaceName),
              subtitle: Text(summary(p)),
              onTap: () => _Editor.open(context, ref, workspaceId, p),
              trailing: IconButton(
                key: ValueKey('export-profile-retire-${p.id}'),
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
              key: ValueKey('export-profile-${p.id}'),
              child: ListTile(
                title: Text(names[p.siteId] ?? workspaceName),
                subtitle: Text(l10n.expenseCategoryRetiredMark),
                trailing: TextButton(
                  key: ValueKey('export-profile-restore-${p.id}'),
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
