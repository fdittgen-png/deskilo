// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #825 — a member's terms: how they are treated once their monthly entitlement
// is used (0041, 0042), and their financial agreement printed and shared
// (#494).
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/share/file_sharer.dart';
import '../../../money/domain/report_data_letters.dart';
import '../../../money/presentation/invoice_documents.dart';
import '../../../money/presentation/report_facts_of.dart';
import '../../../money/presentation/report_layout_actions.dart';
import '../../../money/presentation/report_strings_l10n.dart';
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
    action: () async {
      await (
        readDocumentPolicies(ref),
        warmLetterDocProviders(ref, 'agreement'),
      ).wait;
      final facts = await readAgreementFacts(ref); // #3680 — as read, awaited
      if (!context.mounted) return;
      // #496 — the agreement prints in the MEMBER's language.
      final profile = ref.read(memberProfilesProvider).value?[member.userId];
      final language = resolveMemberReportLanguage(
        ref,
        memberLocale:
            member.preferredLocaleOverride ?? profile?.preferredLocale ?? '',
      );
      final docL10n = l10nForLanguage(language);
      final data = agreementReportData(
        reportStringsFor(context, l10n: docL10n, localeName: language),
        facts,
        memberName: name,
        subscriptionPct: member.subscriptionPct,
        reference: requireWorkspaceTaxReference(ref),
        memberTerms: memberTermsFor(ref, member.id),
      );
      final report = renderLetterDoc(
        context,
        ref,
        docId: 'agreement',
        data: data,
        language: language,
      );
      final pdf = await letterDocPdf(
        context,
        ref,
        report: report,
        letter: PrintedLetter(
          kind: 'agreement',
          title: '${docL10n.reportDocAgreement} $name',
        ),
        layoutXml: letterLayoutXml(ref, docId: 'agreement', language: language),
        data: data,
      );
      await ref.read(fileSharerProvider)(
        bytes: pdf.bytes,
        fileName: pdf.fileName,
        mimeType: 'application/pdf',
      );
    },
  );
}
