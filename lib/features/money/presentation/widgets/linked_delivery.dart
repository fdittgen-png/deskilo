// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An invoice of a linked customer goes straight to that business once it is issued: the ticked line of the check step,
// and the delivery after the issue with its result in words.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_privacy.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/linked_delivery_commands.dart';
import '../../domain/billing_party_link.dart';
import '../../providers/linked_invoice_providers.dart';
import '../../providers/outstanding_attempts.dart';
import 'billing_party_link_texts.dart';

/// What the person left ticked in one form. A customer is ticked until somebody takes the tick away.
class LinkedDeliveryChoice extends ChangeNotifier {
  /// The choice of a form that is never opened again for the same invoice.
  LinkedDeliveryChoice() : _kept = null, _document = null;

  /// The choice of the form over [_document] (a quote, an order, a draft): a tick taken away before an issue whose
  /// answer never came is still away when the form is opened again.
  LinkedDeliveryChoice.of(WidgetRef ref, this._document) : _kept = ref.read(keptUnticksProvider) {
    if (_document case final document?) _unticked.addAll(_kept?[document] ?? const {});
  }

  final OutstandingAttempts<Set<String>>? _kept;
  final String? _document;
  final Set<String> _unticked = {};

  /// Whether the invoice of [memberId] goes to its business.
  bool isTicked(String memberId) => !_unticked.contains(memberId);

  /// Ticks or unticks the line of [memberId].
  void tick(String memberId, {required bool on}) {
    on ? _unticked.remove(memberId) : _unticked.add(memberId);
    notifyListeners();
  }

  /// Notes that the invoice of [memberId] is being issued with the line as it stands now, for the form's document or
  /// for [document], which it can be issued from as well.
  void sent(String memberId, {String? document}) =>
      _keep(memberId, document ?? _document, unticked: !isTicked(memberId));

  /// Notes that the invoice of [memberId] stands: the next one starts ticked.
  void answered(String memberId, {String? document}) => _keep(memberId, document ?? _document, unticked: false);

  /// Keeps or forgets that [memberId] was unticked for [document].
  void _keep(String memberId, String? document, {required bool unticked}) {
    final kept = _kept;
    if (kept == null || document == null) return;
    final now = {...?kept[document]}..remove(memberId);
    if (unticked) now.add(memberId);
    now.isEmpty ? kept.remove(document) : kept[document] = now;
  }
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

/// The deliveries of one press of Issue. Made before the issue, so it holds what was unticked then; it outlives the form.
///
/// Who gets an invoice is a matter of the issued customers and the confirmed links, never of which lines were drawn: a
/// long list draws only the rows near the window.
class LinkedDeliveryRun {
  /// Keeps what [choice] leaves out, the links of the business [_workspaceId] as far as they are read, and where the
  /// result is said once the form is closed.
  ///
  /// Issuing for one [customer], a tick taken away is kept with the document of the choice, or with [_document], until
  /// the invoice stands.
  LinkedDeliveryRun(
    WidgetRef ref,
    BuildContext context,
    this._choice,
    this._workspaceId, {
    String? customer,
    this._document,
  }) : _unticked = {..._choice._unticked},
       _filming = ref.read(recordingPrivacyProvider),
       _container = ProviderScope.containerOf(context, listen: false),
       _sending = LinkedSending(context) {
    if (customer != null) _choice.sent(customer, document: _document);
    final links = ref.read(linkedCustomersProvider(_workspaceId));
    // links that could not be read are no links here: the form showed no line, and the invoice is issued as ever
    _links = links.hasError && !links.isLoading ? const {} : links.settled;
    if (_links?.isNotEmpty ?? false) _sending.commands;
  }

  final LinkedDeliveryChoice _choice;
  final String _workspaceId;
  final String? _document;
  final Set<String> _unticked;
  final bool _filming;
  final ProviderContainer _container;
  final LinkedSending _sending;
  final Set<String> _taken = {};

  /// The customers with a confirmed link; null while they were still being read at the press.
  Map<String, BillingPartyLink>? _links;

  /// Delivers the issued invoices of [invoiceOf] (by customer) in turn, each once however often this is called, and says
  /// what became of them. A customer who was unticked is left out.
  Future<void> deliver(Map<String, String> invoiceOf) async {
    for (final customer in invoiceOf.keys) {
      _choice.answered(customer, document: _document);
    }
    final going = {
      for (final e in invoiceOf.entries)
        if (!_unticked.contains(e.key) && _taken.add(e.value)) e.key: e.value,
    };
    if (going.isEmpty) return;
    final links = _links ??= await _readLinks();
    await _sending.send([
      for (final MapEntry(key: memberId, value: invoiceId) in going.entries)
        if (links[memberId] case final link?)
          _sending.commands.parcelOf(invoiceId, _filming ? recordingName(memberId, link.business) : link.business),
    ]);
  }

  /// Waits for the links that were not read yet when Issue was pressed; none when they cannot be read.
  Future<Map<String, BillingPartyLink>> _readLinks() async {
    final reading = _container.listen(linkedCustomersProvider(_workspaceId).future, (_, _) {});
    try {
      return await reading.read();
    } on Object catch (e, st) {
      TraceLogger.instance.error('money', 'links of customers not read', error: e, stackTrace: st);
      return const {};
    } finally {
      reading.close();
    }
  }
}

/// Sends invoices to linked businesses and says what became of them, on the page that is open when the answer comes.
class LinkedSending {
  /// Speaks on the root page of [context], which outlives the form or the sheet that sends.
  LinkedSending(BuildContext context)
    : _container = ProviderScope.containerOf(context, listen: false),
      _host = Navigator.of(context, rootNavigator: true);

  final ProviderContainer _container;
  final NavigatorState _host;

  /// The commands of the business that was open first: the parcels stay with it.
  late final LinkedDeliveryCommands commands = _container.read(linkedDeliveryCommandProvider);

  /// Sends those of [parcels] without an answer, and says what became of all.
  Future<void> send(List<LinkedParcel> parcels) async {
    if (parcels.isEmpty) return;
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
        onPressed: () => send(parcels),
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
