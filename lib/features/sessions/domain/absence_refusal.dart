// SPDX-License-Identifier: AGPL-3.0-or-later
/// Why the server refused something about an absence: DKO19 for the absence itself, DKO02 for a class that meets one.
enum AbsenceRefusal {
  /// No such absence, or not one this person reads.
  absent('unknown'),
  kind('kind'),
  dates('dates'),
  part('part'),
  past('past'),

  /// Half of a day on which the person does not work.
  noHours('no_hours'),

  /// More days wait for a decision already.
  asked('asked'),
  begun('begun'),
  notBegun('not_begun'),
  over('over'),
  earlier('earlier'),

  /// Declined, withdrawn or still asked for, where only an absence that stands is changed.
  settled('state'),

  /// Somebody put onto a time they are away.
  practitionerAway('practitioner_away'),

  /// A class given to the person while their absence was being approved.
  classAssigned('class_assigned'),

  /// A reason this build does not know.
  unknown('');

  const AbsenceRefusal(this.wire);

  /// The reason as the server writes it.
  final String wire;

  /// The reason [details] name: a word alone, or the reason of a JSON detail.
  static AbsenceRefusal of(String? details) {
    final wire = RegExp(r'"reason":\s*"(\w+)"').firstMatch(details ?? '')?.group(1) ?? details;
    return values.where((r) => r.wire == wire).firstOrNull ?? unknown;
  }
}
