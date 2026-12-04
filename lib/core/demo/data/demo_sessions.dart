// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630, #3632 -- the Demo's sessions: the reference business's rooms and practitioners (a service is offered as a session
// when the money fake's service says so), and its bookings, one book per business on the Demo's clock.
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart'
    show sessionBookingPortProvider;
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../seed/demo_session_seed.dart';
import 'demo_money.dart';
import 'demo_session_booking.dart';

/// The overrides of the sessions in the business whose money is [money].
List<Override> demoSessionOverrides(DemoMoney Function(Ref ref) money) => [
  sessionResourceRepositoryProvider.overrideWith(
    (ref) => InMemorySessionResources(
      rooms: demoSessionRooms,
      practitioners: demoSessionPractitioners,
      offered: (ws, id) async =>
          (await money(ref).commercialTerms.fetchServices(
            ws,
            includeInactive: true,
          )).any((s) => s.id == id && s.session.offered),
    ),
  ),
  sessionBookingPortProvider.overrideWith(
    (ref) => demoSessionBookingOf(money(ref), money(ref).clock),
  ),
];
