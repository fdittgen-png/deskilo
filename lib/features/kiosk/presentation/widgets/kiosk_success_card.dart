// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../../profile/presentation/widgets/member_avatar.dart';

/// The self-dismissing receipt: who, what, where, until when — big
/// enough to verify the badge resolved to the right person, gone in a
/// few seconds so the next member finds a clean wall. Tap anywhere to
/// dismiss sooner.
class KioskSuccessCard extends StatefulWidget {
  const KioskSuccessCard({
    super.key,
    required this.actionLabel,
    required this.memberName,
    required this.avatarUserId,
    required this.avatarPath,
    required this.targetName,
    required this.rangeText,
  });

  final String actionLabel;
  final String memberName;

  /// The subject's auth user id for their profile photo (#616) — null
  /// hides the avatar entirely (feature off or unknown user).
  final String? avatarUserId;

  /// The photo the subject's profile names; null shows their initial.
  final String? avatarPath;
  final String targetName;
  final String? rangeText;

  @override
  State<KioskSuccessCard> createState() => KioskSuccessCardState();
}

class KioskSuccessCardState extends State<KioskSuccessCard> {
  Timer? _dismiss;

  @override
  void initState() {
    super.initState();
    _dismiss = Timer(_shownFor, () {
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  void dispose() {
    _dismiss?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rangeText = widget.rangeText;
    return AlertDialog(scrollable: true,
      key: const ValueKey('kiosk-success-card'),
      icon: Icon(
        Icons.check_circle_outline,
        size: 44,
        color: Theme.of(context).colorScheme.primary,
      ),
      title: Text(widget.actionLabel),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // #616 — the badge's face: the member's photo when they set
          // one, their initial otherwise.
          if (widget.avatarUserId case final userId?
              when userId.isNotEmpty) ...[
            MemberAvatarOfAccount(
              key: const ValueKey('kiosk-summary-avatar'),
              userId: userId,
              name: widget.memberName,
              avatarPath: widget.avatarPath,
              radius: 32,
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          Text(
            widget.memberName,
            key: const ValueKey('kiosk-summary-name'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(widget.targetName),
          if (rangeText != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              rangeText,
              key: const ValueKey('kiosk-summary-range'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

/// How long the kiosk shows a check-in's confirmation before the pad is free again.
const Duration _shownFor = Duration(seconds: 4);
