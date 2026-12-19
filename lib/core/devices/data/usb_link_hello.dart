// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4906 -- what a board says of itself in the hello frame of its USB link, read where it is read. Unauthenticated: shown
// to a person, never trusted for a decision. A hello that is not JSON, or names no board, is no hello.
// #5127 -- the hello also says where the board stands with its installation (its link) and, once the first screen of
// its use is drawn, that it is ready: that use and the revision of the settings it started with
// (firmware/till/main/usb_link_hello.h, test/fixtures/usb_link_hello.json). An install is finished on it.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show JsonReader, JsonShapeException;
import 'package:meta/meta.dart' show immutable;

import '../../trace/trace_logger.dart';

/// Where a board stands with its installation, as its hello says it.
enum UsbLinkBoardState {
  /// Not connected to a business yet: it shows its code.
  enroll,

  /// Connected, waiting for the owner's approval.
  pending,

  /// Approved, asking for a cashier.
  asking,

  /// Working.
  selling;

  static UsbLinkBoardState? of(String? wire) => values.where((s) => s.name == wire).firstOrNull;
}

/// #5127 -- the board drew the first screen of its use ([role], as its settings name it) with the settings of
/// [revision] (0: settings written without one).
typedef UsbLinkBoardReady = ({String role, int revision});

@immutable
class UsbLinkBoardHello {
  const UsbLinkBoardHello({required this.id, this.firmware, this.state, this.ready});

  /// The board's id as it says it (its readable short id).
  final String id;

  /// The firmware it says it runs, when it says one.
  final String? firmware;

  /// #5127 -- where it stands with its installation; null from a board that does not say it (yet, or ever).
  final UsbLinkBoardState? state;

  /// #5127 -- null until the first screen of its use is drawn.
  final UsbLinkBoardReady? ready;

  /// The hello in [payload], or null when it is not one.
  static UsbLinkBoardHello? fromPayload(List<int> payload) {
    try {
      final r = JsonReader.orEmpty(
        jsonDecode(utf8.decode(payload)),
        context: 'usb_link.hello',
      );
      final id = r.stringOrNull('id');
      if (id == null || id.isEmpty) return null;
      final ready = r.objectOrNull('ready');
      final role = ready?.stringOrNull('role');
      return UsbLinkBoardHello(
        id: id,
        firmware: r.stringOrNull('fw'),
        state: UsbLinkBoardState.of(r.stringOrNull('link')),
        ready: ready == null || role == null || role.isEmpty ? null : (role: role, revision: ready.intOrNull('rev') ?? 0),
      );
    } on JsonShapeException catch (e, st) {
      // a field of another type: a board that names nobody (the streams still work)
      TraceLogger.instance.warn(
        'devices',
        'a board hello of another shape',
        error: e,
        stackTrace: st,
      );
      return null;
    } on FormatException catch (e, st) {
      // not JSON: a board that names nobody (the streams still work)
      TraceLogger.instance.warn(
        'devices',
        'a board hello that is not JSON',
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }
}
