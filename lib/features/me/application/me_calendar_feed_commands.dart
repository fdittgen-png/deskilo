// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M2 -- what the person does with their calendar address, decided here rather than in the sheet: a new address
// carries the word the busy times are called by in the person's language; a renewed one keeps what the old one showed;
// a change of what it shows renames the busy times too; removing it leaves none.
import '../domain/me_calendar_feed.dart';

class MeCalendarFeedCommands {
  const MeCalendarFeedCommands(this._repository);

  final MeCalendarFeedRepository _repository;

  /// A first address, showing [detail], its busy times called [busyWord]; shown once.
  Future<MeCalendarFeed> make(
    MeCalendarFeedDetail detail, {
    required String busyWord,
  }) => _repository.rotate(detail: detail, busyLabel: busyWord);

  /// A new address in place of the one before, which stops answering; it shows what the old one did.
  Future<MeCalendarFeed> renew({required String busyWord}) =>
      _repository.rotate(busyLabel: busyWord);

  /// What the address shows from now on.
  Future<MeCalendarFeed> show(
    MeCalendarFeedDetail detail, {
    required String busyWord,
  }) => _repository.show(detail, busyLabel: busyWord);

  /// No address any more.
  Future<MeCalendarFeed> remove() => _repository.revoke();
}
