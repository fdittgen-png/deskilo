// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The small form that asks what an hour is invoiced at: the rate of a member on the team, and the price of time that had none
// and is to be invoiced after all. A refusal of the server stands at the field, and what was typed stays.
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies, ExactDecimal;
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../application/project_actions.dart';
import '../application/project_refusal.dart';
import '../domain/project.dart';
import '../domain/project_amount.dart';
import '../domain/project_rules.dart';
import '../providers/project_providers.dart';
import 'project_price_vat.dart';
import 'project_words.dart';

/// The form's only field.
const _sell = 'sell';

/// What the form says: the [name] its keys begin with, its [title], what the price is for [above] the field where the page
/// around it does not name it, the button where it does more than save, the [help] under the field, whether a price is
/// [needed], and with [vat] whether the VAT is in it, which is asked then; without it the price is one before VAT.
typedef ProjectPriceWords = ({
  String name,
  String title,
  String? above,
  String? submit,
  String? help,
  bool needed,
  ProjectPriceVat? vat,
});

/// Whether the VAT is in the price a form asks for, as its switch says.
class ProjectPriceVat {
  bool gross = false;
}

/// Asks for the price of an hour with the [words], opened on the one that [stands]; unless one is needed, the
/// field may be left empty. [save] files it, and [failed] says why another refusal than one of the price came; true once it
/// is filed.
Future<bool> askProjectPrice(
  BuildContext context,
  ProjectPriceWords words, {
  required Future<void> Function(ProjectActions actions, String? sell) save,
  String Function(AppLocalizations l10n, Object error) failed = projectFailureText,
  ExactDecimal? stands,
  String? requestId,
}) {
  final l10n = context.l10n, saveLabel = MaterialLocalizations.of(context).saveButtonLabel;
  final vat = words.vat;
  final currency = appFormatOf(context).currencyCode, digits = Currencies.minorDigits(currency);
  final fields = FormControllers({_sell: stands == null ? '' : projectAmountText(stands)});
  var refused = const <String, String>{};
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: words.title,
      submitLabel: words.submit ?? saveLabel,
      submitKey: ValueKey('${words.name}-save'),
      onDispose: fields.dispose,
      validate: () => {
        if (projectFieldProblem(fields.text(_sell), optional: !words.needed, decimals: digits) case final problem?)
          _sell: projectProblemText(l10n, problem, decimals: digits),
      },
      refusedFields: () => refused,
      onSubmit: () {
        refused = const {};
        final typed = projectNumberText(fields.text(_sell));
        return guardSave(
          domain: 'projects',
          message: '${words.name} failed',
          requestId: requestId,
          saves: SavedTables(ref, const ['project_entries']),
          problem: (e) {
            if (projectRefusalOf(e) case (field: RefusedField.sell, reason: final said, digits: final most, entries: _)) {
              final reason = ProjectAmountRefusal.of(said);
              refused = {_sell: _refusedText(l10n, reason, most ?? 0)};
              // somebody else gave it one: the page behind the form does not show it yet
              if (reason == ProjectAmountRefusal.unexpected) unawaited(savedTo(ref, const ['project_entries']));
            }
            // the page behind the form still offers a project that somebody closed meanwhile
            if (projectClosed(e)) unawaited(savedTo(ref, const ['freelance_projects']));
            return failed(l10n, e);
          },
          action: () => save(ref.read(projectActionsProvider), typed.isEmpty ? null : typed),
        );
      },
      builder: (context, refresh) => [
        if (words.above case final above?) ...[Text(above, style: Theme.of(context).textTheme.titleSmall), const FormGap()],
        AppAmountField(
          key: ValueKey('${words.name}-field'),
          currency: currency,
          allowNegative: false,
          controller: fields[_sell],
          fieldKey: _sell,
          label: projectPriceLabel(l10n, hourly: true, gross: vat?.gross ?? false),
          helper: words.help,
        ),
        if (vat != null)
          ProjectPriceVatSwitch(
            key: ValueKey('${words.name}-vat'),
            name: words.name,
            known: const [],
            value: vat.gross,
            onChanged: (gross) {
              vat.gross = gross;
              refresh();
            },
          ),
      ],
    ),
  );
}

/// What stands at the field when the server refused the price for [reason]; it takes at most [digits] decimals.
String _refusedText(AppLocalizations l10n, ProjectAmountRefusal reason, int digits) => switch (reason) {
  ProjectAmountRefusal.missing => l10n.projectsRequired,
  ProjectAmountRefusal.unexpected => l10n.projectsPricedMeanwhile,
  ProjectAmountRefusal.tooLarge => l10n.projectsTooLarge,
  _ => projectProblemText(l10n, ProjectFieldProblem.amount, decimals: digits),
};

/// Asks for the price of the time [entry], which has none, and makes it billable with it; true once it is.
Future<bool> openProjectPrice(BuildContext context, String workspaceId, ProjectEntry entry) {
  final vat = ProjectPriceVat();
  return askProjectPrice(
    context,
    (
      name: 'project-price',
      title: context.l10n.projectsMakeBillable,
      above: projectEntryName(context.l10n, entry),
      submit: null,
      help: null,
      needed: true,
      vat: vat,
    ),
    save: (actions, sell) =>
        actions.setBillable(workspaceId, entry, billable: true, sell: sell, sellGross: vat.gross),
    failed: (l10n, e) => projectEventFailureText(l10n, e) ?? projectFailureText(l10n, e),
  );
}
