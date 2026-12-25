// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M3 -- the person's meetings on the server: me_meeting_invitable_v1, me_meeting_v1, me_meeting_save_v2,
// me_meeting_cancel_v1 and me_meeting_answer_v1. A server from before me_meeting_save_v2 gets me_meeting_save_v1.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/backend/released_call.dart';
import '../../../core/codes/dk_code.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../domain/me_meeting.dart';

class SupabaseMeMeetingRepository implements MeMeetingRepository {
  const SupabaseMeMeetingRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<MeMeetingPerson>> invitable(String query) async {
    final rows = await _client.rpc<List<Object?>?>('me_meeting_invitable_v1', params: {'p_query': query});
    return [
      for (final row in rows ?? const <Object?>[])
        if (JsonReader.of(row, context: 'person to invite') case final p)
          MeMeetingPerson(id: p.string('id'), name: p.stringOr('name'), spaces: p.strings('spaces')),
    ];
  }

  @override
  Future<MeMeeting> read(String id) async {
    final Object? answer;
    try {
      answer = await _client.rpc<Object?>('me_meeting_v1', params: {'p_meeting': id});
    } on Object catch (e, st) {
      // a meeting gone is the reader's answer, said in the sheet; any other failure goes on as the app's failure
      final failure = appFailureFrom(e);
      if (failure is Refusal && failure.code == DkCode.dkn04) throw const MeMeetingGone();
      Error.throwWithStackTrace(failure, st);
    }
    final r = JsonReader.of(answer, context: 'meeting');
    final mine = r.stringOrNull('answer');
    return MeMeeting(
      id: r.string('id'),
      title: r.stringOr('title'),
      startsAt: r.dateTime('starts_at'),
      endsAt: r.dateTime('ends_at'),
      place: r.stringOr('place'),
      link: r.stringOr('link'),
      note: r.stringOr('note'),
      cancelled: r.isTrue('cancelled'),
      mine: r.isTrue('mine'),
      organiser: r.stringOr('organiser'),
      answer: mine == null ? null : MeMeetingAnswer.of(mine),
      guests: [
        for (final row in r.list('guests'))
          if (JsonReader.of(row, context: 'guest') case final g)
            MeMeetingPerson(
              id: g.stringOr('id'),
              name: g.stringOr('name'),
              answer: MeMeetingAnswer.of(g.stringOrNull('answer')),
            ),
      ],
      otherGuests: r.intOrNull('other_guests') ?? 0,
      revision: r.intOrNull('revision'),
    );
  }

  @override
  Future<MeMeetingSaveAnswer> save(MeMeetingDraft draft) {
    final content = {
      'p_meeting': draft.id,
      'p_title': draft.title.trim(),
      'p_starts_at': draft.startsAt.toUtc().toIso8601String(),
      'p_ends_at': draft.endsAt.toUtc().toIso8601String(),
      'p_place': draft.place.trim(),
      'p_link': draft.link.trim(),
      'p_note': draft.note.trim(),
      'p_guests': draft.guests,
    };
    return callOrReleased(
      _client,
      function: 'me_meeting_save_v2',
      call: () async {
        final answer = await _client.rpc<Object?>(
          'me_meeting_save_v2',
          params: {...content, 'p_request': draft.requestId, 'p_revision': draft.revision},
        );
        final saved = JsonReader.of(answer, context: 'meeting saved');
        return (id: saved.string('id'), revision: saved.intOrNull('revision'), dropped: saved.strings('dropped'));
      },
      released: () async {
        final answer = await _client.rpc<Object?>('me_meeting_save_v1', params: content);
        // it answers the id alone
        return (id: JsonReader.of(answer, context: 'meeting saved').string('id'), revision: null, dropped: null);
      },
    );
  }

  @override
  Future<void> cancel(String id) => _client.rpc<Object?>('me_meeting_cancel_v1', params: {'p_meeting': id});

  @override
  Future<void> answer(String id, MeMeetingAnswer answer) =>
      _client.rpc<Object?>('me_meeting_answer_v1', params: {'p_meeting': id, 'p_answer': answer.wire});
}
