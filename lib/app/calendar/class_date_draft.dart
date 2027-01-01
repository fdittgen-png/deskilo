// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the form of one date of a class holds while it is open, and the draft it leaves. Who leads the date and its places
// come once they are read; until then, and from a server that does not know them, the form offers the teacher alone and
// leaves what else the date has as it is.
import '../../core/ui/form_kit.dart';
import '../../features/sessions/domain/class_in_hand.dart';
import '../../features/sessions/domain/class_plan.dart';
import '../../features/sessions/domain/class_stays.dart';
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/domain/session_date_statement.dart';
import '../../features/sessions/domain/session_leader_refusal.dart';
import '../../features/sessions/domain/session_leaders.dart';
import '../../features/sessions/domain/session_resources.dart';
import '../../features/sessions/domain/session_timetable.dart' show TimetableLimits;
import '../../features/sessions/presentation/session_leader_refusal_words.dart';
import '../../l10n/app_localizations.dart';

/// The fields the form names a problem under.
const classDateDay = 'day';
const classDatePlaces = 'planner-date-places';
const classDateLeaders = 'planner-date-leaders';

class ClassDateDraft {
  ClassDateDraft(this.hand, {required this._now})
    : at = hand.at,
      off = hand.session.state.isOff,
      leaders = [SessionLeader(hand.session.practitionerId)];

  final ClassInHand hand;

  /// The instant it is, asked each time: the class may begin while the form is open.
  final DateTime Function() _now;

  /// The text of the places.
  final fields = FormControllers();

  /// Where the date is put; who gives it is the first of [leaders].
  DateStand at;
  bool off;
  bool weekly = false;

  /// The day as it was written last.
  DateRead? day;

  /// Who shall lead the date; its teacher alone until [take].
  List<SessionLeader> leaders;

  EntryLeaders? _read;
  DateLed? _led;

  /// Whether the date was given back who leads its class, and its places. Naming somebody makes them its own again.
  bool _leadersBack = false;
  bool _placesBack = false;

  /// Takes what the server says of who leads the date and of its places, the first time; what the person changed since
  /// stays. Null from a server that does not know them.
  void take(EntryLeaders? read) {
    if (_read != null || read == null || read.leaders.isEmpty || read.date == null) return;
    final led = hand.led(read);
    _read = read;
    _led = led;
    leaders = led.ahead.leaders ?? led.usual;
    fields[classDatePlaces].text = '${led.ahead.capacity ?? hand.usual.capacity}';
  }

  /// Whether who leads the date and its places are known, so that the form may change them.
  bool get knowsOwn => _led != null;

  /// The most people who may lead one class.
  int get maxLeaders => _read?.maxLeaders ?? 1;

  /// Whether the form names several people: more than one may lead a class, or more than one does since before.
  bool get severalLead => knowsOwn && (maxLeaders > 1 || leaders.length > 1);

  int get bookedPlaces => _read?.date?.booked ?? hand.session.booked;

  /// The number of places written; null while it is none.
  int? get places => int.tryParse(fields.text(classDatePlaces));

  /// What the places written mean for the date; null while they are not known.
  DatePlaces? get judged =>
      knowsOwn ? DatePlaces.judge(places, booked: bookedPlaces, most: TimetableLimits.maxCapacity) : null;

  /// Whether the date names who leads it: others than its class, or the same people since before.
  bool get ownLeaders => switch (_led) {
    (:final usual, :final ahead, now: _, moved: _) =>
      !sameLeaders(leaders, usual) || !_leadersBack && sameLeaders(leaders, ahead.leaders ?? const []),
    null => false,
  };

  /// Whether the date has a number of places of its own.
  bool get ownPlaces => switch (places) {
    final places? when knowsOwn => places != hand.usual.capacity || !_placesBack && places == _led?.ahead.capacity,
    _ => false,
  };

  DateAsked? get _asked => switch (_read) {
    final read? => (
      read: read,
      own: DateOwn(leaders: ownLeaders ? leaders : null, capacity: ownPlaces ? places : null),
    ),
    null => null,
  };

  /// The draft with the class so from this date on; null where that is no choice.
  List<PlanChange>? get lasting => off ? hand.ended() : hand.weekly(at, asked: _asked);

  /// The draft the form leaves.
  List<PlanChange> get next {
    if (weekly) {
      if (lasting case final lasting?) return lasting;
    }
    if (off) return hand.session.state.isOff ? hand.held : hand.off();
    return hand.once(at, asked: _asked);
  }

  /// Whether the form leaves a change of this one date, which the server refuses for a class that has begun and for an hour
  /// that is over; a change of every week leaves such a class as it is instead.
  bool get _ofOneDate => !hand.isNew && !(weekly && lasting != null);

  /// The classes the draft the form leaves does not change, because they have begun or their new hour is over.
  List<ClassStays> get staying {
    if (_ofOneDate) return const [];
    final left = next, held = hand.held;
    final staying = classesStaying([?hand.published], left, factsOfToday(hand.facts, _now()));
    return [
      for (final (i, change) in left.indexed)
        if (!held.contains(change)) ...?staying[i],
    ];
  }

  /// Why this one date cannot change any more, or not to this hour.
  String? _hourProblem(AppLocalizations l10n) {
    bool over(DateTime startsAt) => !startsAt.isAfter(_now());
    if (!_ofOneDate) return null;
    if (over(hand.session.startsAt)) return l10n.refusalSessionClassBegun;
    return over(classInstantOf(at, hand.facts.calendar)) ? l10n.refusalSessionHourOver : null;
  }

  void move({DateTime? day, int? minute, String? roomId}) => at = DateStand(
    day: day ?? at.day,
    minute: minute ?? at.minute,
    practitionerId: at.practitionerId,
    roomId: roomId ?? at.roomId,
  );

  /// [next] lead the date.
  void name(List<SessionLeader> next) {
    _leadersBack = false;
    _lead(next);
  }

  /// The date is led by who leads its class.
  void giveLeadersBack() {
    _leadersBack = true;
    _lead(_led?.usual ?? leaders);
  }

  void _lead(List<SessionLeader> next) {
    leaders = next;
    at = DateStand(day: at.day, minute: at.minute, practitionerId: next.leadId ?? at.practitionerId, roomId: at.roomId);
  }

  /// The date has the places of its class.
  void givePlacesBack() {
    _placesBack = true;
    fields[classDatePlaces].text = '${hand.usual.capacity}';
  }

  /// What the form names before the change is planned, by field.
  FieldErrors problems(AppLocalizations l10n, List<SessionPractitioner> practitioners) => {
    if (!off) ...{
      if (day case (date: null, :final problem))
        classDateDay: problem == null ? l10n.dateFieldRequired : dateInputProblemText(l10n, problem)
      else
        classDateDay: ?_hourProblem(l10n),
      classDateLeaders: ?_leadersProblem(l10n, practitioners),
      if (!weekly) classDatePlaces: ?_placesProblem(l10n),
    },
  };

  /// What the server would refuse of leaders changed here.
  String? _leadersProblem(AppLocalizations l10n, List<SessionPractitioner> practitioners) {
    final led = _led;
    if (led == null || sameLeaders(leaders, led.ahead.leaders ?? led.usual)) return null;
    if (leaders.isEmpty) return l10n.sessionTimetableChoosePractitioner;
    final refusal = sessionLeadersRefusal(
      leaders,
      practitioners: practitioners,
      serviceId: hand.session.serviceId,
      max: maxLeaders,
    );
    return refusal == null ? null : sessionLeaderRefusalText(l10n, refusal);
  }

  /// Why the places written cannot be the date's.
  String? _placesProblem(AppLocalizations l10n) => switch (judged) {
    _ when places == (_led?.ahead.capacity ?? hand.usual.capacity) => null,
    DatePlaces.outOfRange => l10n.sessionTimetableCapacityRange('${TimetableLimits.maxCapacity}'),
    DatePlaces.belowBooked => sessionLeaderRefusalText(
      l10n,
      SessionLeaderRefusal(SessionLeaderRefusalReason.placesBooked, bookedPlaces),
    ),
    DatePlaces.full || DatePlaces.open || null => null,
  };
}
