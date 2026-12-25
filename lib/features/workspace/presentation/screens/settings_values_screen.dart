// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every value of the settings registry on one page: of a business, or of the whole installation for its operator. The
// values stand in sections, in the order of use, and a filter on top finds one across all of them.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/settings/settings.dart';
import '../../../../core/text/search_match.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/page_measure.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/search_field.dart';
import '../../../../core/ui/kit/sections_beside.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/unsaved_changes_guard.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/kept_deposits_provider.dart';
import '../../providers/settings_providers.dart';
import '../../providers/workspace_providers.dart';
import '../setting_sections.dart';
import '../settings_labels.dart';
import '../widgets/kept_deposit_card.dart';
import '../widgets/setting_row.dart';

/// The page of the values of [scope]: the business the reader is in, or the installation.
class SettingsValuesScreen extends ConsumerWidget {
  const SettingsValuesScreen({this.scope = SettingScope.workspace, super.key});

  final SettingScope scope;

  /// The page's name in its bar.
  String _title(BuildContext context) =>
      scope == SettingScope.workspace ? context.l10n.settingsWorkspaceTitle : context.l10n.settingsPlatformTitle;

  /// The page while there are no values to show, with [body] saying why.
  Widget _bare(BuildContext context, Widget body) => Scaffold(
    appBar: pageBar(context, title: _title(context)),
    body: body,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ofBusiness = scope == SettingScope.workspace;
    final workspaceId = ofBusiness ? ref.watch(currentWorkspaceProvider).value?.id : null;
    if (ofBusiness && workspaceId == null) return _bare(context, const LoadingView());
    if (!ofBusiness) {
      final operator = ref.watch(isPlatformOwnerProvider);
      if (operator.isLoading) return _bare(context, const LoadingView());
      if (!(operator.value ?? false)) {
        return _bare(context, Padding(padding: AppSpacing.gutterAll, child: Text(context.l10n.settingsInstallationOnly)));
      }
    }
    return ref.watch(settingsSetProvider(workspaceId)).when(
      loading: () => _bare(context, const LoadingView()),
      error: (e, st) => _bare(
        context,
        ReadFailureBanner(error: e, onRetry: () => ref.invalidate(settingsSetProvider(workspaceId))),
      ),
      data: (set) => _SettingsValues(
        title: _title(context),
        set: set,
        scope: scope,
        workspaceId: workspaceId,
        held: ofBusiness ? ref.watch(myPermissionsProvider) : null,
        keptDeposits: ofBusiness && ref.watch(asksKeptDepositsProvider),
      ),
    );
  }
}

/// The values of [set] in their sections, under the filter.
class _SettingsValues extends StatefulWidget {
  const _SettingsValues({
    required this.title,
    required this.set,
    required this.scope,
    required this.workspaceId,
    required this.held,
    required this.keptDeposits,
  });

  final String title;
  final SettingsSet set;
  final SettingScope scope;
  final String? workspaceId;

  /// The rights the reader holds in the business; null for the installation's values.
  final Set<WorkspacePermission>? held;

  /// Whether the business is asked what happens to a deposit it keeps.
  final bool keptDeposits;

  @override
  State<_SettingsValues> createState() => _SettingsValuesState();
}

/// Holds what is typed in the filter.
class _SettingsValuesState extends State<_SettingsValues> {
  final _filter = TextEditingController();

  /// The stock settings of a business stand on a page of their own.
  static const _elsewhere = 'stock.';

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  /// Whether [d] is chosen on a card of its own, which says more than a row can.
  bool _onCard(SettingDefinition d) => widget.scope == SettingScope.workspace && d.key == keptDepositSettingKey;

  /// The values [definitions] by their section, each section by name.
  Map<SettingSection, List<SettingDefinition>> _bySection(Iterable<SettingDefinition> definitions) {
    final found = <SettingSection, List<SettingDefinition>>{};
    for (final d in settingsByName(context.l10n, definitions)) {
      (found[settingSectionOf(d)] ??= []).add(d);
    }
    return found;
  }

  /// The rows of [definitions] of [section], under small headings where the section has parts.
  List<Widget> _rows(SettingSection section, List<SettingDefinition> definitions) {
    Widget row(SettingDefinition d) => SettingRow(
      definition: d,
      set: widget.set,
      workspaceId: widget.workspaceId,
      canEdit: true,
      held: widget.held,
    );
    if (section != SettingSection.sessions) return [for (final d in definitions) row(d)];
    return [
      for (final part in SessionSettingPart.values)
        if (definitions.any((d) => SessionSettingPart.of(d.key) == part)) ...[
          _heading(part.title(context.l10n), Theme.of(context).textTheme.titleSmall),
          for (final d in definitions)
            if (SessionSettingPart.of(d.key) == part && !_onCard(d)) row(d),
          // the kept deposits come after the settings that ask for one
          if (part == SessionSettingPart.appointments && definitions.any(_onCard)) const KeptDeposits(),
        ],
    ];
  }

  /// A heading over rows.
  Widget _heading(String text, TextStyle? style) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.md),
    child: Semantics(header: true, child: Text(text, style: style)),
  );

  /// Says that the stock settings stand on their own page, and leads there.
  List<Widget> _stockElsewhere() => [
    const SizedBox(height: AppSpacing.sm),
    Text(context.l10n.stockSettingsElsewhere, key: const ValueKey('settings-stock-elsewhere')),
    Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton(
        key: const ValueKey('settings-stock-open'),
        onPressed: () => context.go(Routes.stockSettings),
        child: Text(context.l10n.stockSettingsOpen),
      ),
    ),
  ];

  /// What [query] finds in all sections, each under its name; a line where it finds nothing.
  Widget _hits(String query, List<SettingDefinition> here, List<SettingDefinition> elsewhere) {
    final l10n = context.l10n;
    bool hit(SettingDefinition d) => searchMatches(query, [settingLabel(l10n, d.key), ...settingSearchTexts(l10n, d)]);
    final found = _bySection(here.where(hit));
    final inStock = elsewhere.any(hit);
    return SingleChildScrollView(
      key: const ValueKey('setting-values-hits'),
      padding: AppSpacing.gutterAll,
      child: FormColumn(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final section in SettingSection.values) ...[
              if (found[section] != null || (section == SettingSection.goods && inStock))
                _heading(section.title(l10n), Theme.of(context).textTheme.titleMedium),
              ..._rows(section, found[section] ?? const []),
              if (section == SettingSection.goods && inStock) ..._stockElsewhere(),
            ],
            if (found.isEmpty && !inStock) Text(l10n.settingsNoMatch(query), key: const ValueKey('setting-values-none')),
          ],
        ),
      ),
    );
  }

  /// The sections that hold a value, and the goods of a business with the way to the stock settings.
  List<BesideSection> _sections(List<SettingDefinition> here, {required bool stock}) {
    final l10n = context.l10n;
    final named = WindowClass.of(context).index >= WindowClass.expanded.index;
    final bySection = _bySection(here);
    return [
      for (final section in SettingSection.values)
        if (bySection[section] != null || (section == SettingSection.goods && stock))
          BesideSection(
            id: section.name,
            title: section.title(l10n),
            icon: section.icon,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // a section that has the page to itself has its name in the page's bar
                if (named) Text(section.title(l10n), style: Theme.of(context).textTheme.titleLarge),
                ..._rows(section, bySection[section] ?? const []),
                if (section == SettingSection.goods && stock) ..._stockElsewhere(),
              ],
            ),
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final all = widget.set.definitions.values.where(
      (d) => d.allows(widget.scope) && (widget.keptDeposits || !_onCard(d)),
    );
    bool keptElsewhere(SettingDefinition d) =>
        widget.scope == SettingScope.workspace && d.key.startsWith(_elsewhere);
    final here = [for (final d in all) if (!keptElsewhere(d)) d];
    final elsewhere = all.where(keptElsewhere).toList();
    final query = _filter.text.trim();
    return AddressedSections(
      id: 'setting-values',
      sections: _sections(here, stock: elsewhere.isNotEmpty),
      builder: (context, view) {
        final alone = query.isEmpty ? view.alone : null;
        return UnsavedChangesGuard(
          isDirty: () => false,
          // back empties the filter first, then leads from a section to the list
          stepBack: query.isNotEmpty ? () => setState(_filter.clear) : (alone == null ? null : view.toList),
          child: Scaffold(
            appBar: pageBar(
              context,
              title: alone?.title ?? widget.title,
              leading: alone == null
                  ? null
                  : BackButton(key: const ValueKey('setting-values-back'), onPressed: view.toList),
            ),
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: AppSpacing.gutterAll,
                  child: FormColumn(
                    child: AppSearchField(
                      fieldKey: const ValueKey('setting-values-filter'),
                      controller: _filter,
                      hint: l10n.settingsFind,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ),
                if (widget.set.holdsDefaultsOnly)
                  Padding(padding: AppSpacing.gutterAll, child: Text(l10n.settingsOfflineRegistry)),
                Expanded(child: query.isEmpty ? view.body : _hits(query, here, elsewhere)),
              ],
            ),
          ),
        );
      },
    );
  }
}
