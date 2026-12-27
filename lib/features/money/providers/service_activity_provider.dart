// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The seams through which a category becomes an activity: what the business says of its sessions (its kinds of activity, its
// words and its booking rules), and the rooms and the people an activity can name. All of it is other features' knowledge,
// so the app hands it over (app/session_wiring.dart). Rooms and people are two reads, so that one that fails leaves the other.
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/settings.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/service_activity.dart';

/// A kind of activity on offer: its code, its name, and the name of the family it works like; null for a family itself.
typedef ActivityKind = ({String code, String name, String? family});

/// What a business that gives sessions says of the activities it can have.
class ServiceActivityBusiness {
  const ServiceActivityBusiness({
    required this.kinds,
    required this.kindName,
    required this.kindWord,
    required this.settings,
    required this.readSettingsAgain,
    required this.settingName,
    required this.settingValue,
    required this.settingProblem,
  });

  /// The kinds on offer, in the order of the list.
  final List<ActivityKind> Function(AppLocalizations l10n) kinds;

  /// The name of a kind; null for one this app does not know.
  final String? Function(AppLocalizations l10n, String code) kindName;

  /// The word a kind has for a key of the lexicon; null when it has none of its own.
  final String? Function(AppLocalizations l10n, String? kind, String key) kindWord;

  /// The business's own settings: the names, the bounds and the values of its booking rules.
  final AsyncValue<SettingsSet> settings;
  final void Function() readSettingsAgain;

  /// How a setting, a value of it and a problem with a value are said.
  final String Function(AppLocalizations l10n, String key) settingName;
  final String Function(BuildContext context, SettingDefinition definition, Object? value) settingValue;
  final String Function(AppLocalizations l10n, SettingProblem problem) settingProblem;
}

/// What the business says of its activities, by its id; null while it gives no sessions, and until the app wires them.
final serviceActivityBusinessProvider = Provider.autoDispose.family<ServiceActivityBusiness?, String>(
  (ref, workspaceId) => null,
);

/// The rooms of a business, by its id, retired ones included; none until the app wires the sessions.
final serviceActivityRoomsProvider = FutureProvider.autoDispose.family<List<ActivityOption>, String>(
  (ref, workspaceId) async => const [],
  name: 'serviceActivityRoomsProvider',
);

/// The practitioners of a business, by its id, retired ones included; none until the app wires the sessions.
final serviceActivityPeopleProvider = FutureProvider.autoDispose.family<List<ActivityOption>, String>(
  (ref, workspaceId) async => const [],
  name: 'serviceActivityPeopleProvider',
);
