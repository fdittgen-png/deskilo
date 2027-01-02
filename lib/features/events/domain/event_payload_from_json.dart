// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- the named values an event's payload carries, decoded once for the
// feed's words: why a payment could not be checked and how that ended, which
// way credentials changed, and the few flags a line turns on. A value a newer
// server writes is the neutral one each reader already showed.

import 'workspace_event.dart';

/// #4136 -- why a payment could not be checked at its provider.
enum PaymentAttemptProblem {
  unreachable('unreachable'),
  refused('refused'),
  notConfigured('not_configured'),
  unknownOrder('unknown_order'),
  mismatch('mismatch'),
  unexpectedAnswer('unexpected_answer'),
  recordFailed('record_failed'),
  approvedNotCaptured('approved_not_captured'),

  /// A reason a newer server writes: shown as written.
  unknown('');

  const PaymentAttemptProblem(this.wire);

  /// The reason as the payload stores it.
  final String wire;

  /// [raw] as this app reads it; a reason it does not know is [unknown].
  static PaymentAttemptProblem fromWire(Object? raw) {
    for (final p in values) {
      if (p != unknown && p.wire == raw) return p;
    }
    return unknown;
  }
}

/// #4136 -- how an unreadable payment attempt was later closed, if it was.
enum PaymentAttemptEnd {
  read('read'),
  settled('settled'),
  ended('ended'),

  /// Not closed yet, or closed in a way this app does not word.
  open('');

  const PaymentAttemptEnd(this.wire);

  /// The value as the payload stores it.
  final String wire;

  /// [raw] as this app reads it; anything else is [open].
  static PaymentAttemptEnd fromWire(Object? raw) {
    for (final e in values) {
      if (e != open && e.wire == raw) return e;
    }
    return open;
  }
}

/// #3914 -- which way a provider's credentials changed.
enum CredentialChange {
  clear('clear'),
  replace('replace'),

  /// Set for the first time, or a change this app does not word.
  set('');

  const CredentialChange(this.wire);

  /// The value as the payload stores it.
  final String wire;

  /// [raw] as this app reads it; anything else is [set].
  static CredentialChange fromWire(Object? raw) {
    for (final c in values) {
      if (c != set && c.wire == raw) return c;
    }
    return set;
  }
}

/// The payload's named values, read once.
extension EventPayloadValues on WorkspaceEvent {
  /// #4136 -- why the payment could not be checked.
  PaymentAttemptProblem get paymentAttemptProblem => PaymentAttemptProblem.fromWire(payload['reason']);

  /// #4136 -- how the attempt was closed since.
  PaymentAttemptEnd get paymentAttemptEnd => PaymentAttemptEnd.fromWire(payload['ended']);

  /// #3914 -- which way the credentials changed.
  CredentialChange get credentialChange => CredentialChange.fromWire(payload['change']);

  /// The request was decided without the person it is about, who had left and is not asked any more.
  bool get subjectLeft => payload['subject_left'] == true;

  /// #3914 -- the credentials are the e-invoice connector's, not a payment provider's.
  bool get einvoiceCredentials => payload['area'] == 'einvoice';

  /// The provider whose credentials changed, as the payload names it.
  String get credentialProvider => '${payload['provider'] ?? ''}';

  /// The names of the credentials that changed; the payload holds no value.
  List<String> get credentialKeys => [
    if (payload['keys'] case final List<Object?> keys)
      for (final k in keys) '$k',
  ];

  /// A lease entry that gives notice, not one that changes the rent.
  bool get leaseNotice => payload['fn'] == 'notice';

  /// #4325 -- the e-invoice was prepared and never sent.
  bool get einvoicePreparedOnly => payload['phase'] == 'prepared';

  /// Whether the business goes on again; false when it was put to rest.
  bool get businessWoken => payload['change'] == 'woken';

  /// The WhatsApp group whose link does not work.
  String get whatsappGroupName => payload['name'] as String? ?? '';

  /// The supplier's number on the bill the entry is about; empty where it had none.
  String get billReference => switch (payload['reference']) {
    final String reference => reference,
    _ => '',
  };

  /// The number of the credit note that ended the hold on a bill; empty where none is named.
  String get creditReference => switch (payload['credit_reference']) {
    final String reference => reference,
    _ => '',
  };

  /// A kiosk device was revoked, not enrolled.
  bool get kioskRevoked => payload['change'] == 'revoked';

  /// The way a payment was made, as it was written; null where none was.
  String? get paymentWay => switch (payload['method']) {
    final String way => way,
    _ => null,
  };

  /// #4008 -- this house's welcome decided the join.
  bool get houseWelcomed => payload['by'] == 'house_welcome';

  /// The other house of the organisation a member who joins comes from, null for anybody else.
  String? get joinedFrom => switch (payload['from_workspace_name']) {
    final String name => name,
    _ => null,
  };

  /// Whether the person who joins used the code of an administrator, and becomes one once they are let in.
  bool get joinsAsAdmin => payload['as_admin'] == true;

  /// Whether the person who joins had left this business: they begin with what a new member is given.
  bool get joinsAgain => payload['returning'] == true;

  /// Whether the person who joins takes over the record the business kept for them.
  bool get takesOverRecord => payload['claimed'] == true;

  /// The first day of the pause this entry is about and its last one, where it has one; null for any other entry.
  ({DateTime? from, DateTime? until})? get pauseDays => type == EventType.memberStatusChange && payload['after'] == 'paused'
      ? (from: DateTime.tryParse('${payload['effective_on']}'), until: DateTime.tryParse('${payload['until']}'))
      : null;

  /// The day a pause was planned from that does not come: it was called off, or refused on that day; null for any other entry.
  DateTime? get calledOffPause => type == EventType.memberStatusChange && payload['called_off'] == true
      ? DateTime.tryParse('${payload['effective_on']}')
      : null;

  /// What the request is for, when it names it: the service with how often, or the place of a lease; empty otherwise.
  String get askedFor => switch (type) {
    EventType.serviceCharge => servedQuantity > 1 && servedName.isNotEmpty ? '$servedName ×$servedQuantity' : servedName,
    EventType.leaseChange => payload['premises'] as String? ?? '',
    _ => '',
  };

  /// Whether the payment of an invoice is one the business makes: the refund of a credit note.
  bool get paysBack => type == EventType.invoicePayment && payload['resolution'] == 'refunded';
}

/// What a consumption that awaits validation is of: the service's name and how many.
extension ServiceChargePayload on WorkspaceEvent {
  /// The service as the event names it, '' when it does not.
  String get servedName => payload['name'] as String? ?? '';

  /// How many were served, 0 when the event does not say.
  int get servedQuantity => (payload['quantity'] as num?)?.toInt() ?? 0;
}
