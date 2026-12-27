// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #825 — a member's terms: how they are treated once their monthly entitlement
// is used (0041, 0042), and their financial agreement printed and shared
// (#494).
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/share/file_sharer.dart';
import '../../../money/presentation/money_letters.dart'; // #4766 money's printing door
import '../../application/set_member_subscription.dart';
import '../../domain/member.dart';
import '../../domain/overage_policy.dart';
import '../../providers/member_admin_providers.dart';
import '../../providers/workspace_providers.dart';
import '../../providers/workspace_tax_reference.dart'
    show requireWorkspaceTaxReference;
import 'member_command.dart';
import 'member_radio_dialog.dart';

/// Sets how the member is treated once they have used their whole monthly
/// entitlement (migration 0041): block, pay-as-you-go, or buy a pre-defined
/// day package (0042).
Future<void> pickMemberOveragePolicy(
  BuildContext context,
  WidgetRef ref,
  Member member,
) async {
  final l10n = context.l10n;
  final chosen = await showMemberChoice<OveragePolicy>(
    context,
    title: (
      title: l10n.memberOveragePolicyLabel,
      anchor: HelpAnchor.membersOveragePolicy,
    ),
    options: [
      (OveragePolicy.blocked, l10n.overagePolicyBlocked),
      (OveragePolicy.payg, l10n.overagePolicyPayg),
      (OveragePolicy.package, l10n.overagePolicyPackage),
    ],
    current: member.overagePolicy,
    keyOf: (p) => ValueKey('overage-policy-${p.name}'),
    offered: (policy) => overagePolicyOffered(member, policy),
  );
  if (chosen == null || chosen == member.overagePolicy) return;
  if (!context.mounted) return;
  if (!await runMemberCommand(
    context,
    message: 'member overage policy update failed',
    action: () =>
        ref.read(memberAdminCommandsProvider).setOveragePolicy(member, chosen),
  )) {
    return;
  }
  ref.invalidate(workspaceMembersProvider);
}

/// #494 — builds THIS member's financial agreement through the report
/// engine and hands the PDF to the share sheet.
Future<void> sendMemberAgreement(
  BuildContext context,
  WidgetRef ref,
  Member member,
  String name,
) async {
  await runMemberCommand(
    context,
    message: 'agreement share failed',
    errorText: context.l10n.ownPricesNotRead,
    action: () async {
      await (
        readDocumentPolicies(ref),
        warmLetterDocProviders(ref, 'agreement'),
      ).wait;
      final facts = await readAgreementFacts(ref, member.id); // #3680 — as read, awaited
      if (!context.mounted) return;
      // #496 — the agreement prints in the MEMBER's language.
      final profile = (await ref.read(memberProfilesAsSentProvider))[member.userId];
      // the page may call the member by an invented name: the agreement carries the true one
      final sentName = ref.read(recordingPrivacyProvider)
          ? (await ref.read(memberNamesAsSentProvider))[member.id] ?? ''
          : name;
      if (!context.mounted) return;
      final language = resolveMemberReportLanguage(
        ref,
        memberLocale:
            member.preferredLocaleOverride ?? profile?.preferredLocale ?? '',
      );
      final docL10n = await wordsForThisBusiness(ref, language, of: member.workspaceId);
      if (docL10n == null || !context.mounted) return;
      final strings = reportStringsFor(context, l10n: docL10n, localeName: language);
      final data = agreementReportData(
        strings,
        facts,
        memberName: sentName,
        subscriptionPct: member.subscriptionPct,
        reference: requireWorkspaceTaxReference(ref),
        memberTerms: memberTermsFor(ref, member.id),
      );
      final letter = prepareLetter(
        context,
        ref,
        letter: PrintedLetter(
          kind: 'agreement',
          title: '${agreementTitleOf(strings, facts)} $sentName',
        ),
        data: data,
        language: language,
      );
      final pdf = await preparedLetterPdf(ref, letter);
      await ref.read(fileSharerProvider)(
        bytes: pdf.bytes,
        fileName: pdf.fileName,
        mimeType: 'application/pdf',
      );
    },
  );
}
