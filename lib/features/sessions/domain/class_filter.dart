// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 (studio S5) -- the three filters a person narrows a list of classes by: the service, the practitioner and the
// level. The booking page and the class directory in Me use the same one. A filter left open keeps every class; a class
// with no value for a chosen filter is left out. The choices are what the classes on hand carry, never a list typed here.
import 'package:meta/meta.dart';

import '../../../core/text/collation.dart';

/// The filters chosen; null leaves that filter open.
@immutable
final class ClassFilter {
  const ClassFilter({this.service, this.practitioner, this.level});

  static const none = ClassFilter();

  /// The service's id, the practitioner's id and the level's words.
  final String? service;
  final String? practitioner;
  final String? level;

  bool get active => service != null || practitioner != null || level != null;

  /// Whether a class of [service], given by [practitioners] at [level] ('' or null: none) passes; one of the
  /// practitioners chosen is enough.
  bool keeps({String? service, Iterable<String> practitioners = const [], String? level}) =>
      (this.service == null || this.service == service) &&
      (practitioner == null || practitioners.contains(practitioner)) &&
      (this.level == null || this.level == level);

  ClassFilter withService(String? value) => ClassFilter(service: value, practitioner: practitioner, level: level);

  ClassFilter withPractitioner(String? value) => ClassFilter(service: service, practitioner: value, level: level);

  ClassFilter withLevel(String? value) => ClassFilter(service: service, practitioner: practitioner, level: value);

  @override
  bool operator ==(Object other) =>
      other is ClassFilter && other.service == service && other.practitioner == practitioner && other.level == level;

  @override
  int get hashCode => Object.hash(service, practitioner, level);
}

/// One choice of a filter: the key it filters on and the words shown.
typedef ClassFilterChoice = ({String key, String label});

/// The choices one filter offers over [rows]: each key [of] gives once (a row giving none offers nothing), in the order
/// of their words.
List<ClassFilterChoice> classFilterChoices<T>(Iterable<T> rows, ClassFilterChoice? Function(T row) of) =>
    classFilterChoicesOfEach(rows, (row) => [?of(row)]);

/// As [classFilterChoices], where a row may give several choices: a class with two teachers is found under both.
List<ClassFilterChoice> classFilterChoicesOfEach<T>(Iterable<T> rows, Iterable<ClassFilterChoice> Function(T row) of) {
  final byKey = <String, String>{};
  for (final (:key, :label) in rows.expand(of)) {
    if (key.isNotEmpty && label.isNotEmpty) byKey.putIfAbsent(key, () => label);
  }
  return [for (final e in byKey.entries) (key: e.key, label: e.value)]
    ..sort((a, b) => compareNames(a.label, b.label));
}
