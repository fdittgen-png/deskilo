// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1865 — the words for a recording's identifiers, in five languages.
// A step is stored as identifiers and categories; this is the only
// place they become sentences, so a recording made in French reads in
// German on another device, and nothing the person typed is ever shown
// as if the recorder had observed it.

import 'package:deskilo_task_recording/step_values.dart';
import 'package:deskilo_task_recording/task_recording.dart';

import '../../../core/calendar/calendar_item.dart';
import '../../../core/calendar/calendar_kind_labels.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/presentation/feature_names.dart';
import '../../workspace/presentation/screens/roles_screen_labels.dart'
    show permissionLabel;
import '../domain/action_registry.dart';
import '../domain/recorder_value.dart';
import 'recorder_target_vocabulary.dart';
import 'ui_label_words.dart';

/// The sentence for a registered action; null for one this build does
/// not describe.
String? actionLabel(AppLocalizations l10n, String? action) => switch (action) {
  RecorderActions.openReserve =>
    l10n.taskRecorderActionOpenReserve,
  RecorderActions.selectDate =>
    l10n.taskRecorderActionSelectDate,
  RecorderActions.selectPeriod =>
    l10n.taskRecorderActionSelectPeriod,
  RecorderActions.switchView =>
    l10n.taskRecorderActionSwitchView,
  RecorderActions.selectResource =>
    l10n.taskRecorderActionSelectResource,
  RecorderActions.changeBookingField =>
    l10n.taskRecorderActionChangeField,
  RecorderActions.confirmBooking =>
    l10n.taskRecorderActionConfirmBooking,
  RecorderActions.cancelReview =>
    l10n.taskRecorderActionCancelReview,
  RecorderActions.viewDetails =>
    l10n.taskRecorderActionViewDetails,
  RecorderActions.back => l10n.taskRecorderActionBack,
  RecorderActions.switchFeature =>
    l10n.taskRecorderActionSwitchFeature,
  RecorderActions.declineOptIn =>
    l10n.taskRecorderActionDeclineOptIn,
  RecorderActions.selectLevel =>
    l10n.taskRecorderActionSelectLevel,
  RecorderActions.checkIn => l10n.taskRecorderActionCheckIn,
  RecorderActions.checkOut => l10n.taskRecorderActionCheckOut,
  RecorderActions.cancelReservation =>
    l10n.taskRecorderActionCancelReservation,
  RecorderActions.closeMyReservation =>
    l10n.taskRecorderActionCloseMyReservation,
  RecorderActions.calendarSwitchView =>
    l10n.taskRecorderActionCalendarView,
  RecorderActions.calendarMove =>
    l10n.taskRecorderActionCalendarMove,
  RecorderActions.calendarSelectDay =>
    l10n.taskRecorderActionCalendarSelectDay,
  RecorderActions.calendarFilterKind =>
    l10n.taskRecorderActionCalendarFilterKind,
  RecorderActions.calendarChooseWhose =>
    l10n.taskRecorderActionCalendarWhose,
  RecorderActions.calendarOpenItem =>
    l10n.taskRecorderActionCalendarOpenItem,
  RecorderActions.calendarCancelReservation =>
    l10n.taskRecorderActionCalendarCancel,
  RecorderActions.decideEvent =>
    l10n.taskRecorderActionDecideEvent,
  RecorderActions.uiOpenScreen =>
    l10n.taskRecorderActionUiOpenScreen,
  RecorderActions.uiTap => l10n.taskRecorderActionUiTap,
  RecorderActions.uiCommitField =>
    l10n.taskRecorderActionUiCommitField,
  RecorderActions.uiCommand =>
    l10n.taskRecorderActionUiCommand,
  RecorderActions.uiOpenWindow =>
    l10n.taskRecorderActionUiOpenWindow,
  RecorderActions.uiCloseWindow =>
    l10n.taskRecorderActionUiCloseWindow,
  RecorderActions.togglePermission =>
    l10n.taskRecorderActionTogglePermission,
  RecorderActions.saveRole =>
    l10n.taskRecorderActionSaveRole,
  RecorderActions.giveRole =>
    l10n.taskRecorderActionGiveRole,
  RecorderActions.cancelRoleEdit =>
    l10n.taskRecorderActionCancelRoleEdit,
  RecorderActions.saveValidationRule =>
    l10n.taskRecorderActionSaveValidationRule,
  RecorderActions.cancelValidationRule =>
    l10n.taskRecorderActionCancelValidationRule,
  _ => null,
};

/// The sentence for a registered outcome.
String? outcomeLabel(AppLocalizations l10n, String? outcome) =>
    switch (outcome) {
      RecorderOutcomes.bookingConfirmed =>
        l10n.taskRecorderOutcomeConfirmed,
      RecorderOutcomes.bookingRequested =>
        l10n.taskRecorderOutcomeRequested,
      RecorderOutcomes.seriesBooked =>
        l10n.taskRecorderOutcomeSeries,
      RecorderOutcomes.bookingRefused =>
        l10n.taskRecorderOutcomeRefused,
      RecorderOutcomes.bookingUnknown =>
        l10n.taskRecorderOutcomeUnknown,
      RecorderOutcomes.settingSaved =>
        l10n.taskRecorderOutcomeSettingSaved,
      RecorderOutcomes.settingNotSaved =>
        l10n.taskRecorderOutcomeSettingNotSaved,
      RecorderOutcomes.settingUnknown =>
        l10n.taskRecorderOutcomeUnknown,
      RecorderOutcomes.checkedIn =>
        l10n.taskRecorderOutcomeCheckedIn,
      RecorderOutcomes.checkedOut =>
        l10n.taskRecorderOutcomeCheckedOut,
      RecorderOutcomes.cancelled =>
        l10n.taskRecorderOutcomeCancelled,
      RecorderOutcomes.reservationRefused =>
        l10n.taskRecorderOutcomeRefused,
      RecorderOutcomes.reservationUnknown =>
        l10n.taskRecorderOutcomeUnknown,
      RecorderOutcomes.settingPending =>
        l10n.taskRecorderOutcomeSettingPending,
      RecorderOutcomes.eventDecided =>
        l10n.taskRecorderOutcomeEventDecided,
      RecorderOutcomes.eventNotConfirmed =>
        l10n.taskRecorderOutcomeEventNotConfirmed,
      RecorderOutcomes.commandDone =>
        l10n.taskRecorderOutcomeCommandDone,
      RecorderOutcomes.commandPending =>
        l10n.taskRecorderOutcomeCommandPending,
      RecorderOutcomes.commandRefused =>
        l10n.taskRecorderOutcomeRefused,
      RecorderOutcomes.commandUnknown =>
        l10n.taskRecorderOutcomeUnknown,
      _ => null,
    };

/// The words for one category value; the raw value is never shown.
String _valueLabel(AppLocalizations l10n, String value) => switch (RecorderValue.fromWire(value)) {
  RecorderValue.today => l10n.taskRecorderValueToday,
  RecorderValue.tomorrow => l10n.taskRecorderValueTomorrow,
  RecorderValue.laterThisWeek => l10n.taskRecorderValueLaterThisWeek,
  RecorderValue.later => l10n.taskRecorderValueLater,
  RecorderValue.past => l10n.taskRecorderValuePast,
  RecorderValue.fullDay => l10n.taskRecorderValueFullDay,
  RecorderValue.morning => l10n.taskRecorderValueMorning,
  RecorderValue.afternoon => l10n.taskRecorderValueAfternoon,
  RecorderValue.hours => l10n.taskRecorderValueHours,
  RecorderValue.custom => l10n.taskRecorderValueCustom,
  RecorderValue.plan => l10n.taskRecorderValuePlan,
  RecorderValue.list => l10n.taskRecorderValueList,
  RecorderValue.day => l10n.taskRecorderValueDay,
  RecorderValue.on => l10n.taskRecorderValueOn,
  RecorderValue.off => l10n.taskRecorderValueOff,
  RecorderValue.week => l10n.taskRecorderValueWeek,
  RecorderValue.month => l10n.taskRecorderValueMonth,
  RecorderValue.desk => l10n.taskRecorderValueDesk,
  RecorderValue.room => l10n.taskRecorderValueRoom,
  RecorderValue.other => l10n.taskRecorderValueOther,
  RecorderValue.self => l10n.taskRecorderValueSelf,
  RecorderValue.otherMember => l10n.taskRecorderValueOtherMember,
  RecorderValue.once => l10n.taskRecorderValueOnce,
  RecorderValue.series => l10n.taskRecorderValueSeries,
  RecorderValue.allBooked => l10n.taskRecorderValueAllBooked,
  RecorderValue.partiallyBooked => l10n.taskRecorderValuePartiallyBooked,
  RecorderValue.conflict => l10n.taskRecorderValueConflict,
  RecorderValue.policy => l10n.taskRecorderValuePolicy,
  RecorderValue.quota => l10n.taskRecorderValueQuota,
  RecorderValue.permission => l10n.taskRecorderValuePermission,
  RecorderValue.closed => l10n.taskRecorderValueClosed,
  RecorderValue.offline => l10n.taskRecorderValueOffline,
  RecorderValue.agenda => l10n.taskRecorderValueAgenda,
  RecorderValue.timeline => l10n.taskRecorderValueTimeline,
  RecorderValue.range => l10n.taskRecorderValueRange,
  RecorderValue.previous => l10n.taskRecorderValuePrevious,
  RecorderValue.next => l10n.taskRecorderValueNext,
  RecorderValue.mine => l10n.taskRecorderValueMine,
  RecorderValue.someoneElse => l10n.taskRecorderValueSomeoneElse,
  RecorderValue.everyone => l10n.taskRecorderValueEveryone,
  RecorderValue.conversation => l10n.taskRecorderValueConversation,
  RecorderValue.alert => l10n.taskRecorderValueAlert,
  RecorderValue.decision => l10n.taskRecorderValueDecision,
  RecorderValue.payment => l10n.taskRecorderValuePayment,
  RecorderValue.invoice => l10n.taskRecorderValueInvoice,
  RecorderValue.project => l10n.projectsKindProject,
  RecorderValue.accept => l10n.taskRecorderValueAccept,
  RecorderValue.decline => l10n.taskRecorderValueDecline,
  RecorderValue.owner => l10n.taskRecorderValueRoleOwner,
  RecorderValue.coOwner => l10n.taskRecorderValueRoleCoOwner,
  RecorderValue.admin => l10n.taskRecorderValueRoleAdmin,
  RecorderValue.member => l10n.taskRecorderValueRoleMember,
  RecorderValue.created => l10n.taskRecorderValueCreated,
  RecorderValue.edited => l10n.taskRecorderValueEdited,
  RecorderValue.renamed => l10n.taskRecorderValueRenamed,
  RecorderValue.withheld => l10n.taskRecorderValueWithheld,
};

/// The words for a booking field a step changed.
String _fieldLabel(AppLocalizations l10n, String field) => switch (RecorderField.fromWire(field)) {
  RecorderField.forWhom => l10n.taskRecorderFieldForWhom,
  RecorderField.repeat => l10n.taskRecorderFieldRepeat,
  RecorderField.checkIn => l10n.taskRecorderFieldCheckIn,
  RecorderField.time => l10n.taskRecorderFieldTime,
  RecorderField.accessories => l10n.taskRecorderFieldAccessories,
  RecorderField.unknown => l10n.taskRecorderValueWithheld,
};

/// The words for a kind of protected screen.
String protectedLabel(AppLocalizations l10n, ProtectedSurface category) =>
    switch (category) {
      ProtectedSurface.authentication =>
        l10n.taskRecorderProtectedAuthentication,
      ProtectedSurface.payment =>
        l10n.taskRecorderProtectedPayment,
      ProtectedSurface.provider =>
        l10n.taskRecorderProtectedProvider,
      ProtectedSurface.secrets =>
        l10n.taskRecorderProtectedSecrets,
      ProtectedSurface.messenger =>
        l10n.taskRecorderProtectedMessenger,
      ProtectedSurface.identity =>
        l10n.taskRecorderProtectedIdentity,
      ProtectedSurface.operator =>
        l10n.taskRecorderProtectedOperator,
    };

/// How complete a recording is, in words.
String completenessLabel(AppLocalizations l10n, Completeness c) => switch (c) {
  Completeness.complete => l10n.taskRecorderCompletenessComplete,
  Completeness.partial => l10n.taskRecorderCompletenessPartial,
  Completeness.interrupted =>
    l10n.taskRecorderCompletenessInterrupted,
};

/// Why a recording ended, in words.
String endReasonLabel(AppLocalizations l10n, RecordingEndReason? r) =>
    switch (r) {
      RecordingEndReason.stopped =>
        l10n.taskRecorderEndStopped,
      RecordingEndReason.scopeChanged =>
        l10n.taskRecorderEndScopeChanged,
      RecordingEndReason.limitReached =>
        l10n.taskRecorderEndLimitReached,
      RecordingEndReason.storageFailed =>
        l10n.taskRecorderEndStorageFailed,
      RecordingEndReason.referenceMissing =>
        l10n.taskRecorderEndReferenceMissing,
      RecordingEndReason.interrupted || null =>
        l10n.taskRecorderEndInterrupted,
    };

/// One step as the person reads it: a title and an optional detail.
({String title, String? detail}) stepText(
  AppLocalizations l10n,
  RecordedStep step, {
  required RecorderTargetVocabulary vocabulary,
}) {
  // #2142 — a generic step reads in the app's own words when it has
  // them (its label, shown in the reader's language), else by its name.
  final label = step.payload.values['label'];
  final words = label == null ? null : uiLabel(l10n, label);
  final details = [
    if (words != null)
      words
    else if (step.target != null)
      _uiTargetText(l10n, step.action, step.target!) ??
          targetLabel(
            l10n,
            step.target!,
            action: step.action,
            vocabulary: vocabulary,
          ),
    for (final e in step.payload.toJson().entries)
      if (e.key != _labelField) _valueLabel(l10n, e.value),
  ];
  final detail = details.isEmpty ? null : details.join(' · ');
  return switch (step.kind) {
    StepKind.action => (
      title:
          actionLabel(l10n, step.action) ??
          (l10n.taskRecorderStepUnrecorded),
      detail: detail,
    ),
    StepKind.observation => (
      title:
          outcomeLabel(l10n, step.outcome) ??
          (l10n.taskRecorderOutcomeUnknown),
      detail: detail,
    ),
    StepKind.annotation => (
      title: l10n.taskRecorderStepNote,
      detail: step.note,
    ),
    StepKind.excluded => (
      title:
          l10n.taskRecorderStepExcluded,
      detail: step.protectedCategory == null
          ? null
          : protectedLabel(l10n, step.protectedCategory!),
    ),
    StepKind.unrecorded => (
      title:
          l10n.taskRecorderStepUnrecorded,
      detail: null,
    ),
  };
}

/// #1872 — the steps as readable Markdown, for a package's transcript.
/// Words come from the labels above; nothing the recording does not
/// hold is added, and a note stays marked as the person's own.
String recordingTranscript(
  AppLocalizations l10n,
  TaskRecording recording, {
  required RecorderTargetVocabulary vocabulary,
}) {
  final out = StringBuffer(
    '# ${recording.title ?? (l10n.taskRecorderUntitled)}\n\n',
  );
  var segment = 0;
  for (final step in recording.steps) {
    if (step.segment != segment) {
      segment = step.segment;
      out.writeln('— ${l10n.taskRecorderSegmentGap} —');
    }
    final text = stepText(l10n, step, vocabulary: vocabulary);
    out.write('${step.seq}. ${text.title}');
    if (text.detail != null) out.write(' — ${text.detail}');
    out.writeln();
    // What was entered or chosen, when the recording captured it.
    for (final e in step.values.entries.entries) {
      final shown = valueText(
        e.value,
        redacted: (n) =>
            l10n.taskExportValueRedacted(n),
        on: l10n.taskExportValueOn,
        off: l10n.taskExportValueOff,
      );
      out.writeln('   ${l10n.labelWithValue(e.key, shown)}');
    }
  }
  out
    ..writeln()
    ..writeln(
    '${completenessLabel(l10n, recording.completeness)} · '
    '${endReasonLabel(l10n, recording.endReason)}',
  );
  return out.toString();
}

const _noVocabulary =
    'a validation-rule target needs the composed RecorderTargetVocabulary';

/// The words for a step's target: a booking field, or a workspace
/// feature by its own name (#1884).
/// A step's target in words. The vocabulary depends on the action (a
/// calendar kind and an event type can share a wire name), so the action
/// picks it; a target outside it reads "not recorded".
String targetLabel(
  AppLocalizations l10n,
  String target, {
  String? action,
  RecorderTargetVocabulary? vocabulary,
}) {
  T? find<T>(List<T> values, bool Function(T) test) =>
      values.where(test).firstOrNull;
  switch (action) {
    case RecorderActions.switchFeature:
      final feature = workspaceFeatureOfKey(target);
      if (feature != null) return featureName(l10n, feature);
    case RecorderActions.calendarFilterKind:
      if (target == calendarAllKinds) {
        return l10n.taskRecorderTargetAllKinds;
      }
      final kind = find(CalendarKind.values, (k) => k.wire == target);
      if (kind != null) return calendarKindLabel(l10n, kind);
    case RecorderActions.togglePermission:
      final permission = find(
        WorkspacePermission.values,
        (p) => p.wireName == target,
      );
      if (permission != null) return permissionLabel(l10n, permission);
    case RecorderActions.saveValidationRule:
      if (target == validationDefaultRule) {
        return l10n.taskRecorderTargetDefaultRule;
      }
      // The events feature owns the wording of an event type; the app composes
      // it in (#4158). A scope that did not is a bug, not an unknown target.
      final rule = (vocabulary ?? (throw StateError(_noVocabulary))).labelOf(
        l10n,
        action!,
        target,
      );
      if (rule != null) return rule;
  }
  final kind = CalendarKind.values.where((k) => k.wire == target);
  if (kind.isNotEmpty) return calendarKindLabel(l10n, kind.first);
  return _fieldLabel(l10n, target);
}

/// #2142 — a generic step's name, as a reader sees it; null when the
/// step is not a generic one.
String? _uiTargetText(AppLocalizations l10n, String? action, String target) =>
    switch (action) {
      RecorderActions.uiTap || RecorderActions.uiCommitField
          when target == uiUnkeyed =>
        l10n.taskRecorderTargetUnkeyed,
      RecorderActions.uiCommand => target.replaceFirst(
        RegExp(r'\s+failed$'),
        '',
      ),
      RecorderActions.uiTap ||
      RecorderActions.uiCommitField ||
      RecorderActions.uiOpenScreen => target,
      _ => null,
    };

/// The payload field that names a control by its label, worded apart from the values.
const _labelField = 'label';
