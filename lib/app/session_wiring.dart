// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- what the sessions feature reads from the rest of the app: the places a class room may be, the same list (each
// level, then its rooms, desks and seats, named by their path) a seat display chooses from. #5254 -- and who owns the
// roster's queued commands.
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncData, AsyncValueExtensions, Ref;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/money/application/service_category_commands.dart' show ServiceCategoryProblem;
import '../features/money/presentation/widgets/service_category_sheet.dart' show serviceCategoryProblemText;
import '../features/money/providers/money_providers.dart' show allServicesProvider;
import '../features/money/providers/service_activity_provider.dart';
import '../features/money/providers/service_category_providers.dart' show serviceCategoriesProvider, serviceCategoryCommandsProvider;
import '../features/money/providers/service_room_kinds_provider.dart' show serviceRoomKindsProvider;
import '../features/money/providers/till_providers.dart' show tillBoardPlacesProvider;
import '../features/reservations/data/supabase_place_class_spans.dart';
import '../features/reservations/providers/reservation_providers.dart' show placeClassSpansReaderProvider;
import '../features/sessions/domain/roster_outbox.dart';
import '../features/sessions/providers/recorded_session_providers.dart' show shownWithPractitioners;
import '../features/sessions/providers/recorded_sessions.dart' show recordingPractitionerName;
import '../features/sessions/providers/session_providers.dart'
    show sessionPlanReaderProvider, sessionResourceRepositoryProvider, sessionRoomPlacesProvider, sessionRoomsProvider;
import '../features/sessions/providers/session_resource_providers.dart' show sessionPractitionersProvider;
import '../features/sessions/providers/session_room_reservation_providers.dart' show planClassInRoomProvider;
import '../features/sessions/providers/session_roster_providers.dart' show rosterOutboxOwnerProvider;
import '../features/workspace/domain/bi_class_scope.dart' show BiTeacherName;
import '../features/workspace/domain/kpi_sessions.dart' show SessionKpiDimension;
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/presentation/business_kind_names.dart' show businessKindLabel;
import '../features/workspace/presentation/kind_words.dart' show kindWordsOf;
import '../features/workspace/presentation/session_variant_names.dart';
import '../features/workspace/presentation/setting_value_text.dart' show settingValueText;
import '../features/workspace/presentation/settings_labels.dart' show settingLabel, settingProblemLabel;
import '../features/workspace/providers/bi_class_names.dart';
import '../features/workspace/providers/bi_teacher_names.dart' show biTeacherNamesShownProvider;
import '../features/workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../features/workspace/providers/service_deposits_provider.dart' show serviceDepositsProvider;
import '../features/workspace/providers/session_activity_start.dart';
import '../features/workspace/providers/settings_providers.dart' show settingsSetProvider;
import '../features/workspace/providers/workspace_providers.dart' show currentAccountIdProvider, enabledFeaturesSyncProvider;
import 'calendar/class_rooms.dart' show planClassInHeldRoom;
import 'plan_place_class_spans.dart';

/// The places a class room may be, from the business's floor plan.
final Override sessionRoomPlacesFromApp =
    sessionRoomPlacesProvider.overrideWith((ref) => ref.watch(tillBoardPlacesProvider.future));

/// Whether an active service asks a deposit of its own, for the settings that say what happens to a kept one.
final Override serviceDepositsFromApp = serviceDepositsProvider.overrideWith((ref) async => (await ref.watch(
  allServicesProvider.future,
)).any((s) => s.active && (s.session.appointment.depositPercent ?? 0) > 0));

/// The kinds of rooms a service chooses from, read from the business's rooms. A room changed elsewhere is read again; the
/// rooms are read here and not taken from their own provider, so that Try again asks the server anew.
final Override serviceRoomKindsFromApp = serviceRoomKindsProvider.overrideWith((ref, workspaceId) async {
  ref.listen(sessionRoomsProvider(workspaceId), (before, after) {
    if (before is AsyncData && after is AsyncData) ref.invalidateSelf();
  });
  final resources = ref.watch(sessionResourceRepositoryProvider);
  final listed = await resources.roomKinds(workspaceId);
  final rooms = await resources.rooms(workspaceId);
  return (listed: listed, inUse: {for (final r in rooms) if (!r.retired && r.kind.isNotEmpty) r.kind});
});

/// What a business says of its activities: the kinds and their names, the words a kind brings and the booking rules among its
/// settings. Null while it gives no sessions: a category is then a name and nothing more.
final Override serviceActivityBusinessFromApp = serviceActivityBusinessProvider.overrideWith((ref, workspaceId) {
  if (!ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessions)) return null;
  return ServiceActivityBusiness(
    kinds: (l10n) => [
      for (final v in sessionVariantChoices(l10n))
        (code: v.code, name: v.name, family: v.family == v.code ? null : businessKindLabel(l10n, v.family)),
    ],
    kindName: sessionVariantName,
    kindWord: (l10n, kind, key) => kindWordsOf(kind)?.call(l10n, key),
    settings: ref.watch(settingsSetProvider(workspaceId)),
    readSettingsAgain: () => ref.invalidate(settingsSetProvider(workspaceId)),
    settingName: settingLabel,
    settingValue: settingValueText,
    settingProblem: settingProblemLabel,
  );
});

/// The categories of services for the kinds of activity ticked with the kind of business: which are in use, and one made of
/// a kind, with the money feature's own words for a refusal.
final Override sessionActivityStartFromApp = sessionActivityStartProvider.overrideWith((ref, workspaceId) {
  final categories = serviceCategoriesProvider(workspaceId);
  final commands = ref.watch(serviceCategoryCommandsProvider);
  return SessionActivityStart(
    held: ref.watch(categories).whenData((all) => [
      for (final c in all)
        if (!c.retired) (name: c.label, variant: c.activity.variant),
    ]),
    readAgain: () => ref.invalidate(categories),
    save: (l10n, {required variant, required name, required requestId}) async {
      final problem = await commands.save(workspaceId, label: name, activity: {'variant': variant}, requestId: requestId);
      if (problem == null) return null;
      // these are about the one kind; anything else (no connection, no sessions) would stop the next one as well
      const itsOwn = {ServiceCategoryProblem.nameTaken, ServiceCategoryProblem.variantUnknown};
      return (text: serviceCategoryProblemText(l10n, problem), goOn: itsOwn.contains(problem));
    },
  );
});

/// The rooms an activity names. Read here and not taken from their own provider, so that Try again asks the server anew; a
/// room changed elsewhere is read again.
final Override serviceActivityRoomsFromApp = serviceActivityRoomsProvider.overrideWith((ref, workspaceId) async {
  ref.listen(sessionRoomsProvider(workspaceId), (before, after) {
    if (before is AsyncData && after is AsyncData) ref.invalidateSelf();
  });
  final rooms = await ref.watch(sessionResourceRepositoryProvider).rooms(workspaceId);
  return [for (final r in rooms) (id: r.id, name: r.name, retired: r.retired)];
});

/// The people an activity names, as the practitioners' own page shows them: invented ones while the app is being filmed.
final Override serviceActivityPeopleFromApp = serviceActivityPeopleProvider.overrideWith((ref, workspaceId) async {
  final practitioners = sessionPractitionersProvider(workspaceId);
  // #4414 kept: Try again asks for this list anew, and one that failed is asked again with it
  if (ref.read(practitioners).hasError) ref.invalidate(practitioners);
  return [for (final p in await ref.watch(practitioners.future)) (id: p.id, name: p.displayName, retired: p.retired)];
});

/// #4690 1b -- the classes that hold placed rooms, read from the business's server.
final Override placeClassSpansFromApp = placeClassSpansReaderProvider.overrideWith(
  (ref) => SupabasePlaceClassSpans(ref.watch(selectedWorkspaceClientProvider)),
);

/// #4690 1b -- the Demo's classes on placed rooms, made from its own timetable and rooms (the app reads the server).
final Override placeClassSpansFromDemo = placeClassSpansReaderProvider.overrideWith(
  (ref) => PlanPlaceClassSpans(
    sessions: (ws, from, to) => ref.read(sessionPlanReaderProvider).sessions(ws, from: from, to: to),
    rooms: (ws) => ref.read(sessionRoomsProvider(ws).future),
  ),
);

/// A class planned inside a room's reservation: the planner's own form, its draft and its Publish.
final Override planClassInRoomFromApp = planClassInRoomProvider.overrideWithValue(planClassInHeldRoom);

/// #5254 -- the owner of the roster's queued commands: the host of the business's installation and the signed-in
/// account. Another account, installation or business never sends them.
final Override rosterOutboxOwnerFromApp = rosterOutboxOwnerProvider.overrideWith((ref) {
  final installation = Uri.parse(ref.watch(selectedWorkspaceClientProvider).rest.url).host;
  final account = ref.watch(currentAccountIdProvider);
  return (workspaceId) => account == null
      ? null
      : RosterOutboxOwner(installation: installation, account: account, workspaceId: workspaceId);
});

/// How the figures of the classes name a teacher while the app is being filmed: as the practitioners' own page does.
final Override biTeacherNamesFromApp = biTeacherNamesShownProvider.overrideWith(
  (ref, workspaceId) => shownWithPractitioners<BiTeacherName?>(
    ref,
    workspaceId,
    Future.value(),
    (_, keys) =>
        (id, name) => recordingPractitionerName(keys, name, id: id),
  ),
);

/// The names a filter on the figures of the classes chooses from: the services given as sessions, the rooms and the
/// practitioners there are now. People come from their own page's read, which shows invented ones while it is filmed.
final Override classFilterNamesFromApp = biClassNamesReaderProvider.overrideWith(_classFilterNames);

/// The same in the Demo, whose figures know a room by its name alone.
final Override classFilterNamesFromDemo = biClassNamesReaderProvider.overrideWith((ref, key) async {
  final names = await _classFilterNames(ref, key);
  return key.of == SessionKpiDimension.room ? {for (final n in names.values) n: n} : names;
});

/// The services, rooms or practitioners of [key]'s business, by id.
Future<Map<String, String>> _classFilterNames(Ref ref, BiClassNamesKey key) async => switch (key.of) {
  SessionKpiDimension.service => {
    for (final s in await ref.watch(allServicesProvider.future))
      if (s.active && s.session.offered) s.id: s.name,
  },
  SessionKpiDimension.room => {
    for (final r in await ref.watch(sessionRoomsProvider(key.workspaceId).future))
      if (!r.retired) r.id: r.name,
  },
  SessionKpiDimension.practitioner => {
    for (final p in await ref.watch(sessionPractitionersProvider(key.workspaceId).future))
      if (!p.retired) p.id: p.displayName,
  },
  // a day and an hour have their words in the app
  SessionKpiDimension.weekday || SessionKpiDimension.hour => const {},
};
