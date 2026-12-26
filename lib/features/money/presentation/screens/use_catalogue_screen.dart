// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- Master data › Passes and memberships catalogue: everything a customer buys to use the business on one page,
// the coworking's shares, carnets, day packages and guest passes beside the studio's passes and memberships. Each entry
// says what one use is, how many uses it holds, how long they stay valid and its price, and opens the page that still
// edits it. #4718 P3 -- an entry with an editor in place (the studio's passes and memberships) is opened, added, offered
// again or no longer offered here; filtered to sessions, the page is the studio's products page. In each section the
// studio's entries stand under the activity they are for, after the coworking's.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/page_measure.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/passes_by_activity.dart';
import '../../domain/service_item.dart';
import '../../providers/bank_statement_providers.dart'
    show
        WorkspaceFeature,
        currentWorkspaceProvider,
        enabledFeaturesSyncProvider,
        myPermissionsProvider;
import '../../providers/money_providers.dart' show allServicesProvider;
import '../../providers/service_category_providers.dart' show serviceCategoriesProvider;
import '../../providers/use_catalogue_providers.dart';
import '../catalogue_editor.dart';
import '../widgets/pass_group_heading.dart';
import '../widgets/till_key_button.dart';

class UseCatalogueScreen extends ConsumerWidget {
  const UseCatalogueScreen({super.key, this.editor, this.sessionsOnly = false});

  /// The editor opened in place for its entries, when the reader may use it.
  final CatalogueEditor? editor;

  /// The studio's products page: only what is counted in sessions.
  final bool sessionsOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final workspaceId = workspace?.id;
    final inPlace = editor?.mayEdit(ref) ?? false ? editor : null;
    // #4718 P4 -- who manages billing names the till keys of the carnets and day packages, when the counter sells
    final tillKeys =
        !sessionsOnly &&
        ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.counterReceipts) &&
        ref.watch(myPermissionsProvider).any((p) => p.wireName == 'manageBilling');
    final itemNames = <String, String>{
      if (tillKeys)
        // the names offer nothing while they load; an entry then shows no till item yet
        for (final ServiceItem s in ref.watch(allServicesProvider).value ?? const []) s.id: s.name, // empty-ok: loading names
    };
    final title = sessionsOnly ? l10n.sessionProductsTitle : l10n.useCatalogueTitle;
    Future<void> refresh() async => ref.invalidate(useCatalogueProvider(workspaceId!));
    Future<void> open(CatalogueEntry? entry) async {
      await inPlace!.open(context, ref, workspaceId!, workspace!.currencyCode, entry);
      await refresh();
    }

    Future<void> setActive(CatalogueEntry entry, {required bool active}) async {
      final refusal = await inPlace!.setActive(context, ref, workspaceId!, entry, active: active);
      await refresh();
      if (refusal != null && context.mounted) AppSnack.error(context, refusal);
    }

    return Scaffold(
      appBar: pageBar(context,
        title: title,
        actions: [
          if (workspaceId != null && inPlace != null)
            pageBarAction(
              key: const ValueKey('use-catalogue-add'),
              label: inPlace.addLabel(l10n),
              onPressed: () => open(null),
            ),
          HelpDot(
            title,
            anchor: sessionsOnly ? HelpAnchor.sessionProducts : MoneyHelpAnchor.moneyUseCatalogue,
          ),
        ],
      ),
      body: workspaceId == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              padding: AppSpacing.gutterAll,
              child: FormColumn(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(sessionsOnly ? l10n.sessionProductsSubtitle : l10n.useCatalogueSubtitle),
                    const FormGap(),
                    AsyncReadBody<List<CatalogueEntry>>.part(
                      value: ref.watch(useCatalogueProvider(workspaceId)),
                      onRetry: () =>
                          ref.invalidate(useCatalogueProvider(workspaceId)),
                      data: (all) => _Entries(
                        workspaceId: workspaceId,
                        all: [
                          for (final e in all)
                            if (!sessionsOnly || e.owner == CatalogueOwner.studio) e,
                        ],
                        inPlace: inPlace,
                        onOpen: open,
                        onSetActive: setActive,
                        sessionsOnly: sessionsOnly,
                        tillKeys: tillKeys
                            ? (workspaceId: workspaceId, names: itemNames, afterChange: refresh)
                            : null,
                      ),
                    ),
                  ],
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

/// The entries in their sections: what is offered by kind, then what is no longer offered.
class _Entries extends ConsumerWidget {
  const _Entries({
    required this.workspaceId,
    required this.all,
    required this.inPlace,
    required this.onOpen,
    required this.onSetActive,
    required this.sessionsOnly,
    required this.tillKeys,
  });

  final String workspaceId;
  final List<CatalogueEntry> all;
  final CatalogueEditor? inPlace;
  final Future<void> Function(CatalogueEntry entry) onOpen;
  final Future<void> Function(CatalogueEntry entry, {required bool active}) onSetActive;
  final bool sessionsOnly;

  /// Where till keys are named: the business, its items' names, and what to do after a change; null where they are not.
  final ({String workspaceId, Map<String, String> names, Future<void> Function() afterChange})? tillKeys;

  /// The action that opens [e]: its sheet here, the page that edits it, or nothing (the studio's own page, read only).
  VoidCallback? _tap(BuildContext context, CatalogueEntry e) {
    if (inPlace?.edits(e) ?? false) return e.active ? () => onOpen(e) : null;
    if (sessionsOnly) return null;
    return () => context.push(_editorOf(e));
  }

  /// The entries of one section: the coworking's, then the studio's under the activity each is for. In the order they were
  /// given and under no heading while nothing tells the studio's apart; a heading is not worth an error, so that holds
  /// while the categories are not read, too.
  List<PassGroup<CatalogueEntry>> _grouped(WidgetRef ref, List<CatalogueEntry> entries) {
    final studio = [for (final e in entries) if (e.owner == CatalogueOwner.studio) e];
    final together = [PassGroup(PassHeading.none, entries)];
    if (studio.length < 2) return together;
    final groups = passesByActivity(
      studio,
      ref.watch(serviceCategoriesProvider(workspaceId)).settled,
      (e) => e.categoryIds,
    );
    if (groups.length < 2) return together;
    final coworking = [for (final e in entries) if (e.owner != CatalogueOwner.studio) e];
    return [if (coworking.isNotEmpty) PassGroup(PassHeading.none, coworking), ...groups];
  }

  /// The till key of [e], where it takes one here.
  Widget? _tillKey(CatalogueEntry e) {
    final t = tillKeys;
    if (t == null || !e.takesTillKey || !e.active) return null;
    return TillKeyButton(workspaceId: t.workspaceId, entry: e, afterChange: t.afterChange);
  }

  /// Offering [e] again, or no longer, where its editor is in place.
  Widget? _offer(AppLocalizations l10n, CatalogueEntry e) {
    if (!(inPlace?.edits(e) ?? false)) return null;
    return e.active
        ? IconButton(
            key: ValueKey('use-catalogue-retire-${e.id}'),
            tooltip: l10n.useCatalogueRetire,
            icon: const Icon(Icons.archive_outlined),
            onPressed: () => onSetActive(e, active: false),
          )
        : TextButton(
            key: ValueKey('use-catalogue-restore-${e.id}'),
            onPressed: () => onSetActive(e, active: true),
            child: Text(l10n.useCatalogueRestore),
          );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
            [
              l10n.useCatalogueLine(
                _terms(l10n, format, e),
                e.priceByBand ? l10n.useCatalogueByBand(price) : price,
              ),
              if (tillKeys?.names[e.catalogueItemId] case final item?) l10n.useCatalogueSoldAs(item),
            ].join('\n'),
          ),
          trailing:
              _offer(l10n, e) ??
              _tillKey(e) ??
              (sessionsOnly
                  ? null
                  : Tooltip(
                      message: l10n.useCatalogueOpen,
                      child: const Icon(Icons.chevron_right),
                    )),
          onTap: _tap(context, e),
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
            for (final (i, group) in _grouped(ref, entries).indexed) ...[
              if (passGroupTitle(l10n, group) case final heading?) ...[
                if (i > 0) const FormGap.small(),
                PassGroupHeading(heading, inSection: true),
                const FormGap.small(),
              ],
              for (final e in group.passes) card(e),
            ],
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
