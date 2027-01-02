// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A client is added to a class: staff find the person by name, or name a new client, and the sheet says before the tap
// what happens now. The server answers it: before the check-in opens the client is booked, from then on booked and
// checked in at once, on a full class they wait. What pays, or what stays open, stands under it. An answer that never
// came is sent again with the same request: the person is never booked twice.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart' show myPermissionsProvider;
import '../application/client_booking_commands.dart';
import '../application/session_roster_commands.dart';
import '../domain/client_booking.dart';
import '../domain/session_booking.dart' show SessionBookingState;
import '../domain/session_clients.dart';
import '../providers/client_booking_providers.dart';
import '../providers/open_places_providers.dart' show openPlacesProvider;
import '../providers/session_course_providers.dart';
import '../providers/session_desk_customer_providers.dart' show deskCustomersProvider;
import '../providers/session_roster_providers.dart';
import 'appointment_book_button.dart' show mayBookClassForClient;
import 'client_place_lines.dart';
import 'roster_command_notice.dart';
import 'roster_refusal_text.dart';
import 'session_client_picker.dart';
import 'session_course_sheet.dart';

/// Opens the sheet that adds a client to the class [sessionId]; true when the client was added. [heldFor] are the members a
/// freed place of a full class is held for: the desk gives it to them.
Future<bool> showAddClientSheet(
  BuildContext context, {
  required String workspaceId,
  required String sessionId,
  Set<String> heldFor = const {},
}) async =>
    await showTask<bool>(
      context,
      size: TaskSize.standard,
      builder: (_) => _AddClientSheet(workspaceId: workspaceId, sessionId: sessionId, heldFor: heldFor),
    ) ??
    false;

/// The sheet: the client, and what adding them does now.
class _AddClientSheet extends ConsumerStatefulWidget {
  const _AddClientSheet({required this.workspaceId, required this.sessionId, required this.heldFor});

  final String workspaceId;
  final String sessionId;
  final Set<String> heldFor;

  @override
  ConsumerState<_AddClientSheet> createState() => _AddClientSheetState();
}

class _AddClientSheetState extends ConsumerState<_AddClientSheet> {
  final _picker = ClientPickerController();

  /// Everything that changes who is added: the choice, and the names typed for a new client.
  late final Listenable _who = Listenable.merge([_picker, _picker.firstName, _picker.lastName]);

  @override
  void initState() {
    super.initState();
    _who.addListener(_changed);
  }

  @override
  void dispose() {
    _who.removeListener(_changed);
    _picker.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  /// The place asked about; null while nobody is chosen or being named.
  ClientPlaceKey? get _key => _picker.chosen == null && !_picker.adding
      ? null
      : (workspaceId: widget.workspaceId, sessionId: widget.sessionId, memberId: _picker.chosen?.memberId);

  /// What adding the client to [place] does for the person at the desk.
  ClientPlaceAct? _actOf(ClientPlace place) {
    final held = ref.watch(myPermissionsProvider);
    return place.actFor(
      mayBook: mayBookClassForClient(held),
      mayCheckIn: held.contains(WorkspacePermission.checkInSessions),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final key = _key;
    final read = key == null ? null : ref.watch(clientPlaceProvider(key));
    // only a finished read says what happens: while it is read again, nothing old is offered
    final place = switch (read) {
      AsyncData(:final value, isLoading: false) => widget.heldFor.contains(key?.memberId) ? value.held : value,
      _ => null,
    };
    final act = place == null ? null : _actOf(place);
    return AppFormSheet(
      title: l10n.sessionAddClientAction,
      submitLabel: switch (act) {
        ClientPlaceAct.checkIn => l10n.sessionWalkInSubmit,
        ClientPlaceAct.wait => l10n.sessionAddClientWait,
        ClientPlaceAct.book => l10n.sessionAddClientBook,
        // read, and nothing can be done: the lines say why
        null when place != null => null,
        null => l10n.sessionAddClientBook,
      },
      submitWaits: key != null && place == null,
      submitKey: const ValueKey('add-client-submit'),
      validate: () => _picker.choice == null
          ? {_picker.adding ? 'clientFirstName' : 'client': l10n.sessionClientNameNeeded}
          : const {},
      onSubmit: () => _submit(act),
      builder: (context, refresh) => [
        SessionClientPicker(workspaceId: widget.workspaceId, controller: _picker),
        if (key != null && read != null)
          ClientPlaceLines(
            read: read,
            act: act,
            client: _picker.choice?.display ?? l10n.sessionAddClientNew,
            onRetry: () => ref.invalidate(clientPlaceProvider(key)),
          ),
        if (_course() case final course?)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton(
              key: const ValueKey('add-client-course'),
              onPressed: () => _bookCourse(course),
              child: Text(l10n.courseBook),
            ),
          ),
      ],
    );
  }

  /// The course this session is a date of, while the client chosen can still be booked into it by the reader; null for a
  /// class of its own. A new client has no record yet, so they are added to this date only.
  SessionCourse? _course() {
    final client = _picker.chosen;
    if (client == null || !mayBookClassForClient(ref.watch(myPermissionsProvider))) return null;
    final key = (workspaceId: widget.workspaceId, memberId: client.memberId);
    return ref
        .watch(sessionCoursesProvider(key))
        .settled
        ?.where((c) => c.hasDate(widget.sessionId) && !c.joined)
        .firstOrNull;
  }

  /// Opens [course] for the client chosen; once it is booked there is nothing left to add here.
  Future<void> _bookCourse(SessionCourse course) async {
    final client = _picker.chosen!;
    final booked = await showCourseSheet(
      context,
      workspaceId: widget.workspaceId,
      courseSeriesId: course.id,
      memberId: client.memberId,
      client: client.name,
    );
    if (!booked || !mounted) return;
    _added();
    Navigator.of(context).pop(true);
  }

  /// Does what the sheet said, [act]; null when it is done, else why not.
  Future<String?> _submit(ClientPlaceAct? act) {
    final client = _picker.choice;
    if (client == null || act == null) return Future.value(context.l10n.sessionClientNameNeeded);
    return act == ClientPlaceAct.checkIn ? _walkIn(client) : _book(client);
  }

  /// Books [client] and checks them in, in one step.
  Future<String?> _walkIn(ClientChoice client) async {
    final l10n = context.l10n;
    final outcome = await ref
        .read(sessionRosterCommandsProvider)
        .walkIn(widget.workspaceId, sessionId: widget.sessionId, client: client);
    if (!mounted) return null;
    switch (outcome) {
      case RosterCommandDone():
        _added();
        AppSnack.success(context, l10n.sessionWalkInDone(client.display));
        return null;
      case RosterCommandRefused(:final error):
        return _refused(l10n, error);
      case RosterCommandLost():
        // the same intent keeps its request id: submitting again asks for the first answer
        return l10n.sessionRosterLost;
    }
  }

  /// Books [client] without checking them in; a full class puts them on its waiting list.
  Future<String?> _book(ClientChoice client) async {
    final l10n = context.l10n;
    final outcome = await ref
        .read(clientBookingCommandsProvider)
        .book(widget.workspaceId, sessionId: widget.sessionId, client: client);
    if (!mounted) return null;
    switch (outcome) {
      case ClientBookingDone(:final answer):
        _added();
        _sayBooked(l10n, answer, client.display);
        return null;
      case ClientBookingRefused(:final error):
        return _refused(l10n, error);
      case ClientBookingLost():
        return l10n.sessionRosterLost;
    }
  }

  /// A refusal may mean that the class moved on (the check-in opens later, the last place went): what adding does now is
  /// read again, and the choice stays.
  String _refused(AppLocalizations l10n, Object error) {
    ref.invalidate(clientPlaceProvider);
    return rosterRefusalText(context, error) ?? sessionNotDoneText(l10n, error);
  }

  /// Everything that shows who is in a class is read again, and who the customers of the business are.
  void _added() {
    ref
      ..invalidate(sessionRosterProvider)
      ..invalidate(rosterDayProvider)
      ..invalidate(openPlacesProvider)
      ..invalidate(clientPlaceProvider)
      // somebody's first booking puts them on the page of the clients, which may stay open behind this one
      ..invalidate(deskCustomersProvider)
      ..invalidate(clientBookingOptionsProvider);
    // whoever was new has a customer record from now on
    unawaited(savedTo(ref, const ['billing_customers']));
  }

  /// The notice of [answer]; when the check-in opened while the sheet stood open, it offers to check [name] in.
  void _sayBooked(AppLocalizations l10n, ClientBookingAnswer answer, String name) {
    // the answer carries the true name; a filmed page says the one of the lists of members
    final said = ref.read(recordingPrivacyProvider) ? recordingName(answer.memberId, answer.person) : answer.person;
    final person = said.isEmpty ? name : said;
    if (answer.state == SessionBookingState.waiting) {
      final text = switch (answer.waitingPosition) {
        final position? => l10n.sessionAddClientWaiting(person, position),
        null => l10n.sessionAddClientIsWaiting(person),
      };
      return AppSnack.success(context, text);
    }
    // the notice outlives the sheet: its action works from the page under it
    final page = Navigator.of(context, rootNavigator: true).context;
    final container = ProviderScope.containerOf(context, listen: false);
    final mayCheckIn = ref.read(myPermissionsProvider).contains(WorkspacePermission.checkInSessions);
    final offers = answer.checkInOpen && mayCheckIn && answer.state == SessionBookingState.booked;
    AppSnack.success(
      context,
      answer.already ? l10n.sessionAddClientHasPlace(person) : l10n.sessionAddClientBooked(person),
      action: !offers
          ? null
          : SnackBarAction(
              key: const ValueKey('add-client-check-in'),
              label: l10n.sessionRosterCheckIn,
              onPressed: () => runRosterCommand(
                page,
                container,
                person: person,
                send: () => container
                    .read(sessionRosterCommandsProvider)
                    .checkIn(widget.workspaceId, bookingId: answer.bookingId, sessionId: widget.sessionId),
                done: (l10n) => l10n.sessionRosterCheckedIn(person),
              ),
            ),
    );
  }
}
