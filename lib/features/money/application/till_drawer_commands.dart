// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367 -- the cash drawer's commands: each is one call to the server and what it makes stale. A screen reads the drawer, a sheet
// asks for a command; the sheet never resolves a repository or an invalidation itself, so the operation is the same wherever it is
// asked from (a test replaces the port, nothing else).
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/sent_requests.dart';
import '../../../core/realtime/realtime_wiring.dart' show invalidationLookupProvider;
import '../domain/till_drawer.dart';
import '../providers/lease_site_names_provider.dart';
import '../providers/till_drawer_providers.dart';

class TillDrawerCommands {
  TillDrawerCommands(this._ref, {required this.workspaceId});

  final Ref _ref;
  final String workspaceId;

  TillDrawerPort get _port => _ref.read(tillDrawerPortProvider);

  /// #4631 -- the names of the business's sites by id, offered as a till's site.
  Map<String, String> get siteNames => _ref.read(leaseSiteNamesProvider);

  /// A new till or the edit of one, saved whole in one command with the place it sells from and its drawer settings (#4631).
  Future<DrawerTill> saveTill({required String requestId, required DrawerTillEdit till}) async {
    final saved = await sentRequests.send(requestId, () => _port.saveTill(workspaceId, requestId: requestId, till: till));
    _ref.invalidate(tillDrawerProvider(workspaceId));
    return saved;
  }

  /// #4514 -- a new reason of the business's own (null [code]) or the edit of one.
  Future<CashReason> saveCashReason({String? code, required String name, required Set<CashReasonProcess> processes, bool? archived}) async {
    final saved = await _port.saveCashReason(workspaceId, code: code, name: name, processes: processes, archived: archived);
    _ref.invalidate(cashReasonsProvider(workspaceId));
    return saved;
  }

  /// #4530 -- a till category: a new one (no [code]) or an existing one's name, position and archive.
  Future<TillCategory> saveTillCategory({String? code, required String name, int? position, bool? archived}) async {
    final saved = await _port.saveTillCategory(workspaceId, code: code, name: name, position: position, archived: archived);
    _ref.invalidate(tillCategoriesProvider(workspaceId));
    return saved;
  }

  /// The places a till may be given, read when its sheet opens.
  Future<TillSellingPlaces> sellingPlaces() => _port.sellingPlaces(workspaceId);

  Future<DrawerOpened> openSession({required String requestId, required String tillId, required int floatMinor, Denominations? denominations}) async {
    final opened = await sentRequests.send(
      requestId,
      () => _port.openSession(workspaceId, requestId: requestId, tillId: tillId, floatMinor: floatMinor, denominations: denominations),
    );
    _ref.invalidate(tillDrawerProvider(workspaceId));
    return opened;
  }

  Future<DrawerEntryMade> cashEntry({required String requestId, required String sessionId, required DrawerEntry entry}) async {
    final made = await sentRequests.send(requestId, () => _port.cashEntry(workspaceId, requestId: requestId, sessionId: sessionId, entry: entry));
    _ref
      ..invalidate(drawerExpectedProvider)
      ..invalidate(tillDrawerProvider(workspaceId));
    // the bill it names is paid by it, or waits for it: every page that shows bills reads them again
    if (made.bill != null) {
      _ref.read(invalidationLookupProvider)('till_bill_payments').providers.forEach(_ref.invalidate);
    }
    return made;
  }

  Future<DrawerClosed> closeSession({required String requestId, required String sessionId, required DrawerCount count, String? approvalId}) async {
    final closed = await sentRequests.send(requestId, () => _port.closeSession(workspaceId, requestId: requestId, sessionId: sessionId, count: count, approvalId: approvalId));
    _ref
      ..invalidate(drawerExpectedProvider)
      ..invalidate(tillDrawerProvider(workspaceId));
    return closed;
  }
}

/// The drawer's commands for one business.
final tillDrawerCommandsProvider = Provider.family<TillDrawerCommands, String>((ref, workspaceId) => TillDrawerCommands(ref, workspaceId: workspaceId));
