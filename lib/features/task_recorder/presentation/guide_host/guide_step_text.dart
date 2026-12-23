// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1867 — what a guide step asks, in the reader's words.
//
// The author's own text wins. Otherwise the step is said from what the
// recorder knows about it: the app message the control showed ("Tap
// “Save”"), or the kind of thing to do ("Fill in the highlighted
// field"), or the screen seam's own action. Never raw text that is not
// an app message, never a recorded value.

import 'package:deskilo_task_recording/task_guide.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/action_registry.dart';
import '../../domain/booking_field.dart';
import '../../domain/recording_reference.dart';
import '../../domain/safe_payload.dart' show RecordedMeTab;
import '../recorder_labels.dart';
import '../ui_label_words.dart';

export '../../guide/guide_destination.dart' show guideStepRoute;

/// The words for [step].
String guideStepText(AppLocalizations l10n, GuideStep step) {
  final own = step.text?.trim();
  if (own != null && own.isNotEmpty) return own;
  switch (step.kind) {
    case GuideStepKind.instruction:
      return l10n.guideHostInstruction;
    case GuideStepKind.manual:
      final category = step.manualCategory;
      if (category != null) {
        final name = protectedLabel(l10n, category);
        return l10n.guideHostManualProtected(name);
      }
      final page = step.destination;
      if (page != null) {
        final form = guideDestinationLabel(l10n, page);
        return l10n.guideHostManualAt(form);
      }
      return l10n.guideHostDestinationMissing;
    case GuideStepKind.perform:
      return _performText(l10n, step);
  }
}

String _performText(AppLocalizations l10n, GuideStep step) {
  final label = step.label == null
      ? null
      : uiLabel(l10n, step.label!);
  switch (step.action) {
    case RecorderActions.uiTap:
      return label != null
          ? (l10n.guideHostTapLabel(label))
          : (l10n.guideHostTapControl);
    case RecorderActions.uiCommitField:
      return label != null
          ? (l10n.guideHostFillLabel(label))
          : (l10n.guideHostFillField);
    case RecorderActions.uiOpenScreen:
      final page = step.destination ?? guidePageOf(step.target);
      if (page != null && isPagePattern(page)) {
        return guideOpenRecordText(l10n, page);
      }
      final name =
          label ?? (page == null ? null : guideDestinationLabel(l10n, page));
      return name != null
          ? (l10n.guideHostOpenLabel(name))
          : (l10n.guideHostDestinationMissing);
    case RecorderActions.changeBookingField:
      final target = step.target;
      if (target != null) {
        final name = targetLabel(l10n, target, action: step.action);
        return l10n.guideHostTapLabel(name);
      }
      return l10n.guideHostFillField;
    case RecorderActions.uiCommand:
      return l10n.guideHostCommand;
  }
  final action =
      _seamAction(l10n, step.action) ??
      actionLabel(l10n, step.action) ??
      step.action ??
      '';
  return l10n.guideHostDoAction(action);
}

/// The imperative words of the booking seam's actions.
String? _seamAction(AppLocalizations l10n, String? action) => switch (action) {
  RecorderActions.openReserve => l10n.guideActionOpenReserve,
  RecorderActions.selectDate => l10n.guideActionSelectDate,
  RecorderActions.selectPeriod =>
    l10n.guideActionSelectPeriod,
  RecorderActions.selectResource =>
    l10n.guideActionSelectResource,
  RecorderActions.confirmBooking =>
    l10n.guideActionConfirmBooking,
  _ => null,
};

/// The control a step points at: its recorded target when that names a
/// control, else the existing key of a screen seam's own control, else the
/// button its recorded command was started with. Null when the step happens anywhere (the host then only says it).
String? guideStepAnchor(GuideStep step) {
  final target = step.target;
  if (target != null &&
      (step.action == RecorderActions.uiTap ||
          step.action == RecorderActions.uiCommitField)) {
    return target;
  }
  return switch (step.action) {
    RecorderActions.selectDate => 'reserve-date-button',
    RecorderActions.selectPeriod => 'reserve-window-controls',
    RecorderActions.switchView => 'reserve-seat-view-switch',
    RecorderActions.confirmBooking => 'booking-confirm',
    RecorderActions.changeBookingField =>
      BookingField.fromWire(target)?.anchor,
    _ => step.anchor,
  };
}

/// Reader-facing page names, including the personal tab within Me.
/// A page of one record is named after the kind of record it shows.
String guideDestinationLabel(AppLocalizations l10n, String route) {
  if (isPagePattern(route)) {
    final kind = l10n.guideRecordKind(recordKindOf(route)?.name ?? '');
    return route.endsWith('/edit') ? '$kind · ${l10n.taskWizardEdit}' : kind;
  }
  final uri = Uri.parse(route);
  if (uri.path == '/me') {
    final tab = switch (RecordedMeTab.of(uri.queryParameters['tab'])) {
      RecordedMeTab.discover => l10n.meTabDiscover,
      RecordedMeTab.messages => l10n.messagesTitle,
      RecordedMeTab.me => l10n.meGroupProfile,
      RecordedMeTab.home || RecordedMeTab.unknown => l10n.meTabHome,
    };
    return '${l10n.meTabMe} · $tab';
  }
  final key = const {
    '/reserve': 'shellReserveButton',
    '/calendar': 'tabCalendar',
    '/members': 'membersTitle',
    '/directory': 'directoryTitle',
    '/discover': 'meTabDiscover',
    '/messages': 'messagesTitle',
    '/money': 'tabMoney',
    '/features': 'featuresTitle',
    '/roles': 'rolesTitle',
    '/validation': 'validationTitle',
    '/settings': 'settingsTitle',
    '/workspace-settings': 'workspaceSettingsTitle',
  }[uri.path];
  final label = key == null ? null : uiLabel(l10n, key);
  if (label != null) return label;
  return uri.path
      .split('/')
      .where((part) => part.isNotEmpty)
      .map((part) {
        final words = part.replaceAll('-', ' ');
        return '${words[0].toUpperCase()}${words.substring(1)}';
      })
      .join(' › ');
}

/// Asks the reader to open the record that a step on [page] means: a guide
/// knows its kind and never which one.
String guideOpenRecordText(AppLocalizations l10n, String page) =>
    l10n.guideHostOpenRecord(recordKindOf(page)?.name ?? '');

/// The words of the button that leaves [step] undone: skipping what is
/// optional, or going on without what is not.
String guideSkipLabel(AppLocalizations l10n, GuideStep step) =>
    step.optional ? l10n.guideHostSkip : l10n.guideHostGoOnWithout;
