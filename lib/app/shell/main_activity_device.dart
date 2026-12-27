// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4620 -- the main activity a person puts first on this device. While the business lets the order be chosen
// (mainActivitiesOrder), the person may put one of their own main activities first; the choice stays on the device
// and wins over the business's (main_activity_lead.dart). "As the business set it" removes it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/help/help_anchors.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/l10n/lexicon.dart';
import '../../core/storage/prefs_stores.dart';
import '../../core/trace/trace_logger.dart';
import '../../core/ui/help_row.dart';
import '../../core/ui/open_modal.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../../l10n/app_localizations.dart';
import 'main_activities.dart';

/// Where this device keeps its first activity: the activity's name, or null for the business's order.
abstract class MainActivityFirstStore {
  Future<String?> read();

  Future<void> write(String? activity);
}

class _PrefsMainActivityFirstStore extends PrefsStringStore
    implements MainActivityFirstStore {
  const _PrefsMainActivityFirstStore() : super('main_activity_first');
}

/// The device's store; tests and the Demo keep it in memory.
final mainActivityFirstStoreProvider = Provider<MainActivityFirstStore>(
  (ref) => const _PrefsMainActivityFirstStore(),
);

/// The activity this device puts first, or null for the business's order.
final deviceFirstActivityProvider =
    AsyncNotifierProvider<DeviceFirstActivity, MainActivity?>(
      DeviceFirstActivity.new,
      name: 'deviceFirstActivityProvider',
    );

/// Reads and changes this device's first activity.
class DeviceFirstActivity extends AsyncNotifier<MainActivity?> {
  @override
  Future<MainActivity?> build() async {
    try {
      final code = await ref.watch(mainActivityFirstStoreProvider).read();
      return MainActivity.values.where((a) => a.name == code).firstOrNull;
    } on Object catch (e, st) {
      // Unreadable: the business's order stands.
      TraceLogger.instance.warn(
        'shell',
        'first activity of this device unreadable',
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }

  /// Puts [activity] first on this device; null returns to the business's order.
  Future<void> set(MainActivity? activity) async {
    state = AsyncData(activity);
    try {
      await ref.read(mainActivityFirstStoreProvider).write(activity?.name);
    } on Object catch (e, st) {
      // The menu still changed; only the memory of it is lost.
      TraceLogger.instance.warn(
        'shell',
        'first activity of this device not kept',
        error: e,
        stackTrace: st,
      );
    }
  }
}

/// The name an activity has in the menu.
String _activityLabel(
  BuildContext context,
  AppLocalizations l10n,
  MainActivity a,
) => switch (a) {
  MainActivity.overview => l10n.overviewTitle,
  MainActivity.reserve => lexiconText(
    context,
    key: 'shellReserveButton',
    fallback: l10n.shellReserveButton,
  ),
  MainActivity.calendar => lexiconText(
    context,
    key: 'tabCalendar',
    fallback: l10n.tabCalendar,
  ),
  MainActivity.classes => lexiconText(
    context,
    key: 'sessionBookingTitle',
    fallback: l10n.sessionBookingTitle,
  ),
  MainActivity.till => l10n.tillTitle,
};

/// The Settings row that chooses this device's first activity: shown while the business lets the order be chosen
/// and the person has more than one activity to put first.
Widget? mainActivityFirstTile(BuildContext context, WidgetRef ref) {
  final features = ref.watch(enabledFeaturesSyncProvider);
  if (!features.contains(WorkspaceFeature.mainActivitiesOrder)) return null;
  final choices = [
    for (final a in mainActivitiesFor(
      features,
      ref.watch(myPermissionsProvider),
    ))
      if (a != MainActivity.overview) a,
  ];
  if (choices.length < 2) return null;
  final l10n = context.l10n;
  final current = ref.watch(deviceFirstActivityProvider).value;
  return HelpRow(
    key: const ValueKey('settings-first-activity'),
    leading: const Icon(Icons.low_priority_outlined),
    title: l10n.mainActivityFirstTitle,
    topic: l10n.helpTopicSettings,
    anchor: HelpAnchor.profileNavigation,
    subtitle: Text(
      current == null
          ? l10n.mainActivityFirstBusiness
          : _activityLabel(context, l10n, current),
    ),
    onTap: () => showAppDialog<void>(
      context: context,
      builder: (_) => _FirstActivityDialog(choices),
    ),
  );
}

class _FirstActivityDialog extends ConsumerWidget {
  const _FirstActivityDialog(this.choices);

  final List<MainActivity> choices;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return SimpleDialog(
      title: Text(l10n.mainActivityFirstTitle),
      children: [
        RadioGroup<MainActivity?>(
          groupValue: ref.watch(deviceFirstActivityProvider).value,
          onChanged: (a) {
            unawaited(ref.read(deviceFirstActivityProvider.notifier).set(a));
            // This is a dialog of its own: the choice closes it.
            Navigator.of(context).pop();
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RadioListTile<MainActivity?>(
                key: const ValueKey('first-activity-business'),
                value: null,
                title: Text(l10n.mainActivityFirstBusiness),
              ),
              for (final a in choices)
                RadioListTile<MainActivity?>(
                  key: ValueKey('first-activity-${a.name}'),
                  value: a,
                  title: Text(_activityLabel(context, l10n, a)),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
