// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether the VAT is in the price of an hour or a sale: asked with the words of an invoice line, of a business that charges
// VAT and on a server that keeps the answer.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/providers/credit_providers.dart' show businessChargesVatProvider;
import '../../workspace/providers/workspace_schema_providers.dart';
import '../domain/project.dart';

/// The schema from which a server keeps that the VAT is in a price: the number of the migration that brought it.
@visibleForTesting
const int projectPriceWithVatSince = 1562;

/// Whether a price may be said to have the VAT in it, by what the server answered: its [schema], null while that is not
/// known, or an entry among [known] with such a price.
bool _keepsPriceWithVat(int? schema, Iterable<ProjectEntry> known) =>
    (schema ?? 0) >= projectPriceWithVatSince || known.any((e) => e.sellGross);

/// Whether the form asks if the VAT is in the price; [known] is the work it was opened on.
bool watchPriceWithVat(WidgetRef ref, Iterable<ProjectEntry> known) =>
    ref.watch(businessChargesVatProvider) && _keepsPriceWithVat(ref.watch(currentWorkspaceSchemaProvider), known);

/// The same, asked once, for what a press or an answer puts into the form.
bool readPriceWithVat(WidgetRef ref, Iterable<ProjectEntry> known) =>
    ref.read(businessChargesVatProvider) && _keepsPriceWithVat(ref.read(currentWorkspaceSchemaProvider), known);

/// The label of the price field: whether the price is one before VAT or has it in it ([gross]), and for an hour ([hourly]).
String projectPriceLabel(AppLocalizations l10n, {required bool hourly, required bool gross}) => switch ((hourly, gross)) {
  (true, true) => l10n.projectsFieldSellHourlyGross,
  (true, false) => l10n.projectsFieldSellHourly,
  (false, true) => l10n.projectsFieldSellGross,
  (false, false) => l10n.projectsFieldSell,
};

/// The switch "The price includes tax" under the price; nothing where it is not asked.
class ProjectPriceVatSwitch extends ConsumerWidget {
  const ProjectPriceVatSwitch({
    super.key,
    required this.name,
    required this.known,
    required this.value,
    required this.onChanged,
  });

  /// What the key of the switch begins with.
  final String name;

  /// The work the form was opened on.
  final Iterable<ProjectEntry> known;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!watchPriceWithVat(ref, known)) return const SizedBox.shrink();
    return AppSwitchRow(
      key: ValueKey('$name-gross'),
      title: context.l10n.standaloneInvoiceLineGross,
      value: value,
      onChanged: onChanged,
    );
  }
}
