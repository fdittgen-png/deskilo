// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3235 — `/demo`: the neutral public entry of the demonstration.
//
// One page for every visitor. It opens the same explanation the sign-in
// screen's button opens and, once the visitor agreed, the same visit; what
// differs is only the way out of it — a signed-in person goes back to their
// workspace, a signed-out one to sign-in. A signed-in person is never shown
// the sign-in form for a demo link, and a person already inside the demo is
// never given a second demo inside it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/route_classes.dart' show kDefaultHome;
import '../../../features/auth/providers/auth_providers.dart';
import '../../../features/workspace/domain/workspace_feature.dart';
import '../../../features/workspace/providers/workspace_providers.dart';
import '../../l10n/context_l10n.dart';
import '../../theme/app_spacing.dart';
import '../../trace/trace_logger.dart';
import '../../ui/kit/page_back_button.dart';
import '../demo_entry.dart';
import '../demo_link.dart';
import '../demo_reload_marker_provider.dart';
import 'demo_entry_sheet.dart';
import 'demo_environment.dart';
import 'demo_examples_list.dart';

class DemoEntryScreen extends ConsumerStatefulWidget {
  const DemoEntryScreen({super.key, required this.link});

  /// Where the demo starts once the visitor agreed.
  final DemoLink link;

  static const Key openKey = Key('demo-entry-start'); // #4824 the one start action, as the sheet's elsewhere
  static const Key leaveKey = Key('demo-entry-leave');

  @override
  ConsumerState<DemoEntryScreen> createState() => _DemoEntryScreenState();
}

class _DemoEntryScreenState extends ConsumerState<DemoEntryScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (DemoEnvironment.maybeOf(context) != null) {
        // Already exploring: the entry has nothing to offer.
        context.go(kDefaultHome);
      }
      // #4795 slice 9 (#4824) -- the page is the one explanation; no sheet repeats it.
    });
  }

  /// Starts the Demo at [link] (#4952: an example's), else where the page's own link says.
  Future<bool> _offer([DemoLink? link]) async {
    final outer = ProviderScope.containerOf(context, listen: false);
    final marker = ref.read(demoReloadMarkerProvider);
    final entered = await offerDemoEntry(context, ref, link: link ?? widget.link, explained: true);
    if (!entered) {
      try {
        // A later cancelled offer must not clear a visit that already won.
        if (!outer.read(demoEntryProvider)) marker?.clear();
      } on Object catch (e, st) {
        TraceLogger.instance.log(TraceLevel.info, 'demo', 'demo_entry_screen: Object handled', error: e, stackTrace: st);
        // A disposed outer scope cannot safely settle this hint; keep it.
      }
    }
    return entered;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final signedIn = ref.watch(authStateProvider).value != null;
    final available = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.demoMode);
    return Scaffold(
      // #4618 -- the demo's entry, reached by a link, has a way back
      appBar: AppBar(leading: const PageBackButton(key: ValueKey('page-back'))),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: AppSpacing.gutterAll,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.demoEntryTitle,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    !available
                        ? l10n.demoEntryUnavailable
                        : signedIn
                            ? l10n.demoEntryBodySignedIn
                            : l10n.demoEntryBody,
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      if (available)
                        FilledButton(
                          key: DemoEntryScreen.openKey,
                          onPressed: _offer,
                          child: Text(l10n.demoEntryAction),
                        ),
                      TextButton(
                        key: DemoEntryScreen.leaveKey,
                        onPressed: () {
                          ref.read(demoReloadMarkerProvider)?.clear();
                          context.go(kDefaultHome);
                        },
                        child: Text(
                          signedIn ? l10n.demoEntryBack : l10n.demoEntrySignIn,
                        ),
                      ),
                    ],
                  ),
                  if (available) ...[
                    const SizedBox(height: AppSpacing.xl),
                    DemoExamplesList(onPick: _offer), // #4952 start straight in a kind of business
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
