// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One value of the settings, on one line: its name, and what it is now. The whole row opens the task of this value.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/settings/settings.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/setting_place.dart';
import '../../domain/setting_service.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/setting_places_provider.dart';
import '../../providers/setting_services_provider.dart';
import '../setting_value_text.dart';
import '../settings_labels.dart';
import 'setting_about.dart';
import 'setting_edit_sheet.dart';
import 'setting_place_sheet.dart';
import 'setting_service_sheet.dart';

/// The right that changes [d] when it is not among [held]; null when it is, when nobody may change [d], when [held]
/// is not known, and when this version does not know the right: the server decides then.
WorkspacePermission? settingWithheldBy(SettingDefinition d, Set<WorkspacePermission>? held) {
  final right = WorkspacePermission.values.where((p) => p.wireName == d.editPermission).firstOrNull;
  return !d.editable || held == null || right == null || held.contains(right) ? null : right;
}

/// The row of [definition], whose value is in [set].
class SettingRow extends ConsumerWidget {
  const SettingRow({
    required this.definition,
    required this.set,
    required this.workspaceId,
    required this.canEdit,
    this.held,
    super.key,
  });

  final SettingDefinition definition;
  final SettingsSet set;

  /// The business the value belongs to; null for the installation's own.
  final String? workspaceId;

  /// Whether the page lets the reader change values at all.
  final bool canEdit;

  /// The rights the reader holds, where they are known.
  final Set<WorkspacePermission>? held;

  /// The value now, as a person reads it: a place and a service by their name.
  String _shown(BuildContext context, WidgetRef ref, Object? value) {
    final l10n = context.l10n;
    final id = workspaceId;
    if (id != null && definition.key == settingKeyInvoiceSalePlace) {
      final places = ref.watch(settingPlacesProvider(id)).value;
      if (places != null) return placeSettingText(l10n, '$value', places);
    }
    if (id != null && definition.key == settingKeyRoomHireService) {
      final services = ref.watch(settingServicesProvider(id)).value;
      if (services != null) return serviceSettingText(l10n, '$value', services);
    }
    final text = settingValueText(context, definition, value);
    return text.isEmpty ? l10n.settingNotSet : text;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final d = definition;
    final value = set.effective[d.key] ?? d.defaultValue;
    final shown = _shown(context, ref, value);
    final withheld = settingWithheldBy(d, held);
    final changeable = canEdit && d.editable && !set.holdsDefaultsOnly && withheld == null;
    final about = SettingAbout(
      definition: d,
      set: set,
      workspaceId: workspaceId,
      withheldBy: withheld,
      range: !changeable,
    );
    return ListTile(
      key: ValueKey('setting-${d.key}'),
      contentPadding: EdgeInsets.zero,
      // the name and the value share the line; where they do not fit, the value stands under the name
      title: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: AppSpacing.md,
        children: [
          Text(settingLabel(l10n, d.key)),
          Text(shown, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ],
      ),
      trailing: d.editable ? null : Icon(Icons.lock_outline, semanticLabel: l10n.settingGuardrail),
      onTap: () => changeable
          ? SettingEditSheet.openFor(context, ref, about: about, current: value)
          : showSettingToRead(context, about: about, value: shown),
    );
  }
}
