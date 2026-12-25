// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An invoice of a linked customer goes straight to that business once it is issued: the ticked line of the check step,
// and the delivery after the issue with its result in words.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/linked_delivery_commands.dart';
import '../../domain/linked_invoice_delivery.dart';
import '../../providers/linked_invoice_providers.dart';
import 'billing_party_link_texts.dart';

/// What one form offers and what the person left ticked. Only a line that was on the page is ever delivered.
class LinkedDeliveryChoice extends ChangeNotifier {
  final Map<String, String> _offered = {};
  final Set<String> _unticked = {};

  /// Whether the invoice of [memberId] goes to its business.
  bool isTicked(String memberId) => !_unticked.contains(memberId);

  /// Ticks or unticks the line of [memberId].
  void tick(String memberId, {required bool on}) {
    on ? _unticked.remove(memberId) : _unticked.add(memberId);
    notifyListeners();
  }

  /// Notes that the line of [memberId] is on the page for [business], or with null that it is not.
  void _offer(String memberId, String? business) =>
      business == null ? _offered.remove(memberId) : _offered[memberId] = business;

  /// The offered and ticked customers, each with the name its line said.
  Map<String, String> get _going => {
    for (final e in _offered.entries)
      if (isTicked(e.key)) e.key: e.value,
  };
}

/// The ticked line "Goes straight to ..." of a customer with a confirmed link; nothing for any other.
class LinkedDeliveryLine extends ConsumerWidget {
  /// The line of the customer [memberId]; it cannot be changed while not [enabled].
  const LinkedDeliveryLine({
    super.key,
    required this.workspaceId,
    required this.memberId,
    required this.choice,
    this.enabled = true,
  });

  final String workspaceId;
  final String? memberId;
  final LinkedDeliveryChoice choice;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = memberId;
    if (id == null) return const SizedBox.shrink();
    // links that cannot be read are no links here: the invoice is issued as ever
    final link = ref.watch(linkedCustomersProvider(workspaceId)).settled?[id];
    final business = link == null ? null : filmedName(ref, id, link.business);
    choice._offer(id, business);
    if (business == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: choice,
      // a surface of its own: the coloured rows of a list would hide the press
      builder: (context, _) => Material(
        type: MaterialType.transparency,
        child: AppCheckbox(
          key: ValueKey('linked-delivery-$id'),
          value: choice.isTicked(id),
          title: context.l10n.linkedDeliveryTo(business),
          onChanged: enabled ? (on) => choice.tick(id, on: on) : null,
        ),
      ),
    );
  }
}

/// The deliveries of one press of Issue. Made before the issue, so it holds what was ticked then; it outlives the form.
class LinkedDeliveryRun {
  /// Keeps what [choice] sends, and where the result is said once the form is closed.
  LinkedDeliveryRun(WidgetRef ref, BuildContext context, LinkedDeliveryChoice choice)
    : _going = choice._going,
      _commands = choice._going.isEmpty ? null : ref.read(linkedDeliveryCommandProvider),
      _container = ProviderScope.containerOf(context, listen: false),
      _host = Navigator.of(context, rootNavigator: true);

  final Map<String, String> _going;
  final LinkedDeliveryCommands? _commands;
  final ProviderContainer _container;
  final NavigatorState _host;
  final Set<String> _taken = {};

  /// Delivers the issued invoices of [invoiceOf] (by customer) in turn, each once however often this is called, and says
  /// what became of them. A customer whose line was not ticked is left out.
  Future<void> deliver(Map<String, String> invoiceOf) => _send([
    for (final MapEntry(key: memberId, value: invoiceId) in invoiceOf.entries)
      if (_going[memberId] case final business? when _taken.add(invoiceId)) LinkedParcel(invoiceId, business),
  ]);

  /// Sends those of [parcels] without an answer, and says what became of all.
  Future<void> _send(List<LinkedParcel> parcels) async {
    final commands = _commands;
    if (commands == null || parcels.isEmpty) return;
    await commands.send(parcels);
    _container.invalidate(linkedInvoiceDeliveriesProvider);
    if (_host.mounted) _say(_host.context, parcels);
  }

  /// The result in words, with "Send again" while an invoice has no answer.
  void _say(BuildContext context, List<LinkedParcel> parcels) {
    final l10n = context.l10n;
    final left = [for (final p in parcels) if (p.state != LinkedDeliveryState.delivered) p];
    final text = [
      if (parcels.length > 1) l10n.linkedDeliveryCount(parcels.length - left.length),
      for (final p in parcels.length > 1 ? left : parcels)
        if (parcels.length > 1 && p.state != LinkedDeliveryState.noPurchases)
          l10n.labelWithValue(p.business, _words(l10n, p.state, p.business))
        else
          _words(l10n, p.state, p.business),
    ].join('\n');
    if (left.isEmpty) return AppSnack.success(context, text);
    if (left.every((p) => p.state != LinkedDeliveryState.unanswered)) return AppSnack.info(context, text);
    AppSnack.error(
      context,
      text,
      action: SnackBarAction(
        key: const ValueKey('linked-delivery-again'),
        label: l10n.linkedDeliverySendAgain,
        onPressed: () => _send(parcels),
      ),
    );
  }
}

/// What became of a delivery to [business], in words.
String _words(AppLocalizations l10n, LinkedDeliveryState state, String business) => switch (state) {
  LinkedDeliveryState.delivered => l10n.linkedDelivered(business),
  LinkedDeliveryState.noPurchases => l10n.linkedDeliveryNoPurchases(business),
  LinkedDeliveryState.noLink => l10n.linkedDeliveryNoLink,
  LinkedDeliveryState.copy => l10n.linkedDeliveryCopy,
  LinkedDeliveryState.unanswered => l10n.linkedDeliveryNotDelivered,
};
