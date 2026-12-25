// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3545 step 0 -- the ONE table of the Me screens the experience guards walk:
// the route, the source files that build its Scaffold, and the states to pump
// (what the person has: a populated Demo, nothing, one source failed). A new
// Me screen is added here in the PR that adds it; `me_scaffold_table_test`
// fails when a Scaffold under lib/features/me/presentation is not listed.
import 'package:deskilo/core/demo/data/account_activity_repository.dart';
import 'package:deskilo/core/demo/data/public_directory_repository.dart';
import 'package:deskilo/features/directory/domain/messenger_kinds.dart';
import 'package:deskilo/features/directory/domain/public_workspace.dart';
import 'package:deskilo/features/directory/presentation/messenger/context_thread_screen.dart';
import 'package:deskilo/features/directory/presentation/messenger/space_inquiries_screen.dart';
import 'package:deskilo/features/me/domain/me_calendar.dart';
import 'package:deskilo/features/me/providers/me_providers.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/domain/finance_selection.dart';
import 'package:deskilo/features/money/providers/finance_selection_provider.dart';
import 'package:deskilo/features/reservations/domain/my_reservations.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/me/me_app.dart';
import '../helpers/mock_providers.dart';
import '../helpers/no_my_sessions.dart';
import '../helpers/screens/my_finances_screen.dart' show invoice;

/// What a state pumps: the workspace repository, the account repositories and
/// the extra provider overrides.
class MeScenario {
  const MeScenario({
    required this.workspace,
    required this.overrides,
    this.me,
    this.documents,
    this.messenger,
    this.directory,
  });

  final FakeWorkspaceRepository workspace;
  final List<Override> overrides;
  final FakeMeRepository? me;
  final FakeAccountActivityRepository? documents;
  final FakeMessengerRepository? messenger;

  /// #3554 — the public directory Discover reads; the empty one by default.
  final FakeDirectoryRepository? directory;
}

/// The instant every Me guard and sheet runs at (UTC, so no zone moves it).
final DateTime meGuardNow = DateTime.utc(2026, 5, 13, 10);

/// A state of a screen, by name, and how to set it up.
typedef MeStateBuilder = MeScenario Function();

/// One Me screen: where it lives and what to walk.
class MeScreen {
  const MeScreen({
    required this.id,
    required this.route,
    required this.sources,
    required this.states,
    this.extra,
  });

  final String id;
  final String route;

  /// #4795 slice 9c -- what a page opened with an object is opened with (its
  /// PageSpec's extra); null for a page reached by its address alone.
  final Object? Function()? extra;

  /// The files of Me (test/lint/me_files.dart) that build its page.
  final List<String> sources;
  final Map<String, MeStateBuilder> states;
}

class _Hosts implements MyReservationsRepository {
  _Hosts({this.items = const [], this.failing = false});

  final List<MyReservationItem> items;
  final bool failing;

  @override
  Future<MyReservationsLimits> limits() async => const MyReservationsLimits(
    windowDays: 7,
    maxDays: 60,
    concurrency: 4,
    timeout: Duration(seconds: 12),
  );

  @override
  Future<MyReservationsPage> page(
    MyReservationsSource source,
    MyReservationsQuery query,
  ) async {
    if (failing) throw StateError('host down');
    return MyReservationsPage(
      source: source.installationId,
      items: items,
      next: null,
      hasMore: false,
    );
  }
}

const _host = MyReservationsSource(
  installationId: 'inst-a',
  workspaceIds: ['ws-1'],
  hostedHere: true,
  labels: ['Pézenas'],
);

MyReservationItem _booking() {
  // A fixed instant, not a local one: the same text in every time zone.
  final start = DateTime.utc(2026, 5, 14, 9);
  return MyReservationItem(
    id: 'b1',
    workspaceId: 'ws-1',
    workspaceName: 'Pézenas',
    placeKind: MyReservationPlaceKind.desk,
    placeId: 'desk-1',
    placeLabel: 'Desk 1',
    startsAt: start,
    endsAt: start.add(const Duration(hours: 2)),
    status: ReservationStatus.reserved,
    checkedInAt: null,
    checkedOutAt: null,
  );
}

/// Two businesses, two currencies: the figure the sum guard looks for.
FakeAccountActivityRepository twoCurrencies() => FakeAccountActivityRepository()
  ..financeOverview = FinanceOverview(
    invoices: [
      invoice('eur', ws: 'One', due: DateTime(2999)),
      invoice('chf', ws: 'Two', total: 8000, currency: 'CHF', due: DateTime(2999)),
    ],
  );

/// The amounts of [twoCurrencies] (cents): 100.00 EUR and 80.00 CHF.
const List<int> twoCurrencyCents = [10000, 8000];

List<Override> _shell({_Hosts? hosts}) => [
  personalShellEnabledProvider.overrideWithValue(true),
  noMySessions,
  myReservationsRepositoryProvider.overrideWithValue(hosts ?? _Hosts()),
  myReservationsSourcesProvider.overrideWith((ref) async => const [_host]),
];

/// #4735 — the person's calendar, answering [items] (or failing).
class _Calendar implements MeCalendarRepository {
  const _Calendar(this.items, {this.failing = false});

  final List<MeCalendarItem> items;
  final bool failing;

  @override
  Future<MeCalendarPage> page(DateTime from, DateTime to, {MeCalendarCursor? after, int limit = 200}) async {
    if (failing) throw StateError('the calendar could not be read');
    return MeCalendarPage(after == null ? items : const []);
  }
}

List<Override> _calendar(_Calendar calendar) => [
  ..._shell(),
  meCalendarEnabledProvider.overrideWithValue(true),
  meCalendarRepositoryProvider.overrideWithValue(calendar),
];

MeScenario _calendarPopulated() => MeScenario(
  workspace: twoSpaces(),
  overrides: _calendar(
    _Calendar([
      MeCalendarItem(
        kind: MeCalendarKind.booking,
        id: 'b1',
        businessId: 'ws-1',
        business: 'Atelier du Marché',
        member: true,
        at: meGuardNow,
        title: 'Desk 4',
        key: 'booking:b1',
      ),
      MeCalendarItem(
        kind: MeCalendarKind.invoice,
        id: 'i1',
        businessId: 'ws-10',
        business: 'Kessler Conseil',
        member: false,
        at: meGuardNow,
        title: 'Workshop preparation',
        amountMinor: 10800,
        currency: 'EUR',
        number: 'KC-2026-0003',
        key: 'invoice:i1',
      ),
    ]),
  ),
);

MeScenario _calendarEmpty() => MeScenario(workspace: twoSpaces(), overrides: _calendar(const _Calendar([])));

MeScenario _calendarFailed() =>
    MeScenario(workspace: twoSpaces(), overrides: _calendar(const _Calendar([], failing: true)));

MeScenario _populated() => MeScenario(
  workspace: twoSpaces(),
  overrides: _shell(hosts: _Hosts(items: [_booking()])),
  documents: twoCurrencies(),
);

MeScenario _empty() => MeScenario(
  workspace: FakeWorkspaceRepository(workspaces: []),
  overrides: _shell(),
);

MeScenario _oneSourceFailed() => MeScenario(
  workspace: twoSpaces(),
  overrides: _shell(hosts: _Hosts(failing: true)),
  documents: twoCurrencies(),
);

/// #3556 (1b) — one of my invoices, as the overview answers it about paying.
FinanceInvoice _mine(
  String id, {
  String period = '2026-04',
  int due = 12000,
  bool payable = true,
  bool inPayment = false,
  String? claimPaymentId,
  bool received = false,
}) => FinanceInvoice(
  id: id,
  workspaceId: 'ws-1',
  workspaceName: 'Atelier du Marché',
  number: 'F-$id',
  issuedAt: DateTime.utc(2026, 5, 2),
  totalCents: due,
  paidCents: 0,
  currency: 'EUR',
  state: FinanceState.open,
  stillDueCents: due,
  period: period,
  payable: payable,
  inPayment: inPayment,
  claimPaymentId: claimPaymentId,
  paymentReceived: received,
);

FakeAccountActivityRepository _paying(
  List<FinanceInvoice> invoices, {
  List<String> unavailable = const [],
}) => FakeAccountActivityRepository()
  ..financeOverview = FinanceOverview(
    invoices: invoices,
    unavailableSources: unavailable,
  );

class _Preselected extends FinanceSelectionController {
  _Preselected(this.selection);
  final FinanceSelection selection;

  @override
  FinanceSelection build() => selection;
}

MeScenario _payingScenario(
  List<FinanceInvoice> invoices, {
  List<FinanceInvoice> selected = const [],
  List<String> unavailable = const [],
}) => MeScenario(
  workspace: twoSpaces(),
  overrides: [
    ..._shell(),
    financeSelectionControllerProvider.overrideWith(
      () => _Preselected(FinanceSelection(selected)),
    ),
  ],
  documents: _paying(invoices, unavailable: unavailable),
);

MeScenario _nothingPayable() => _payingScenario([
  _mine('1', payable: false, received: true),
]);

MeScenario _aSelection() {
  final a = _mine('1');
  return _payingScenario([a, _mine('2', due: 4000)], selected: [a]);
}

MeScenario _aSelectionAcrossMonths() {
  final a = _mine('1');
  final b = _mine('2', period: '2026-05', due: 5900);
  return _payingScenario([a, b], selected: [a, b]);
}

MeScenario _inPayment() => _payingScenario([
  _mine('1', payable: false, inPayment: true, claimPaymentId: 'order-1'),
  _mine('2', payable: false, inPayment: true),
]);

MeScenario _paymentReceived() => _payingScenario([
  _mine('1', payable: false, received: true),
  _mine('2'),
]);

MeScenario _payableBesideUnavailable() => _payingScenario(
  [_mine('1')],
  unavailable: ['https://elsewhere.example'],
);

/// #3554 — Discover with a kind chosen, one of its two sources failing: the
/// other's practice is listed, the failed one says so with its retry, and
/// the chip stays chosen.
MeScenario _discoverSourceFailed() => MeScenario(
  workspace: twoSpaces(),
  overrides: _shell(),
  directory: FakeDirectoryRepository()
    ..cards.addAll(const [
      PublicWorkspace('p1', 'https://a.example', 'k', {
        'name': 'Cabinet Garrigue',
        'address': '8 rue Conti\n34120 Pézenas',
        'kinds': ['practice'],
        'services': [
          {
            'name': 'Relaxing massage',
            'duration_minutes': 60,
            'price_minor': 6500,
            'currency': 'EUR',
            'tax_treatment': 'none',
          },
        ],
      }),
      PublicWorkspace('p2', 'https://b.example', 'k', {
        'name': 'Praxis am Markt',
        'kinds': ['practice'],
      }),
    ])
    ..failPages.add('https://b.example#0'),
);

/// The Spaces page's own source is the references of the account: when they
/// cannot be read it says so beside what it could read (#1650, #3545).
MeScenario _spacesSourceFailed() => MeScenario(
  workspace: twoSpaces(),
  overrides: [
    ..._shell(hosts: _Hosts()),
    personalWorkspaceRefsProvider.overrideWith(
      (ref) async => throw StateError('the account references are unreadable'),
    ),
  ],
  documents: twoCurrencies(),
);

/// #4795 slice 9c -- a conversation about an inquiry, as Discover opens it.
Object _inquiryThread() => const ContextThreadScreen(
  kind: MessageContextKind.inquiryOut,
  contextId: 'inq-1',
  title: 'Atelier du Marché',
  subtitle: 'Your question to Atelier du Marché',
);

/// #4795 slice 9c -- a space's inquiries, as its answerers open them.
Object _spaceInquiries() => const SpaceInquiriesScreen(
  workspaceId: 'ws-1',
  workspaceName: 'Atelier du Marché',
);

const Map<String, MeStateBuilder> _states = {
  'populated': _populated,
  'empty': _empty,
  'one source failed': _oneSourceFailed,
};

/// The Me screens, one row each.
final List<MeScreen> meScreens = [
  // #4735 — the person's own calendar: dates of two businesses, none, or a read that fails.
  const MeScreen(
    id: 'calendar',
    route: '/me/calendar',
    sources: ['me_calendar_screen.dart'],
    states: {'populated': _calendarPopulated, 'empty': _calendarEmpty, 'one source failed': _calendarFailed},
  ),
  const MeScreen(
    id: 'home',
    route: '/me',
    sources: ['personal_overview.dart', 'me_home_tab.dart'],
    states: _states,
  ),
  const MeScreen(
    id: 'spaces',
    route: '/me/spaces',
    sources: ['personal_spaces_view.dart'],
    states: {
      'populated': _populated,
      'empty': _empty,
      'one source failed': _spacesSourceFailed,
    },
  ),
  const MeScreen(
    id: 'discover',
    route: '/me/discover',
    sources: ['directory_screen.dart'],
    states: {'populated': _populated, 'empty': _empty},
  ),
  // #3554 — Discover narrowed to a kind: the chips stay with nothing found
  // and with one source failed.
  const MeScreen(
    id: 'discover · a kind chosen',
    route: '/me/discover?kind=practice',
    sources: [],
    states: {
      'nothing found': _empty,
      'one source failed': _discoverSourceFailed,
    },
  ),
  const MeScreen(
    id: 'messages',
    route: '/me/messages',
    sources: ['unified_inbox_view.dart'],
    states: {'populated': _populated, 'empty': _empty},
  ),
  // #4795 slice 9c -- the pages Messages opens, beside the dock.
  const MeScreen(
    id: 'messages · new',
    route: '/me/messages/new',
    sources: ['account_messenger_screen.dart'],
    states: {'populated': _populated},
  ),
  const MeScreen(
    id: 'messages · a person',
    route: '/me/messages/user-2?name=Ana',
    sources: ['account_thread.dart'],
    states: {'populated': _populated},
  ),
  const MeScreen(
    id: 'messages · a thread',
    route: '/me/messages/thread',
    sources: ['context_thread_screen.dart'],
    states: {'populated': _populated},
    extra: _inquiryThread,
  ),
  const MeScreen(
    id: 'messages · inquiries',
    route: '/me/messages/inquiries',
    sources: ['space_inquiries_screen.dart'],
    states: {'populated': _populated},
    extra: _spaceInquiries,
  ),
  // #4795 slice 9d -- the starred messages and a new group, from the inbox.
  const MeScreen(
    id: 'messages · starred',
    route: '/me/messages/starred',
    sources: ['starred_messages_screen.dart'],
    states: {'populated': _populated},
  ),
  const MeScreen(
    id: 'messages · new group',
    route: '/me/messages/new-group',
    sources: ['create_group_screen.dart'],
    states: {'populated': _populated},
  ),
  // #4795 slice 9c -- the spaces this server manages, opened from Places.
  const MeScreen(
    id: 'spaces · manage',
    route: '/me/spaces/manage',
    sources: ['profiles_screen.dart'],
    states: {'populated': _populated},
  ),
  const MeScreen(
    id: 'data',
    route: '/me/data',
    sources: ['me_data_tab.dart'],
    states: {'populated': _populated, 'empty': _empty},
  ),
  // #3556 (1b) -- paying what I select: the states the selection, the
  // payments being processed and a source that did not answer show.
  const MeScreen(
    id: 'data · paying a selection',
    route: '/me/data?view=finances',
    sources: ['my_finances_screen.dart'],
    states: {
      'nothing payable': _nothingPayable,
      'a selection': _aSelection,
      'a selection across months': _aSelectionAcrossMonths,
      'in payment': _inPayment,
      'payment received': _paymentReceived,
      'one source unavailable': _payableBesideUnavailable,
    },
  ),
  // #3620 -- my reservations: a phone journey of the day, guarded with Me.
  const MeScreen(
    id: 'data · my reservations',
    route: '/me/data?view=reservations',
    sources: ['my_reservations_body.dart'],
    states: {'populated': _populated, 'empty': _empty},
  ),
  const MeScreen(
    id: 'account',
    route: '/me/account',
    sources: ['me_account_page.dart', 'me_account_tab.dart'],
    states: {'populated': _populated, 'empty': _empty},
  ),
  // #4795 slice 9c -- the connected installations, from the avatar menu.
  const MeScreen(
    id: 'account · connections',
    route: '/me/account/connections',
    sources: ['connections_screen.dart'],
    states: {'populated': _populated},
  ),
  // #5540 -- what the account opens inside Me: how I sign in, what others may do with my data, what is written on my
  // documents, how I read dates and amounts, and the third view of my data.
  const MeScreen(
    id: 'account · linked accounts',
    route: '/me/account/linked',
    sources: [],
    states: {'populated': _populated},
  ),
  const MeScreen(
    id: 'account · privacy',
    route: '/me/account/privacy',
    sources: [],
    states: {'populated': _populated},
  ),
  const MeScreen(
    id: 'account · personal information',
    route: '/me/account/personal',
    sources: ['personal_info_screen.dart'],
    states: {'populated': _populated},
  ),
  const MeScreen(
    id: 'formats',
    route: '/me/formats',
    sources: ['regional_formats_section.dart'],
    states: {'populated': _populated},
  ),
  const MeScreen(
    id: 'data · personal information',
    route: '/me/data?view=profile',
    sources: [],
    states: {'populated': _populated, 'empty': _empty},
  ),
];

/// The files that build a page the guards cover without a table row of their
/// own, each with the test that walks it.
const List<String> meShellScaffolds = [
  // the shell around every screen
  'me_personal_shell.dart',
  'me_shell.dart',
  // the page of another person (public_profile_test)
  'public_person_screen.dart',
  // the detail of a business, which opens in the peek and has no address (me_who_sees_me_test, at both widths and with
  // large text)
  'known_business_peek.dart',
  // the page of a business in Discover: in the peek, or public (public_space_page_test)
  'public_workspace_view.dart',
  // free places, reached from Discover and public (availability_search_screen_test)
  'availability_search_screen.dart',
  // the classes offered nearby, which open in the peek (class_directory_panel_test)
  'class_directory_panel.dart',
  // a conversation with a business, in the pane beside the list (conversation_pane_test)
  'workspace_conversation_pane.dart',
  // the settings of a business, whose rows about the person Me shows too (settings_sections_test, walked_routes)
  'settings_screen.dart',
];
