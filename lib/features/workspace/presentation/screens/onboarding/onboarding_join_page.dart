// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Joining a workspace instead of creating one: the same page with the field for the invitation.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/navigation/routes.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../../../core/ui/adaptive/page_measure.dart';
import '../../../../../core/ui/kit/page_bar.dart';
import '../../../../../core/ui/wizard_navigation.dart';
import '../../../../mcp/presentation/widgets/ended_access.dart';
import '../../widgets/invitation_join_panel.dart';

/// The page of a person who joins.
class OnboardingJoinPage extends StatelessWidget {
  const OnboardingJoinPage({
    required this.actions,
    required this.modeSwitch,
    required this.code,
    required this.navigation,
    super.key,
  });

  final List<Widget> actions;

  /// The Create / Join switch.
  final Widget modeSwitch;

  /// The field of the invitation.
  final TextEditingController code;
  final WizardNavigationController? navigation;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: pageBar(context, title: context.l10n.onboardingTitle, actions: actions),
    body: Center(
      child: SingleChildScrollView(
        padding: AppSpacing.xlAll,
        child: FormColumn(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.xl,
            children: [
              modeSwitch,
              const EndedAccess(),
              InvitationJoinPanel(code: code, navigation: navigation),
              TextButton(
                key: const ValueKey('onboarding-member-before'),
                // not on top of this page: its guard against leaving would hold the person when the business opens
                onPressed: () => context.go(Routes.memberBefore),
                child: Text(context.l10n.memberBeforeTitle),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
