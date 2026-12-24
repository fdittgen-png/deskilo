// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheets that change an employment: add or correct terms, end it, state the bank account. Each keeps what was typed
// while it is open and says a refusal in place. One intent is sent under one request id, however often it is tried. When
// somebody else wrote a revision in the meantime, the employment is read again and the next try follows that one.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/currency_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/employment.dart';
import '../../domain/employment_overview.dart';
import '../../domain/employment_repository.dart';
import '../../providers/employment_providers.dart';
import '../employment_words.dart';

/// The table the terms are kept in, and the one of the accounts: what a page reads again after a change.
const _termsTable = 'employment_terms';
const _accountTable = 'employee_bank_revisions';

/// One command, given what the change carries.
typedef _Send = Future<int> Function(EmploymentRepository repository, EmploymentChange change);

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
      action: () => send(
        ref.read(employmentRepositoryProvider),
        EmploymentChange(memberId: place.memberId, follows: follows, requestId: requestId),
      ),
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
        'amount': switch (term?.pay.monthlyAmountMinor) {
          null => '',
          final minor => amountInputText(minor, currency: currency, locale: appFormatOf(context).locale),
        },
        'currency': currency,
        'basis': term?.pay.basis ?? '',
        'due': '${term?.pay.dueDay ?? ''}',
        'number': term?.pay.employeeNumber ?? '',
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
    final typed = fields['currency'].text.trim().toUpperCase();
    return Currencies.isKnown(typed) ? _currency = typed : _currency;
  }

  int? get _dueDay => int.tryParse(fields['due'].text.trim());

  /// The amount typed, or null for an empty field and for one that is no amount.
  int? get _minor {
    final text = fields['amount'].text.trim();
    return text.isEmpty
        ? null
        : format.readAmount(text, currency: currency, allowNegative: false).minor;
  }

  /// The pay as typed; without an amount there is no currency either.
  EmploymentPay get pay => EmploymentPay(
    monthlyAmountMinor: _minor,
    currencyCode: _minor == null ? null : currency,
    basis: fields['basis'].text.trim(),
    dueDay: _dueDay,
    employeeNumber: fields['number'].text.trim(),
  );

  /// What stands in the way of sending, by field.
  Map<String, String> problems() {
    final (from, to, due) = (first, last, _dueDay);
    return {
      if (needsFirst && from == null) 'first': l10n.employmentDayMissing,
      if (from != null && to != null && to.isBefore(from)) 'last': l10n.employmentRefusedDates,
      if (fields['amount'].text.trim().isNotEmpty && _minor == null) 'amount': l10n.employmentRefusedAmount,
      if (fields['amount'].text.trim().isNotEmpty && !Currencies.isKnown(fields['currency'].text))
        'currency': l10n.employmentRefusedAmount,
      if (fields['due'].text.trim().isNotEmpty && (due == null || due < 1 || due > 31))
        'due': l10n.employmentDueDayWrong,
    };
  }

  /// The two days, and under the first one what new terms do to the open ones of [read].
  List<Widget> days(Employment read, VoidCallback refresh) {
    final from = first;
    final ends = term == null && from != null && read.openBefore(from) != null;
    return [
      AppDateField(
        key: const ValueKey('employment-first'),
        label: l10n.employmentFirstDay,
        fieldKey: 'first',
        value: first,
        isRequired: needsFirst,
        onChanged: (day) {
          first = day.date;
          refresh();
        },
      ),
      if (ends) ...[
        const FormGap.small(),
        Text(
          l10n.employmentEndsOpen(format.dates(DateShape.date).format(dayBefore(from))),
          key: const ValueKey('employment-ends-open'),
        ),
      ],
      const FormGap(),
      AppDateField(
        key: const ValueKey('employment-last'),
        label: l10n.employmentLastDay,
        helper: l10n.employmentLastDayHelper,
        fieldKey: 'last',
        value: last,
        onChanged: (day) {
          last = day.date;
          refresh();
        },
      ),
    ];
  }

  /// The fields of what the pay office is told.
  List<Widget> payFields(VoidCallback refresh) => [
    AppAmountField(
      key: const ValueKey('employment-amount'),
      controller: fields['amount'],
      label: l10n.employmentAmount,
      helper: l10n.employmentAmountHelper,
      fieldKey: 'amount',
      currency: currency,
      allowNegative: false,
    ),
    const FormGap(),
    CurrencyField(
      controller: fields['currency'],
      label: l10n.employmentCurrency,
      fieldKey: 'currency',
      textKey: const ValueKey('employment-currency'),
      onChanged: (_) => refresh(),
    ),
    const FormGap(),
    AppTextField(
      key: const ValueKey('employment-basis'),
      controller: fields['basis'],
      label: l10n.employmentBasis,
      helper: l10n.employmentBasisHelper,
    ),
    const FormGap(),
    AppTextField(
      key: const ValueKey('employment-due'),
      controller: fields['due'],
      label: l10n.employmentDueDay,
      fieldKey: 'due',
      keyboardType: TextInputType.number,
    ),
    const FormGap(),
    AppTextField(
      key: const ValueKey('employment-number'),
      controller: fields['number'],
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
        final (first, pay) = (draft.first, draft.pay);
        final until = draft.last == null ? null : dayAfter(draft.last!);
        return attempt.submit(
          ref,
          [term?.id, first, until, pay.monthlyAmountMinor, pay.currencyCode, pay.basis, pay.dueDay, pay.employeeNumber],
          (repository, change) => repository.saveTerm(
            place.workspaceId,
            change,
            termId: term?.id,
            validFrom: first,
            validUntil: until,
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

/// Ends the employment [read] at [place] after a day, and says beforehand what that takes back. True once it is saved.
Future<bool> showEmploymentEndSheet(BuildContext context, {required EmploymentKey place, required Employment read}) {
  final l10n = context.l10n;
  final attempt = _Attempt(place, read, table: _termsTable, revisionOf: (e) => e.revision);
  DateTime? last;
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.employmentEnd,
      submitLabel: l10n.employmentEnd,
      submitKey: const ValueKey('employment-end-save'),
      validate: () => {if (last == null) 'last': l10n.employmentDayMissing},
      onSubmit: () => attempt.submit(
        ref,
        ['end', last],
        (repository, change) => repository.end(place.workspaceId, change, until: dayAfter(last!)),
        done: l10n.employmentSaved,
      ),
      builder: (context, refresh) {
        final words = EmploymentWords(context, filmed: false);
        return [
          Text(l10n.employmentEndLead),
          const FormGap(),
          AppDateField(
            key: const ValueKey('employment-end-last'),
            label: l10n.employmentLastDay,
            fieldKey: 'last',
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
    'holder': account?.holder ?? '',
    'iban': account?.iban ?? '',
    'bic': account?.bic ?? '',
  });
  var none = false;
  String typed(String field) => none ? '' : fields[field].text.trim();
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.employmentAccountEdit,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('employment-account-save'),
      onDispose: fields.dispose,
      // three empty fields would say that there is no account: that is asked for by its own switch
      validate: () => {if (!none && typed('iban').isEmpty) 'iban': l10n.employmentIbanMissing},
      onSubmit: () => attempt.submit(
        ref,
        ['account', typed('holder'), typed('iban'), typed('bic')],
        (repository, change) => repository.saveAccount(
          place.workspaceId,
          change,
          holder: typed('holder'),
          iban: typed('iban'),
          bic: typed('bic'),
        ),
        done: l10n.employmentAccountSaved,
      ),
      builder: (context, refresh) => [
        for (final (field, label) in [
          ('holder', l10n.employmentHolder),
          ('iban', l10n.employmentIban),
          ('bic', l10n.employmentBic),
        ]) ...[
          AppTextField(
            key: ValueKey('employment-$field'),
            controller: fields[field],
            label: label,
            fieldKey: field,
            enabled: !none,
          ),
          const FormGap(),
        ],
        if (attempt.read.accountGiven)
          SwitchListTile(
            key: const ValueKey('employment-no-account'),
            contentPadding: EdgeInsets.zero,
            value: none,
            title: Text(l10n.employmentNoAccount),
            onChanged: (on) {
              none = on;
              refresh();
            },
          ),
      ],
    ),
  );
}
