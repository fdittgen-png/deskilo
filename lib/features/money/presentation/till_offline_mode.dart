// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4373 (CS11) -- what the till knows about selling offline: the kit it is given (the device's queue, the server's port, the currency
// and the clock), what it shows (offline or not, how many sales wait, the sale just recorded, the answer of the last send) and the
// ways it says no (a line it holds no price for). The logic is `till_session_offline.dart`; the words are in `till_text.dart`.
import 'package:flutter/foundation.dart';

import '../../../core/failure/app_failure.dart' show TypedRefusal;

import '../domain/till_offline.dart';
import '../domain/till_offline_queue.dart';

/// Everything a till session needs to go on selling for cash when the connection is lost.
class TillOfflineKit {
  const TillOfflineKit({
    required this.queue,
    required this.port,
    required this.currency,
    required this.minorDigits,
    required this.now,
    this.reconnectEvery = kOfflineReconnectEvery,
  });

  final TillOfflineQueue queue;
  final TillOfflinePort port;
  final String currency;
  final int minorDigits;
  final DateTime Function() now;

  /// How often an offline till looks for its connection again (nothing a business sets: a technical interval).
  final Duration reconnectEvery;
}

/// A line the till has no price for on the device: nothing is guessed, the basket is not sold offline.
class TillOfflineNoPrice implements TypedRefusal {
  const TillOfflineNoPrice();
}

/// What came of sending the sales that waited: how many the server took, the ones it refused with their reason, the numbers it
/// finds missing, and the error of a send the server refused as a whole (a closed session): its sales stay on the device.
@immutable
class OfflineReport {
  const OfflineReport({required this.sessions});

  /// #4941 -- what came of each session's send: its answers, its missing numbers, why it stopped and what still waits.
  final List<OfflineSessionSync> sessions;

  int get accepted => sessions.fold(0, (a, s) => a + s.acceptedCount);

  /// How many sales stay on the device after the send.
  int get kept => sessions.fold(0, (a, s) => a + s.kept);

  bool get clean => sessions.every((s) => s.clean);
}

/// What the till shows of its offline state.
@immutable
class TillOfflineStatus {
  const TillOfflineStatus({this.active = false, this.waiting = 0, this.sale, this.report, this.unreadableKind, this.syncing = false});

  /// The till is selling offline: cash only, at the prices it held.
  final bool active;

  /// How many sales wait on the device to be sent.
  final int waiting;

  /// The sale just recorded offline: its device number is what the receipt carries.
  final OfflineSale? sale;

  /// The answer of the last send, until it is dismissed.
  final OfflineReport? report;

  /// #4962 -- why the offline state on the device could not be read, or null: nothing is sold offline until it is read again
  /// or a manager decides.
  final OfflineUnreadableKind? unreadableKind;

  bool get unreadable => unreadableKind != null;
  final bool syncing;

  TillOfflineStatus copyWith({
    bool? active,
    int? waiting,
    OfflineSale? Function()? sale,
    OfflineReport? Function()? report,
    OfflineUnreadableKind? Function()? unreadable,
    bool? syncing,
  }) => TillOfflineStatus(
    active: active ?? this.active,
    waiting: waiting ?? this.waiting,
    sale: sale == null ? this.sale : sale(),
    report: report == null ? this.report : report(),
    unreadableKind: unreadable == null ? unreadableKind : unreadable(),
    syncing: syncing ?? this.syncing,
  );
}
