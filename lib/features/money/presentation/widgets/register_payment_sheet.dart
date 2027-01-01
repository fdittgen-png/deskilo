// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/failure/outcome_or_throw.dart';
import '../../../../core/format/cents.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/calendar_days.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../events/providers/event_providers.dart';
import '../../../workspace/domain/member.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/billing_customer.dart';
import '../../providers/billing_customer_names.dart' show billingCustomersReadableProvider;
import '../../providers/billing_customer_providers.dart';
import '../../providers/money_providers.dart';
import '../customer_name_text.dart';
import '../payment_method_labels.dart';
import '../was_member_text.dart';

/// What the sheet holds when Register is pressed; two alike are one payment.
typedef PaymentEntry = ({int amountMinor, PaymentMethod method, DateTime paidOn, String note});

/// What the caller says under the amount before the payment is recorded, and whether it may be recorded now.
abstract class PaymentAnswer extends ChangeNotifier {
  /// The amount is now [minor] and the day the money came in [paidOn]; each is null while its field holds none.
  void entryChanged(int? minor, DateTime? paidOn);

  /// Whether [minor] paid on [paidOn] may be recorded: what is said now belongs to both.
  bool readyFor(int? minor, DateTime? paidOn);

  /// The words under the amount.
  Widget view(BuildContext context);
}

/// A button that closes the form, and the answers it is offered after.
typedef LeavePayment = ({String label, bool Function(CommandOutcome<Object?> outcome) offered});

/// What a caller already knows of the payment, and how it is recorded: the sheet then names the customer instead of
/// asking for them, and starts with the method and the amount.
class RegisterPaymentFor {
  const RegisterPaymentFor({
    required this.customerId,
    required this.customerName,
    this.method,
    this.amountMinor,
    this.advice,
    this.instead,
    this.record,
    this.refusalText,
    this.leave,
    this.answer,
  });

  final String customerId;
  final String customerName;

  /// The method the sheet starts with; bank transfer when none is agreed. It can be changed.
  final PaymentMethod? method;

  /// The amount the sheet starts with; it can be changed.
  final int? amountMinor;

  /// What to know before recording, in place of the sheet's own sentence.
  final String? advice;

  /// The other way [advice] speaks of, offered below it: the sheet is closed, nothing is recorded, and it opens. Null
  /// offers none.
  final ({String label, VoidCallback open})? instead;

  /// Records the entry under the one request id of the opened form; null records it as a payment of the customer.
  final Future<CommandOutcome<Object?>> Function(PaymentEntry entry, String requestId)? record;

  /// The words for a payment [record] did not record; null for none of its own.
  final String? Function(CommandOutcome<Object?> outcome)? refusalText;

  /// The way out below [refusalText] for an answer that is [LeavePayment.offered] one: the form closes and nothing more is
  /// sent from it. Null offers none.
  final LeavePayment? leave;

  /// What is said under the amount; the sheet disposes it. Null says nothing and holds nothing up.
  final PaymentAnswer? answer;
}

/// #827 — an admin registers a payment that came in FOR a member (a
/// bank line, cash at the desk): the same `record_payment` RPC members
/// use for themselves, which files a pending payment event for the
/// member to confirm. Until now the server allowed it and no screen
/// offered it. Pops with true when a payment was registered. A caller that
/// knows the customer names them with [target].
Future<bool> showRegisterPaymentSheet(
  BuildContext context,
  WidgetRef ref, {
  RegisterPaymentFor? target,
}) async {
  // #3614 — a standard task: a sheet on a phone, a side panel at the desk.
  final done = await showTask<bool>(
    context,
    size: TaskSize.standard,
    builder: (_) => _RegisterPaymentSheet(target: target),
  );
  return done ?? false;
}

class _RegisterPaymentSheet extends ConsumerStatefulWidget {
  const _RegisterPaymentSheet({this.target});

  final RegisterPaymentFor? target;

  @override
  ConsumerState<_RegisterPaymentSheet> createState() =>
      _RegisterPaymentSheetState();
}

class _RegisterPaymentSheetState extends ConsumerState<_RegisterPaymentSheet> {
  late String? _memberId = widget.target?.customerId;
  late final _amount = TextEditingController(
    text: switch (widget.target?.amountMinor) {
      final minor? => centsToMajor(minor),
      null => '',
    },
  );
  final _note = TextEditingController();
  late PaymentMethod _method = widget.target?.method ?? PaymentMethod.bankTransfer;
  late final DateTime _today = _dayOf(ref.read(clockProvider).now());
  late DateRead _paidOn = (date: _today, problem: null);
  bool _busy = false;

  /// The request id of this form: whatever is sent again from it is the same payment, never a second one.
  late final String _requestId = newRequestId();

  /// Why the caller's command did not record the payment.
  String? _refused;

  /// Whether the way out of the form is offered below [_refused].
  bool _mayLeave = false;

  bool _listening = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // heard only after the first amount was told, which must not rebuild while the sheet is being built
    _tellAnswer();
    if (!_listening) widget.target?.answer?.addListener(_changed);
    _listening = true;
  }

  /// Tells what is said under the amount which payment the form holds now.
  void _tellAnswer() => widget.target?.answer?.entryChanged(_cents, _paidOn.date);

  /// The amount or what is said under it changed, and with it whether the payment may be recorded.
  void _changed() => setState(() {});

  @override
  void dispose() {
    widget.target?.answer
      ?..removeListener(_changed)
      ..dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  static DateTime _dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

  String get _currency =>
      ref.read(currentWorkspaceProvider).value?.currencyCode ?? '';

  int? get _cents {
    // The currency's own minor digits, never a literal 100.
    final c = appFormatOf(context)
        .readAmount(_amount.text, currency: _currency, allowNegative: false)
        .minor;
    return (c == null || c <= 0) ? null : c;
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    final memberId = _memberId;
    final cents = _cents;
    final paidOn = _paidOn.date;
    if (workspace == null ||
        memberId == null ||
        cents == null ||
        paidOn == null) {
      return;
    }
    setState(() {
      _busy = true;
      _refused = null;
    });
    final entry = (amountMinor: cents, method: _method, paidOn: paidOn, note: _note.text.trim());
    final record = widget.target?.record;
    // who confirms it is said before the answer comes: the lists may be read again by then
    final done = _doneText(l10n, memberId);
    String? refused;
    var mayLeave = false;
    // The month a payment belongs to is the decision, and it lives in
    // application/record_payment.dart — not in this widget (#1449).
    final payments = ref.read(paymentsProvider);
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'register payment failed',
      requestId: record == null ? null : _requestId,
      errorText: l10n.workspaceGenericError,
      // #4444 -- the command answers an outcome; anything but done is
      // handed to the guarded path as what was caught, so a refusal, a lost
      // connection or a held request is said as before.
      action: () async {
        final outcome = record != null
            ? await record(entry, _requestId)
            : await payments.record(
                workspaceId: workspace.id,
                memberId: memberId,
                amountCents: cents,
                note: _note.text,
                method: _method,
                paidOn: paidOn,
              );
        refused = widget.target?.refusalText?.call(outcome);
        mayLeave = widget.target?.leave?.offered(outcome) ?? false;
        if (refused == null) valueOrThrow(outcome);
      },
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _refused = refused;
      _mayLeave = mayLeave;
    });
    if (!ok || refused != null) return;
    ref.invalidate(eventsProvider);
    Navigator.of(context).pop(true);
    AppSnack.success(context, done);
  }

  /// What is said once the payment of [memberId] is registered: the member confirms it, the business does for somebody who
  /// left, and nobody is named for somebody without an account.
  String _doneText(AppLocalizations l10n, String memberId) {
    if (widget.target != null) return l10n.registerPaymentDone;
    if (ref.read(membersWithoutAccountProvider).contains(memberId)) return l10n.registerPaymentDoneNoAccount;
    final members = ref.read(workspaceMembersProvider).settled ?? const <Member>[]; // empty-ok: whoever was chosen came from the list
    final left = members.any((m) => m.id == memberId && m.status == MemberStatus.exited);
    return left ? l10n.registerPaymentDoneLeft : l10n.registerPaymentDone;
  }

  /// The customers of the business while somebody among its [members] has left and the reader may read them; null where
  /// there is nothing to ask: only who left is looked up there.
  AsyncValue<List<BillingParty>>? _customersRead(List<Member> members) {
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    if (workspaceId == null || !members.any((m) => m.status == MemberStatus.exited)) return null;
    if (!ref.watch(billingCustomersReadableProvider)) return null;
    return ref.watch(billingCustomersProvider(workspaceId)).settledRead;
  }

  /// The choice of whose payment it is: the active members, then who left and is still one of the [customers].
  Widget _memberField(AppLocalizations l10n, List<Member> all, List<BillingParty> customers) {
    final members = all.where((m) => m.status == MemberStatus.active && !m.isKiosk);
    final names = ref.watch(memberNamesProvider).value ?? const {}; // empty-ok: names are labels; an unread one is left blank, never a figure
    return AppDropdownField<String>(
      key: const ValueKey('register-payment-member'),
      value: _memberId,
      label: l10n.registerPaymentMember,
      items: [
        for (final m in members) (m.id, customerNameText(l10n, names[m.id])),
        for (final c in _formerMembers(all, customers))
          (c.subjectId, nameWithWasMember(context, customerNameText(l10n, names[c.subjectId] ?? c.displayName), c.wasMember)),
      ],
      itemKey: (id) => ValueKey('register-payment-member-$id'),
      onChanged: (v) => setState(() => _memberId = v),
    );
  }

  /// Who of [members] left and is offered, by name: whoever is still one of the [customers], neither archived nor met once,
  /// and whose record was not joined into another.
  static List<BillingParty> _formerMembers(List<Member> members, List<BillingParty> customers) {
    final joined = members.joinedRecords;
    final left = {
      for (final m in members)
        if (m.status == MemberStatus.exited && !joined.isJoined(m.id)) m.id,
    };
    return [
      for (final c in customers)
        if (c.formerMember && !c.archived && !c.oneTime && left.contains(c.subjectId)) c,
    ]..sort((a, b) => compareNames(a.displayName, b.displayName));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final target = widget.target;
    // the members are read only to choose one: a customer the caller names is no choice
    final membersRead = target == null ? ref.watch(workspaceMembersProvider) : null;
    // #3680 — the choices are offered only from a list that was read.
    final members = membersRead?.settled ?? const <Member>[]; // empty-ok: read, or the stand-in is shown below
    final customersRead = _customersRead(members);
    final standIn = ReadsAnswer.of([?membersRead, ?customersRead]).standIn(
      onRetry: () => ref
        ..invalidate(workspaceMembersProvider)
        ..invalidate(billingCustomersProvider),
    );
    if (standIn != null) return SafeArea(child: standIn);
    final currency = ref.watch(currentWorkspaceProvider).value?.currencyCode ?? '';
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SheetShell(
          title: l10n.registerPaymentTitle,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    target?.advice ?? l10n.registerPaymentHint,
                    key: const ValueKey('register-payment-hint'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (target?.instead case final instead?)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        key: const ValueKey('register-payment-instead'),
                        onPressed: _busy
                            ? null
                            : () {
                                Navigator.of(context).pop(false);
                                instead.open();
                              },
                        child: Text(instead.label),
                      ),
                    ),
                  const SizedBox(height: AppSpacing.md),
                  if (target != null)
                    Text(
                      target.customerName,
                      key: const ValueKey('register-payment-customer'),
                      style: Theme.of(context).textTheme.titleSmall,
                    )
                  else
                    _memberField(l10n, members, customersRead?.settled ?? const []), // empty-ok: not asked for, or the stand-in is shown above
                  const SizedBox(height: AppSpacing.sm),
                  AppAmountField(
                    key: const ValueKey('register-payment-amount'),
                    controller: _amount,
                    label: l10n.registerPaymentAmount,
                    currency: currency,
                    allowNegative: false,
                    onChanged: (_) {
                      _tellAnswer();
                      _changed();
                    },
                  ),
                  if (target?.answer case final answer?) answer.view(context),
                  const SizedBox(height: AppSpacing.sm),
                  AppDropdownField<PaymentMethod>(
                    key: const ValueKey('register-payment-method'),
                    value: _method,
                    label: l10n.registerPaymentMethod,
                    items: [for (final m in PaymentMethod.values) (m, paymentMethodLabel(l10n, m))],
                    onChanged: (v) =>
                        setState(() => _method = v ?? PaymentMethod.other),
                  ),
                  const FormGap(),
                  AppDateField(
                    key: const ValueKey('register-payment-date'),
                    label: l10n.registerPaymentDate,
                    value: _paidOn.date,
                    first: DateTime(_today.year - 1),
                    last: addCalendarDays(_today, 1),
                    isRequired: true,
                    onChanged: (read) {
                      setState(() => _paidOn = read);
                      _tellAnswer();
                    },
                  ),
                  const FormGap(),
                  AppTextField(
                    key: const ValueKey('register-payment-note'),
                    controller: _note,
                    label: l10n.invoiceMatchNoteLabel,
                  ),
                  if (_refused case final words?)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.sm),
                      child: Text(
                        words,
                        key: const ValueKey('register-payment-refused'),
                        style: TextStyle(color: Theme.of(context).colorScheme.error),
                      ),
                    ),
                  if (target?.leave case final leave? when _refused != null && _mayLeave)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        key: const ValueKey('register-payment-leave'),
                        onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                        child: Text(leave.label),
                      ),
                    ),
                  const SizedBox(height: AppSpacing.lg),
                  FilledButton(
                    key: const ValueKey('register-payment-submit'),
                    onPressed:
                        _busy ||
                                _memberId == null ||
                                _cents == null ||
                                _paidOn.date == null ||
                                !(target?.answer?.readyFor(_cents, _paidOn.date) ?? true)
                            ? null
                            : _submit,
                    child: Text(l10n.registerPaymentSubmit),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
