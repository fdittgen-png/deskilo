// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #523/#842 — the composer's references, picked from the same filterable sheet: a mention, any participant's
// reservation or check-in of the coming week (mine first), a space of a level, a record (an alert, a validation
// trail, an invoice, a month's payments). Each inserts its token at the caret. #4746 -- apart from the composer's
// state: a mixin of it, as the pickers were its methods.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_format.dart';
import '../../../../../core/i18n/format_controller.dart';
import '../../../../../core/i18n/reference_when.dart';
import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/privacy/recording_privacy.dart';
import '../../../../../core/privacy/recording_providers.dart';
import '../../../../../core/time/calendar_days.dart';
import '../../../../../core/time/clock.dart';
import '../../../../../core/trace/trace_logger.dart';
import '../../../../../core/ui/app_sheet.dart';
import '../../../../../core/ui/app_snack.dart';
import '../../../../plan/providers/floor_plan_providers.dart';
import '../../../../reservations/domain/reservation.dart';
import '../../../../reservations/domain/space_code.dart';
import '../../../../reservations/providers/reservation_providers.dart';
import '../../../domain/member_note_refs.dart';
import '../../../providers/recorded_note_words.dart';
import '../../../providers/workspace_providers.dart';
import '../../reference_locale.dart';
import '../member_note_composer.dart';
import '../note_record_choices.dart';
import '../note_record_open.dart';
import '../ref_picker_sheet.dart';

/// Somebody who can be mentioned: the [name] the page shows and the one a message has [stored], null when it is not known.
typedef MentionPerson = ({String id, String name, String? stored});

mixin ComposerReferencePickers on ConsumerState<MemberNoteComposer> {
  /// Inserts [token] at the caret, as the composer does; [sent] is what the stored note carries in its place.
  void insertToken(String token, {String? sent});

  /// The label a reservation reference carries: who · space · when —
  /// the name matters because ANY participant's booking or check-in can
  /// be the subject of the conversation, not just my own.
  String _reservationLabel(
    Reservation reservation,
    Map<String, String> spaceNames,
    Map<String, String> memberNames,
    String? localeName, {
    AppFormat? reader,
  }) {
    final target = reservation.seatId ??
        reservation.deskId ??
        reservation.officeId ??
        reservation.levelId;
    final (who, space) = (memberNames[reservation.memberId] ?? '', spaceNames[target] ?? '');
    final when = referenceWhen(reservation.startsAt, localeName, reader: reader);
    return [who, space, when].where((p) => p.isNotEmpty).join(' · ');
  }

  /// The name a stored mention of [picked] carries: the page's own, and while the app is being filmed the true one. The
  /// id is a member's in a conversation of the business and an account's in a group across businesses. Null when the page
  /// invents the name and the true one is not known.
  Future<String?> _trueNameOf(({String id, String name}) picked) async {
    if (!ref.read(recordingPrivacyProvider)) return picked.name;
    final names = await ref.read(memberNamesAsSentProvider);
    final memberId = await _memberIdOf(picked.id);
    for (final id in [picked.id, ?memberId]) {
      // an empty name says nobody
      if (names[id] case final name? when name.trim().isNotEmpty) return name;
    }
    // a group across businesses may name its people itself, untouched by the recording
    return _inventedFor(picked, memberId) ? null : picked.name;
  }

  /// The member the account [id] is in this business; null when it is none, or [id] is a member's already.
  Future<String?> _memberIdOf(String id) async {
    final members = await ref.read(workspaceMembersProvider.future);
    return members.where((m) => m.userId == id).firstOrNull?.id;
  }

  /// Whether the page's name of [person], who is [memberId] here, is the invented one. It is recognised by itself: the
  /// true name has more than one spelling, so being another than the one that is sent proves nothing.
  bool _inventedFor(({String id, String name}) person, String? memberId) =>
      [person.id, ?memberId].any((id) => recordingName(id, person.name) == person.name);

  /// Everybody who can be mentioned, each under a name of their own: two people may be given one invented name, and a
  /// mention stored as plain text could not tell them apart. While nobody films, the names are the page's.
  Future<List<MentionPerson>> mentionPeople() async {
    final candidates = widget.mentionCandidates;
    if (!ref.read(recordingPrivacyProvider)) {
      return [for (final c in candidates) (id: c.id, name: c.name, stored: c.name)];
    }
    final stored = <String?>[];
    final shown = <String>[];
    for (final candidate in candidates) {
      String? name;
      // the page's name is kept only when it is known to be invented
      var invented = recordingName(candidate.id, candidate.name);
      try {
        if (mounted && _inventedFor(candidate, await _memberIdOf(candidate.id))) invented = candidate.name;
        name = mounted ? await _trueNameOf(candidate) : null;
      } on Object catch (e, st) {
        TraceLogger.instance.error('workspace', 'names for a mention read failed', error: e, stackTrace: st);
      }
      stored.add(name);
      shown.add(invented);
    }
    final taken = {...stored.nonNulls};
    return [
      for (final (i, c) in candidates.indexed)
        (id: c.id, name: _taking(taken, shown[i]), stored: stored[i]),
    ];
  }

  /// A name for somebody shown as [name] that nobody in [taken] has; it is taken from then on.
  String _taking(Set<String> taken, String name) {
    final free = freeRecordedName(name, taken);
    taken.add(free);
    return free;
  }

  Future<void> pickMention() async {
    final people = await mentionPeople();
    if (!mounted) return;
    final picked = await showAppSheet<MentionPerson>(
      context: context,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final c in people)
              ListTile(
                key: ValueKey('mention-${c.name}'),
                leading: const Icon(Icons.alternate_email),
                title: Text(c.name),
                onTap: () => Navigator.of(sheet).pop(c),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final name = picked.stored;
    // nobody is mentioned under an invented name
    if (name == null) return AppSnack.error(context, context.l10n.readStateFailed);
    String token(String name) => widget.mentionTokens ? mentionToken(picked.id, name) : '@$name';
    insertToken(token(picked.name), sent: token(name));
  }

  Future<void> pickReservation() async {
    final l10n = context.l10n;
    final localeName = Localizations.maybeLocaleOf(context)?.toString();
    final workspace = ref.read(currentWorkspaceProvider).value;
    final me = ref.read(myMemberProvider).value;
    if (workspace == null) return;
    // EVERY participant's linkable booking: still-running or upcoming
    // reservations AND live check-ins of the whole workspace (the
    // conversation is often about someone else's seat) — mine first.
    final now = ref.read(clockProvider).now();
    final window =
        await ref.read(reservationRepositoryProvider).fetchWindow(
              workspace.id,
              from: now,
              to: addCalendarDays(now, 7),
            );
    final spaceNames = await ref.read(targetNamesProvider.future);
    final memberNames = await ref.read(memberNamesProvider.future);
    final trueNames = await ref.read(memberNamesAsSentProvider);
    if (!mounted) return;
    final reservations = window
        .where((r) =>
            (r.status == ReservationStatus.reserved ||
                r.status == ReservationStatus.checkedIn) &&
            r.endsAt.isAfter(now))
        .toList()
      ..sort((a, b) {
        final aMine = a.memberId == me?.id ? 0 : 1;
        final bMine = b.memberId == me?.id ? 0 : 1;
        if (aMine != bMine) return aMine - bMine;
        return a.startsAt.compareTo(b.startsAt);
      });
    if (reservations.isEmpty) {
      AppSnack.info(
        context,
        l10n.noteRefNoReservations,
      );
      return;
    }
    // #842 — the same filterable sheet every reference uses. A busy
    // workspace has dozens of live bookings in a week; a flat list of
    // them is a list you scroll past, not one you choose from.
    final pickedId = await showRefPicker(
      context,
      title: l10n.noteRefReservation,
      keyPrefix: 'note-ref-res',
      candidates: [
        for (final reservation in reservations)
          refCandidate(
            id: reservation.id,
            label: _reservationLabel(
                reservation, spaceNames, memberNames, localeName,
                reader: appFormatOf(context)),
            icon: reservation.status == ReservationStatus.checkedIn
                ? Icons.login_outlined
                : Icons.event_available_outlined,
          ),
      ],
    );
    if (pickedId == null || !mounted) return;
    final picked =
        reservations.where((r) => r.id == pickedId).firstOrNull;
    if (picked == null || !mounted) return;
    // #1179 — baked in the WORKSPACE's language, not this phone's.
    final locale = referenceLocale(ref, context);
    String token(Map<String, String> names) =>
        reservationToken(picked.id, _reservationLabel(picked, spaceNames, names, locale));
    insertToken(token(memberNames), sent: token(trueNames));
  }

  Future<void> pickSpace() async {
    final l10n = context.l10n;
    final levels = await ref.read(levelsProvider.future);
    if (!mounted || levels.isEmpty) return;
    // Step 1: the level. Step 2: the level itself, or one of its rooms,
    // tables and seats — every kind a future booking can be about.
    final levelId = levels.length == 1
        ? levels.single.id
        : await showRefPicker(
            context,
            title: l10n.noteRefSpace,
            keyPrefix: 'note-ref-level',
            candidates: [
              for (final candidate in levels)
                refCandidate(
                  id: candidate.id,
                  label: candidate.name,
                  icon: Icons.layers_outlined,
                ),
            ],
          );
    if (levelId == null || !mounted) return;
    final level = levels.where((l) => l.id == levelId).firstOrNull;
    if (level == null || !mounted) return;
    final plan = await ref.read(floorPlanProvider(level.id).future);
    if (!mounted) return;
    // Every bookable thing on the level, in one searchable list: a
    // level with sixty seats was sixty rows to scroll before #842.
    final spaces = <({SpaceKind kind, String id, String label})>[
      (kind: SpaceKind.level, id: level.id, label: level.name),
      for (final office in plan.offices)
        (kind: SpaceKind.office, id: office.id, label: office.name),
      for (final desk in plan.desks)
        (kind: SpaceKind.desk, id: desk.id, label: desk.name),
      for (final seat in plan.seats)
        (kind: SpaceKind.seat, id: seat.id, label: seat.name),
    ];
    final pickedKey = await showRefPicker(
      context,
      title: l10n.noteRefSpace,
      keyPrefix: 'note-ref-space',
      candidates: [
        for (final space in spaces)
          refCandidate(
            // The key stays `note-ref-space-<kind>-<id>`: one sheet now,
            // same address as the four lists it replaced.
            id: '${space.kind.name}-${space.id}',
            label: space.kind == SpaceKind.level
                ? l10n.titleDashDetail(level.name, l10n.noteRefWholeLevel)
                : space.label,
            icon: switch (space.kind) {
              SpaceKind.level => Icons.layers_outlined,
              SpaceKind.office => Icons.meeting_room_outlined,
              SpaceKind.desk => Icons.table_restaurant_outlined,
              SpaceKind.seat => Icons.chair_outlined,
            },
          ),
      ],
    );
    if (pickedKey == null || !mounted) return;
    final picked = spaces
        .where((s) => '${s.kind.name}-${s.id}' == pickedKey)
        .firstOrNull;
    if (picked == null || !mounted) return;
    insertToken(spaceToken(picked.kind, picked.id, picked.label));
  }

  /// #842 — an alert, the validation trail behind one, an invoice or a
  /// month's payments. Every list goes through the same filterable
  /// sheet, because every one of them is long in a real workspace.
  Future<void> pickRecord(NoteRecordKind kind) async {
    final l10n = context.l10n;
    final NoteRecordChoices choices;
    try {
      choices = await noteRecordChoices(ref, context, kind);
    } on Object catch (e, st) {
      // #3680 -- a list that could not be read is not an empty one.
      TraceLogger.instance.error('workspace', 'reference choices read failed', error: e, stackTrace: st);
      if (mounted) showRecordReadFailed(context, e, () => pickRecord(kind));
      return;
    }
    final (:candidates, :baked, :shown, :facets, :formatAmount) = choices;

    if (!mounted) return;
    if (candidates.isEmpty) {
      AppSnack.info(
          context, l10n.noteRefNone);
      return;
    }
    final picked = await showRefPicker(
      context,
      title: switch (kind) {
        NoteRecordKind.alert => l10n.noteRefPickAlert,
        NoteRecordKind.validation =>
          l10n.noteRefPickValidation,
        NoteRecordKind.payment =>
          l10n.noteRefPickPayment,
        _ => l10n.noteRefPickInvoice,
      },
      keyPrefix: 'note-ref-${kind.name}',
      candidates: candidates,
      facets: facets,
      formatAmount: formatAmount,
    );
    if (picked == null || !mounted) return;
    insertToken(
      recordToken(kind, picked, shown[picked] ?? baked[picked] ?? picked),
      sent: recordToken(kind, picked, baked[picked] ?? picked),
    );
  }
}
