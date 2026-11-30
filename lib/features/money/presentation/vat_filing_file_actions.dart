// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The filing-ready file of a prepared VAT return, where the workspace's
// country has one (see `vat_filing_files.dart`). The owner hands it to the
// channel that files it; nothing here transmits.
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/jurisdiction/installed_vat_filings.dart';
import '../application/save_vat_filing_file.dart';
import '../application/vat_filer_inputs.dart';
import '../domain/vat_filing_files.dart';
import '../domain/vat_filing_profile.dart';
import '../providers/vat_filing_profile_providers.dart';
import 'vat_filing_facts_dialogs.dart';

/// The words of each file button, by the id the add-on declares
/// (`VatFilingContribution.fileButtonId`): the add-on says which button, the
/// host says it in the reader's language.
final Map<String, String Function(AppLocalizations)> _fileButtonLabels = {
  'elster': (l10n) => l10n.vatDeclElster,
  'ediTva': (l10n) => l10n.vatDeclEdiTva,
  'mtdCsv': (l10n) => l10n.vatDeclMtdCsv,
  'mwstXml': (l10n) => l10n.vatDeclMwstXml,
  'gstQstCsv': (l10n) => l10n.vatDeclGstQstCsv,
  'aeat303': (l10n) => l10n.vatDeclAeat303,
  'lipeXml': (l10n) => l10n.vatDeclLipeXml,
};

/// The button's label for [country], or null where no file exists.
String? vatFilingFileLabel(AppLocalizations l10n, String? country) {
  final id = vatFilingOf(country)?.fileButtonId ?? '';
  return _fileButtonLabels[id]?.call(l10n);
}

/// #4533 -- the filing profiles of the business when the feature is on: every row (a return names its row even once retired), and how
/// the facts answered for a file are kept so the next file asks them no more.
typedef VatFilerSource = ({List<VatFilingProfile> profiles, Future<void> Function(String country, VatFilerProfile facts) keep});

/// The filing profiles of the current business while the feature is on; null when it is off (the file is stated for the business as
/// it stands and the facts are asked, as before). Kept answers refresh the list.
Future<VatFilerSource?> vatFilerSourceOf(WidgetRef ref) async {
  final ws = ref.read(currentWorkspaceProvider).value;
  if (ws == null || !ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.vatFilingProfiles)) return null;
  final profiles = await ref.read(vatFilingProfilesProvider(ws.id).future);
  final commands = ref.read(vatFilingProfileCommandsProvider);
  return (
    profiles: profiles,
    keep: (String country, VatFilerProfile facts) async {
      // a refusal only means the next file asks again: the file itself is still saved
      await commands.save(ws.id, countryCode: country, facts: facts);
      ref.invalidate(vatFilingProfilesProvider(ws.id));
    },
  );
}

/// Asks what the file still needs, then lets [save] write it.
/// #4533 -- with [filer], the file is stated for the party the return recorded and with the facts of the profile row it names; only
/// what that row lacks is asked, and a business with no row for its country keeps the answers from the period's first day. A filed return
/// that recorded no filer says so, and its facts are asked.
Future<void> exportVatFilingFile(
  BuildContext context,
  SaveVatFilingFile save,
  VatDeclaration declaration, {
  VatFilerSource? filer,
}) async {
  final l10n = context.l10n;
  final recorded = declaration.filer;
  final reference = save.reference;
  final party = filer != null && recorded != null && reference != null ? vatFilingPartyOf(recorded, reference: reference) : null;
  final country = save.country;
  final asked = vatFilingOf(country)?.factsAsked ?? const <String>{};
  final notRecorded = filer != null && declaration.isFiled && recorded == null;
  final row = filer == null || country == null
      ? null
      : (recorded?.profileId == null
            ? vatFilingProfileAt(filer.profiles, country, declaration.periodEnd)
            : filer.profiles.where((p) => p.id == recorded!.profileId).firstOrNull);
  if (notRecorded) AppSnack.info(context, l10n.vatFilingFactsNotRecorded);
  final kept = filer != null && !notRecorded && vatFilingFactsKept(asked, row?.facts);
  final facts = kept ? vatFilingFactsOf(row?.facts) : await _askFacts(context, l10n, save, initial: vatFilingFactsOf(row?.facts));
  if (facts == null || !context.mounted) return;
  if (filer != null && !notRecorded && row == null && country != null && asked.isNotEmpty) {
    await filer.keep(country, vatFilerProfileOf(facts, asked, validFrom: declaration.periodStart));
    if (!context.mounted) return;
  }
  await runGuarded(
    context,
    domain: 'money',
    message: 'vat filing file failed',
    errorText: l10n.commonSaveFailed,
    action: () async {
      final String? path;
      try {
        path = await save(declaration, facts: facts, as: party);
      } on VatFilingFileException catch (e, st) {
        TraceLogger.instance.warn(
          'money',
          'vat filing file refused: ${e.problem.name}',
          stackTrace: st,
        );
        if (!context.mounted) return;
        AppSnack.error(context, vatFilingProblemText(l10n, e.problem));
        return;
      }
      if (!context.mounted) return;
      AppSnack.success(context, l10n.commonSavedTo(path ?? ''), replace: true);
    },
  );
}

/// The sentence that says why a filing file or a register was refused.
String vatFilingProblemText(AppLocalizations l10n, VatFilingFileProblem p) =>
    switch (p) {
      VatFilingFileProblem.period => l10n.vatDeclFilingPeriod,
      VatFilingFileProblem.taxNumber => l10n.vatDeclFilingTaxNumber,
      VatFilingFileProblem.vatNumber => l10n.vatDeclFilingVatNumber,
      VatFilingFileProblem.uid => l10n.vatDeclFilingUid,
      VatFilingFileProblem.businessNumber => l10n.vatDeclFilingBn,
      VatFilingFileProblem.fiscalCode => l10n.vatDeclFilingFiscalCode,
      VatFilingFileProblem.declarant => l10n.vatDeclFilingDeclarant,
      VatFilingFileProblem.unmappedBox => l10n.vatDeclFilingUnmappedBox,
      VatFilingFileProblem.negativeAmount => l10n.vatDeclFilingNegative,
      VatFilingFileProblem.annualVolume => l10n.vatDeclFilingAnnualVolume,
      VatFilingFileProblem.exoneratedBySii => l10n.vatRegister347Sii,
    };

/// What the file of [save]'s country asks beyond the settings (the add-on
/// declares which facts, the host asks them); null when the person cancelled.
Future<VatFilingFacts?> _askFacts(
  BuildContext context,
  AppLocalizations l10n,
  SaveVatFilingFile save, {
  VatFilingFacts initial = const VatFilingFacts(),
}) {
  final asked = vatFilingOf(save.country)?.factsAsked ?? const <String>{};
  if (asked.contains('taxNumber')) {
    // The Steuernummer is not the VAT id a registered space keeps.
    return _askTaxNumber(context, l10n, initial.taxNumber.isNotEmpty ? initial.taxNumber : save.party?.legalId ?? '').then(
      (number) => number == null ? null : VatFilingFacts(taxNumber: number),
    );
  }
  if (asked.contains('spanishFacts')) {
    return askSpanishFilingFacts(context, l10n, initial: initial);
  }
  if (asked.contains('italianDeclarant')) {
    return askItalianDeclarant(
      context,
      l10n,
      roles: vatFilingOf(save.country)?.factChoices['declarantRole'] ?? const [],
      initial: initial,
    );
  }
  return Future.value(const VatFilingFacts());
}

/// Asks the Steuernummer the ELSTER file names; null when cancelled.
Future<String?> _askTaxNumber(
  BuildContext context,
  AppLocalizations l10n,
  String initial,
) => showDialog<String>(
  context: context,
  builder: (context) => _TaxNumberDialog(l10n: l10n, initial: initial),
);

class _TaxNumberDialog extends StatefulWidget {
  const _TaxNumberDialog({required this.l10n, required this.initial});

  final AppLocalizations l10n;
  final String initial;

  @override
  State<_TaxNumberDialog> createState() => _TaxNumberDialogState();
}

class _TaxNumberDialogState extends State<_TaxNumberDialog> {
  late final TextEditingController _number = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    return AlertDialog(
      title: Text(l10n.vatDeclElster),
      content: AppTextField(
        key: const ValueKey('vat-filing-tax-number'),
        controller: _number,
        fieldKey: 'taxNumber',
        autofocus: true,
        label: l10n.vatDeclFilingTaxNumberField,
      ),
      actions: [
        TextButton(
          key: const ValueKey('vat-filing-tax-number-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('vat-filing-tax-number-ok'),
          onPressed: () => Navigator.of(context).pop(_number.text.trim()),
          child: Text(l10n.vatDeclElster),
        ),
      ],
    );
  }
}
