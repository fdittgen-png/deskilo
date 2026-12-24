// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the tests of the disposal share: a keeper of invented records, the store over it that says what it was asked and
// loses or refuses answers on demand, and the page on both.
import 'dart:async';
import 'dart:io';

import 'package:deskilo/app/client_record_disposal_page.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/core/session/session_source.dart';
import 'package:deskilo/features/members/data/in_memory_client_record_disposal.dart';
import 'package:deskilo/features/members/data/in_memory_client_record_holds.dart';
import 'package:deskilo/features/members/domain/client_record.dart';
import 'package:deskilo/features/members/domain/client_record_disposal.dart';
import 'package:deskilo/features/members/domain/client_record_holds.dart';
import 'package:deskilo/features/members/providers/client_record_disposal_providers.dart';
import 'package:deskilo/features/members/providers/client_record_hold_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../helpers/mock_providers.dart';
import '../../../helpers/pump_app.dart';

/// A policy of twelve months that ends in [action].
DisposalPolicy policyOf(DisposalAction action, {int version = 1, int? months = 12, bool retired = false, DateTime? from, bool contact = false}) =>
    DisposalPolicy(
      name: 'Client notes',
      version: version,
      effectiveFrom: from ?? DateTime(2020),
      periodMonths: months,
      fromLastContact: contact,
      action: action,
      retired: retired,
    );

/// A record of [name], created on 10 March 2025 unless said otherwise.
DisposableRecord recordOf(
  String id,
  String name, {
  DisposalPolicy? policy,
  int? version = 1,
  ClientRecordCategory category = ClientRecordCategory.operational,
  ClientRecordState state = ClientRecordState.active,
  DateTime? created,
  int revision = 1,
  bool held = false,
  DateTime? contact,
  bool toCome = false,
  DateTime? erased,
}) => DisposableRecord(
  recordId: id,
  memberId: 'm-$id',
  memberName: name,
  category: category,
  state: state,
  createdAt: created ?? DateTime.utc(2025, 3, 10, 12),
  revision: revision,
  noteRevisions: 2,
  policy: policy,
  policyVersion: policy == null ? null : version,
  held: held,
  lastContactAt: contact,
  sessionToCome: toCome,
  eraseAskedAt: erased,
);

/// The records by their id, and what was done to which.
class Keeper implements HoldableRecords {
  /// The policies of the business.
  final policies = <DisposalPolicy>[];

  @override
  Iterable<DisposalPolicy> policiesOf(String workspaceId) => policies;

  @override
  void putUnder(String workspaceId, String recordId, DisposalPolicy policy) {
    final r = records[recordId]!;
    keep(recordOf(recordId, r.memberName, policy: policy, version: policy.version, category: r.category,
        state: r.state, created: r.createdAt, revision: r.revision + 1));
  }

  final records = <String, DisposableRecord>{};
  final done = <String, DisposalAction>{};

  /// The records whose disposal fails.
  final broken = <String>{};

  /// Keeps [record], in place of the one with its id.
  void keep(DisposableRecord record) => records[record.recordId] = record;

  @override
  Iterable<DisposableRecord> recordsOf(String workspaceId) => records.values.toList();

  @override
  void dispose(String workspaceId, String recordId, DisposalAction action) {
    if (broken.contains(recordId)) throw StateError('broken');
    done[recordId] = action;
    records.remove(recordId);
  }
}

/// A signed-in person who can change.
class SessionOf implements SessionSource {
  SessionOf(this.currentUserId);

  @override
  String? currentUserId;
  final _changes = StreamController<String?>.broadcast();

  @override
  Stream<String?> authStateChanges() => _changes.stream;

  /// Signs [id] in in place of the person before.
  void change(String id) => _changes.add(currentUserId = id);
}

/// The store, saying what it was asked and failing on demand.
class DisposalDoor extends InMemoryClientRecordDisposal {
  DisposalDoor(this.keeper, {required super.now, super.timezoneOf = _paris, super.mayAdminister, super.holds}) : super(records: keeper);

  static String _paris(String workspaceId) => 'Europe/Paris';

  final Keeper keeper;

  /// The days asked for.
  final days = <DateTime?>[];

  /// The request ids the runs came under, and the records of each in their order.
  final runs = <(String, List<String>)>[];

  /// How many next runs are done and their answers lost; how many the server stops and undoes.
  int lose = 0, stop = 0;

  /// The next preview does not come.
  Exception? failPreview;

  /// What the preview shows in place of the store's own.
  DisposalPreview Function(DisposalPreview own)? shows;

  /// What the run answers in place of the store's own.
  DisposalAnswer Function(DisposalAnswer own)? answers;

  /// Holds the next run until it is completed.
  Completer<void>? gate;

  @override
  Future<DisposalPreview> preview(String workspaceId, {DateTime? day}) async {
    days.add(day);
    final failure = failPreview;
    failPreview = null;
    if (failure != null) throw failure;
    final own = await super.preview(workspaceId, day: day);
    return shows?.call(own) ?? own;
  }

  @override
  Future<DisposalAnswer> run(String workspaceId, List<DueRecord> records, {required String requestId}) async {
    runs.add((requestId, [for (final r in records) r.record.recordId]));
    await gate?.future;
    if (stop > 0) {
      stop--;
      throw const PostgrestException(message: 'canceling statement due to statement timeout', code: PgCode.queryCanceled);
    }
    final own = await super.run(workspaceId, records, requestId: requestId);
    if (lose > 0) {
      lose--;
      throw const SocketException('the answer was lost');
    }
    return answers?.call(own) ?? own;
  }
}

/// The holds, saying what they were asked and failing on demand.
class HoldsDoor extends InMemoryClientRecordHolds {
  HoldsDoor(Keeper keeper, {required super.now, super.mayAdminister, required super.writer})
    : super(records: keeper, timezoneOf: DisposalDoor._paris, nameOf: (_, id) => id == 'gone' ? null : 'Name of $id');

  /// The keys the pages were asked by.
  final asked = <Object?>[];

  /// The request ids the writes came under, with the reason or the policy of each.
  final sent = <(String, String)>[];

  /// How many next writes are done and their answers lost.
  int lose = 0;

  /// The server does not have the lists yet.
  bool old = false;

  /// The next list does not come; the next page of it neither when [failMore] says so.
  Exception? failHolds, failMore, failPolicies;

  /// Happens just before the next write: what somebody else does meanwhile.
  Future<void> Function()? meanwhile;

  /// Places a hold that is not counted among what the page sent.
  Future<void> quietly(String? recordId, String reason, String requestId) =>
      super.place('ws-1', recordId: recordId, reason: reason, requestId: requestId);

  /// Releases a hold as somebody else would, uncounted.
  Future<void> releaseQuietly(String holdId) => super.release('ws-1', holdId, reason: 'Done', requestId: 'quiet-$holdId');

  /// Does [write] under [requestId], and loses its answer when it is to.
  Future<void> _sent(String requestId, String what, Future<void> Function() write) async {
    sent.add((requestId, what));
    final other = meanwhile;
    meanwhile = null;
    await other?.call();
    await write();
    if (lose > 0) {
      lose--;
      throw const SocketException('the answer was lost');
    }
  }

  @override
  Future<ClientRecordHoldsPage> holds(String workspaceId, {Object? after}) async {
    asked.add(after);
    if (old) throw const HoldsNotOnServer();
    final failure = after == null ? failHolds : failMore;
    after == null ? failHolds = null : failMore = null;
    if (failure != null) throw failure;
    return super.holds(workspaceId, after: after);
  }

  @override
  Future<List<NamablePolicy>> policies(String workspaceId) async {
    final failure = failPolicies;
    failPolicies = null;
    if (failure != null) throw failure;
    return super.policies(workspaceId);
  }

  @override
  Future<void> place(String workspaceId, {required String? recordId, required String reason, required String requestId}) =>
      _sent(requestId, reason, () => super.place(workspaceId, recordId: recordId, reason: reason, requestId: requestId));

  @override
  Future<void> release(String workspaceId, String holdId, {required String reason, required String requestId}) =>
      _sent(requestId, reason, () => super.release(workspaceId, holdId, reason: reason, requestId: requestId));

  @override
  Future<void> namePolicy(
    String workspaceId,
    String recordId, {
    required int revision,
    required String policyId,
    required String requestId,
  }) => _sent(requestId, policyId, () => super.namePolicy(workspaceId, recordId,
      revision: revision, policyId: policyId, requestId: requestId));
}

/// The refusal of whoever may not see the page.
const closedPage = PostgrestException(message: 'this page is closed to you', code: DkCode.dkn01);

/// The disposal page over a keeper.
class DisposalPage {
  DisposalPage(this.tester);

  /// Who is signed in.
  final session = SessionOf('user-1');

  final WidgetTester tester;
  final keeper = Keeper();

  /// The clock of the server; Christmas Eve in Paris.
  DateTime now = DateTime.utc(2026, 12, 24, 12);

  /// Whether the person may administer the records.
  bool open = true;
  late final door = DisposalDoor(keeper, now: () => now, mayAdminister: (_) => open, holds: holds.isHeld);

  /// Who acts, as the holds name them.
  String me = 'ines';

  /// The holds on the same records.
  late final holds = HoldsDoor(keeper, now: () => now, mayAdminister: (_) => open, writer: () => me);

  /// The rights of the person, beside the one that opens the page.
  Set<WorkspacePermission> rights = const {};

  /// The functions the business has on.
  Set<WorkspaceFeature> features = {WorkspaceFeature.clientRecords, WorkspaceFeature.privacyRecords};
  int _placed = 0;

  /// Places a hold as [by], before the page is shown or behind its back.
  Future<void> hold(String? recordId, String reason, {String by = 'ines'}) async {
    final before = me;
    me = by;
    await holds.quietly(recordId, reason, 'kit-${_placed++}');
    me = before;
  }

  /// Three records due, by each action, one more that a hold keeps, and one without a policy.
  void seed() {
    keeper
      ..keep(recordOf('ada', 'Ada Lindner', policy: policyOf(DisposalAction.anonymise)))
      ..keep(recordOf('ben', 'Ben Okoro', policy: policyOf(DisposalAction.erase), category: ClientRecordCategory.sensitive))
      ..keep(recordOf('cleo', 'Cleo Marin', policy: policyOf(DisposalAction.archive)))
      ..keep(recordOf('dan', 'Dan Rossi', policy: policyOf(DisposalAction.erase)))
      ..keep(recordOf('eve', 'Eve Novak'));
    unawaited(hold('dan', 'A question about the bill'));
  }

  /// Shows the page.
  Future<void> show(Size size, {Locale? locale, double? textScale, bool filmed = false}) async {
    await pumpApp(
      tester,
      const ClientRecordDisposalPage(),
      size: size,
      locale: locale,
      textScale: textScale,
      overrides: [
        ...standardTestOverrides(
          workspace: FakeWorkspaceRepository.withWorkspace(),
          pinFormats: locale != const Locale('de'),
        ),
        clientRecordDisposalRepositoryProvider.overrideWithValue(door),
        clientRecordHoldsRepositoryProvider.overrideWithValue(holds),
        enabledFeaturesSyncProvider.overrideWithValue(features),
        myPermissionsProvider.overrideWithValue({WorkspacePermission.administerClientRecords, ...rights}),
        recordingPrivacyProvider.overrideWithValue(filmed),
        sessionSourceProvider.overrideWithValue(session),
        // a person who reads German writes the day before the month
        if (locale == const Locale('de'))
          appFormatProvider.overrideWithValue(const AppFormat(locale: 'de_DE', currencyCode: 'EUR')),
      ],
    );
    await frames();
  }

  /// Enough frames for an answer to be shown and a dialog to open or leave.
  Future<void> frames() async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// The widget with the key [key].
  Finder key(String key) => find.byKey(ValueKey(key));

  /// Scrolls the page from its start until [finder] is built and shown.
  Future<void> reveal(Finder finder) async {
    final list = find.descendant(of: key('record-disposal'), matching: find.byType(Scrollable)).first;
    tester.state<ScrollableState>(list).position.jumpTo(0);
    await tester.pump();
    await tester.scrollUntilVisible(finder, 200, scrollable: list, maxScrolls: 60);
    await tester.pump();
  }

  /// Taps the widget with the key [k], wherever on the page it stands.
  Future<void> tap(String k) async {
    if (key(k).evaluate().isEmpty) await reveal(key(k));
    await tester.ensureVisible(key(k).first);
    await tester.pump();
    await tester.tap(key(k).first);
    await frames();
  }

  /// Whether the record [id] is ticked; null when its tick rests.
  bool? ticked(String id) {
    final box = tester.widget<Checkbox>(key('record-disposal-tick-$id'));
    return box.onChanged == null ? null : box.value;
  }

  /// Chooses all that can go, and confirms.
  Future<void> disposeOfAll() async {
    await tap('record-disposal-all');
    await tap('record-disposal-run');
    await tap('record-disposal-confirm');
  }

  /// Expects [text] on the row of what became of [id].
  Future<void> says(String id, String text) async {
    final row = key('record-disposal-result-$id');
    await reveal(row);
    expect(find.descendant(of: row, matching: find.text(text)), findsOneWidget, reason: id);
  }
}
