// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an assistant's setup write changes, in the words of the screens that
// make the same change: the opening days and hours, the closure days, a
// number series. The person confirms exactly the server's proposal: every
// field it changes, from its current value to the new one.

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/l10n/closure_reason_words.dart';
import '../../../core/l10n/number_journal_labels.dart';
import '../../../core/l10n/payment_instructions_labels.dart';
import '../../../l10n/app_localizations.dart';
import '../../../l10n/dictionary_labels.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/presentation/screens/roles_screen_labels.dart';
import '../domain/mcp_setup_change.dart';

class McpSetupChangeText {
  const McpSetupChangeText(this._l10n, this._format);

  final AppLocalizations _l10n;
  final AppFormat _format;

  /// What the change is about, or null for a target of another kind.
  String? subject(Map<String, Object?> target) => switch (McpSetupKind.fromWire(target['kind'])) {
    McpSetupKind.workspaceBasics => _l10n.setupStepTitle('basics'),
    McpSetupKind.memberRights => _l10n.setupStepTitle('member_rights'),
    McpSetupKind.invitation => _l10n.setupStepTitle('invite'),
    McpSetupKind.membershipPlan => _level(target['percent']),
    McpSetupKind.paymentInstructions => _l10n.paymentInstructionsTitle,
    McpSetupKind.openingHours => _l10n.availabilityWorkHoursTitle,
    McpSetupKind.closureDays => [
      if (target['days'] case final List<Object?> days)
        for (final day in days)
          if (DateTime.tryParse('$day') case final date?)
            // A calendar day, not an instant: no zone to convert.
            _format.dates(DateShape.date).format(date),
    ].join(', '),
    McpSetupKind.numberSequence => _journal('${target['journal']}'),
    McpSetupKind.unknown => null,
  };

  /// What it changes, one line per field, or null for another kind.
  String? change(Map<String, Object?> target) => switch (McpSetupKind.fromWire(target['kind'])) {
    McpSetupKind.workspaceBasics ||
    McpSetupKind.memberRights ||
    McpSetupKind.invitation ||
    McpSetupKind.membershipPlan ||
    McpSetupKind.paymentInstructions ||
    McpSetupKind.openingHours ||
    McpSetupKind.numberSequence => [
      if (target['changes'] case final List<Object?> changes)
        for (final c in changes.whereType<Map<Object?, Object?>>())
          _l10n.mcpConfirmFieldChange(
            _field('${c['field']}'),
            _value('${c['field']}', c['from']),
            _value('${c['field']}', c['to']),
          ),
    ].join('\n'),
    McpSetupKind.closureDays =>
      '${target['reason'] ?? ''}'.isEmpty
          ? ''
          : _l10n.mcpConfirmClosureReason(closureReasonText(_l10n, '${target['reason']}')),
    McpSetupKind.unknown => null,
  };

  String _field(String field) => switch (McpSetupField.fromWire(field)) {
    McpSetupField.invitee => _l10n.mcpConfirmInvitee,
    McpSetupField.subscriptionLevel => _l10n.billingLevels,
    McpSetupField.timezone => _l10n.workspaceTimezoneLabel,
    McpSetupField.defaultLocale => _l10n.languageTitle,
    McpSetupField.address => _l10n.workspaceAddressLabel,
    McpSetupField.openWeekdays => _l10n.availabilityOpenWeekdays,
    McpSetupField.workStartMinutes => _l10n.availabilityWorkStart,
    McpSetupField.halfBoundaryMinutes => _l10n.availabilityHalfBoundary,
    McpSetupField.workEndMinutes => _l10n.availabilityWorkEnd,
    McpSetupField.prefix => _l10n.numberSequencePrefix,
    McpSetupField.suffix => _l10n.numberSequenceSuffix,
    McpSetupField.datePart => _l10n.numberSequenceDatePart,
    McpSetupField.digits => _l10n.numberSequenceDigits,
    McpSetupField.reset => _l10n.numberSequenceReset,
    McpSetupField.nextValue => _l10n.numberSequenceNext,
    _ =>
      paymentInstructionsFieldLabel(_l10n, field) ??
          _permissionLabel(field) ??
          field,
  };

  /// A permission's own words, as the role matrix shows it (#3132).
  String? _permissionLabel(String wire) {
    for (final p in WorkspacePermission.values) {
      if (p.wireName == wire) return permissionLabel(_l10n, p);
    }
    return null;
  }

  String _value(String field, Object? value) {
    final named = McpSetupField.fromWire(field);
    return switch (named) {
      McpSetupField.openWeekdays => [
        if (value is List)
          for (final d in value.whereType<num>())
            // 1 January 2024 was a Monday: ISO weekday d is the d-th.
            _format.dates(DateShape.weekday).format(DateTime(2024, 1, d.toInt())),
      ].join(', '),
      McpSetupField.workStartMinutes || McpSetupField.halfBoundaryMinutes || McpSetupField.workEndMinutes
          when value is num =>
        _format.wallTime(DateTime(2024, 1, 1, 0, value.toInt())),
      McpSetupField.datePart => switch (_datePart(value)) {
        NumberDatePart.year => _l10n.numberSequenceDateYear,
        NumberDatePart.yearMonth => _l10n.numberSequenceDateYearMonth,
        NumberDatePart.none || null => _l10n.numberSequenceDateNone,
      },
      McpSetupField.reset => switch (_reset(value)) {
        NumberReset.yearly => _l10n.numberSequenceResetYearly,
        NumberReset.monthly => _l10n.numberSequenceResetMonthly,
        NumberReset.never || null => _l10n.numberSequenceResetNever,
      },
      McpSetupField.subscriptionLevel when value is num => _level(value),
      _ when McpSetupField.dashWhenEmpty.contains(named) && '${value ?? ''}'.isEmpty => '—',
      _ when value is bool => value ? _l10n.compareYes : _l10n.compareNo,
      _ when '${value ?? ''}'.isEmpty => _l10n.numberSequenceDateNone,
      _ => '$value',
    };
  }

  /// A number series' date part as the kernel names it; null for another value.
  NumberDatePart? _datePart(Object? value) {
    for (final p in NumberDatePart.values) {
      if (NumberSequence.datePartWire(p) == value) return p;
    }
    return null;
  }

  /// A number series' reset as the kernel names it; null for another value.
  NumberReset? _reset(Object? value) {
    for (final r in NumberReset.values) {
      if (NumberSequence.resetWire(r) == value) return r;
    }
    return null;
  }

  /// A subscription level in the words of the billing and setup screens.
  String _level(Object? percent) =>
      _l10n.setupPricingLevel(
        _format.ratePercent(percent is num ? percent.toInt() : 0),
      );

  String _journal(String journal) => numberJournalLabel(_l10n, NumberJournal.fromWire(journal));
}
