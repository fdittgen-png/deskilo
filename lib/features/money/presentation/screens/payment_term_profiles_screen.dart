// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4522 -- Master data › Payment-term profiles: when the business's invoices and bills fall due. The owner adds a profile, changes
// one, makes one the default and retires one that is no longer used (it stays on whoever names it, and can be brought back). The
// default is never retired; nothing is deleted.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/payment_term_profile_commands.dart';
import '../../domain/payment_term_profile.dart';
import '../../providers/bank_statement_providers.dart'
    show currentWorkspaceProvider;
import '../../providers/payment_term_profile_providers.dart';
import '../payment_term_profile_names.dart';

/// What the refusal of a change says.
String _problemText(
  AppLocalizations l10n,
  PaymentTermProfileProblem problem,
) => switch (problem) {
  PaymentTermProfileProblem.nameTaken => l10n.paymentTermProfileNameTaken,
  PaymentTermProfileProblem.nameRequired => l10n.paymentTermProfileNameRequired,
  PaymentTermProfileProblem.daysInvalid => l10n.paymentTermProfileDaysInvalid,
  PaymentTermProfileProblem.discountInvalid =>
    l10n.paymentTermProfileDiscountInvalid,
  PaymentTermProfileProblem.defaultRetired =>
    l10n.paymentTermProfileDefaultRetired,
  PaymentTermProfileProblem.failed => l10n.paymentTermProfileSaveFailed,
};

class PaymentTermProfilesScreen extends ConsumerWidget {
  const PaymentTermProfilesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    // #4795 slice 3 -- a Records page: the profiles in a table, the worded "New profile" in the bar
    return MasterListPage(
      title: l10n.paymentTermProfilesTitle,
      intro: l10n.paymentTermProfilesSubtitle,
      create: ListNew(
        key: const ValueKey('payment-term-profile-add'),
        label: l10n.paymentTermProfileAdd,
        onPressed: workspace == null
            ? null
            : () => _Editor.open(context, ref, workspace.id, workspace.currencyCode, null),
      ),
      actions: [HelpDot(l10n.paymentTermProfilesTitle, anchor: MoneyHelpAnchor.moneyPaymentTermProfiles)],
      table: workspace == null
          ? const LoadingView()
          : _Profiles(workspaceId: workspace.id, currency: workspace.currencyCode),
    );
  }
}

// the fields of the sheet, and what each number field takes as it is typed
final _digits = [FilteringTextInputFormatter.digitsOnly];
final _decimals = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))];
const _name = 'profileName';
const _days = 'profileDays';
const _pct = 'profileDiscountPercent';
const _pctDays = 'profileDiscountDays';
const _rate = 'profileLatePenalty';
const _indemnity = 'profileRecovery';

/// What the page does: the sheet of a profile, and the changes the cards make.
abstract final class _Editor {
  /// Says what the server refused, and reads the list again.
  static Future<void> done(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    PaymentTermProfileProblem? problem,
  ) async {
    ref.invalidate(paymentTermProfilesProvider(workspaceId));
    if (problem != null && context.mounted) {
      AppSnack.error(context, _problemText(context.l10n, problem));
    }
  }

  /// The draft the fields hold; a number that does not read is null (and refused by the check).
  static PaymentTermProfileDraft _draft(
    AppFormat format,
    FormControllers fields, {
    required String currency,
    required bool endOfMonth,
    required bool isDefault,
  }) {
    num? n(String key) => fields.text(key).trim().isEmpty
        ? null
        : format.parseNumber(fields.text(key), grouping: false);
    return PaymentTermProfileDraft(
      label: fields.text(_name).trim(),
      dueDays: n(_days)?.toInt() ?? -1,
      endOfMonth: endOfMonth,
      discountPercent: n(_pct)?.toDouble(),
      discountDays: n(_pctDays)?.toInt(),
      latePenaltyRate: n(_rate)?.toDouble(),
      recoveryIndemnityMinor: fields.text(_indemnity).trim().isEmpty
          ? null
          : format
                    .readAmount(
                      fields.text(_indemnity),
                      currency: currency,
                      allowNegative: false,
                    )
                    .minor ??
                -1,
      isDefault: isDefault,
    );
  }

  /// The values a profile keeps beside its days: the discount and its days, the late penalty and the recovery indemnity.
  static List<Widget> _numbers(
    AppLocalizations l10n,
    FormControllers fields,
    String currency,
  ) => [
    const FormGap(),
    AppTextField(
      key: const ValueKey('payment-term-profile-discount'),
      controller: fields[_pct],
      fieldKey: _pct,
      label: l10n.paymentTermProfileDiscountPercent,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: _decimals,
    ),
    const FormGap(),
    AppTextField(
      key: const ValueKey('payment-term-profile-discount-days'),
      controller: fields[_pctDays],
      fieldKey: _pctDays,
      label: l10n.paymentTermProfileDiscountDays,
      keyboardType: TextInputType.number,
      inputFormatters: _digits,
    ),
    const FormGap(),
    AppTextField(
      key: const ValueKey('payment-term-profile-penalty'),
      controller: fields[_rate],
      fieldKey: _rate,
      label: l10n.paymentTermProfileLatePenalty,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: _decimals,
    ),
    const FormGap(),
    AppAmountField(
      key: const ValueKey('payment-term-profile-recovery'),
      controller: fields[_indemnity],
      fieldKey: _indemnity,
      label: l10n.paymentTermsFieldRecovery,
      currency: currency,
      allowNegative: false,
    ),
  ];

  static Future<void> open(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    String currency,
    PaymentTermProfile? profile,
  ) async {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final commands = ref.read(paymentTermProfileCommandsProvider);
    String number(num? v) => v == null ? '' : format.numbers().format(v);
    final indemnity = profile?.recoveryIndemnityMinor;
    final fields = FormControllers({
      _name: profile?.label ?? '',
      _days: '${profile?.dueDays ?? 30}',
      _pct: number(profile?.discountPercent),
      _pctDays: profile?.discountDays?.toString() ?? '',
      _rate: number(profile?.latePenaltyRate),
      _indemnity: indemnity == null
          ? ''
          : amountInputText(
              indemnity,
              currency: currency,
              locale: format.locale,
            ),
    });
    var endOfMonth = profile?.endOfMonth ?? false;
    var isDefault = profile?.isDefault ?? false;
    final clauses = profile?.clauses[_printedTerms] ?? '';
    await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: profile == null
            ? l10n.paymentTermProfileNewTitle
            : l10n.paymentTermProfileEditTitle,
        submitLabel: MaterialLocalizations.of(ref.context).saveButtonLabel,
        submitKey: const ValueKey('payment-term-profile-save'),
        onDispose: fields.dispose,
        validate: () {
          final wrong = paymentTermDraftCheck(
            _draft(
              format,
              fields,
              currency: currency,
              endOfMonth: endOfMonth,
              isDefault: isDefault,
            ),
            builtIn: profile?.builtIn ?? false,
          );
          return {
            if (wrong.contains(PaymentTermField.name))
              _name: l10n.paymentTermProfileNameRequired,
            if (wrong.contains(PaymentTermField.dueDays))
              _days: l10n.paymentTermProfileDaysInvalid,
            if (wrong.contains(PaymentTermField.discount))
              _pct: l10n.paymentTermProfileDiscountInvalid,
            if (wrong.contains(PaymentTermField.penalty))
              _rate: l10n.paymentTermProfilePenaltyInvalid,
          };
        },
        onSubmit: () async {
          final problem = await commands.save(
            workspaceId,
            id: profile?.id,
            draft: _draft(
              format,
              fields,
              currency: currency,
              endOfMonth: endOfMonth,
              isDefault: isDefault,
            ),
          );
          ref.invalidate(paymentTermProfilesProvider(workspaceId));
          return problem == null ? null : _problemText(l10n, problem);
        },
        builder: (context, refresh) => [
          AppTextField(
            key: const ValueKey('payment-term-profile-name'),
            controller: fields[_name],
            fieldKey: _name,
            label: l10n.expenseCategoryName,
            helper: l10n.paymentTermProfileNameHint,
            autofocus: true,
          ),
          const FormGap(),
          AppTextField(
            key: const ValueKey('payment-term-profile-days'),
            controller: fields[_days],
            fieldKey: _days,
            label: l10n.paymentTermProfileDueDays,
            helper: l10n.paymentTermProfileDueDaysHint,
            keyboardType: TextInputType.number,
            inputFormatters: _digits,
          ),
          AppSwitchRow(
            key: const ValueKey('payment-term-profile-end-of-month'),
            title: l10n.paymentTermProfileEndOfMonth,
            value: endOfMonth,
            onChanged: (v) {
              endOfMonth = v;
              refresh();
            },
          ),
          ..._numbers(l10n, fields, currency),
          AppSwitchRow(
            key: const ValueKey('payment-term-profile-default'),
            title: l10n.paymentTermProfileIsDefault,
            value: isDefault,
            onChanged: (v) {
              isDefault = v;
              refresh();
            },
          ),
          if (clauses.isNotEmpty)
            Text(
              l10n.paymentTermProfileKeepsClauses(clauses),
              key: const ValueKey('payment-term-profile-clauses'),
            ),
        ],
      ),
    );
  }
}

// the clause a profile kept from before that names its terms (payment_terms_clean, 0154)
const _printedTerms = 'payment_terms';

/// The profiles as a records table: the name, the terms and whether it is the default or retired; the default
/// first, the retired after those in use. A row opens its profile; making one the default, retiring and bringing back
/// are the row's actions.
class _Profiles extends ConsumerWidget {
  const _Profiles({required this.workspaceId, required this.currency});

  final String workspaceId;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final commands = ref.read(paymentTermProfileCommandsProvider);
    final read = ref.watch(paymentTermProfilesProvider(workspaceId));
    final all = read.recordRows;
    final rows = [...activePaymentTermProfiles(all), for (final p in all) if (p.retired) p];
    Future<void> act(Future<PaymentTermProfileProblem?> change) async {
      final problem = await change;
      if (context.mounted) await _Editor.done(context, ref, workspaceId, problem);
    }

    String state(PaymentTermProfile p) => p.retired
        ? l10n.expenseCategoryRetiredMark
        : p.isDefault
        ? l10n.paymentTermProfileDefaultMark
        : '';
    List<RecordAction<PaymentTermProfile>> actions(PaymentTermProfile p) => [
      if (!p.retired && !p.isDefault)
        RecordAction(
          id: 'default',
          label: l10n.paymentTermProfileMakeDefault,
          icon: Icons.star_outline,
          onRun: (p) => act(commands.save(workspaceId, id: p.id, draft: PaymentTermProfileDraft.of(p).asDefault())),
        ),
      // the default is never retired
      if (!p.isDefault)
        ...retireActions<PaymentTermProfile>(
          l10n,
          retired: p.retired,
          run: (p, {required retired}) => act(commands.setRetired(workspaceId, p.id, retired: retired)),
        ),
    ];
    return RecordsTable<PaymentTermProfile>(
      tableId: 'payment-term-profiles',
      rows: rows,
      state: read.recordsState,
      error: read.error,
      onRetry: () => ref.invalidate(paymentTermProfilesProvider(workspaceId)),
      keyOf: (p) => p.id,
      nameOf: (p) => paymentTermProfileName(l10n, p),
      searchText: (p) => paymentTermProfileName(l10n, p),
      onOpen: (p) {
        if (!p.retired) unawaited(_Editor.open(context, ref, workspaceId, currency, p));
      },
      empty: Center(child: Text(l10n.paymentTermProfilesEmpty, key: const ValueKey('payment-term-profiles-none'))),
      chips: retiredChips(l10n, (p) => p.retired),
      columns: [
        RecordColumn(
          id: 'name',
          label: l10n.expenseCategoryName,
          flex: 3,
          hideable: false,
          sortKey: (p) => paymentTermProfileName(l10n, p),
          cell: (_, p) => Text(
            paymentTermProfileName(l10n, p),
            key: ValueKey('payment-term-profile-open-${p.id}'),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        RecordColumn(
          id: 'terms',
          label: l10n.paymentTermsFieldTerms,
          rank: 1,
          flex: 5,
          cell: (_, p) => Text(paymentTermProfileSummary(l10n, format, p)),
        ),
        RecordColumn(id: 'state', label: l10n.masterListState, kind: RecordColumnKind.state, rank: 0, flex: 2, staysBeside: false, cell: (_, p) => Text(state(p))),
      ],
      rowActions: actions,
      cardBuilder: (context, p) => RecordCard<PaymentTermProfile>(
        key: ValueKey('payment-term-profile-open-${p.id}'),
        row: p,
        title: paymentTermProfileName(l10n, p),
        subtitle: p.retired
            ? l10n.expenseCategoryRetiredMark
            : p.isDefault
            ? l10n.labelWithValue(l10n.paymentTermProfileDefaultMark, paymentTermProfileSummary(l10n, format, p))
            : paymentTermProfileSummary(l10n, format, p),
        actions: actions(p),
        keyOf: (a) => ValueKey('payment-term-profile-${a.id}-${p.id}'),
      ),
    );
  }
}
