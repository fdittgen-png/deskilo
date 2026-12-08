// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- Master data › Passes and memberships catalogue: everything a customer buys to use the business on one page,
// the coworking's shares, carnets, day packages and guest passes beside the studio's passes and memberships. Each entry
// says what one use is, how many uses it holds, how long they stay valid and its price, and opens the page that still
// edits it (the catalogue becomes the editor when the studio folds in, #4718 P3).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/page_measures.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_back_button.dart';
import '../../../../core/ui/kit/page_title.dart';
import '../../../../l10n/app_localizations.dart';
import '../../providers/bank_statement_providers.dart'
    show currentWorkspaceProvider;
import '../../providers/use_catalogue_providers.dart';

class UseCatalogueScreen extends ConsumerWidget {
  const UseCatalogueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(
      currentWorkspaceProvider.select((w) => w.value?.id),
    );
    return Scaffold(
      appBar: AppBar(
        leading: PageBackButton.fallback(context),
        title: PageTitle(l10n.useCatalogueTitle),
        actions: [
          HelpDot(l10n.useCatalogueTitle, anchor: HelpAnchor.moneyUseCatalogue),
        ],
      ),
      body: workspaceId == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              padding: AppSpacing.gutterAll,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: kFormColumnWidth),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(l10n.useCatalogueSubtitle),
                      const FormGap(),
                      AsyncReadBody<List<CatalogueEntry>>.part(
                        value: ref.watch(useCatalogueProvider(workspaceId)),
                        onRetry: () =>
                            ref.invalidate(useCatalogueProvider(workspaceId)),
                        data: (all) => _Entries(all: all),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

/// The route of the page that edits [entry] today.
String _editorOf(CatalogueEntry entry) => switch (entry.owner) {
  CatalogueOwner.shareLevels ||
  CatalogueOwner.carnets ||
  CatalogueOwner.dayPackages => Routes.billing,
  CatalogueOwner.monthExtensions => Routes.billing,
  CatalogueOwner.guestPasses => Routes.guestPasses,
  CatalogueOwner.studio => Routes.sessionProducts,
};

/// [count] uses of [unit], in words.
String priceUnitCountText(AppLocalizations l10n, PriceUnit unit, int count) =>
    switch (unit) {
      PriceUnit.session => l10n.priceUnitSessions(count),
      PriceUnit.hour => l10n.priceUnitHours(count),
      PriceUnit.halfDay => l10n.priceUnitHalfDays(count),
      PriceUnit.day => l10n.priceUnitDays(count),
      PriceUnit.week => l10n.priceUnitWeeks(count),
      PriceUnit.month => l10n.priceUnitMonths(count),
      PriceUnit.year => l10n.priceUnitYears(count),
      PriceUnit.flat => l10n.priceUnitFlat(count),
    };

/// What [entry] holds and how long: its uses (a pass) or its allowance (a membership), then its validity.
String _terms(AppLocalizations l10n, AppFormat format, CatalogueEntry entry) {
  final uses = switch (entry) {
    CatalogueEntry(kind: UseKind.membership, sharePct: final pct?) =>
      l10n.useCatalogueShare(format.ratePercent(pct)),
    CatalogueEntry(
      kind: UseKind.membership,
      quota: final q?,
      quotaPeriod: final p?,
    ) =>
      l10n.useCatalogueQuota(q, p),
    CatalogueEntry(kind: UseKind.membership) => l10n.useCatalogueUnlimited,
    CatalogueEntry(uses: final n?) => priceUnitCountText(l10n, entry.unit, n),
    _ => priceUnitCountText(l10n, entry.unit, 1),
  };
  if (entry.kind == UseKind.membership) return uses;
  final valid = switch (entry.validity) {
    Validity.days => l10n.useCatalogueValidDays(entry.validityDays ?? 0),
    Validity.months => l10n.useCatalogueValidMonths(entry.validityMonths ?? 0),
    Validity.calendarMonth => l10n.useCatalogueValidMonth,
    Validity.none => l10n.useCatalogueNoEnd,
  };
  return l10n.labelWithValue(uses, valid);
}

class _Entries extends StatelessWidget {
  const _Entries({required this.all});

  final List<CatalogueEntry> all;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final sections = catalogueSections(all);
    if (sections.offered.values.every((e) => e.isEmpty) &&
        sections.retired.isEmpty) {
      return Text(
        l10n.useCatalogueEmpty,
        key: const ValueKey('use-catalogue-none'),
      );
    }
    Widget card(CatalogueEntry e) {
      final price = format.money(e.priceMinor, currency: e.currency);
      return Card(
        key: ValueKey('use-catalogue-${e.id}'),
        child: ListTile(
          key: ValueKey('use-catalogue-open-${e.id}'),
          // a share is named by its percent, in the reader's format
          title: Text(
            e.sharePct == null ? e.name : format.ratePercent(e.sharePct!),
          ),
          subtitle: Text(
            l10n.useCatalogueLine(
              _terms(l10n, format, e),
              e.priceByBand ? l10n.useCatalogueByBand(price) : price,
            ),
          ),
          trailing: Tooltip(
            message: l10n.useCatalogueOpen,
            child: const Icon(Icons.chevron_right),
          ),
          onTap: () => context.push(_editorOf(e)),
        ),
      );
    }

    Widget section(String title, List<CatalogueEntry> entries, String key) =>
        Column(
          key: ValueKey('use-catalogue-section-$key'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            const FormGap.small(),
            for (final e in entries) card(e),
            const FormGap.large(),
          ],
        );
    final headings = {
      UseKind.membership: l10n.useCatalogueMemberships,
      UseKind.pass: l10n.useCataloguePasses,
      UseKind.singleUse: l10n.useCatalogueSingles,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final MapEntry(key: kind, value: entries)
            in sections.offered.entries)
          if (entries.isNotEmpty) section(headings[kind]!, entries, kind.name),
        if (sections.retired.isNotEmpty)
          section(l10n.useCatalogueRetired, sections.retired, 'retired'),
      ],
    );
  }
}
