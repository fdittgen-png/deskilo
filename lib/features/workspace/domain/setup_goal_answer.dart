// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether the first thing a business wants to do can really be done, as the
// server answers it with the setup status: yes, no with the one piece that is
// missing, or that it could not be checked. Pure Dart.
import 'setup_step_id.dart';

/// What can be missing before a first goal can be done, with the [step] of the
/// setup that repairs it. The server's `setup_goal_missing_steps()` holds the
/// same list, and a test keeps the two equal.
enum SetupGoalPiece {
  noClass('no_class', SetupStepId.sessionTimetable),
  classFull('class_full', SetupStepId.sessionTimetable),
  noTeacher('no_teacher', SetupStepId.sessionPractitioners),
  noRoom('no_room', SetupStepId.sessionRooms),
  noService('no_service', SetupStepId.sessionServices),
  nobodyOffers('nobody_offers', SetupStepId.sessionPractitioners),
  noHours('no_hours', SetupStepId.sessionPractitioners),
  nothingFree('nothing_free', SetupStepId.sessionPractitioners),
  noPlace('no_place', SetupStepId.places),
  noOpenDay('no_open_day', SetupStepId.hours),
  noPrice('no_price', SetupStepId.pricing),
  noFee('no_fee', SetupStepId.pricing),
  nobodyOnFee('nobody_on_fee', SetupStepId.invite),
  membersMayNotBook('members_may_not_book', SetupStepId.memberRights),
  noIdentity('no_identity', SetupStepId.legalIdentity),
  noVat('no_vat', SetupStepId.legalIdentity),
  noCustomer('no_customer', null),
  noProject('no_project', null),
  noOpenProject('no_open_project', null);

  const SetupGoalPiece(this.code, this.step);

  /// The piece as the server names it.
  final String code;

  /// The step that repairs it; null for a customer and for a project, which no step enters.
  final SetupStepId? step;

  /// The piece [code] names; null for one this app does not know.
  static SetupGoalPiece? fromCode(Object? code) {
    for (final piece in values) {
      if (piece.code == code) return piece;
    }
    return null;
  }
}

/// The answer to whether a first goal can be done now.
sealed class SetupGoalAnswer {
  const SetupGoalAnswer();

  /// The answer in [json]; null when nothing is said: an older server, or a
  /// goal that has happened. A state or a piece this app does not know is an
  /// answer it cannot give, so never a yes.
  static SetupGoalAnswer? fromJson(Object? json) => switch (json) {
    null => null,
    {'state': 'ready'} => const SetupGoalCan(),
    {'state': 'missing', 'missing': final code} => switch (SetupGoalPiece.fromCode(code)) {
      final piece? => SetupGoalLacks(piece),
      null => const SetupGoalUnchecked(),
    },
    _ => const SetupGoalUnchecked(),
  };
}

/// It can be done now.
final class SetupGoalCan extends SetupGoalAnswer {
  const SetupGoalCan();
}

/// It cannot be done yet: [piece] is missing.
final class SetupGoalLacks extends SetupGoalAnswer {
  const SetupGoalLacks(this.piece);

  final SetupGoalPiece piece;
}

/// Nobody knows: the check failed, or it answered what this app does not know.
final class SetupGoalUnchecked extends SetupGoalAnswer {
  const SetupGoalUnchecked();
}
