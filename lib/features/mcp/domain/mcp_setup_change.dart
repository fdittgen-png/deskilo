// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- what an assistant's setup write proposes, decoded once: the kind
// of target and the fields it changes, as the server names them. A kind or a
// field a newer server sends is [McpSetupKind.unknown] / [McpSetupField.other]
// and is never read as one of these.

/// The kind of setup target a write proposes.
enum McpSetupKind {
  workspaceBasics('workspace_basics'),
  memberRights('member_rights'),
  invitation('invitation'),
  membershipPlan('membership_plan'),
  paymentInstructions('payment_instructions'),
  openingHours('opening_hours'),
  closureDays('closure_days'),
  numberSequence('number_sequence'),

  /// A target of another kind: the screen says nothing about it.
  unknown('');

  const McpSetupKind(this.wire);

  /// The kind as the server sends it.
  final String wire;

  /// [raw] as this app reads it; a kind it does not know is [unknown].
  static McpSetupKind fromWire(Object? raw) {
    for (final k in values) {
      if (k != unknown && k.wire == raw) return k;
    }
    return unknown;
  }
}

/// A field a setup write changes.
enum McpSetupField {
  invitee('invitee'),
  subscriptionLevel('subscription_level'),
  timezone('timezone'),
  defaultLocale('default_locale'),
  address('address'),
  openWeekdays('open_weekdays'),
  workStartMinutes('work_start_minutes'),
  halfBoundaryMinutes('half_boundary_minutes'),
  workEndMinutes('work_end_minutes'),
  prefix('prefix'),
  suffix('suffix'),
  datePart('date_part'),
  digits('digits'),
  reset('reset'),
  nextValue('next_value'),
  iban('iban'),
  bic('bic'),
  bankName('bank_name'),
  accountNumber('account_number'),
  bankCode('bank_code'),
  qrIban('qr_iban'),

  /// Another field: a permission of the role matrix, or one from a newer
  /// server, named by the screens that own it or shown as its own name.
  other('');

  const McpSetupField(this.wire);

  /// The field as the server names it.
  final String wire;

  /// Text fields whose empty value is shown as a dash, not as "none".
  static const Set<McpSetupField> dashWhenEmpty = {
    invitee,
    subscriptionLevel,
    timezone,
    defaultLocale,
    address,
    iban,
    bic,
    bankName,
    accountNumber,
    bankCode,
    qrIban,
  };

  /// [raw] as this app reads it; a field it does not know is [other].
  static McpSetupField fromWire(String? raw) {
    for (final f in values) {
      if (f != other && f.wire == raw) return f;
    }
    return other;
  }
}
