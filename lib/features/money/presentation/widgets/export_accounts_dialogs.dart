// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/accounting_export_profile.dart';

/// The account dialogs for the three mapped exports (#669).
///
/// FEC, DATEV and Sage all post to a chart of accounts DesKilo does not
/// own. The rule they share, and the reason these dialogs exist at all:
/// **show the numbers before writing the file, never invent them behind
/// the owner\'s back.** Every wrong code has to be unbooked by hand, and
/// the person who unbooks it is not the person who tapped Export.
///
/// The shipped defaults are each country\'s standard chart — the PCG for
/// France, SKR03 for Germany, Sage\'s own nominal ranges for the UK — so
/// the common case is a glance and a confirm rather than four blank
/// fields nobody can fill in.

/// Asks which accounts the FEC will book to. A FEC is made of accounting
/// entries, so unlike SAF-T it cannot avoid account numbers — the honest
/// move is to show the ones about to be used and let them be corrected,
/// rather than inventing them behind the owner's back.
Future<FecAccounts?> showFecAccountsDialog(
  BuildContext context, {
  required FecAccounts initial,
}) {
  final l10n = context.l10n;
  final customers = TextEditingController(text: initial.customers);
  final revenue = TextEditingController(text: initial.revenue);
  final bank = TextEditingController(text: initial.bank);
  final vat = TextEditingController(text: initial.vat);
  final expenses = TextEditingController(text: initial.expenses);
  return showAppDialog<FecAccounts>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.fecAccountsTitle),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(
            l10n.fecAccountsIntro,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            key: const ValueKey('fec-account-customers'),
            controller: customers,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: l10n.fecAccountCustomers,
            ),
          ),
          TextField(
            key: const ValueKey('fec-account-revenue'),
            controller: revenue,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: l10n.fecAccountRevenue,
            ),
          ),
          TextField(
            key: const ValueKey('fec-account-vat'),
            controller: vat,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: l10n.fecAccountVat,
            ),
          ),
          TextField(
            key: const ValueKey('fec-account-bank'),
            controller: bank,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: l10n.bookRoleBank,
            ),
          ),
          TextField(
            key: const ValueKey('fec-account-expenses'),
            controller: expenses,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: l10n.fecAccountExpenses,
            ),
          ),
        ]),
      ),
      actions: [
        TextButton(
          key: const ValueKey('export-accounts-dialogs-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('fec-accounts-confirm'),
          onPressed: () => Navigator.of(context).pop(FecAccounts(
            reference: initial.reference,
            chartCountry: initial.chartCountry,
            journals: initial.journals,
            customers: customers.text.trim(),
            revenue: revenue.text.trim(),
            bank: bank.text.trim(),
            vat: vat.text.trim(),
            expenses: expenses.text.trim(),
          )),
          child: Text(l10n.commonSave),
        ),
      ],
    ),
  );
}

/// The DATEV batch\'s identity and accounts.
///
/// [consultantNumber] and [clientNumber] come from the accountant, and
/// they are REQUIRED: DATEV refuses an import whose numbers do not match
/// the target client. That refusal is the feature — it is what stops a
/// file landing in the wrong company\'s books — so the dialog cannot
/// default them to anything.
class DatevExportSettings {
  const DatevExportSettings({
    required this.accounts,
    required this.consultantNumber,
    required this.clientNumber,
    required this.accountLength,
    required this.debtorBase,
    required this.creditorBase,
    required this.costCentre,
    required this.voucherLinks,
    this.profileId,
    this.keep = false,
  });

  final DatevAccounts accounts;
  final String consultantNumber;
  final String clientNumber;

  /// The Sachkontenlänge of the accountant's chart; an unreadable entry is
  /// 0, which the export refuses with its own reason.
  final int accountLength;

  /// The Debitor of member counter 0.
  final int debtorBase;

  /// The Kreditor of supplier counter 0.
  final int creditorBase;

  /// KOST1 of a row whose document names no site.
  final String costCentre;

  /// Whether the invoice PDFs travel with the file, linked from each row.
  final bool voucherLinks;

  /// #4532 -- the profile the numbers were taken from; null = typed.
  final String? profileId;

  /// #4532 -- whether the numbers are kept for the profile (a new one, or the changed numbers of [profileId]).
  final bool keep;
}

/// #4532 -- a profile offered to the DATEV dialog: its issuer's name and the numbers it keeps.
typedef DatevProfileChoice = ({String id, String label, DatevProfileSettings settings});

/// #4532 -- the choice of the profile the numbers are taken from.
Widget _profileField(AppLocalizations l10n, ValueNotifier<String> chosen, List<DatevProfileChoice> profiles, void Function(String id) take) =>
    ValueListenableBuilder<String>(
      valueListenable: chosen,
      builder: (context, id, _) => AppDropdownField<String>(
        key: const ValueKey('datev-profile'),
        label: l10n.uxProfileSection,
        value: id,
        items: [('', l10n.datevProfileNone), for (final p in profiles) (p.id, p.label)],
        onChanged: (v) {
          if (v != null) take(v);
        },
      ),
    );

Future<DatevExportSettings?> showDatevAccountsDialog(
  BuildContext context, {
  required String costCentre,
  required DatevAccounts initial,
  List<DatevProfileChoice> profiles = const [],
  bool mayKeep = false,
}) {
  final l10n = context.l10n;
  final consultant = TextEditingController();
  final client = TextEditingController();
  // The customer side is each member's Debitor, numbered from their
  // member number: no collective account is asked.
  final revenue = TextEditingController(text: initial.revenue);
  final bank = TextEditingController(text: initial.bank);
  final expenses = TextEditingController(text: initial.expenses);
  // The accountant's chart decides these; the defaults are DATEV's own
  // (four-digit Sachkonten, the first Debitor of that length).
  final length = DatevFormatRules.accountLengths.$1;
  final accountLength = TextEditingController(text: '$length');
  final debtorBase = TextEditingController(
    text: '${DatevFormatRules.debtorRange(length).$1}',
  );
  final creditorBase = TextEditingController(
    text: '${DatevFormatRules.creditorRange(length).$1}',
  );
  final kost = TextEditingController(text: costCentre);
  final links = ValueNotifier(true);
  // #4532 -- the numbers are taken from a profile: the one picked, else the only one
  final chosen = ValueNotifier<String>(profiles.length == 1 ? profiles.first.id : '');
  final keep = ValueNotifier(false);
  void take(String id) {
    chosen.value = id;
    for (final p in profiles) {
      if (p.id != id) continue;
      consultant.text = p.settings.consultantNumber;
      client.text = p.settings.clientNumber;
      accountLength.text = '${p.settings.accountLength}';
      debtorBase.text = '${p.settings.debtorBase}';
      creditorBase.text = '${p.settings.creditorBase}';
      kost.text = p.settings.costCentre.isEmpty ? costCentre : p.settings.costCentre;
      links.value = p.settings.voucherLinks;
    }
  }

  if (profiles.length == 1) take(profiles.first.id);

  Widget field(
    String key,
    TextEditingController controller,
    String label, {
    TextInputType keyboardType = TextInputType.number,
  }) => TextField(
    key: ValueKey(key),
    controller: controller,
    keyboardType: keyboardType,
    decoration: InputDecoration(labelText: label),
  );

  return showAppDialog<DatevExportSettings>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.datevAccountsTitle),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(
            l10n.datevAccountsIntro,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          if (profiles.isNotEmpty) _profileField(l10n, chosen, profiles, take),
          field('datev-consultant', consultant,
              l10n.datevConsultantNumber),
          field('datev-client', client,
              l10n.datevClientNumber),
          const SizedBox(height: AppSpacing.md),
          field('datev-account-length', accountLength,
              l10n.datevAccountLength),
          field('datev-account-revenue', revenue,
              l10n.fecAccountRevenue),
          field('datev-account-bank', bank, l10n.bookRoleBank),
          field('datev-account-expenses', expenses,
              l10n.fecAccountExpenses),
          field('datev-debtor-base', debtorBase, l10n.datevDebtorBase),
          field('datev-creditor-base', creditorBase, l10n.datevCreditorBase),
          field('datev-cost-centre', kost, l10n.datevCostCentre,
              keyboardType: TextInputType.text),
          ValueListenableBuilder<bool>(
            valueListenable: links,
            builder: (context, on, _) => SwitchListTile(
              key: const ValueKey('datev-voucher-links'),
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.datevVoucherLinks),
              value: on,
              onChanged: (value) => links.value = value,
            ),
          ),
          if (mayKeep)
            ValueListenableBuilder<bool>(
              valueListenable: keep,
              builder: (context, on, _) => SwitchListTile(
                key: const ValueKey('datev-keep-profile'),
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.datevKeepProfile),
                subtitle: Text(l10n.datevKeepProfileHint),
                value: on,
                onChanged: (value) => keep.value = value,
              ),
            ),
        ]),
      ),
      actions: [
        TextButton(
          key: const ValueKey('export-accounts-dialogs-cancel-2'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('datev-accounts-confirm'),
          onPressed: () => Navigator.of(context).pop(DatevExportSettings(
            consultantNumber: consultant.text.trim(),
            clientNumber: client.text.trim(),
            accounts: DatevAccounts(
              reference: initial.reference,
              chartCountry: initial.chartCountry,
              chart: initial.chart,
              fiscalYearStart: initial.fiscalYearStart,
              revenue: revenue.text.trim(),
              bank: bank.text.trim(),
              expenses: expenses.text.trim(),
            ),
            accountLength: int.tryParse(accountLength.text.trim()) ?? 0,
            debtorBase: int.tryParse(debtorBase.text.trim()) ?? 0,
            creditorBase: int.tryParse(creditorBase.text.trim()) ?? 0,
            costCentre: kost.text.trim(),
            voucherLinks: links.value,
            profileId: chosen.value.isEmpty ? null : chosen.value,
            keep: mayKeep && keep.value,
          )),
          child: Text(l10n.commonSave),
        ),
      ],
    ),
  );
}

/// Sage\'s nominal codes. No consultant number here — Sage imports into
/// whichever company file is open, so the safeguard DATEV has does not
/// exist and the accountant is the one who checks.
Future<SageAccounts?> showSageAccountsDialog(
  BuildContext context, {
  required SageAccounts initial,
}) {
  final l10n = context.l10n;
  final debtors = TextEditingController(text: initial.debtors);
  final sales = TextEditingController(text: initial.sales);
  final bank = TextEditingController(text: initial.bank);
  final taxCode = TextEditingController(text: initial.taxCode);

  return showAppDialog<SageAccounts>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.sageAccountsTitle),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(
            l10n.sageAccountsIntro,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            key: const ValueKey('sage-account-debtors'),
            controller: debtors,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: l10n.fecAccountCustomers,
            ),
          ),
          TextField(
            key: const ValueKey('sage-account-sales'),
            controller: sales,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: l10n.fecAccountRevenue,
            ),
          ),
          TextField(
            key: const ValueKey('sage-account-bank'),
            controller: bank,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: l10n.bookRoleBank,
            ),
          ),
          TextField(
            key: const ValueKey('sage-tax-code'),
            controller: taxCode,
            decoration: InputDecoration(
              labelText: l10n.sageTaxCode,
            ),
          ),
        ]),
      ),
      actions: [
        TextButton(
          key: const ValueKey('export-accounts-dialogs-cancel-3'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('sage-accounts-confirm'),
          onPressed: () => Navigator.of(context).pop(SageAccounts(
            debtors: debtors.text.trim(),
            sales: sales.text.trim(),
            bank: bank.text.trim(),
            taxCode: taxCode.text.trim(),
            reference: initial.reference,
          )),
          child: Text(l10n.commonSave),
        ),
      ],
    ),
  );
}

/// Whether the SAF-T carries derived postings, and to which accounts
/// (#669).
///
/// [withPostings] false is a real answer, not a cancellation: a
/// documents-only SAF-T is the right file for an accountant who will do
/// their own mapping, and it is what this export produced before
/// postings existed. The dialog returning null means the owner backed
/// out, and nothing is written.
class SafTLedgerChoice {
  SafTLedgerChoice({required this.withPostings, required this.accounts});

  final bool withPostings;
  final FecAccounts accounts;
}

Future<SafTLedgerChoice?> showSafTLedgerDialog(
  BuildContext context, {
  required FecAccounts initial,
}) {
  final l10n = context.l10n;
  final customers = TextEditingController(text: initial.customers);
  final revenue = TextEditingController(text: initial.revenue);
  final bank = TextEditingController(text: initial.bank);
  final vat = TextEditingController(text: initial.vat);

  Widget field(String key, TextEditingController controller, String label) =>
      TextField(
        key: ValueKey(key),
        controller: controller,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label),
      );

  return showAppDialog<SafTLedgerChoice>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.saftLedgerTitle),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(
            l10n.saftLedgerIntro,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          field('saft-account-customers', customers,
              l10n.fecAccountCustomers),
          field('saft-account-revenue', revenue,
              l10n.fecAccountRevenue),
          field('saft-account-vat', vat, l10n.fecAccountVat),
          field('saft-account-bank', bank, l10n.bookRoleBank),
        ]),
      ),
      actions: [
        TextButton(
          key: const ValueKey('export-accounts-dialogs-cancel-4'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        TextButton(
          key: const ValueKey('saft-documents-only'),
          onPressed: () => Navigator.of(context).pop(
            SafTLedgerChoice(
              withPostings: false,
              accounts: initial,
            ),
          ),
          child: Text(l10n.saftDocumentsOnly),
        ),
        FilledButton(
          key: const ValueKey('saft-ledger-confirm'),
          onPressed: () => Navigator.of(context).pop(SafTLedgerChoice(
            withPostings: true,
            accounts: FecAccounts(
              reference: initial.reference,
              chartCountry: initial.chartCountry,
              journals: initial.journals,
              customers: customers.text.trim(),
              revenue: revenue.text.trim(),
              bank: bank.text.trim(),
              vat: vat.text.trim(),
            ),
          )),
          child: Text(l10n.saftWithPostings),
        ),
      ],
    ),
  );
}
