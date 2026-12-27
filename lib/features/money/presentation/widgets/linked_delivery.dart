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

/// What the person left ticked in one form, and the business chosen for a customer who is linked with several. A customer is
/// ticked until somebody takes the tick away.
class LinkedDeliveryChoice extends ChangeNotifier {
  /// The choice of a form that is never opened again for the same invoice; of a credit note, over the invoice it [credits].
  LinkedDeliveryChoice({this.credits}) : _kept = null, _document = null;

  /// The choice of the form over [_document] (a quote, an order, a draft): a tick taken away before an issue whose
  /// answer never came is still away when the form is opened again.
  LinkedDeliveryChoice.of(WidgetRef ref, this._document) : _kept = ref.read(keptUnticksProvider), credits = null {
    if (_document case final document?) _unticked.addAll(_kept?[document] ?? const {});
  }

  final OutstandingAttempts<Set<String>>? _kept;
  final String? _document;
  final Set<String> _unticked = {};

  /// The invoice a credit note lowers, which it follows to the business that has it; null for an invoice.
  final String? credits;

  /// The business chosen for each customer who is linked with several. It is not kept with the document: the question is
  /// asked again rather than answered with what was meant earlier.
  final Map<String, String> _chosen = {};

  /// The business the invoice of [memberId] goes to, of several; null while the question has no answer.
  String? chosenFor(String memberId) => _chosen[memberId];

  /// Answers the question for [memberId] with the business [businessId], or with none of them.
  void choose(String memberId, String? businessId) {
    if (businessId != null) _chosen[memberId] = businessId;
    tick(memberId, on: businessId != null);
  }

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

/// What a recording names the business [businessId] by: as the customer [memberId], where that customer is this one business.
String _filmKey(String memberId, List<BillingPartyLink> links, String? businessId) {
  final alone = links.length == 1 && (businessId == null || links.single.targetWorkspaceId == businessId);
  return alone ? memberId : businessId ?? memberId;
}

/// The name of the business [business] with this id, among the [links] of the customer [memberId], as a screen shows it.
String linkedBusinessName(
  WidgetRef ref,
  String memberId,
  List<BillingPartyLink> links, {
  required String? businessId,
  required String business,
}) => filmedName(ref, _filmKey(memberId, links, businessId), business);

/// Before an invoice is issued, where it goes by itself: the ticked line "Goes straight to ..." of a customer with one
/// confirmed link, the question which business for a customer with several, and for a credit note that the link has ended.
/// Nothing for any other.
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
    final links = ref.watch(linkedCustomersProvider(workspaceId)).settled;
    final deliveries = ref.watch(linkedInvoiceDeliveriesProvider(workspaceId)).settled;
    if (links == null || deliveries == null) return const SizedBox.shrink();
    final ways = linkedWaysOf(id, links: links, deliveries: deliveries, credits: choice.credits);
    final linked = links[id] ?? const <BillingPartyLink>[];
    if (ways.ended.isNotEmpty) {
      final gone = deliveries[choice.credits]?.businessId;
      return Text(
        context.l10n.linkedDeliveryEnded(
          linkedBusinessName(ref, id, linked, businessId: gone, business: ways.ended),
        ),
        key: ValueKey('linked-delivery-ended-$id'),
      );
    }
    if (ways.to.isEmpty) return const SizedBox.shrink();
    final businesses = [
      for (final l in ways.to)
        (
          id: l.targetWorkspaceId,
          name: linkedBusinessName(ref, id, linked, businessId: l.targetWorkspaceId, business: l.business),
        ),
    ];
    return ListenableBuilder(
      listenable: choice,
      // a surface of its own: the coloured rows of a list would hide the press
      builder: (context, _) => Material(
        type: MaterialType.transparency,
        child: businesses.length > 1
            ? _LinkedBusinessQuestion(memberId: id, businesses: businesses, choice: choice, enabled: enabled)
            : AppCheckbox(
                key: ValueKey('linked-delivery-$id'),
                value: choice.isTicked(id),
                title: context.l10n.linkedDeliveryTo(businesses.single.name),
                onChanged: enabled ? (on) => choice.tick(id, on: on) : null,
              ),
      ),
    );
  }
}

/// The question which of several linked businesses an invoice goes to, with the way to send it to none. It starts without an
/// answer: an invoice is not sent on a guess.
class _LinkedBusinessQuestion extends StatelessWidget {
  /// The question for the customer [memberId], naming the [businesses]; the answer stands in [choice].
  const _LinkedBusinessQuestion({
    required this.memberId,
    required this.businesses,
    required this.choice,
    required this.enabled,
  });

  final String memberId;
  final List<({String id, String name})> businesses;
  final LinkedDeliveryChoice choice;
  final bool enabled;

  /// The answer that sends it to no business; no id of a business is empty.
  static const _none = '';

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(context.l10n.linkedDeliveryWhich),
      AppRadioRows<String?>(
        key: ValueKey('linked-delivery-question-$memberId'),
        rows: [
          for (final b in businesses)
            AppRadioRow(value: b.id, key: ValueKey('linked-delivery-$memberId-${b.id}'), title: Text(b.name)),
          AppRadioRow(
            value: _none,
            key: ValueKey('linked-delivery-$memberId-none'),
            title: Text(context.l10n.linkedDeliveryToNone),
          ),
        ],
        selected: choice.isTicked(memberId) ? choice.chosenFor(memberId) : _none,
        onSelected: enabled ? (id) => choice.choose(memberId, id == _none ? null : id) : null,
      ),
    ],
  );
}

/// The links by customer and what was delivered, as one press of Issue reads them.
typedef _Known = ({Map<String, List<BillingPartyLink>> links, Map<String, LinkedInvoiceDelivery> deliveries});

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
       _chosen = {..._choice._chosen},
       _filming = ref.read(recordingPrivacyProvider),
       _container = ProviderScope.containerOf(context, listen: false),
       _sending = LinkedSending(context) {
    if (customer != null) _choice.sent(customer, document: _document);
    final links = ref.read(linkedCustomersProvider(_workspaceId));
    final deliveries = ref.read(linkedInvoiceDeliveriesProvider(_workspaceId)).settled ?? const {}; // empty-ok: unread, the server keeps a credit note to the business of its invoice
    // links that could not be read are no links here: the form showed no line, and the invoice is issued as ever
    final read = links.settled ?? (links.isLoading ? null : const <String, List<BillingPartyLink>>{});
    if (read == null) return;
    _known = (links: read, deliveries: deliveries);
    if (read.isNotEmpty) _sending.commands;
  }

  final LinkedDeliveryChoice _choice;
  final String _workspaceId;
  final String? _document;
  final Set<String> _unticked;
  final Map<String, String> _chosen;
  final bool _filming;
  final ProviderContainer _container;
  final LinkedSending _sending;
  final Set<String> _taken = {};

  /// The customers with a confirmed link and what was delivered; null while they were still being read at the press.
  _Known? _known;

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
    final known = _known ??= await _read();
    await _sending.send([
      for (final MapEntry(key: memberId, value: invoiceId) in going.entries) ?_parcel(known, memberId, invoiceId),
    ]);
  }

  /// The invoice [invoiceId] of [memberId] on its way: to the only business it can go to, or to the one chosen; unsent while
  /// nobody chose, and null when it goes nowhere.
  LinkedParcel? _parcel(_Known known, String memberId, String invoiceId) {
    final linked = known.links[memberId] ?? const <BillingPartyLink>[];
    final to = linkedWaysOf(memberId, links: known.links, deliveries: known.deliveries, credits: _choice.credits).to;
    if (to.isEmpty) return null;
    String nameOf(BillingPartyLink l) =>
        _filming ? recordingName(_filmKey(memberId, linked, l.targetWorkspaceId), l.business) : l.business;
    final link = to.length == 1 ? to.single : to.where((l) => l.targetWorkspaceId == _chosen[memberId]).firstOrNull;
    if (link == null) return LinkedParcel.unchosen(invoiceId, to.map(nameOf).join(' / '));
    return _sending.commands.parcelOf(
      invoiceId,
      nameOf(link),
      businessId: link.targetWorkspaceId,
      ofSeveral: linked.length > 1,
    );
  }

  /// Waits for the links and the deliveries that were not read yet when Issue was pressed; none when they cannot be read.
  Future<_Known> _read() async {
    final links = _container.listen(linkedCustomersProvider(_workspaceId).future, (_, _) {});
    final deliveries = _container.listen(linkedInvoiceDeliveriesProvider(_workspaceId).future, (_, _) {});
    try {
      return (links: await links.read(), deliveries: await deliveries.read() ?? const {});
    } on Object catch (e, st) {
      TraceLogger.instance.error('money', 'links of customers not read', error: e, stackTrace: st);
      return (links: const <String, List<BillingPartyLink>>{}, deliveries: const <String, LinkedInvoiceDelivery>{});
    } finally {
      links.close();
      deliveries.close();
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

  /// Whether the names the server answers are replaced, as every name on a recorded screen.
  bool get _filming => _container.read(recordingPrivacyProvider);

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
        if (parcels.length > 1 && !_namesBusiness.contains(p.state))
          l10n.labelWithValue(p.business, _words(l10n, p, filming: _filming))
        else
          _words(l10n, p, filming: _filming),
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

/// The answers whose words name the business themselves.
const _namesBusiness = {
  LinkedDeliveryState.noPurchases,
  LinkedDeliveryState.otherBusiness,
  LinkedDeliveryState.ended,
};

/// What became of [parcel], in words; while [filming] a business the answer names has the name of a recording.
String _words(AppLocalizations l10n, LinkedParcel parcel, {required bool filming}) {
  final named = filming ? recordingName(parcel.invoiceId, parcel.named) : parcel.named;
  return switch (parcel.state) {
    LinkedDeliveryState.delivered => l10n.linkedDelivered(parcel.business),
    LinkedDeliveryState.noPurchases => l10n.linkedDeliveryNoPurchases(parcel.business),
    LinkedDeliveryState.noLink => l10n.linkedDeliveryNoLink,
    LinkedDeliveryState.copy => l10n.linkedDeliveryCopy,
    LinkedDeliveryState.choose => l10n.linkedDeliveryChoose,
    LinkedDeliveryState.otherBusiness => l10n.linkedDeliveryOther(named),
    LinkedDeliveryState.ended => l10n.linkedDeliveryEnded(named),
    LinkedDeliveryState.unanswered => l10n.linkedDeliveryNotDelivered,
  };
}
