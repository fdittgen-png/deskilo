// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An order for a customer met once. In the order's editor a switch replaces the customer picker by the identity form
// of a billing customer (the one form, billing_party_fields.dart), inline; the order's first save makes that customer,
// and a later save of a draft never confirmed edits it. On the order's page the customer is said to be one-time, and
// whoever manages the customers may keep it as a regular one.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/billing_customer.dart';
import '../../providers/billing_customer_providers.dart';
import '../screens/money_view_data.dart';
import '../widgets/billing_party_fields.dart';

/// What an order's editor holds of a one-time customer: whether the switch is on, whether the seller set it, the
/// party's fields and the problems shown under them, and one request id per party content, so a save sent again after
/// a lost answer makes the customer once.
class OrderOneTimeCustomer {
  /// Whether the order's customer is entered on the order.
  bool on = false;

  /// Whether the seller moved the switch: a retail order opens with it on only while nobody chose.
  bool touched = false;

  BillingPartyFields? _party;

  /// The problems shown under the fields, by field key.
  FieldErrors errors = const {};
  final Map<String, String> _requests = {};

  /// The business's own country, where a new one-time customer starts; read when the fields are first asked for.
  String homeCountry = '';

  /// The invented customer shown in their place while the app is being filmed.
  BillingPartyFields? _invented;

  /// Whether the fields come from a draft read back, not from the seller alone.
  bool _read = false;

  /// Whether the page is being filmed, as its last build saw it.
  bool filming = false;

  /// Whether the fields shown are those of the invented customer.
  bool get _showsInvented => _read && filming;

  /// The party's fields, those of a new customer the first time they are asked for.
  BillingPartyFields get party =>
      _showsInvented ? _invented! : _party ??= BillingPartyFields(null, homeCountry);

  /// Whether the fields of the customer read back are there; until then none are shown.
  bool get ready => !_read || (filming ? _invented : _party) != null;

  /// Whether the fields shown are only to be read: nobody edits an invented customer.
  bool get readOnly => _showsInvented;

  /// Whether a save sends the party: never the invented one, and none before the true one is there.
  bool get sends => on && !_showsInvented && ready;

  /// Takes the one-time customer [customer] of a draft read back into the fields, once, with the switch on. While
  /// filming it is the invented customer, who stands beside what the seller entered: that is back when filming ends.
  void takeFrom(BillingParty customer) {
    if (filming) {
      _invented ??= BillingPartyFields(customer.draft);
    } else {
      _party ??= BillingPartyFields(customer.draft);
    }
    if (!_read) on = true;
    _read = true;
  }

  /// The party as entered when it breaks none of the customer form's rules, else null with [errors] set.
  BillingPartyDraft? check(AppLocalizations l10n) {
    errors = party.problems(l10n);
    return errors.isEmpty ? party.read() : null;
  }

  /// The request id of a save that sends [draft]: the same content keeps its id, other content is another request.
  String requestIdFor(BillingPartyDraft draft) =>
      _requests.putIfAbsent(draft.toWire().entries.map((e) => '${e.key}=${e.value}').join('\u001f'), newRequestId);

  /// Releases the fields.
  void dispose() {
    _party?.dispose();
    _invented?.dispose();
  }
}

/// The switch that replaces the customer picker by the one-time customer's form.
class OrderOneTimeCustomerSwitch extends StatelessWidget {
  const OrderOneTimeCustomerSwitch({super.key, required this.value, required this.onChanged});

  final bool value;

  /// Null shows the switch disabled (while the order saves).
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppSwitchRow(
      key: const ValueKey('order-one-time-switch'),
      title: l10n.orderOneTimeCustomer,
      subtitle: l10n.orderOneTimeCustomerHelper,
      value: value,
      onChanged: onChanged,
    );
  }
}

/// The one-time customer's fields inline, each showing its own problem as the customer form shows it; editing a field
/// clears its problem. The EU VAT register is offered as it is there.
class OrderOneTimeCustomerFields extends ConsumerWidget {
  const OrderOneTimeCustomerFields({super.key, required this.state, required this.locked, required this.onChanged});

  final OrderOneTimeCustomer state;
  final bool locked;

  /// Called after a choice that redraws the fields, and after a problem was cleared.
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gates = MoneyViewData.gates(ref);
    final business = gates.workspace;
    state.homeCountry = business?.countryCode ?? '';
    return FormErrorsScope(
      errors: state.errors,
      onEdit: (key) {
        if (!state.errors.containsKey(key)) return;
        state.errors = {...state.errors}..remove(key);
        onChanged();
      },
      child: Column(
        key: const ValueKey('order-one-time-fields'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: state.party.widgets(
          context.l10n,
          onChanged,
          enabled: !locked && !state.readOnly,
          lookupWorkspaceId: gates.customerLookupOn && !state.readOnly ? business?.id : null,
        ),
      ),
    );
  }
}

/// On an order's page: its customer was met once. Whoever manages the customers may keep it as a regular customer of
/// the list; nothing is shown for a regular customer.
class OrderOneTimeCustomerCard extends ConsumerStatefulWidget {
  const OrderOneTimeCustomerCard({
    super.key,
    required this.workspaceId,
    required this.subjectId,
    required this.mayKeep,
  });

  final String workspaceId;
  final String subjectId;

  /// Whether the person may manage the billing customers, which keeping one is.
  final bool mayKeep;

  @override
  ConsumerState<OrderOneTimeCustomerCard> createState() => _OneTimeCardState();
}

class _OneTimeCardState extends ConsumerState<OrderOneTimeCustomerCard> {
  bool _busy = false;
  String? _said;

  Future<void> _keep() async {
    setState(() => _busy = true);
    final outcome = await ref.read(billingCustomerCommandProvider).keepOneTime(widget.workspaceId, widget.subjectId);
    if (!mounted) return;
    final l10n = context.l10n;
    setState(() {
      _busy = false;
      _said = outcome is CommandDone ? l10n.orderOneTimeKept : l10n.orderOneTimeKeepFailed;
    });
    // the customer list now holds it, and whoever reads it reads it again
    if (outcome is CommandDone) ref.invalidate(billingCustomersProvider(widget.workspaceId));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final customers = ref.watch(billingCustomersWithOneTimeProvider(widget.workspaceId)).value;
    final oneTime = customers?.any((c) => c.subjectId == widget.subjectId && c.oneTime) ?? false;
    if (!oneTime && _said == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Card.outlined(
        key: const ValueKey('order-one-time-card'),
        margin: EdgeInsets.zero,
        child: Padding(
          padding: AppSpacing.mdAll,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (oneTime) Text(l10n.orderOneTimeCustomer, style: Theme.of(context).textTheme.titleSmall),
              if (_said case final said?) Text(said, key: const ValueKey('order-one-time-said')),
              if (oneTime && widget.mayKeep) ...[
                const FormGap.small(),
                OutlinedButton(
                  key: const ValueKey('order-one-time-keep'),
                  onPressed: _busy ? null : () => unawaited(_keep()),
                  child: Text(l10n.orderOneTimeKeep),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
