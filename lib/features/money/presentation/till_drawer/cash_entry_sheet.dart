// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367 -- cash paid into or out of the drawer during a session, with a reason from the business's own list (#4514: the
// active reasons of the entry's kind, by name). A paid-out
// above the business's limit is the server's to refuse for someone who may not record outgoing payments. A paid-out
// may name the purchase it paid; who may not read the purchases is told why none is offered.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart' show SameIntent;
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/till_drawer_commands.dart';
import '../../domain/purchase.dart';
import '../../domain/till_drawer.dart';
import '../../domain/till_drawer_rules.dart';
import 'cash_reason_text.dart';
import 'cash_reasons_missing.dart';
import 'drawer_text.dart';

/// What the entry sheet is opened over: the session, the business's rules and reasons, and the purchases a paid-out may
/// name.
class CashEntryInput {
  const CashEntryInput({
    required this.session,
    required this.currency,
    required this.settings,
    required this.reasons,
    this.purchases = const PaidOutPurchases.off(),
  });

  final DrawerSession session;
  final String currency;
  final DrawerSettings settings;
  final List<CashReason> reasons;
  final PaidOutPurchases purchases;
}

/// Opens the sheet over [input]; true when the entry was recorded.
Future<bool> showCashEntrySheet(BuildContext context, TillDrawerCommands commands, CashEntryInput input) =>
    showAppFormSheet(context, _EntryForm(context, commands, input).sheet());

/// The state and the words of one entry: what is typed and chosen, and what the server answered.
class _EntryForm {
  _EntryForm(BuildContext context, this._commands, this._input)
    : _l10n = context.l10n,
      _format = appFormatOf(context);

  final TillDrawerCommands _commands;
  final CashEntryInput _input;
  final AppLocalizations _l10n;
  final AppFormat _format;
  final FormControllers _fields = FormControllers();
  final SameIntent _intent = SameIntent();
  CashReasonProcess _kind = CashReasonProcess.paidOut;
  String? _reason;
  String? _purchase;

  bool get _paysOut => _kind == CashReasonProcess.paidOut;
  String get _currency => _input.currency;
  String? get _linked => _paysOut ? _purchase : null;
  List<CashReason> _offered() => cashReasonsFor(_input.reasons, _kind);
  int? _amount() => _format.readAmount(_fields.text('amount'), currency: _currency, allowNegative: false).minor;

  AppFormSheet sheet() => AppFormSheet(
    title: _l10n.tillDrawerEntryTitle,
    submitLabel: _l10n.tillDrawerEntrySubmit,
    submitKey: const ValueKey('drawer-entry-submit'),
    onDispose: _fields.dispose,
    validate: () => drawerFieldErrors(_l10n, checkCashEntry(amountMinor: _amount(), reason: _reason)),
    onSubmit: _submit,
    builder: _body,
  );

  Future<String?> _submit() async {
    try {
      await _commands.cashEntry(
        requestId: _intent.idFor('${_input.session.id}|${_kind.wire}|${_amount()}|$_reason|$_linked'),
        sessionId: _input.session.id,
        entry: DrawerEntry(kind: _kind.wire, amountMinor: _amount()!, reason: _reason!, purchaseDocumentId: _linked),
      );
      return null;
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the till drawer refused', error: e, stackTrace: st);
      return drawerProblemText(_l10n, e);
    }
  }

  List<Widget> _body(BuildContext context, VoidCallback refresh) {
    final limit = _input.settings.paidOutLimitMinor;
    return [
      AppChoiceChips<CashReasonProcess>(
        key: const ValueKey('drawer-entry-kinds'),
        choices: [
          for (final k in const [CashReasonProcess.paidIn, CashReasonProcess.paidOut])
            AppChoice(
              value: k,
              key: ValueKey('drawer-entry-${k.wire}'),
              label: k == CashReasonProcess.paidIn ? _l10n.tillDrawerEntryPaidIn : _l10n.tillDrawerEntryPaidOut,
            ),
        ],
        selected: _kind,
        onSelected: (k) {
          _kind = k;
          if (!_offered().any((r) => r.code == _reason)) _reason = null;
          refresh();
        },
      ),
      const FormGap(),
      AppAmountField(
        key: const ValueKey('drawer-entry-amount'),
        controller: _fields['amount'],
        fieldKey: 'amount',
        label: _l10n.tillDrawerEntryAmount,
        currency: _currency,
        allowNegative: false,
        autofocus: true,
        helper: _paysOut && limit > 0 ? _l10n.tillDrawerEntryLimit(_format.moneyIn(_currency).formatMinor(limit)) : null,
      ),
      if (_paysOut && _input.purchases.shown) ...[const FormGap(), _purchasePick(refresh)],
      const FormGap(),
      Text(_l10n.tillDrawerEntryReason, style: Theme.of(context).textTheme.titleSmall),
      const FormGap.small(),
      if (_offered().isEmpty)
        const CashReasonsMissing(key: ValueKey('drawer-entry-reasons-none'))
      else
        AppChoiceChips<String>(
          key: const ValueKey('drawer-entry-reasons'),
          choices: [
            for (final r in _offered())
              AppChoice(value: r.code, key: ValueKey('drawer-entry-reason-${r.code}'), label: cashReasonLabel(_l10n, r)),
          ],
          selected: _reason,
          onSelected: (r) {
            _reason = r;
            refresh();
          },
        ),
      // read under the sheet's own scope: the builder's context sits above it
      Builder(
        builder: (c) {
          final reasonError = FormErrorsScope.maybeOf(c)?.errors['reason'];
          return reasonError == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(reasonError, key: const ValueKey('drawer-entry-reason-error'), style: TextStyle(color: Theme.of(c).colorScheme.error)),
                );
        },
      ),
    ];
  }

  /// The purchase a paid-out paid: the list, or in words why there is none to pick.
  Widget _purchasePick(VoidCallback refresh) {
    final purchases = _input.purchases;
    if (!purchases.readable) {
      return Text(_l10n.tillDrawerEntryPurchaseNotAllowed, key: const ValueKey('drawer-entry-purchase-refused'));
    }
    if (purchases.choices.isEmpty) {
      return Text(_l10n.tillDrawerEntryPurchaseNoneToName, key: const ValueKey('drawer-entry-purchase-none'));
    }
    return AppDropdownField<String>(
      key: const ValueKey('drawer-entry-purchase'),
      label: _l10n.tillDrawerEntryPurchase,
      value: _purchase ?? '',
      items: [
        ('', _l10n.tillDrawerEntryPurchaseNone),
        for (final p in purchases.choices) (p.id, _purchaseText(p)),
      ],
      onChanged: (id) {
        _purchase = (id == null || id.isEmpty) ? null : id;
        refresh();
      },
    );
  }

  String _purchaseText(PurchaseSummary p) => [
    if (p.reference.isNotEmpty) p.reference,
    if (p.originalDate ?? p.receivedOn case final day?) _format.calendarDay(day),
    _format.moneyIn(_currency).formatMinor(p.grossCents),
  ].join(' · ');
}
