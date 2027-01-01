// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The owner's own money: what is left of a movement was put into the business
// or taken out of it. The page says that it is no income and no cost, which
// account the books keep it on, and the way to the accounts while none is
// chosen.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors_money.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/bank_own_money_commands.dart';
import '../../domain/bank/bank_records.dart';
import '../../providers/bank_statement_providers.dart' show bankOwnMoneyAccountProvider;
import '../accounting_export_refusals.dart' show ExportFix, openExportFix;
import '../bank_labels.dart' show bankOwnMoneyName;
import 'bank_invoice_list.dart' show BankMovementFacts;
import 'bank_review_sending.dart';

/// Opens the page that books the [cents] left of [line] as own money; [said] is a note typed before. True: the person opens the movement
/// again instead, which is offered for one set aside; null: they left, or it is booked.
Future<bool?> showBankOwnMoney(
  BuildContext context, {
  required StoredBankLine line,
  required int cents,
  required BankOwnMoneyCommands commands,
  required BankReviewPage page,
  String said = '',
}) => showTask<bool>(
  context,
  size: TaskSize.beside,
  builder: (_) => _BankOwnMoney(line: line, cents: cents, commands: commands, page: page, said: said),
);

/// Whether opening the closed [line] again goes on: a movement set aside alone as private may be own money instead.
Future<bool> opensAgainFromPrivate(
  BuildContext context,
  StoredBankLine line, {
  required BankOwnMoneyCommands commands,
  required BankReviewPage page,
}) async =>
    line.setAside?.kind != BankSetAsideKind.private ||
    line.pairedLine != null ||
    await showBankOwnMoney(context, line: line, cents: line.amountCents.abs(), commands: commands, page: page) == true;

/// The page of [showBankOwnMoney].
class _BankOwnMoney extends ConsumerStatefulWidget {
  const _BankOwnMoney({required this.line, required this.cents, required this.commands, required this.page, required this.said});

  final StoredBankLine line;
  final int cents;
  final BankOwnMoneyCommands commands;
  final BankReviewPage page;
  final String said;

  @override
  ConsumerState<_BankOwnMoney> createState() => _BankOwnMoneyState();
}

class _BankOwnMoneyState extends ConsumerState<_BankOwnMoney> with BankReviewSending<_BankOwnMoney> {
  late final _note = TextEditingController(text: widget.said);

  /// One request id per note: the same entry sent again is booked once.
  final _requestIds = <String, String>{};

  StoredBankLine get _line => widget.line;
  bool get _wasPrivate => _line.status == BankLineStatus.setAside;
  String get _name => bankOwnMoneyName(context.l10n, moneyIn: _line.isMoneyIn);

  @override
  BankReviewPage get page => widget.page;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Future<BankLineStatus?> book() {
    final note = _note.text.trim();
    return widget.commands.book(_line, note: note, requestId: _requestIds.putIfAbsent(note, newRequestId));
  }

  @override
  Future<BankLineStatus?> bookedStatus() async {
    final work = await widget.page.readAgain();
    final now = work.items.where((i) => i.line.id == _line.id).firstOrNull?.line;
    return now != null && now.booked.entries.any((e) => e.kind == BankEntryKind.own) ? now.status : null;
  }

  @override
  String bookedText({required bool waits}) => context.l10n.bankLineBookedAs(_name);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final idle = sending == BankSending.no;
    final amount = appFormatOf(context).moneyIn(_line.currency).formatMinor(widget.cents);
    return TaskChoice(
      title: _name,
      help: HelpDot(l10n.helpTopicOwnMoney, anchor: MoneyHelpAnchor.moneyBankOwn),
      content: Column(
        key: const ValueKey('bank-own'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BankMovementFacts(line: _line),
          const FormGap(),
          if (_wasPrivate) ...[
            Text(l10n.bankOwnMoneyWasPrivate, key: const ValueKey('bank-own-was-private')),
            const FormGap.small(),
          ],
          Text(l10n.bankOwnMoneyBody),
          const FormGap.small(),
          ..._account(),
          const FormGap(),
          AppTextField(
            key: const ValueKey('bank-own-note'),
            controller: _note,
            label: l10n.bankSetAsideNoteLabel,
            maxLines: 2,
            maxLength: bankSetAsideNoteWidth,
            enabled: idle,
          ),
          ...sendingNotes(),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('bank-own-cancel'),
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(l10n.commonCancel),
        ),
        if (_wasPrivate)
          TextButton(
            key: const ValueKey('bank-own-reopen'),
            onPressed: idle ? () => Navigator.of(context).pop(true) : null,
            child: Text(l10n.bankReopenConfirm),
          ),
        sendingButton(key: 'bank-own-book', label: l10n.bankEndsBook(amount, _name), act: () => unawaited(send())),
      ],
    );
  }

  /// The account the books keep it on, or that none is chosen with the way there; nothing where the business keeps no
  /// books here.
  List<Widget> _account() {
    final l10n = context.l10n;
    final read = ref.watch(bankOwnMoneyAccountProvider(_line.id));
    if (read.hasError && !read.hasValue) {
      return [
        ReadFailureBanner(
          key: const ValueKey('bank-own-account-failed'),
          error: read.error!,
          onRetry: () => ref.invalidate(bankOwnMoneyAccountProvider(_line.id)),
        ),
      ];
    }
    final account = read.value;
    if (account == null || !account.asked) return const [];
    if (!account.isMissing) {
      return [
        Text(l10n.bankOwnMoneyAccount('${account.code} ${account.name}'), key: const ValueKey('bank-own-account')),
      ];
    }
    final fix = openExportFix(context, ExportFix.bookAccounts);
    return [
      Text(l10n.bankOwnMoneyNoAccount, key: const ValueKey('bank-own-no-account')),
      if (fix != null)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const ValueKey('bank-own-choose-account'),
            onPressed: () => unawaited(_chooseAccount(fix.route!)),
            child: Text(fix.label(l10n)),
          ),
        ),
    ];
  }

  /// Opens the accounts over this page and reads the chosen one when the person is back.
  Future<void> _chooseAccount(String route) async {
    await visitRecordOver(context, route);
    if (mounted) ref.invalidate(bankOwnMoneyAccountProvider(_line.id));
  }
}
