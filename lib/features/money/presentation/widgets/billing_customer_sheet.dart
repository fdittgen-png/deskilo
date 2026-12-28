// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4164 A2 -- the seller's editor of a billing customer: the name or company
// they are billed under, the postal identity, the tax numbers and a contact for
// the invoice. Domain-first: the pure rules run before anything is sent; the
// server's own refusals (a stale revision, no right) come back as a closed
// outcome of the command and are worded here, the sheet staying open.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/failure/problem_report.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/parties/customer_capacity.dart';
import '../../../../core/people/already_here.dart';
import '../../../../core/people/same_person.dart';
import '../../../../core/trace/server_answer_text.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/billing_customer_commands.dart';
import '../../domain/billing_customer.dart';
import '../../domain/business_link.dart' show NewLinkedRecord;
import '../../domain/sales_policy.dart';
import '../customer_group_words.dart';
import '../orders/partial_delivery_field.dart';
import '../payment_method_labels.dart';
import 'billing_party_fields.dart';
import 'new_from_code.dart';

/// Opens the editor. [existing] edits a customer (at the revision it was read);
/// null creates one. [may] says what the sheet offers: `change` to save it; without that it
/// shows [existing], an invented person, and says why nothing can be changed; `capacity` the
/// business/person choice, which needs the right to issue invoices, `vatLookup` the search in the EU VAT register,
/// `paymentMethod` how the customer usually pays, which only an order reads
/// (sales orders on), `policies` what may be said of its orders (delivery in parts, delivery charges), and
/// `groups` the customer groups of the business, or why they could not be read. [from] is the
/// customer that is changed, or what is known already of a new one; a new customer starts in the country of [business],
/// the person's own. [heard] is told of a record refused as changed or gone, with the scope of
/// the open sheet to read it again through, and of the subject id of the customer as soon as the server keeps it. Returns true when something was saved.
Future<bool> showBillingCustomerSheet(
  BuildContext context, {
  required BillingCustomerCommands commands,
  required ({String id, String country, AskByCode? byCode}) business,
  ({BillingParty? kept, BillingPartyDraft? start}) from = (kept: null, start: null),
  required ({
    bool change,
    bool capacity,
    bool vatLookup,
    bool paymentMethod,
    Set<SalesPolicy> policies,
    OfferedCustomerGroups groups,
  }) may,
  ({ValueChanged<WidgetRef> onStale, ValueChanged<String> onSaved, ValueChanged<NewLinkedRecord> onLinked, TakesHit take})? heard,
}) async {
  final l10n = context.l10n;
  final existing = from.kept;
  final workspaceId = business.id;
  final readOnly = !may.change;
  final form = _BillingCustomerForm(
    existing,
    start: from.start,
    homeCountry: business.country,
    asksRegister: may.vatLookup,
    canSetCapacity: may.capacity,
    canSetPaymentMethod: may.paymentMethod,
    policies: may.policies,
    workspaceId: workspaceId,
    offered: may.groups,
    readGroups: () => commands.groups.offered(workspaceId),
    onStale: heard?.onStale,
    onSaved: heard?.onSaved,
    onLinked: heard?.onLinked,
    code: switch (business.byCode) {
      final ask? when existing == null => NewFromCode(ask),
      _ => null,
    },
    readOnly: readOnly,
  );
  if (existing == null) {
    form.here = AlreadyHere.within(
      ProviderScope.containerOf(context, listen: false),
      workspaceId: workspaceId,
      facts: form.facts,
      take: (hit) => heard?.take(hit, () => form.close()),
    );
  }
  final submitLabel = readOnly ? MaterialLocalizations.of(context).closeButtonLabel : l10n.commonSave;
  final done = await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: existing == null
          ? l10n.billingCustomerNewTitle
          : l10n.billingCustomerEditTitle,
      submitLabel: submitLabel,
      submitKey: ValueKey(readOnly ? 'billing-customer-read' : 'billing-customer-save'),
      submitLabelNow: () => form.byCode ? l10n.newFromCodeAsk : null,
      refusedFields: () => form.byCode ? form.code!.problems : const {},
      onDispose: form.dispose,
      // the party's own problems, worded as the one identity form words them
      validate: readOnly ? null : () => form.byCode ? const {} : form.party.problems(l10n),
      onSubmit: readOnly ? () async => null : () => form.submit(ref, l10n, commands, workspaceId),
      builder: (context, refresh) {
        form.close = () {
          // the person chose this way out: what was typed is not asked about
          TaskSession.maybeOf(context)?.completed();
          Navigator.of(context).pop(false);
        };
        return form.widgets(context, l10n, refresh);
      },
    ),
  );
  return done && !readOnly;
}

/// How the opener goes on with somebody who is here already, once `close` left the form; null when it cannot.
typedef TakesHit = VoidCallback? Function(PersonHit hit, VoidCallback close);

/// The state of one open editor: its fields, the capacity and the usual payment method being chosen.
class _BillingCustomerForm {
  _BillingCustomerForm(this.existing, {BillingPartyDraft? start, required String homeCountry, required this.asksRegister, required this.canSetCapacity, required this.canSetPaymentMethod, required this.policies, required this.workspaceId, required this.offered, required this.readGroups, this.onStale, this.onSaved, this.onLinked, this.code, this.readOnly = false})
    : party = BillingPartyFields(existing?.draft ?? start, homeCountry),
      capacity = existing?.capacity,
      paymentMethod = existing?.paymentMethod,
      groupId = existing?.group?.id;

  final BillingParty? existing;

  /// The code of a business on DesKilo that takes the place of the other fields; null while a customer is edited.
  final NewFromCode? code;

  /// Told the customer that was made from a code.
  final ValueChanged<NewLinkedRecord>? onLinked;

  /// Who is here already with what is typed; null while a customer is edited.
  AlreadyHere? here;

  /// Leaves the form without saving, for a customer who is here.
  VoidCallback close = () {};

  /// What a second record of the same customer is found by.
  PersonFacts facts() {
    final d = read();
    return PersonFacts(
      firstName: d.firstName,
      lastName: d.lastName,
      company: d.company,
      vatId: d.vatId,
      legalId: d.legalId,
      email: d.email,
      phone: d.phone,
      postalCode: d.postalCode,
      country: d.countryCode,
    );
  }

  /// Whether a code is typed.
  bool get byCode => code?.typed ?? false;

  /// Lets go of what the fields hold.
  void dispose() {
    here?.dispose();
    party.dispose();
    code?.dispose();
  }

  /// Whether the fields are only shown: they hold an invented person, which must not be saved over the real one.
  final bool readOnly;

  /// Whether the EU VAT register is offered beside the VAT number.
  final bool asksRegister;
  final bool canSetCapacity;

  /// The identity's fields: the one form every billing party is entered in.
  final BillingPartyFields party;
  String? capacity;
  bool _capacityChanged = false;

  /// Whether the editor offers how the customer usually pays.
  final bool canSetPaymentMethod;

  /// How the customer usually pays, as chosen; null: none.
  PaymentMethod? paymentMethod;
  bool _paymentMethodChanged = false;

  /// Every customer group of the business, archived ones included, or why they could not be read.
  OfferedCustomerGroups offered;

  /// Reads the groups again, after a read that failed.
  final Future<OfferedCustomerGroups> Function() readGroups;

  /// The group the customer is in, as chosen; null: none.
  String? groupId;
  bool _groupChanged = false;

  /// The groups the customer may be put in: those in use, and the one it is in even when it was archived since.
  List<CustomerGroup> get _choices => [
    for (final g in offered.groups)
      if (!g.archived || g.id == existing?.group?.id) g,
  ];

  /// The business the customer is of.
  final String workspaceId;

  /// Whether the editor offers the partial delivery of the customer's orders, and what was chosen there.
  final Set<SalesPolicy> policies;
  final _policyChoices = SalesPolicyChoice.each();

  /// The identity as this sheet last saved it, so that a second save after the group, the usual method or a policy was not
  /// kept does not meet its own change as somebody else's; null before one.
  String? _keptContent;

  /// Whether the party may be in a group: a member that chose a billing identity is no customer of one.
  bool get _hasGroup => existing?.keepsRecord ?? true;
  final _attempt = BillingCustomerCreateAttempt();

  BillingPartyDraft read() => party.read();

  /// #4639 -- told when the server says the record changed or is gone: whoever
  /// opened the sheet reads the customers again, so opening it again shows
  /// the current record, not the one that was refused.
  final ValueChanged<WidgetRef>? onStale;

  /// Hears the subject id of the customer once the server keeps it.
  final ValueChanged<String>? onSaved;

  /// Sends the draft of the sheet open in [ref]; null when saved, else the
  /// sentence to show.
  Future<String?> submit(
    WidgetRef ref,
    AppLocalizations l10n,
    BillingCustomerCommands commands,
    String workspaceId,
  ) async {
    if (byCode) {
      final record = await code!.ask(l10n);
      if (record == null) return code!.problems.values.first;
      onSaved?.call(record.recordId);
      onLinked?.call(record);
      return null;
    }
    final stated = canSetCapacity && _capacityChanged ? capacity : null;
    final saved = existing;
    final draft = read();
    final content = '${draft.toWire()} $stated';
    final outcome = saved == null
        ? await commands.create(workspaceId, draft, capacity: stated, attempt: _attempt)
        // what this sheet kept already is not sent again: only what follows it was not kept
        : _keptContent == content
        ? CommandDone(saved.subjectId)
        : await commands.save(workspaceId, saved, draft, capacity: stated);
    if (outcome is CommandDone) _keptContent = content;
    if (outcome case CommandRefused(
      refusal: Refusal(
        cause: BillingCustomerRefusal(kind: BillingCustomerRefusalKind.stale || BillingCustomerRefusalKind.unknownCustomer),
      ),
    )) {
      onStale?.call(ref);
    }
    if (outcome case CommandDone(value: final subjectId)) {
      onSaved?.call(subjectId);
      // the save does not wait for it, and stands whatever comes of it
      unawaited(here?.saved(PersonHitKind.customer, subjectId));
    }
    // the usual method is its own command: sent once the identity is saved, for the customer it was saved as
    if (outcome case CommandDone(value: final subjectId) when canSetPaymentMethod && _paymentMethodChanged) {
      final method = await commands.setPaymentMethod(workspaceId, subjectId, paymentMethod);
      if (method is! CommandDone) return l10n.billingCustomerPaymentMethodNotSaved;
      _paymentMethodChanged = false;
    }
    // so is the group
    if (outcome case CommandDone(value: final subjectId) when _groupChanged) {
      final problem = await commands.groups.give(workspaceId, subjectId, groupId);
      if (problem != null) return l10n.billingCustomerGroupNotSaved(customerGroupProblemText(l10n, problem));
      _groupChanged = false;
    }
    // and so is each policy
    if (outcome case CommandDone(value: final subjectId)) {
      for (final MapEntry(key: policy, value: choice) in _policyChoices.entries) {
        if (!choice.touched) continue;
        final kept = await commands.policies
            .setPolicy(workspaceId, policy, SalesPolicyScope.customer, subjectId, allowed: choice.own);
        if (!kept) return policy.customerNotSaved(l10n);
        choice.saved();
      }
    }
    return billingCustomerProblemText(l10n, outcome);
  }

  List<Widget> widgets(
    BuildContext context,
    AppLocalizations l10n,
    VoidCallback refresh,
  ) => [
    if (readOnly) ...[
      Text(l10n.recordingPrivacyWriteRefused, key: const ValueKey('billing-customer-read-only')),
      const FormGap(),
    ],
    ...?code?.widgets(l10n, refresh),
    // a business that is on DesKilo states the rest itself; what was typed stays for when the code is taken out
    if (!byCode) ..._fields(context, l10n, refresh),
  ];

  /// Everything a customer typed by hand has.
  List<Widget> _fields(BuildContext context, AppLocalizations l10n, VoidCallback refresh) => [
    ...party.widgets(
      l10n,
      refresh,
      here: here,
      enabled: !readOnly,
      lookupWorkspaceId: asksRegister && !readOnly ? workspaceId : null,
    ),
    if (canSetCapacity) ..._capacityChoice(context, l10n, refresh),
    if (canSetPaymentMethod) ..._paymentMethodChoice(context, l10n, refresh),
    if (_hasGroup)
      if (offered.failure case final failure?)
        ..._groupsUnread(l10n, failure, refresh)
      else if (_choices.isNotEmpty)
        // a business without groups has no choice
        ..._groupChoice(l10n, refresh),
    // nor has it a word of its own: its orders follow the business
    if (_hasGroup && !readOnly)
      for (final policy in policies) PartyPolicyField(
        key: ValueKey('customer-${policy.slug}-field'),
        policy: policy,
        workspaceId: workspaceId,
        party: (scope: SalesPolicyScope.customer, id: existing?.subjectId),
        above: SalesPolicyScope.aboveCustomer(groupId),
        choice: _policyChoices[policy]!,
        onChanged: refresh,
      ),
  ];

  /// The groups could not be read: said in the place of the choice, with Try again. A save leaves the group as it is.
  List<Widget> _groupsUnread(AppLocalizations l10n, Object failure, VoidCallback refresh) => [
    const FormGap(),
    Text(l10n.billingCustomerGroup),
    ReadFailureBanner(
      error: failure,
      retryKey: const ValueKey('billing-customer-group-retry'),
      onRetry: () async {
        offered = await readGroups();
        refresh();
      },
    ),
  ];

  /// The group the customer is sorted into: one of the business's, or none. An archived one is marked.
  List<Widget> _groupChoice(AppLocalizations l10n, VoidCallback refresh) => [
    const FormGap(),
    AppDropdownField<String>(
      key: const ValueKey('billing-customer-group'),
      label: l10n.billingCustomerGroup,
      value: groupId ?? '',
      items: [
        ('', l10n.billingCustomerGroupNone),
        for (final g in _choices)
          (g.id, g.archived ? l10n.billingCustomerGroupArchived(g.name) : g.name),
      ],
      itemKey: (id) => ValueKey('billing-customer-group-${id.isEmpty ? 'none' : id}'),
      onChanged: readOnly ? null : (chosen) {
        groupId = (chosen == null || chosen.isEmpty) ? null : chosen;
        _groupChanged = true;
        refresh();
      },
    ),
  ];

  /// How the customer usually pays: a method of the app's list, or none. A new order of the customer takes it.
  List<Widget> _paymentMethodChoice(BuildContext context, AppLocalizations l10n, VoidCallback refresh) => [
    const FormGap(),
    AppDropdownField<String>(
      key: const ValueKey('billing-customer-payment-method'),
      label: l10n.billingCustomerPaymentMethod,
      value: paymentMethod?.wireName ?? '',
      items: [
        ('', l10n.orderPaymentMethodNone),
        for (final method in PaymentMethod.displayOrder) (method.wireName, paymentMethodLabel(l10n, method)),
      ],
      itemKey: (wire) => ValueKey('billing-customer-payment-method-${wire.isEmpty ? 'none' : wire}'),
      helper: l10n.billingCustomerPaymentMethodHelper,
      onChanged: readOnly ? null : (chosen) {
        paymentMethod = PaymentMethod.fromWire(chosen);
        _paymentMethodChanged = true;
        refresh();
      },
    ),
  ];

  /// The business/person choice, a menu (a choice nobody has to re-state when
  /// they only edit an address).
  List<Widget> _capacityChoice(
    BuildContext context,
    AppLocalizations l10n,
    VoidCallback refresh,
  ) {
    String name(String? value) => switch (CustomerCapacity.fromWire(value)) {
      CustomerCapacity.business => l10n.billingCustomerBusiness,
      CustomerCapacity.consumer => l10n.billingCustomerConsumer,
      null => l10n.billingCustomerUnstated,
    };
    return [
      const FormGap(),
      // #4643 -- the kit's choice control, never a menu over a decorator
      AppDropdownField<String>(
        key: const ValueKey('billing-customer-capacity'),
        label: l10n.billingCustomerCapacity,
        value: capacity ?? '',
        items: [for (final v in const ['business', 'consumer', '']) (v, name(v.isEmpty ? null : v))],
        onChanged: readOnly ? null : (chosen) {
          capacity = (chosen == null || chosen.isEmpty) ? null : chosen;
          _capacityChanged = true;
          refresh();
        },
      ),
      const FormGap.small(),
      Text(
        l10n.billingCustomerCapacityHelper,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ];
  }
}

/// The sentence of a change of a customer that did not succeed; null when it did. A lost answer is not a refusal: the
/// customer may be saved.
String? billingCustomerProblemText<T>(AppLocalizations l10n, CommandOutcome<T> outcome) => switch (outcome) {
  CommandDone<T>() => null,
  CommandRefused<T>(refusal: Refusal(cause: BillingDraftInvalid())) => l10n.billingCustomerNameNeeded,
  CommandRefused<T>(refusal: Refusal(cause: final BillingCustomerRefusal r)) => _refusalText(l10n, r.kind),
  CommandRefused<T>() || CommandHeld<T>() => causeUnknown(l10n, l10n.billingCustomerSaveFailed),
  CommandUnreached<T>(:final failure) => serverAnswerText(l10n, failure) ?? l10n.failureServerNoAnswer,
};

String _refusalText(AppLocalizations l10n, BillingCustomerRefusalKind kind) =>
    switch (kind) {
      BillingCustomerRefusalKind.stale => l10n.billingCustomerStale,
      BillingCustomerRefusalKind.archived => l10n.billingCustomerMemberArchived,
      BillingCustomerRefusalKind.metOnce => l10n.billingCustomerMemberMetOnce,
      BillingCustomerRefusalKind.accessUnanswered => l10n.billingCustomerMemberAccessOpen,
      BillingCustomerRefusalKind.notLeft => l10n.billingCustomerStillMember,
      BillingCustomerRefusalKind.erased => l10n.billingCustomerErased,
      BillingCustomerRefusalKind.notAllowed => l10n.billingCustomerNotAllowed,
      BillingCustomerRefusalKind.unknownCustomer => l10n.billingCustomerGone,
      BillingCustomerRefusalKind.nameNeeded => l10n.billingCustomerNameNeeded,
      BillingCustomerRefusalKind.other => causeUnknown(l10n, l10n.billingCustomerSaveFailed),
    };
