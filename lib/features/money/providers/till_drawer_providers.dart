// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../data/supabase_till_bills.dart';
import '../domain/till_commissioning.dart';
import '../domain/till_day.dart';
import '../domain/till_drawer.dart';
import '../domain/tse_connection.dart';
import 'credit_providers.dart' show moneyClientProvider;

/// #4367 -- the cash drawer's server: tills, sessions, cash entries and the count. The app wires the live one
/// (`tillDrawerPortFromApp`); the Demo and the tests replace it.
final tillDrawerPortProvider = Provider<TillDrawerPort>((ref) => throw UnimplementedError('the till drawer port is wired by the app'));

/// #4369 -- the business's TSE connection: wired by the app (`tseConnectionPortFromApp`); the Demo and the tests replace it.
final tseConnectionPortProvider = Provider<TseConnectionPort>((ref) => throw UnimplementedError('the TSE connection port is wired by the app'));

/// #4370 -- the DSFinV-K export and the registration sheet: wired by the app (`dsfinvkPortFromApp`); the Demo and the tests
/// replace it.
final dsfinvkPortProvider = Provider<DsfinvkPort>((ref) => throw UnimplementedError('the DSFinV-K port is wired by the app'));

/// #4932 -- the owner's commissioning acts (evidence, exemption, reopening after a TSE outage): wired by the app
/// (`tillCommissioningPortFromApp`); the Demo and the tests replace it.
final tillCommissioningPortProvider =
    Provider<TillCommissioningPort>((ref) => throw UnimplementedError('the till commissioning port is wired by the app'));

/// #4369 -- the connection as the server tells it.
final tseStatusProvider = FutureProvider.autoDispose.family<TseStatus, String>(
  (ref, workspaceId) => ref.watch(tseConnectionPortProvider).status(workspaceId),
  name: 'tseStatusProvider',
);

/// #4367 -- the tills of the business with the session open on each, read again when a screen opens or an act changes them.
final tillDrawerProvider = FutureProvider.autoDispose.family<List<DrawerTill>, String>(
  (ref, workspaceId) => ref.watch(tillDrawerPortProvider).tills(workspaceId),
  retry: (_, _) => null,
  name: 'tillDrawerProvider',
);

/// #4367 -- what the open session should hold, or null when the server does not give it: the drawer is counted blind and
/// the person may not see the finances (DKN01). Any other refusal is an error the screen says.
final drawerExpectedProvider = FutureProvider.autoDispose.family<DrawerCash?, ({String workspaceId, String sessionId})>(
  (ref, key) async {
    try {
      return await ref.watch(tillDrawerPortProvider).expected(key.workspaceId, sessionId: key.sessionId);
    } on Object catch (e, st) {
      if (serverErrorCode(e) == DkCode.dkn01) return null;
      Error.throwWithStackTrace(e, st);
    }
  },
  retry: (_, _) => null,
  name: 'drawerExpectedProvider',
);

/// #4367 -- how this business counts its drawer: by denomination or in total, the reasons of a cash entry and the largest
/// paid-out without a second person. The app wires it from the business's settings (`drawerSettingsFromApp`, where the registry
/// default stands for what the business set nothing of); the Demo and the tests replace it.
final drawerSettingsProvider = FutureProvider.autoDispose<DrawerSettings>(
  (ref) => throw UnimplementedError('the drawer settings are wired by the app'),
  retry: (_, _) => null,
  name: 'drawerSettingsProvider',
);

/// #4514 -- the business's cash reasons, archived ones included, in its order: the till offers the active ones of a
/// process, the Master data page lists and edits them all. The till reads them whatever the cash reasons feature.
final cashReasonsProvider = FutureProvider.autoDispose.family<List<CashReason>, String>(
  (ref, workspaceId) => ref.watch(tillDrawerPortProvider).cashReasons(workspaceId),
  retry: (_, _) => null,
  name: 'cashReasonsProvider',
);

/// #4530 -- the business's till categories, archived ones included, in its order: the till names and orders its chips by
/// them, the group sheet offers the active ones, the Master data page lists and edits them all. Read whatever the feature.
final tillCategoriesProvider = FutureProvider.autoDispose.family<List<TillCategory>, String>(
  (ref, workspaceId) => ref.watch(tillDrawerPortProvider).tillCategories(workspaceId),
  retry: (_, _) => null,
  name: 'tillCategoriesProvider',
);

/// #4367 -- whether the business runs till sessions (a sale needs an open session on its till). Off until the app wires it from
/// the business's features (`tillSessionsFromApp`): a business that does not run them sells as before, on no till.
final tillSessionsEnabledProvider = Provider<bool>((ref) => false);

/// Where the bills paid from the drawer live: the server's; the Demo its own.
final tillBillsRepositoryProvider = Provider<TillBillsRepository>(
  (ref) => SupabaseTillBills(ref.watch(moneyClientProvider)),
  name: 'tillBillsRepositoryProvider',
);

/// Whether this person records the bills paid from the drawer (`tillBillsOfferedFromApp`): the business runs till
/// sessions and keeps purchases, and the person records outgoing payments. Off, nothing leads to them.
final tillBillsOfferedProvider = Provider<bool>((ref) => false, name: 'tillBillsOfferedProvider');

/// Whether a till is given a selling place: the business keeps goods (`tillSellingPlaceFromApp`). Off, a till's sheet shows
/// no place and saves the one the till has.
final tillSellingPlaceOfferedProvider = Provider<bool>((ref) => false);

/// #4629 -- whether this person keeps the business's cash reasons (`cashReasonsEditableFromApp`): a sheet whose kind has no
/// active reason then leads to them. Off, it says who adds them.
final cashReasonsEditableProvider = Provider<bool>((ref) => false);

/// Whether this person sets the account a cash reason has in the books (`cashReasonAccountsEditableFromApp`). Off, the
/// reason's sheet does not speak of accounts.
final cashReasonAccountsEditableProvider = Provider<bool>((ref) => false);

/// The sites that may keep books, and the business's day an account holds from unless another is set
/// (`cashReasonIssuersFromApp`).
final cashReasonIssuersProvider = Provider<Future<({List<({String id, String name})> issuers, DateTime today})> Function()>(
  (ref) => () async => (issuers: const <({String id, String name})>[], today: DateTime(2000)),
);

/// #4367 -- the days closed so far, the latest first; the finances read them.
final dayClosesProvider = FutureProvider.autoDispose.family<List<DayCloseRow>, String>(
  (ref, workspaceId) => ref.watch(tillDrawerPortProvider).dayCloses(workspaceId),
  retry: (_, _) => null,
  name: 'dayClosesProvider',
);
