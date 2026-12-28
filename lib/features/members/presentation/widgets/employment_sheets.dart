// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheets that change an employment: add or correct terms, end it, state the bank account. Each keeps what was typed
// while it is open and says a refusal in place. One intent is sent under one request id, however often it is tried. When
// somebody else wrote a revision in the meantime, the employment is read again and the next try follows that one.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/parties/roles_left_seam.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/currency_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/field_pair.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/employment_commands.dart';
import '../../domain/employment.dart';
import '../../domain/employment_overview.dart';
import '../../domain/employment_repository.dart' show EmploymentChange;
import '../../providers/employment_providers.dart';
import '../employment_words.dart';

/// The table the terms are kept in, and the one of the accounts: what a page reads again after a change.
const _termsTable = 'employment_terms';
const _accountTable = 'employee_bank_revisions';

/// One command, given what the change carries.
typedef _Send = Future<int> Function(EmploymentCommands commands, EmploymentChange change);

/// The fields of the two forms by name: the same name finds the text and the place its problem is said at.
enum _Field { first, last, amount, currency, basis, due, number, holder, iban, bic }

/// The text typed in a field.
extension on FormControllers {
  TextEditingController of(_Field field) => this[field.name];
}

/// What one open sheet keeps across its tries: the employment as last read, the revision its change follows and the
/// request id of what was typed.
class _Attempt {
  _Attempt(this.place, this.read, {required this.table, required this.revisionOf});

  final EmploymentKey place;
  final String table;

  /// The revision a change of this kind follows.
  final int? Function(Employment) revisionOf;

  /// The employment the sheet speaks about. It moves only when the server said that it changed: a try whose answer was
  /// lost must be sent again exactly as it was, or it could be written twice.
  Employment read;
  final _intent = SameIntent();

  /// Sends [send] for the content [typed]; null once it is saved, else the sentence the sheet shows.
  Future<String?> submit(WidgetRef ref, List<Object?> typed, _Send send, {required String done}) async {
    final l10n = ref.context.l10n;
    final follows = revisionOf(read) ?? 0;
    // every field is one line, so a line end never stands inside one
    final requestId = _intent.idFor([follows, ...typed].join('\n'));
    var changed = false;
    final problem = await guardSave(
      domain: 'members',
      message: 'save employment failed',
      requestId: requestId,
      saves: SavedTables(ref, [table]),
      action: () {
        final commands = ref.read(employmentCommandsProvider(place));
        return send(commands, commands.change(follows: follows, requestId: requestId));
      },
      problem: (error) {
        changed = employmentChangedMeanwhile(error);
        return employmentProblem(l10n, error);
      },
    );
    if (!ref.context.mounted) return problem;
    if (changed) {
      await savedTo(ref, [table]);
      if (ref.context.mounted) read = ref.read(employmentOfProvider(place)).settled ?? read;
    } else if (problem == null) {
      AppSnack.success(ref.context, done);
    }
    return problem;
  }
}

/// What is typed in the sheet of one term: its days, and what the pay office is told.
class _TermDraft {
  _TermDraft(BuildContext context, this.term, {required String currency})
    : _currency = currency,
      l10n = context.l10n,
      format = appFormatOf(context),
      first = term?.validFrom,
      last = term?.validUntil == null ? null : dayBefore(term!.validUntil!),
      fields = FormControllers({
        _Field.amount.name: switch (term?.pay.monthlyAmountMinor) {
          null => '',
          final minor => amountInputText(minor, currency: currency, locale: appFormatOf(context).locale),
        },
        _Field.currency.name: currency,
        _Field.basis.name: term?.pay.basis ?? '',
        _Field.due.name: '${term?.pay.dueDay ?? ''}',
        _Field.number.name: term?.pay.employeeNumber ?? '',
      });

  /// The term that is corrected; null when one is added.
  final EmploymentTerm? term;
  final AppLocalizations l10n;
  final AppFormat format;
  final FormControllers fields;

  /// The last currency that is one.
  String _currency;
  DateTime? first;
  DateTime? last;

  /// Whether a first day must be stated: a start nobody knows may stay unknown in a correction.
  bool get needsFirst => term == null || term!.validFrom != null;

  /// The currency the amount is read in: the one typed, or the one before while somebody is still typing it.
  String get currency {
    final typed = fields.of(_Field.currency).text.trim().toUpperCase();
    return Currencies.isKnown(typed) ? _currency = typed : _currency;
  }

  int? get _dueDay => int.tryParse(fields.of(_Field.due).text.trim());

  /// The amount typed, or null for an empty field and for one that is no amount.
  int? get _minor {
    final text = fields.of(_Field.amount).text.trim();
    return text.isEmpty
        ? null
        : format.readAmount(text, currency: currency, allowNegative: false).minor;
  }

  /// The pay as typed; without an amount there is no currency either.
  EmploymentPay get pay => EmploymentPay(
    monthlyAmountMinor: _minor,
    currencyCode: _minor == null ? null : currency,
    basis: fields.of(_Field.basis).text.trim(),
    dueDay: _dueDay,
    employeeNumber: fields.of(_Field.number).text.trim(),
  );

  /// What stands in the way of sending, by field.
  Map<String, String> problems() {
    final (from, to, due) = (first, last, _dueDay);
    return {
      if (needsFirst && from == null) _Field.first.name: l10n.employmentDayMissing,
      if (from != null && to != null && to.isBefore(from)) _Field.last.name: l10n.employmentRefusedDates,
      if (fields.of(_Field.amount).text.trim().isNotEmpty && _minor == null) _Field.amount.name: l10n.employmentRefusedAmount,
      if (fields.of(_Field.amount).text.trim().isNotEmpty && !Currencies.isKnown(fields.of(_Field.currency).text))
        _Field.currency.name: l10n.employmentRefusedAmount,
      if (fields.of(_Field.due).text.trim().isNotEmpty && (due == null || due < 1 || due > 31))
        _Field.due.name: l10n.employmentDueDayWrong,
    };
  }

  /// The two days, and under them what new terms do to the open ones of [read].
  List<Widget> days(Employment read, VoidCallback refresh) {
    final from = first;
    final ends = term == null && from != null && read.openBefore(from) != null;
    return [
      FieldPair(
        labels: (l10n.bookPeriodsFrom, l10n.bookPeriodsTo),
        minRoom: FieldPairMetrics.pairMinWidth,
        first: AppDateField(
          key: const ValueKey('employment-first'),
          label: l10n.bookPeriodsFrom,
          fieldKey: _Field.first.name,
          value: first,
          isRequired: needsFirst,
          onChanged: (day) {
            first = day.date;
            refresh();
          },
        ),
        second: AppDateField(
          key: const ValueKey('employment-last'),
          label: l10n.bookPeriodsTo,
          helper: l10n.employmentLastDayHelper,
          fieldKey: _Field.last.name,
          value: last,
          onChanged: (day) {
            last = day.date;
            refresh();
          },
        ),
      ),
      if (ends) ...[
        const FormGap.small(),
        Text(
          l10n.employmentEndsOpen(format.dates(DateShape.date).format(dayBefore(from))),
          key: const ValueKey('employment-ends-open'),
        ),
      ],
    ];
  }

  /// The fields of what the pay office is told.
  List<Widget> payFields(VoidCallback refresh) => [
    FieldPair(
      labels: (l10n.employmentAmount, l10n.employmentCurrency),
      minRoom: FieldPairMetrics.pairMinWidth,
      first: AppAmountField(
        key: const ValueKey('employment-amount'),
        controller: fields.of(_Field.amount),
        label: l10n.employmentAmount,
        helper: l10n.employmentAmountHelper,
        fieldKey: _Field.amount.name,
        currency: currency,
        allowNegative: false,
      ),
      second: CurrencyField(
        controller: fields.of(_Field.currency),
        label: l10n.employmentCurrency,
        fieldKey: _Field.currency.name,
        textKey: const ValueKey('employment-currency'),
        onChanged: (_) => refresh(),
      ),
    ),
    const FormGap(),
    AppTextField(
      key: const ValueKey('employment-basis'),
      controller: fields.of(_Field.basis),
      label: l10n.employmentBasis,
      helper: l10n.employmentBasisHelper,
    ),
    const FormGap(),
    AppTextField(
      key: const ValueKey('employment-due'),
      controller: fields.of(_Field.due),
      label: l10n.employmentDueDay,
      fieldKey: _Field.due.name,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    ),
    const FormGap(),
    AppTextField(
      key: const ValueKey('employment-number'),
      controller: fields.of(_Field.number),
      label: l10n.employmentNumber,
    ),
  ];
}

/// Adds terms to the employment [read] at [place], or corrects [term]. True once it is saved.
Future<bool> showEmploymentTermSheet(
  BuildContext context, {
  required EmploymentKey place,
  required Employment read,
  EmploymentTerm? term,
}) {
  final l10n = context.l10n;
  final attempt = _Attempt(place, read, table: _termsTable, revisionOf: (e) => e.revision);
  final draft = _TermDraft(context, term, currency: term?.pay.currencyCode ?? appFormatOf(context).currencyCode);
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: term == null ? l10n.employmentAdd : l10n.employmentCorrect,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('employment-term-save'),
      onDispose: draft.fields.dispose,
      validate: draft.problems,
      onSubmit: () {
        final (first, last, pay) = (draft.first, draft.last, draft.pay);
        return attempt.submit(
          ref,
          [term?.id, first, last, pay.monthlyAmountMinor, pay.currencyCode, pay.basis, pay.dueDay, pay.employeeNumber],
          (commands, change) => commands.saveTerm(
            change,
            termId: term?.id,
            firstDay: first,
            lastDay: last,
            pay: pay,
          ),
          done: l10n.employmentSaved,
        );
      },
      builder: (context, refresh) => [
        ...draft.days(attempt.read, refresh),
        const FormGap(),
        ...draft.payFields(refresh),
      ],
    ),
  );
}

/// Ends the employment [read] at [place] after a day, and says beforehand what that takes back, and which roles of the
/// person are [left]. True once it is saved.
Future<bool> showEmploymentEndSheet(
  BuildContext context, {
  required EmploymentKey place,
  required Employment read,
  RolesLeft? left,
}) {
  final l10n = context.l10n;
  final attempt = _Attempt(place, read, table: _termsTable, revisionOf: (e) => e.revision);
  DateTime? last;
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.employmentEnd,
      submitLabel: l10n.employmentEnd,
      submitKey: const ValueKey('employment-end-save'),
      validate: () => {if (last == null) _Field.last.name: l10n.employmentDayMissing},
      onSubmit: () => attempt.submit(
        ref,
        ['end', last],
        (commands, change) => commands.end(change, lastDay: last!),
        done: l10n.employmentSaved,
      ),
      builder: (context, refresh) {
        final words = EmploymentWords(context, filmed: false);
        return [
          Text(l10n.employmentEndLead),
          const FormGap(),
          AppDateField(
            key: const ValueKey('employment-end-last'),
            label: l10n.bookPeriodsTo,
            fieldKey: _Field.last.name,
            value: last,
            isRequired: true,
            onChanged: (day) {
              last = day.date;
              refresh();
            },
          ),
          if (last case final day?)
            for (final term in attempt.read.takenBackAfter(day)) ...[
              const FormGap.small(),
              Text(
                l10n.employmentEndTakesBack(words.line(term)),
                key: ValueKey('employment-end-takes-back-${term.id}'),
              ),
            ],
          if (left != null) ...[const FormGap(), left.section()],
        ];
      },
    ),
  );
}

/// States the bank account of the employment [read] at [place], or that there is none any more. True once it is saved.
Future<bool> showEmployeeAccountSheet(BuildContext context, {required EmploymentKey place, required Employment read}) {
  final l10n = context.l10n;
  final attempt = _Attempt(place, read, table: _accountTable, revisionOf: (e) => e.accountRevision);
  final account = read.account;
  final fields = FormControllers({
    _Field.holder.name: account?.holder ?? '',
    _Field.iban.name: account?.iban ?? '',
    _Field.bic.name: account?.bic ?? '',
  });
  var none = false;
  String typed(_Field field) => none ? '' : fields.of(field).text.trim();
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.employmentAccountEdit,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('employment-account-save'),
      onDispose: fields.dispose,
      // three empty fields would say that there is no account: that is asked for by its own switch
      validate: () => {if (!none && typed(_Field.iban).isEmpty) _Field.iban.name: l10n.employmentIbanMissing},
      onSubmit: () => attempt.submit(
        ref,
        ['account', typed(_Field.holder), typed(_Field.iban), typed(_Field.bic)],
        (commands, change) => commands.saveAccount(
          change,
          holder: typed(_Field.holder),
          iban: typed(_Field.iban),
          bic: typed(_Field.bic),
        ),
        done: l10n.employmentAccountSaved,
      ),
      builder: (context, refresh) => [
        for (final (field, label) in [
          (_Field.holder, l10n.employmentHolder),
          (_Field.iban, l10n.suppliersBankIban),
          (_Field.bic, l10n.employmentBic),
        ]) ...[
          AppTextField(
            key: ValueKey('employment-${field.name}'),
            controller: fields.of(field),
            label: label,
            fieldKey: field.name,
            enabled: !none,
          ),
          const FormGap(),
        ],
        if (attempt.read.accountGiven)
          AppSwitchRow(
            key: const ValueKey('employment-no-account'),
            value: none,
            title: l10n.employmentNoAccount,
            onChanged: (on) {
              none = on;
              refresh();
            },
          ),
      ],
    ),
  );
}
