// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands under the two figures over the projects beside their table: the hours of each person, and the sales and the
// cost of each project. And where the line of a project leads.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/l10n/customer_name_text.dart';
import '../../../../core/l10n/project_time_labels.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_query.dart';
import '../../domain/bi_result.dart';
import '../../domain/kpi_projects.dart';
import '../../providers/bi_project_reader.dart' show projectOfRow;
import '../../providers/member_display_providers.dart';
import 'bi_module_section.dart' show biMoneyCell;

/// Where the line [row] of the figure [moduleId] over [period] leads: from the hours to the work of the project in the same
/// months, from the margin to the project itself. Null for the whole and for a figure of another kind.
VoidCallback? projectRowOpener(BuildContext context, String moduleId, BiPeriod period, BiRow row) {
  final project = projectOfRow(row.key), after = period.shift(1).firstDay;
  return switch (moduleId) {
    _ when project == null => null,
    projectHoursKpiId => () => context.push(
      Routes.moneyProjectWork(
        project,
        from: isoDay(period.firstDay),
        to: isoDay(DateTime(after.year, after.month, after.day - 1)),
      ),
    ),
    projectMarginKpiId => () => context.push(Routes.moneyProject(project)),
    _ => null,
  };
}

/// The [sales] and the [cost] in one line, both before VAT; one that is not known is a dash.
String projectSalesAndCost(AppLocalizations l10n, String locale, String currency, int? sales, int? cost) =>
    l10n.biProjectMarginBasis(biMoneyCell(sales, locale, currency), biMoneyCell(cost, locale, currency));

/// A list under a figure, below its [title].
class _Part extends StatelessWidget {
  const _Part({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        ...children,
      ],
    ),
  );
}

/// The hours of each person, and of all suppliers in one line that names nobody. The names come with a read of their own:
/// while it fails, the page says so and offers to ask again.
class BiProjectPeople extends ConsumerWidget {
  const BiProjectPeople({super.key, required this.result});

  final BiResult result;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final people = (result.total.current.detail as ProjectHoursKpi?)?.people ?? const <PersonHours>[];
    if (people.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final locale = appFormatOf(context).locale;
    Widget line(PersonHours p, String name) => ListTile(
      key: ValueKey('bi-project-person-${p.external ? 'suppliers' : p.memberId}'),
      contentPadding: EdgeInsets.zero,
      title: Text(name),
      // under the name rather than beside it: both stay whole in large text
      subtitle: Text(
        l10n.biProjectHoursPart(projectTimeCell(p.minutes, locale), projectTimeCell(p.billableMinutes, locale)),
      ),
    );
    return _Part(
      key: const ValueKey('bi-project-people'),
      title: l10n.biProjectHoursPeople,
      children: switch (ref.watch(memberNamesProvider).shownRead(keep: ref.watch(keepsShownPeopleProvider))) {
        AsyncValue(value: final names?) => [
          for (final p in people) line(p, p.external ? l10n.myBusinessSuppliers : customerNameText(l10n, names[p.memberId])),
        ],
        AsyncError(:final error) => [
          ReadFailureBanner(
            error: error,
            retryKey: const ValueKey('bi-project-people-retry'),
            onRetry: () => ref.invalidate(memberNamesProvider),
          ),
        ],
        _ => const [LoadingView()],
      },
    );
  }
}

/// The sales and the cost of each project, and why the margin of one is not known. A line opens its project.
class BiProjectAmounts extends StatelessWidget {
  const BiProjectAmounts({super.key, required this.result});

  final BiResult result;

  @override
  Widget build(BuildContext context) {
    final k = result.total.current.detail as ProjectMarginKpi?;
    if (k == null || k.projects.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final locale = appFormatOf(context).locale;
    return _Part(
      key: const ValueKey('bi-project-amounts'),
      title: l10n.biProjectMarginParts,
      children: [
        for (final p in k.projects)
          ListTile(
            key: ValueKey('bi-project-amounts-${p.projectId}'),
            contentPadding: EdgeInsets.zero,
            title: Text(p.title),
            subtitle: Text(
              [
                projectSalesAndCost(l10n, locale, k.currency, p.salesMinor, p.costMinor),
                if (p.costsWithVat > 0) l10n.biProjectMarginWithVat(p.costsWithVat),
                if (p.otherCurrency > 0) l10n.projectsInOtherCurrency(p.otherCurrency),
              ].join('\n'),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.moneyProject(p.projectId)),
          ),
      ],
    );
  }
}
