// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a configuration sets up, counted for a card that has no plan to draw. Pure Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// How many classes, services, articles and passes a configuration brings.
class TemplateContents {
  const TemplateContents({
    this.classes = 0,
    this.courses = 0,
    this.appointments = 0,
    this.services = 0,
    this.articles = 0,
    this.passes = 0,
  });

  /// Counts the rows of [configuration] as it is stored; a part that is missing or of another shape counts nothing.
  factory TemplateContents.of(Map<String, Object?> configuration) {
    final tables = JsonReader.orEmpty(JsonReader.orEmpty(configuration).raw('tables'));
    final sold = [for (final row in tables.list('services')) JsonReader.orEmpty(row)];
    int offeredAs(String? form) => sold.where((s) => s.raw('offered_as') == form).length;
    final articles = sold.where((s) => s.raw('offered_as') == null && s.raw('stockable') == true).length;
    return TemplateContents(
      classes: offeredAs('class'),
      courses: offeredAs('course'),
      appointments: offeredAs('appointment'),
      services: offeredAs(null) - articles,
      articles: articles,
      passes: tables.list('session_entitlement_products').length,
    );
  }

  /// The counts [holds] as the search of the server states them; what it does not name is none.
  factory TemplateContents.stated(Map<String, Object?> holds) {
    final read = JsonReader.orEmpty(holds);
    int of(String what) => read.intOrNull(what) ?? 0;
    return TemplateContents(
      classes: of('classes'),
      courses: of('courses'),
      appointments: of('appointments'),
      services: of('services'),
      articles: of('articles'),
      passes: of('passes'),
    );
  }

  final int classes, courses, appointments;

  /// Services that are neither a class, a course nor an appointment.
  final int services;

  /// Things kept in stock.
  final int articles;

  final int passes;

  /// Whether there is nothing to count.
  bool get isEmpty => classes + courses + appointments + services + articles + passes == 0;
}
