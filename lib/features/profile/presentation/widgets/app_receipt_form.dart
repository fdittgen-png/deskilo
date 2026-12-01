// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3732 (K5) -- the form of one availability receipt: a compatibility number,
// a channel picked from the ones this app knows, the day the app became
// available there (not after the platform's today) and the evidence. A
// correction is the same form with the number and the channel of the receipt
// it corrects, which the server requires to match. What the server refuses
// with a field (DKY03) is said under that field.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/instance/app_availability.dart';
import '../../../../core/instance/app_channel.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';

/// The name of the channel the server calls [wire]; a word this app does not
/// know is shown as it came.
String appChannelName(AppLocalizations l10n, String wire) =>
    switch (AppChannel.fromWire(wire)) {
      AppChannel.web => l10n.appChannelWeb,
      AppChannel.androidPlay => l10n.appChannelAndroidPlay,
      AppChannel.androidFdroid => l10n.appChannelAndroidFdroid,
      AppChannel.ios => l10n.appChannelIos,
      AppChannel.macos => l10n.appChannelMacos,
      AppChannel.windows => l10n.appChannelWindows,
      null => l10n.appAvailabilityUnknownChannel(wire),
    };

/// The names of the channels [wires], in their order.
String appChannelNames(AppLocalizations l10n, List<String> wires) =>
    [for (final w in wires) appChannelName(l10n, w)].join(', ');

/// The sentence for a [field] the receipt cannot be recorded with.
String _fieldProblem(AppLocalizations l10n, AppReceiptField field) =>
    switch (field) {
      AppReceiptField.number => l10n.appAvailabilityNumberInvalid,
      AppReceiptField.channel => l10n.appAvailabilityChannelNeeded,
      AppReceiptField.since => l10n.appAvailabilitySinceInvalid,
      AppReceiptField.evidence => l10n.appAvailabilityEvidenceInvalid,
      AppReceiptField.corrects => l10n.appAvailabilityCorrectsInvalid,
    };

/// Opens the form of a new receipt, or of one that corrects [correcting];
/// true when it was recorded. [today] is the platform's day: the latest day
/// a receipt may name.
Future<bool> showAppReceiptForm(
  BuildContext context, {
  required AppAvailabilityCommands commands,
  required DateTime today,
  required VoidCallback onSaved,
  AppAvailabilityReceipt? correcting,
}) {
  final l10n = context.l10n;
  final fields = FormControllers({
    'number': correcting == null ? '' : '${correcting.number}',
    'evidence': '',
  });
  var channel = correcting?.channel;
  DateTime? since;
  var refused = <String, String>{};
  AppReceiptDraft draft() => AppReceiptDraft(
    number: int.tryParse(fields.text('number').trim()),
    channel: channel,
    since: since,
    evidence: fields.text('evidence'),
    correctsId: correcting?.id,
  );
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: correcting == null
          ? l10n.appAvailabilityAdd
          : l10n.appAvailabilityCorrectTitle,
      submitLabel: l10n.appAvailabilityRecord,
      submitKey: const ValueKey('app-receipt-save'),
      onDispose: fields.dispose,
      validate: () => {
        for (final field in appReceiptProblems(draft(), today: today))
          field.name: _fieldProblem(l10n, field),
      },
      refusedFields: () => refused,
      onSubmit: () {
        refused = {};
        return guardSave(
          domain: 'instance',
          message: 'availability receipt record failed',
          action: () async {
            await commands.record(draft());
            onSaved();
          },
          problem: (error) {
            final field = refusedReceiptField(error);
            if (field != null && field != AppReceiptField.corrects) {
              refused = {field.name: _fieldProblem(l10n, field)};
            }
            return field == null
                ? knownRefusalText(l10n, error) ??
                      l10n.appAvailabilityCouldNotSave
                : _fieldProblem(l10n, field);
          },
        );
      },
      builder: (context, refresh) => [
        AppTextField(
          key: const ValueKey('app-receipt-number'),
          controller: fields[AppReceiptField.number.name],
          fieldKey: AppReceiptField.number.name,
          label: l10n.appAvailabilityFieldNumber,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          textInputAction: TextInputAction.next,
          enabled: correcting == null,
        ),
        const FormGap(),
        Builder(
          builder: (context) => AppDropdownField<AppChannel>(
            key: const ValueKey('app-receipt-channel'),
            label: l10n.appAvailabilityFieldChannel,
            value: channel,
            error: FormErrorsScope.maybeOf(context)
                ?.errors[AppReceiptField.channel.name],
            items: [
              for (final c in AppChannel.values)
                (c, appChannelName(l10n, c.wire)),
            ],
            onChanged: correcting != null
                ? null
                : (picked) {
                    channel = picked;
                    FormErrorsScope.maybeOf(context)
                        ?.onEdit(AppReceiptField.channel.name);
                    refresh();
                  },
          ),
        ),
        const FormGap(),
        AppDateField(
          key: const ValueKey('app-receipt-since'),
          fieldKey: AppReceiptField.since.name,
          label: l10n.appAvailabilityFieldSince,
          value: since,
          last: today,
          isRequired: true,
          onChanged: (read) => since = read.date,
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('app-receipt-evidence'),
          controller: fields[AppReceiptField.evidence.name],
          fieldKey: AppReceiptField.evidence.name,
          label: l10n.appAvailabilityFieldEvidence,
          helper: l10n.appAvailabilityFieldEvidenceHelper,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.newline,
          maxLines: 3,
          maxLength: appReceiptEvidenceMax,
        ),
      ],
    ),
  );
}
