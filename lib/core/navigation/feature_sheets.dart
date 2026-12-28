// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2495 — a sheet one feature owns, opened from a feature that does not
// import it: the money feature's negotiation card shows who can see the
// deal (the calendar's access sheet), the profile's platform tools open
// the tax reference (money's) and the messenger opens a member's profile
// (the members feature's). The owner's opener is put in the scope's
// overrides by the composition root (lib/app/feature_sheets_wiring.dart);
// unwired, there is none and the entry does nothing.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The sheets opened across a feature boundary.
enum FeatureSheet {
  /// Who may see my data and who did (#719), owned by the calendar.
  dataAccess,

  /// The platform's tax reference, editable (#2484), owned by money.
  taxReferenceEditor,

  /// The installation's own features, switched by the platform owner (#4735), owned by the workspace.
  installationFeatures,

  /// The national e-invoicing channels of the installation's businesses, owned by the operator's pages.
  nationalChannels,

  /// #4766 -- the business's invoice layout, owned by money, opened from the workspace's reports settings.
  invoiceTemplate,

  /// #4766 -- the payment reminder rules, owned by money, opened from the workspace's parameters.
  reminderRules,

  /// #4766 -- the billing rules, owned by money, opened from the workspace's parameters.
  billingRules,

  /// #4766 -- the business's e-mail sender, owned by money, opened from the workspace's parameters.
  mailSender,
}

/// The openers by sheet, each completing when its sheet is closed; empty
/// until the composition root wires them.
final featureSheetsProvider =
    Provider<Map<FeatureSheet, Future<void> Function(BuildContext, WidgetRef)>>(
      (ref) => const {},
    );

/// Opens [sheet] when its owner is wired; otherwise nothing happens.
Future<void> openFeatureSheet(
  BuildContext context,
  WidgetRef ref,
  FeatureSheet sheet,
) async {
  final open = ref.read(featureSheetsProvider)[sheet];
  if (open != null) await open(context, ref);
}

/// The members feature's opener of a member's profile from anywhere
/// (#695: the member page or the profile sheet, as that feature decides);
/// none until the composition root wires it.
final memberProfileOpenerProvider =
    Provider<
      Future<void> Function(
        BuildContext context,
        WidgetRef ref, {
        required String memberId,
      })?
    >((ref) => null);

/// Opens [memberId]'s profile when its owner is wired; otherwise nothing.
Future<void> openMemberProfile(
  BuildContext context,
  WidgetRef ref, {
  required String memberId,
}) async {
  final open = ref.read(memberProfileOpenerProvider);
  if (open != null) await open(context, ref, memberId: memberId);
}

/// The profile's opener of the field for the own WhatsApp number, over the conversation that needs it: true once a number
/// was saved on the installation `source` (empty is this one); none until the composition root wires it.
final whatsappNumberOpenerProvider = Provider<Future<bool> Function(BuildContext context, {required String source})?>(
  (ref) => null,
);

/// The workspace's opener of the sheet of one setting, from a page that needs just this value: true once it was saved;
/// none until the composition root wires it.
final settingEditOpenerProvider =
    Provider<
      Future<bool> Function(BuildContext context, WidgetRef ref, {required String workspaceId, required String key})?
    >((ref) => null);

/// Opens the setting [key] of [workspaceId] when its owner is wired; false when nothing was changed.
Future<bool> openSettingEdit(
  BuildContext context,
  WidgetRef ref, {
  required String workspaceId,
  required String key,
}) async {
  final open = ref.read(settingEditOpenerProvider);
  return open != null && await open(context, ref, workspaceId: workspaceId, key: key);
}

/// #4182 -- the members feature's opener of a customer's client records, from a record of another feature (the billing
/// customer's); none until the composition root wires it.
final clientRecordsOpenerProvider =
    Provider<
      Future<void> Function(BuildContext context, WidgetRef ref, {required String workspaceId, required String memberId})?
    >((ref) => null);

/// #4182 -- whether the client records are offered to the person here (their feature on, one of their rights held);
/// false until the composition root wires it. The server still decides each customer.
final clientRecordsOfferedProvider = Provider<bool>((ref) => false);

/// Opens the client records of [memberId] when their owner is wired; otherwise nothing.
Future<void> openClientRecords(
  BuildContext context,
  WidgetRef ref, {
  required String workspaceId,
  required String memberId,
}) async {
  final open = ref.read(clientRecordsOpenerProvider);
  if (open != null) await open(context, ref, workspaceId: workspaceId, memberId: memberId);
}
