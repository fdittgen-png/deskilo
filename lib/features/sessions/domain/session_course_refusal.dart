// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The facts a refusal about a course names beside its reason: the course a session belongs to, the first date without a
// place, the price it costs now. Pure: the detail may be a map or a JSON text; anything else names nothing.
import 'dart:convert' show jsonDecode;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// What the detail of a refused booking, cancellation or settlement says of a course.
@immutable
class CourseRefusalFacts {
  const CourseRefusalFacts({
    this.course,
    this.courseSeriesId,
    this.startsAt,
    this.priceMinor,
    this.currency,
  });

  /// The facts [details] names, as the server sent it.
  factory CourseRefusalFacts.of(Object? details) {
    final map = switch (details) {
      final Map<Object?, Object?> m => m,
      final String text => _mapIn(text),
      _ => null,
    };
    if (map == null) return const CourseRefusalFacts();
    final r = JsonReader.of(map, context: 'session_course_refusal');
    return CourseRefusalFacts(
      course: r.textOrAbsent('course'),
      courseSeriesId: r.textOrAbsent('course_series_id'),
      startsAt: DateTime.tryParse(r.textOrAbsent('starts_at') ?? ''),
      priceMinor: switch (map['price_minor']) {
        final num n => n.toInt(),
        _ => null,
      },
      currency: r.textOrAbsent('currency'),
    );
  }

  /// The JSON object [text] holds, or null: some details are a bare word.
  static Map<Object?, Object?>? _mapIn(String text) {
    if (!text.trimLeft().startsWith('{')) return null;
    try {
      return jsonDecode(text) as Map<Object?, Object?>;
    } on FormatException {
      return null;
    }
  }

  /// The title of the course.
  final String? course;
  final String? courseSeriesId;

  /// The date the refusal is about: the first one that is full, or whose held place has gone.
  final DateTime? startsAt;

  /// What the course costs now, when its price changed since the person saw it.
  final int? priceMinor;
  final String? currency;
}
