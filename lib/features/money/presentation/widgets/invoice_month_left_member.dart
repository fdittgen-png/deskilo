// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the month form says about somebody who left: the server bills a month to members only, so the way for them is the
// invoice for goods or services. Said when the form is opened for them, and when the server refuses because they left
// while it was open.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/codes/dk_code.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/member.dart';
import '../../../workspace/providers/workspace_providers.dart';

/// Whether [memberId] is somebody of [members] who left.
bool hasLeft(Iterable<Member> members, String? memberId) =>
    members.any((m) => m.id == memberId && m.status == MemberStatus.exited);

/// The line of the form that was opened for somebody who left.
class InvoiceLeftMemberLine extends StatelessWidget {
  const InvoiceLeftMemberLine({super.key, required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: InlineBanner(
      key: const ValueKey('invoice-month-left-member'),
      icon: Icons.person_off_outlined,
      text: l10n.invoiceMonthLeftMember,
      severity: InlineBannerSeverity.info,
    ),
  );
}

/// The words for a [refusal] to bill a month to [memberId] who left meanwhile; null for any other refusal.
///
/// The server answers the same code for a member paused in that month and for a replaced invoice that is gone, so the
/// members are read again: nobody is said to have left who did not.
Future<String?> leftMemberRefusalText(
  WidgetRef ref,
  AppLocalizations l10n,
  Refusal refusal, {
  required String memberId,
}) async {
  if (refusalCodeOf(refusal).code != DkCode.dkn04) return null;
  try {
    final members = await ref.refresh(workspaceMembersProvider.future);
    return hasLeft(members, memberId) ? l10n.invoiceMonthLeftMember : null;
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'members not read again after a refused invoice', error: e, stackTrace: st);
    return null;
  }
}
