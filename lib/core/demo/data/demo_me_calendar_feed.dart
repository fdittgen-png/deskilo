// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M2 -- the Demo person's calendar address, kept in memory as the server keeps it: made on demand with a new
// secret each time, shown once, showing the busy times until the person asks for the full dates, removed on demand.
// The Demo has no backend, so there is no address to copy: the screen says so.
import 'dart:math';

import '../../../features/me/domain/me_calendar_feed.dart';

class DemoMeCalendarFeedRepository implements MeCalendarFeedRepository {
  DemoMeCalendarFeedRepository({Random? random})
    : _random = random ?? Random.secure();

  final Random _random;
  MeCalendarFeed _feed = MeCalendarFeed.none;

  MeCalendarFeed get _shown => _feed.active
      ? MeCalendarFeed(
          active: true,
          detail: _feed.detail,
          busyLabel: _feed.busyLabel,
          madeAt: _feed.madeAt,
        )
      : MeCalendarFeed.none;

  @override
  Future<MeCalendarFeed> read() async => _shown;

  @override
  Future<MeCalendarFeed> rotate({
    MeCalendarFeedDetail? detail,
    String? busyLabel,
  }) async {
    final token = [
      for (var i = 0; i < 32; i++)
        _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    return _feed = MeCalendarFeed(
      active: true,
      detail:
          detail ?? (_feed.active ? _feed.detail : MeCalendarFeedDetail.busy),
      busyLabel: busyLabel ?? _feed.busyLabel,
      token: token,
    );
  }

  @override
  Future<MeCalendarFeed> show(
    MeCalendarFeedDetail detail, {
    String? busyLabel,
  }) async {
    if (!_feed.active) return MeCalendarFeed.none;
    _feed = MeCalendarFeed(
      active: true,
      detail: detail,
      busyLabel: busyLabel ?? _feed.busyLabel,
      madeAt: _feed.madeAt,
    );
    return _shown;
  }

  @override
  Future<MeCalendarFeed> revoke() async {
    return _feed = MeCalendarFeed.none;
  }
}
