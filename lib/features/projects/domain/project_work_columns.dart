// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands beside each other for a row of a project's work once it leaves the page: the columns a person may read and the
// words in them. The CSV file and the printed sheet have the same ones.
import 'project.dart';

/// The columns of the report, in their order.
enum ProjectWorkColumn { day, kind, description, person, milestone, minutes, quantity, price, priceWithVat, net, state, supplier, cost, costWithVat }

/// The columns a person reads: those of the [milestones] while the business has them, those of the costs when [seesCost].
/// A price with the VAT in it has its column only where there is one ([pricesWithVat]).
List<ProjectWorkColumn> projectWorkColumns({
  required bool milestones,
  required bool seesCost,
  bool pricesWithVat = false,
}) => [
  for (final column in ProjectWorkColumn.values)
    if (switch (column) {
      ProjectWorkColumn.milestone => milestones,
      ProjectWorkColumn.priceWithVat => pricesWithVat,
      ProjectWorkColumn.supplier || ProjectWorkColumn.cost || ProjectWorkColumn.costWithVat => seesCost,
      _ => true,
    })
      column,
];

/// The words of the rows in the reader's language, as a file and a sheet both write them; an entry without the thing asked for answers an empty text.
class ProjectWorkWords {
  const ProjectWorkWords({
    required this.titleOf,
    required this.kindOf,
    required this.personOf,
    required this.supplierOf,
    required this.milestoneOf,
    required this.quantityOf,
    required this.stateOf,
  });

  /// The heading of a column.
  final String Function(ProjectWorkColumn column) titleOf;
  final String Function(ProjectEntry entry) kindOf, personOf, supplierOf, milestoneOf, quantityOf, stateOf;
}
