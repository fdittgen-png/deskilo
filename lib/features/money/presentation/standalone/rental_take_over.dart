// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the open rentals of a customer come onto a new invoice: all at once when the invoice is opened for them, or offered
// when a customer is chosen by hand. It changes the draft's lines and nothing else; the server writes the amounts.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../../../../core/state/settled_value.dart';
import '../../../../core/time/business_calendar.dart';
import '../../domain/rental_charges.dart';
import '../../domain/rental_invoice_request.dart';
import '../../providers/billing_customer_names.dart' show billingCustomersReadableProvider;
import '../../providers/billing_customer_providers.dart' show billingCustomersProvider;
import '../../providers/business_day_provider.dart';
import '../../providers/customer_rentals_providers.dart' show mayInvoiceRentalsProvider;
import '../../providers/money_providers.dart' show dunningRulesProvider, invoicingBusinessProvider;
import '../../providers/payment_term_profile_providers.dart';
import '../../providers/rental_charge_providers.dart' show rentalsToInvoiceProvider;
import '../../providers/standalone_invoice_providers.dart' show invoiceDueDaysProvider;
import 'document_composer.dart';
import 'standalone_line_form.dart';

/// The rentals of the customer of one invoice being composed.
class RentalTakeOver {
  RentalTakeOver({
    required this._ref,
    required this._draft,
    required this.locked,
    required this.repaint,
    required this.edited,
    required this.filled,
  });

  final WidgetRef _ref;
  final CommercialDocumentDraft _draft;

  /// Whether a request is under way, during which the draft keeps its lines.
  final bool Function() locked;

  /// Shows what changed here; [edited] is called when the draft's lines changed, [filled] when an invoice opened for its
  /// rentals is complete.
  final VoidCallback repaint;
  final VoidCallback edited;
  final VoidCallback filled;

  /// Whether the invoice still waits for the rentals it was opened for, and why they could not be read.
  bool opening = false;
  Object? failure;

  /// How many of the rentals the invoice was opened for are not open any more; null when none is left of a customer's
  /// rentals up to today, whose number is not known.
  int? gone = 0;

  /// Whether the customer was chosen by hand, so that their rentals are offered.
  bool offered = false;

  RentalInvoiceRequest? _request;
  String? _customer;

  /// Whether the rentals of the customer just chosen are still to be put on the draft.
  bool _pending = false;
  ProviderSubscription<Object?>? _reads;

  String get _workspaceId => _ref.read(invoicingBusinessProvider).id;

  /// Starts from the draft as it was opened. With a [request] its rentals are read as soon as the person's right to them
  /// is known, unless a customer was chosen before that.
  void start(RentalInvoiceRequest? request) {
    _customer = _draft.subject;
    if (request == null) return;
    _ref.listenManual(mayInvoiceRentalsProvider, (_, may) {
      if (!may || _request != null || _draft.subject != null) return;
      _request = request;
      unawaited(open());
    }, fireImmediately: true);
  }

  /// Starts a draft that opens with its customer chosen: the rentals of the customer are offered as after a choice by
  /// hand, as soon as the person's right to them is known.
  void startChosen() {
    var open = false;
    _ref.listenManual(mayInvoiceRentalsProvider, (_, may) {
      if (!may || _draft.subject == _customer) return;
      customerSeen();
      // while the page is being made nothing is drawn yet
      if (open) edited();
    }, fireImmediately: true);
    open = true;
  }

  /// Reads the rentals the invoice was opened for and fills the draft with them; also the way to try again.
  Future<void> open() async {
    final request = _request;
    if (request == null) return;
    if (failure != null) _ref.invalidate(rentalsToInvoiceProvider(_workspaceId));
    opening = true;
    failure = null;
    repaint();
    _listen();
    final read = await AsyncValue.guard(() => _find(request));
    if (!_ref.context.mounted) return;
    opening = false;
    switch (read) {
      case AsyncData(value: (:final found, :final known)):
        if (known) _customer = _draft.subject = request.customerId;
        _take(found);
        gone = request.reservationIds.isEmpty ? (found.isEmpty ? null : 0) : request.reservationIds.length - found.length;
        repaint();
        if (found.isNotEmpty) filled();
      // #4414 kept: the composer shows it in the shared banner
      case AsyncError(:final error):
        failure = error;
        repaint();
      case AsyncLoading():
        break;
    }
  }

  /// The open rentals [request] asks for, and whether its customer is one of the business's. The payment terms are read
  /// before it answers: the invoice is checked at once, and would otherwise fall due under the terms known by then.
  Future<({List<RentalToInvoice> found, bool known})> _find(RentalInvoiceRequest request) async {
    final id = _workspaceId;
    final open = await _ref.read(rentalsToInvoiceProvider(id).future);
    if (!_ref.context.mounted) return (found: const <RentalToInvoice>[], known: false);
    final found = request.pick(open, today: _ref.read(businessDayProvider), dayOf: _dayOf);
    if (found.isEmpty) {
      if (!_ref.read(billingCustomersReadableProvider)) return (found: found, known: false);
      final parties = await _ref.read(billingCustomersProvider(id).future);
      return (found: found, known: parties.any((p) => p.subjectId == request.customerId && !p.archived));
    }
    final customer = (workspaceId: id, memberId: request.customerId);
    final terms = invoiceTermsInForceProvider((workspaceId: id, profileId: null, memberId: request.customerId));
    // held while they are read: nobody shows them yet
    final held = [
      _ref.listenManual(invoiceDueDaysProvider, (_, _) {}),
      _ref.listenManual(terms, (_, _) {}),
    ];
    // terms that cannot be read leave the business's own days, as for a customer picked by hand
    if (_ref.read(paymentTermProfilesOnProvider)) {
      await AsyncValue.guard(() => Future.wait<Object?>([
        _ref.read(paymentTermProfilesProvider(id).future),
        _ref.read(memberPaymentTermProfileProvider(customer).future),
      ]));
    }
    if (_ref.context.mounted && _ref.read(terms) == null) {
      await AsyncValue.guard(() => _ref.read(dunningRulesProvider.future));
    }
    for (final read in held) {
      read.close();
    }
    return (found: found, known: true);
  }

  /// Takes note of the draft's customer after an edit: another one, chosen by hand, has their rentals up to today put on
  /// the draft.
  void customerSeen() {
    if (_draft.subject == _customer) return;
    _customer = _draft.subject;
    gone = 0;
    _pending = offered = _customer != null && _ref.read(mayInvoiceRentalsProvider);
    if (!offered) return;
    _listen();
    _takePending();
  }

  /// Puts rentals that were read while a request was under way on the draft once it has ended.
  void arrived() {
    if (_takePending()) edited();
  }

  /// Whether each of the customer's rentals up to today is on the draft: all, none, or null for some of them.
  bool? get taken {
    final due = _due;
    final on = due.where((r) => _lineOf(r) != null).length;
    return on == 0 ? false : (on == due.length ? true : null);
  }

  /// Puts the customer's rentals up to today on the draft, or takes them off when all of them are on it.
  void toggle() {
    final due = _due;
    if (taken ?? false) {
      for (final r in due) {
        _draft.removeLine(_draft.lines.indexOf(_lineOf(r)!));
      }
    } else {
      _take(due);
    }
    edited();
  }

  /// The open rentals of the customer up to today, as last read.
  List<RentalToInvoice> get _due => rentalsOfferedTo(_ref.read, _workspaceId, _customer) ?? const [];

  /// Keeps the open rentals read while the invoice is composed.
  void _listen() => _reads ??= _ref.listenManual(rentalsToInvoiceProvider(_workspaceId), (_, _) => arrived());

  /// Puts the rentals of the customer just chosen on the draft, if they are read and nothing is under way. Answers
  /// whether it changed a line.
  bool _takePending() {
    if (!_pending || locked()) return false;
    final due = rentalsOfferedTo(_ref.read, _workspaceId, _customer);
    if (due == null) return false;
    _pending = false;
    _take(due);
    return due.isNotEmpty;
  }

  /// Adds a line for each of [rentals] that has none yet. The empty line nobody wrote in goes: it could not be issued.
  void _take(List<RentalToInvoice> rentals) {
    if (rentals.isEmpty) return;
    final calendar = _ref.read(businessCalendarProvider);
    for (final line in _draft.lines.where((line) => line.isUntouched).toList()) {
      _draft.lines.remove(line);
      line.dispose();
    }
    for (final r in rentals) {
      if (_lineOf(r) != null) continue;
      _draft.lines.add(StandaloneLineForm(from: rentalInvoiceLine(r, wall: (at) => businessWallOf(calendar, at))));
    }
  }

  /// The line of [rental] on the draft, if it is there.
  StandaloneLineForm? _lineOf(RentalToInvoice rental) =>
      _draft.lines.where((line) => line.rental?.reservationChargeId == rental.chargeId).firstOrNull;

  /// The business's day of [instant].
  DateTime _dayOf(DateTime instant) => businessDayOf(_ref.read(businessCalendarProvider), instant);
}

/// The open rentals of [customer] up to today, or null while they are not read. [read] reads or watches a provider.
List<RentalToInvoice>? rentalsOfferedTo(
  T Function<T>(ProviderListenable<T> provider) read,
  String workspaceId,
  String? customer,
) {
  final open = read(rentalsToInvoiceProvider(workspaceId)).settled;
  final calendar = read(businessCalendarProvider);
  return open == null
      ? null
      : rentalsDue(
          open.where((r) => r.memberId == customer),
          today: read(businessDayProvider),
          dayOf: (at) => businessDayOf(calendar, at),
        );
}
