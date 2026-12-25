// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367 -- counting the drawer and closing the session. The person counts what is in the drawer, as a total or by
// denomination; when the business counts blind the expected cash is not given until the count is made, so the difference
// and its reason are asked for when the server says the count differs. Someone who may see the finances sees the expected
// cash and the difference as they type. The figures of the close are shown after it.
//
// #4961 -- cash this device sold offline in the session and has not sent is not in the expected cash yet: the sheet says so,
// sends it on request and reads the expected cash again, and a difference it explains is said to be that cash. While such
// sales wait the session is closed only by a manager, who closes it anyway; the sales then stay on the device for a manager.
// The sheet speaks of this device only: another device of the session keeps its own.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart' show SameIntent;
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/till_drawer_commands.dart';
import '../../domain/till_drawer.dart';
import '../../domain/till_drawer_rules.dart';
import '../../domain/till_second_person.dart';
import '../../providers/till_second_person_providers.dart';
import '../till_second_person_dialog.dart';
import 'cash_reason_text.dart';
import 'cash_reasons_missing.dart';
import 'drawer_inputs.dart';
import 'drawer_text.dart';

/// #4961 -- the cash of the session this device sold offline and has not sent. [unreadable]: the device's offline state cannot
/// be read, so what it holds is not known.
class UnsentCash {
  const UnsentCash({this.count = 0, this.minor = 0, this.unreadable = false});

  final int count;
  final int minor;
  final bool unreadable;

  bool get any => count > 0 || unreadable;
}

/// What sending the unsent cash came to: the expected cash read again, and what still waits.
typedef UnsentSent = ({DrawerCash? expected, UnsentCash unsent});

/// What the close sheet is opened over: the session, its till, how the business counts and what the server gave as expected
/// (null while the count is blind).
class CloseSheetInput {
  const CloseSheetInput({
    required this.session,
    required this.tillName,
    required this.currency,
    required this.byDenomination,
    required this.expected,
    this.values = const [],
    this.reasons = const [],
    this.unsent = const UnsentCash(),
    this.sendUnsent,
    this.mayCloseAnyway = false,
  });

  /// #4961 -- what this device sold offline in the session and has not sent.
  final UnsentCash unsent;

  /// Sends it through the scope it is given; null when this device does not sell offline.
  final Future<UnsentSent> Function(WidgetRef ref)? sendUnsent;

  /// Whether this person may close while it waits (a manager).
  final bool mayCloseAnyway;

  /// #4514 -- the business's cash reasons; a difference is closed with an active count-difference one.
  final List<CashReason> reasons;

  /// #4511 -- the till's notes and coins, largest first; empty when its currency is counted with typed values.
  final List<int> values;

  final DrawerSession session;
  final String tillName;
  final String currency;
  final bool byDenomination;
  final DrawerCash? expected;
}

/// Opens the sheet over [input]; the figures of the close, or null when it was not closed.
Future<DrawerClosed?> showCloseTillSheet(BuildContext context, TillDrawerCommands commands, CloseSheetInput input) async {
  final form = _CloseForm(context, commands, input);
  final done = await showScopedFormSheet(context, form.sheet);
  return done ? form.closed : null;
}

/// The form error of a close with cash payments still to send.
const _unsentKey = 'unsent';

/// The state and the words of one close: what is typed, what it means, and what the server answered.
class _CloseForm {
  _CloseForm(BuildContext context, this._commands, this._input)
    : _l10n = context.l10n,
      _format = appFormatOf(context);

  /// The scope of the open sheet, for what it reads and shows.
  late WidgetRef _sheet;
  final TillDrawerCommands _commands;
  final CloseSheetInput _input;
  final AppLocalizations _l10n;
  final AppFormat _format;
  final FormControllers _fields = FormControllers();
  late final DenominationRows _rows = DenominationRows(values: _input.values);
  final SameIntent _intent = SameIntent();
  DrawerClosed? closed;
  bool _askReason = false;
  String? _reason;
  VoidCallback _refreshSheet = () {};
  late DrawerCash? _expected = _input.expected;
  late UnsentCash _unsent = _input.unsent;
  bool _anyway = false;
  bool _sending = false;
  bool _stillWaiting = false;

  String get _currency => _input.currency;
  int? _read(String key) => _format.readAmount(_fields.text(key), currency: _currency, allowNegative: true).minor; // #4820 a sign typed is refused in words by the rules
  Denominations? _counted() => _input.byDenomination ? _rows.read(_sheet.context) : null;
  int? _countedMinor() => _input.byDenomination ? _counted()?.totalMinor : _read('counted');
  int? _bankedMinor() => _fields.text('banked').isEmpty ? null : _read('banked');
  int? get _known => _expected?.expectedMinor;
  bool get _differs {
    final c = _countedMinor();
    final e = _known;
    return c != null && e != null && c != e;
  }

  /// The sheet itself, in the scope it is opened with.
  AppFormSheet sheet(WidgetRef ref) {
    _sheet = ref;
    return _form();
  }

  /// What the sheet asks and sends.
  AppFormSheet _form() => AppFormSheet(
    title: _l10n.tillDrawerCloseTitle(_input.tillName),
    submitLabel: _l10n.tillDrawerCloseSubmit,
    submitKey: const ValueKey('drawer-close-submit'),
    onDispose: () {
      _fields.dispose();
      _rows.dispose();
    },
    validate: _validate,
    onSubmit: _submit,
    builder: (context, refresh) {
      _refreshSheet = refresh;
      return _body(context, refresh);
    },
  );

  Map<String, String> _validate() => {
    ..._countErrors(),
    if (_unsent.any && !_anyway) _unsentKey: _l10n.tillDrawerUnsentFirst,
  };

  Map<String, String> _countErrors() => drawerFieldErrors(
    _l10n,
    checkClose(
      countedMinor: _countedMinor(),
      bankedMinor: _fields.text('banked').isEmpty ? 0 : _bankedMinor(), // null: not readable (#4820)
      byDenomination: _input.byDenomination,
      denominations: _counted(),
      expectedMinor: _known,
      differenceReason: _reason ?? '',
    ),
  );

  Future<String?> _submit() async {
    final count = _countedMinor()!;
    final reason = _reason ?? '';
    final denominations = _counted();
    final unsent = _unsent.any ? (_unsent.unreadable ? const UnsentAtClose.unknown() : UnsentAtClose(count: _unsent.count, minor: _unsent.minor)) : null;
    if (unsent != null) {
      TraceLogger.instance.warn('money', 'a drawer is closed by a manager while this device holds offline sales of it not sent');
    }
    try {
      final id = _intent.idFor('${_input.session.id}|$count|${denominations?.toJson()}|$reason|${_bankedMinor()}|${unsent?.count}|${unsent?.minor}|${unsent != null}');
      final typed = DrawerCount(countedMinor: count, bankedMinor: _bankedMinor() ?? 0, denominations: denominations, differenceReason: reason.isEmpty ? null : reason, unsent: unsent);
      closed = await sendWithSecondPerson(
        _sheet.context,
        port: _sheet.read(tillSecondPersonPortProvider),
        workspaceId: _commands.workspaceId,
        ask: TillSecondPersonAsk(requestId: id, action: TillSecondPersonAction.cashDifference, subjectId: _input.session.id, amountMinor: count),
        currency: _currency,
        send: (approval) => _commands.closeSession(requestId: id, sessionId: _input.session.id, count: typed, approvalId: approval),
      );
      return null;
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the till drawer refused', error: e, stackTrace: st);
      if (drawerAsksDifferenceReason(e)) {
        _askReason = true;
        _refreshSheet();
      }
      return drawerProblemText(_l10n, e);
    }
  }

  List<Widget> _body(BuildContext context, VoidCallback refresh) {
    final counted = _countedMinor();
    final known = _known;
    final difference = counted != null && known != null ? counted - known : null;
    final money = _format.moneyIn(_currency);
    return [
      if (_expected != null) ..._expectedLines(context, _expected!),
      if (_unsent.any) ..._unsentLines(context),
      _countField(refresh),
      if (difference != null) ...[
        const FormGap.small(),
        Text(_l10n.tillDrawerDifferenceLive(money.formatMinor(difference)), key: const ValueKey('drawer-close-difference')),
        if (difference > 0 && _unsent.minor > 0)
          Text(
            _l10n.tillDrawerUnsentExplains(money.formatMinor(difference < _unsent.minor ? difference : _unsent.minor)),
            key: const ValueKey('drawer-close-unsent-explains'),
          ),
      ],
      if (_askReason || _differs) ..._reasonField(),
      const FormGap(),
      AppAmountField(
        key: const ValueKey('drawer-banked'),
        controller: _fields['banked'],
        fieldKey: 'banked',
        label: _l10n.tillDrawerBanked,
        helper: _l10n.tillDrawerBankedHelp,
        currency: _currency,
        allowNegative: false,
      ),
    ];
  }

  /// #4961 -- the cash this device holds of the session and has not sent, how to send it, and the manager's way past it.
  List<Widget> _unsentLines(BuildContext context) {
    final money = _format.moneyIn(_currency);
    final error = Theme.of(context).colorScheme.error;
    return [
      Text(
        _unsent.unreadable ? _l10n.tillDrawerUnsentUnknown : _l10n.tillDrawerUnsent(_unsent.count, money.formatMinor(_unsent.minor)),
        key: const ValueKey('drawer-close-unsent'),
      ),
      if (_stillWaiting) Text(_l10n.tillDrawerUnsentStill, key: const ValueKey('drawer-close-unsent-still'), style: TextStyle(color: error)),
      if (_input.sendUnsent != null && _unsent.count > 0)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton(key: const ValueKey('drawer-close-send'), onPressed: _sending ? null : _send, child: Text(_l10n.tillDrawerSendUnsent)),
        ),
      if (_input.mayCloseAnyway)
        AppSwitchRow(
          key: const ValueKey('drawer-close-anyway'),
          title: _l10n.tillDrawerCloseAnyway,
          value: _anyway,
          onChanged: (v) {
            _anyway = v;
            _refreshSheet();
          },
        ),
      Builder(
        builder: (c) {
          final message = FormErrorsScope.maybeOf(c)?.errors[_unsentKey];
          return message == null ? const SizedBox.shrink() : Text(message, key: const ValueKey('drawer-close-unsent-error'), style: TextStyle(color: error));
        },
      ),
      const FormGap(),
    ];
  }

  Future<void> _send() async {
    _sending = true;
    _refreshSheet();
    try {
      final sent = await _input.sendUnsent!(_sheet);
      _expected = sent.expected ?? _expected;
      _unsent = sent.unsent;
      _stillWaiting = _unsent.any;
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the offline sales of the drawer were not sent', error: e, stackTrace: st);
      _stillWaiting = true;
    }
    _sending = false;
    _refreshSheet();
  }

  List<Widget> _expectedLines(BuildContext context, DrawerCash expected) {
    final money = _format.moneyIn(_currency);
    return [
      Text(_l10n.tillDrawerExpected(money.formatMinor(expected.expectedMinor)), key: const ValueKey('drawer-close-expected'), style: Theme.of(context).textTheme.titleMedium),
      Text(
        _l10n.tillDrawerBreakdown(
              money.formatMinor(expected.floatMinor),
              money.formatMinor(expected.cashSalesMinor - expected.cashRefundsMinor),
              money.formatMinor(expected.paidInMinor),
              money.formatMinor(expected.paidOutMinor),
            )
           ,
        key: const ValueKey('drawer-close-breakdown'),
      ),
      const FormGap(),
    ];
  }

  Widget _countField(VoidCallback refresh) => _input.byDenomination
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: HelpDot(_l10n.tillDrawerCounted, anchor: MoneyHelpAnchor.moneyTillDrawerCount),
            ),
            DenominationFields(rows: _rows, currency: _currency),
          ],
        )
      : AppAmountField(
          key: const ValueKey('drawer-counted'),
          controller: _fields['counted'],
          fieldKey: 'amount',
          label: _l10n.tillDrawerCounted,
          helper: (_input.expected == null ? _l10n.tillDrawerCountedHelpBlind : _l10n.tillDrawerCountedHelp),
          help: HelpDot(_l10n.tillDrawerCounted, anchor: MoneyHelpAnchor.moneyTillDrawerCount),
          currency: _currency,
          allowNegative: false,
          autofocus: true,
          onChanged: (_) => refresh(),
        );

  List<Widget> _reasonField() => [
    const FormGap(),
    Row(
      children: [
        Expanded(child: Text(_l10n.tillDrawerDifferenceReason, style: Theme.of(_sheet.context).textTheme.titleSmall)),
        HelpDot(_l10n.tillDrawerDifferenceReason, anchor: MoneyHelpAnchor.moneyTillDrawerDifference),
      ],
    ),
    if (_askReason) Text(_l10n.tillDrawerDifferenceAsked),
    const FormGap.small(),
    if (cashReasonsFor(_input.reasons, CashReasonProcess.countDifference).isEmpty)
      const CashReasonsMissing(key: ValueKey('drawer-close-reasons-none'))
    else
      AppChoiceChips<String>(
        key: const ValueKey('drawer-close-reasons'),
        choices: [
          for (final r in cashReasonsFor(_input.reasons, CashReasonProcess.countDifference))
            AppChoice(value: r.code, key: ValueKey('drawer-close-reason-${r.code}'), label: cashReasonLabel(_l10n, r)),
        ],
        selected: _reason,
        onSelected: (r) {
          _reason = r;
          _refreshSheet();
        },
      ),
    Builder(
      builder: (c) {
        final error = FormErrorsScope.maybeOf(c)?.errors['differenceReason'];
        return error == null
            ? const SizedBox.shrink()
            : Text(error, key: const ValueKey('drawer-close-reason-error'), style: TextStyle(color: Theme.of(c).colorScheme.error));
      },
    ),
  ];
}

/// The figures of a close, said after it: what the drawer should have held, what was counted and the difference.
Future<void> showDrawerClosedDialog(BuildContext context, DrawerClosed closed, {required String currency}) {
  final l10n = context.l10n;
  final money = appFormatOf(context).moneyIn(currency);
  final difference = closed.differenceMinor;
  return showAppDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      scrollable: true,
      title: Text(l10n.tillDrawerClosedTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.tillDrawerClosedCounts(money.formatMinor(closed.expectedMinor), money.formatMinor(closed.countedMinor)), key: const ValueKey('drawer-closed-counts')),
          Text(
            difference == 0
                ? l10n.tillDrawerClosedSame
                : difference < 0
                ? l10n.tillDrawerClosedShort(money.formatMinor(-difference))
                : l10n.tillDrawerClosedOver(money.formatMinor(difference)),
            key: const ValueKey('drawer-closed-difference'),
          ),
          if (tillSecondPersonText(l10n, approvedBy: closed.approvedBy, decidedAlone: closed.decidedAlone) case final said?)
            Text(said, key: const ValueKey('drawer-closed-second-person')),
          if (closed.bankedMinor > 0) Text(l10n.tillDrawerClosedBanked(money.formatMinor(closed.bankedMinor))),
          if (closed.unresolvedCardMinor > 0) Text(l10n.tillDrawerClosedCard(money.formatMinor(closed.unresolvedCardMinor))),
        ],
      ),
      actions: [TextButton(key: const ValueKey('drawer-closed-ok'), onPressed: () => Navigator.of(c).pop(), child: Text(MaterialLocalizations.of(c).okButtonLabel))],
    ),
  );
}
