// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The values and the functions of the business among what search finds, in the reader's language: a value by its name,
// by what it does and by its group, with the value it has now; a function by its name and description, on or off; both
// also by the everyday words a person types who does not know the name (search_words.dart). Only what this person may
// change is found, and a value of the whole platform only by its operator. A tap opens the task of that one value or
// function over the page.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/l10n/context_l10n.dart';
import '../core/settings/settings.dart';
import '../core/text/search_match.dart';
import '../core/ui/adaptive/task_surface.dart';
import '../core/ui/app_snack.dart';
import '../core/ui/form_sheet.dart';
import '../features/money/providers/till_providers.dart' show counterSettingsNotFor;
import '../features/search/domain/search_result.dart';
import '../features/workspace/domain/setting_place.dart';
import '../features/workspace/domain/setting_service.dart';
import '../features/workspace/domain/workspace.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/domain/workspace_process.dart';
import '../features/workspace/presentation/feature_copy.dart';
import '../features/workspace/presentation/feature_names.dart';
import '../features/workspace/presentation/search_words.dart';
import '../features/workspace/presentation/setting_sections.dart';
import '../features/workspace/presentation/setting_value_text.dart';
import '../features/workspace/presentation/settings_labels.dart';
import '../features/workspace/presentation/widgets/feature_switch_flow.dart';
import '../features/workspace/presentation/widgets/feature_switch_list.dart';
import '../features/workspace/presentation/widgets/setting_edit_sheet.dart';
import '../features/workspace/presentation/widgets/setting_place_sheet.dart';
import '../features/workspace/presentation/widgets/setting_service_sheet.dart';
import '../features/workspace/presentation/widgets/setting_switched_off_sheet.dart';
import '../features/workspace/providers/setting_places_provider.dart';
import '../features/workspace/providers/setting_services_provider.dart';
import '../features/workspace/providers/settings_providers.dart';
import '../features/workspace/providers/workspace_providers.dart';
import '../features/workspace/providers/workspace_schema_providers.dart';
import 'search_reads.dart';

/// Where a task opens once the search has closed: the context of the app's navigator and the app's own ref, both of
/// which outlive the search window.
typedef SearchTaskPlace = ({BuildContext? Function() later, WidgetRef appRef});

/// The sources whose finds open a task over the page.
List<SearchSource> taskSearchSources(BuildContext context, WidgetRef ref, SearchTaskPlace place) {
  final workspaceId = ref.watch(currentWorkspaceProvider.select((w) => w.value?.id));
  return [
    if (workspaceId != null) _SettingSource(context, ref, workspaceId, place),
    // who opens the Features page
    if (workspaceId != null && ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageConfiguration))
      _FunctionSource(context, ref, place),
  ];
}

/// The matches of [query] among [items], those whose name holds it before those that only say it elsewhere: the search
/// keeps the first few of a source.
List<T> _nameFirst<T>(
  String query,
  Iterable<T> items, {
  required String Function(T item) name,
  required Iterable<String?> Function(T item) more,
}) {
  final named = <T>[], described = <T>[];
  for (final item in items) {
    if (searchMatches(query, [name(item)])) {
      named.add(item);
    } else if (searchMatches(query, [name(item), ...more(item)])) {
      described.add(item);
    }
  }
  return [...named, ...described];
}

/// The places and the services of the business, as far as they are read: a setting that names one is shown by its name.
typedef _Named = ({List<SettingPlace>? places, List<SettingService>? services});

/// The values this person may change.
class _SettingSource implements SearchTaskSource {
  const _SettingSource(this._context, this._ref, this._workspaceId, this._place);

  final BuildContext _context;
  final WidgetRef _ref;
  final String _workspaceId;
  final SearchTaskPlace _place;

  @override
  String get id => 'settings';

  /// The id of the result that is the setting [key].
  static String _idOf(String key) => 'setting:$key';

  @override
  Future<List<SearchResult>> search(String query) async {
    final own = await _ref.read(settingsSetProvider(_workspaceId).future);
    if (!_context.mounted) return const [];
    final l10n = _context.l10n;
    final found = _nameFirst(
      query,
      own.definitions.values.where((d) => d.allows(SettingScope.workspace) ? _mayChange(own, d) : d.editable),
      name: (d) => settingLabel(l10n, d.key),
      more: (d) => settingSearchTexts(l10n, d),
    );
    // the platform is asked only when one of its values was found
    final platform = found.any((d) => !d.allows(SettingScope.workspace)) &&
            await _ref.read(isPlatformOwnerProvider.future)
        ? await _ref.read(settingsSetProvider(null).future)
        : null;
    final _Named named = (
      places: found.any((d) => d.key == settingKeyInvoiceSalePlace)
          ? await searchReadOr<List<SettingPlace>?>(
              _ref,
              settingPlacesProvider(_workspaceId).future,
              without: null,
              trace: 'the places a setting names gave no answer',
            )
          : null,
      services: found.any((d) => d.key == settingKeyRoomHireService)
          ? await searchReadOr<List<SettingService>?>(
              _ref,
              settingServicesProvider(_workspaceId).future,
              without: null,
              trace: 'the services a setting names gave no answer',
            )
          : null,
    );
    if (!_context.mounted) return const [];
    return [
      for (final d in found)
        if (d.allows(SettingScope.workspace))
          _result(own, d, named)
        else if (platform != null && !platform.holdsDefaultsOnly)
          _result(platform, d, named),
    ];
  }

  /// Whether this person may change the business's value of [d] in [set]: a set that holds only the defaults could not
  /// be read from the server, and nothing can be changed then.
  bool _mayChange(SettingsSet set, SettingDefinition d) =>
      !set.holdsDefaultsOnly &&
      d.editable &&
      _ref.read(myPermissionsProvider).any((p) => p.wireName == d.editPermission) &&
      !counterSettingsNotFor(_ref.read(currentWorkspaceProvider).value?.countryCode).contains(d.key);

  /// [d] as the search shows it: its name, then its value in [set] and its group.
  SearchResult _result(SettingsSet set, SettingDefinition d, _Named named) => SearchResult(
    id: _idOf(d.key),
    kind: SearchKind.setting,
    source: id,
    title: settingLabel(_context.l10n, d.key),
    where: switch (_valueOf(set, d, named)) {
      '' => settingGroupLabel(_context.l10n, d.group),
      final value => _context.l10n.searchSettingWhere(value, settingGroupLabel(_context.l10n, d.group)),
    },
  );

  /// The value of [d] in [set] as a person reads it: a place or a service by its name in [named], and nothing as long as
  /// that list is not read, because what is stored for it tells a person nothing.
  String _valueOf(SettingsSet set, SettingDefinition d, _Named named) {
    final value = set.effective[d.key] ?? d.defaultValue;
    final l10n = _context.l10n;
    return switch ((d.key, named)) {
      (settingKeyInvoiceSalePlace, (:final places?, services: _)) => placeSettingText(l10n, '$value', places),
      (settingKeyRoomHireService, (places: _, :final services?)) => serviceSettingText(l10n, '$value', services),
      (settingKeyInvoiceSalePlace || settingKeyRoomHireService, _) => '',
      _ => settingValueText(_context, d, value),
    };
  }

  @override
  SearchResult? now(SearchResult found) {
    final own = _ref.watch(settingsSetProvider(_workspaceId)).value;
    final d = own?.definitions.values.where((d) => _idOf(d.key) == found.id).firstOrNull;
    if (own == null || d == null) return null;
    final _Named named = (
      places: d.key == settingKeyInvoiceSalePlace ? _ref.watch(settingPlacesProvider(_workspaceId)).value : null,
      services: d.key == settingKeyRoomHireService ? _ref.watch(settingServicesProvider(_workspaceId)).value : null,
    );
    if (d.allows(SettingScope.workspace)) return _mayChange(own, d) ? _result(own, d, named) : null;
    final operator = _ref.watch(isPlatformOwnerProvider).value ?? false;
    final platform = operator ? _ref.watch(settingsSetProvider(null)).value : null;
    return platform == null || platform.holdsDefaultsOnly ? null : _result(platform, d, named);
  }

  @override
  void open(SearchResult found) {
    final own = _ref.read(settingsSetProvider(_workspaceId)).value;
    final d = own?.definitions.values.where((d) => _idOf(d.key) == found.id).firstOrNull;
    final at = _place.later();
    if (d == null || at == null || !at.mounted) return;
    unawaited(_change(at, _place.appRef, d, d.allows(SettingScope.workspace) ? _workspaceId : null));
  }
}

/// The functions the Features page lists for this business.
class _FunctionSource implements SearchTaskSource {
  const _FunctionSource(this._context, this._ref, this._place);

  final BuildContext _context;
  final WidgetRef _ref;
  final SearchTaskPlace _place;

  @override
  String get id => 'functions';

  /// The id of the result that is the function [f].
  static String _idOf(WorkspaceFeature f) => 'function:${f.name}';

  /// The functions [workspace] may switch, each with whether it works now: one that waits for another is off.
  /// [schema] is the number of its installation, null while it is not known.
  static Map<WorkspaceFeature, bool> _states(Workspace? workspace, int? schema) {
    if (workspace == null) return const {};
    final raw = resolveEnabledFeatures(workspace.featureFlags);
    final hidden = notSelectableIn(workspace.countryCode, raw);
    final on = effectiveFeatures(raw, withoutNeeds: needsLeftOut(workspace.featureFlags, schema));
    return {
      for (final f in featureManifest.keys)
        if (!hidden.containsKey(f)) f: on.contains(f),
    };
  }

  @override
  Future<List<SearchResult>> search(String query) async {
    final l10n = _context.l10n;
    final states = _states(_ref.read(currentWorkspaceProvider).value, _ref.read(currentWorkspaceSchemaProvider));
    return [
      for (final f in _nameFirst(
        query,
        states.keys,
        name: (f) => featureName(l10n, f),
        more: (f) => [featureDescription(l10n, f), featureWords(l10n, f)],
      ))
        _result(f, on: states[f]!),
    ];
  }

  /// [f] as the search shows it: its name, then on or off.
  SearchResult _result(WorkspaceFeature f, {required bool on}) => SearchResult(
    id: _idOf(f),
    kind: SearchKind.function,
    source: id,
    title: featureName(_context.l10n, f),
    where: on ? _context.l10n.searchFunctionOn : _context.l10n.searchFunctionOff,
  );

  @override
  SearchResult? now(SearchResult found) {
    final states = _states(_ref.watch(currentWorkspaceProvider).value, _ref.watch(currentWorkspaceSchemaProvider));
    final f = _of(found);
    final on = states[f];
    return f == null || on == null ? null : _result(f, on: on);
  }

  /// The function [found] stands for.
  static WorkspaceFeature? _of(SearchResult found) =>
      WorkspaceFeature.values.where((f) => _idOf(f) == found.id).firstOrNull;

  @override
  void open(SearchResult found) {
    final f = _of(found);
    final at = _place.later();
    if (f == null || at == null || !at.mounted) return;
    unawaited(
      showTask<void>(
        at,
        size: TaskSize.standard,
        builder: (context) => SheetShell(
          title: featureName(context.l10n, f),
          // the row of the Features page: what the function does, what it needs, and its switch
          children: [FeatureSwitchList(features: [f])],
        ),
      ),
    );
  }
}

/// Changes the value of [d] of [workspaceId] (null: the platform's) over the page, after switching single values on
/// where they are off, and says what was saved.
Future<void> _change(BuildContext context, WidgetRef ref, SettingDefinition d, String? workspaceId) async {
  final l10n = context.l10n;
  // the function belongs to a business: the platform's values do not wait for it
  if (workspaceId != null && !await _singleValuesOn(context, ref, d)) return;
  if (!context.mounted) return;
  if (!await SettingEditSheet.openKey(context, ref, workspaceId: workspaceId, key: d.key)) return;
  final set = await ref.read(settingsSetProvider(workspaceId).future);
  if (!context.mounted) return;
  final name = settingLabel(l10n, d.key);
  // a server that does not answer now gives the defaults, which are not what was saved
  final value = set.holdsDefaultsOnly || d.key == settingKeyInvoiceSalePlace || d.key == settingKeyRoomHireService
      ? ''
      : settingValueText(context, d, set.effective[d.key] ?? d.defaultValue);
  AppSnack.success(context, l10n.searchSettingSaved(value.isEmpty ? name : l10n.labelWithValue(name, value)), replace: true);
}

/// Whether single values may be changed in this business now. Where the function is off the person is asked, and it is
/// switched on with its own questions.
Future<bool> _singleValuesOn(BuildContext context, WidgetRef ref, SettingDefinition d) async {
  const feature = WorkspaceFeature.configurableSettings;
  final workspace = ref.read(currentWorkspaceProvider).value;
  if (workspace == null) return false;
  final raw = resolveEnabledFeatures(workspace.featureFlags);
  if (effectiveFeatures(raw).contains(feature)) return true;
  final yes = await showSettingSwitchedOff(
    context,
    definition: d,
    mayConfigure: ref.read(myPermissionsProvider).contains(WorkspacePermission.manageConfiguration),
  );
  if (!yes || !context.mounted) return false;
  await switchWorkspaceFeature(
    context,
    ref,
    workspace: workspace,
    feature: feature,
    value: true,
  );
  // What the business has stored decides, not what was asked for: the switch says itself when it was refused.
  final now = await ref.read(currentWorkspaceProvider.future);
  return now != null && effectiveFeatures(resolveEnabledFeatures(now.featureFlags)).contains(feature);
}
