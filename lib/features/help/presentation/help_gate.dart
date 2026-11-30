// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3828 -- the in-app help as a separate download on the web. The help screen and its Markdown renderer (with the
// syntax highlighter it brings) are a deferred library: the web app's first download leaves them out, and opening
// /help fetches them once. Meanwhile the page shows a progress indicator; a failed fetch says so and offers to try
// again. On the other platforms a deferred library is part of the binary and the fetch completes at once.
//
// The one place that imports help_screen.dart; a plain import anywhere in lib/ would put it back into the first
// download (test/features/help/help_gate_test.dart reads the imports).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import 'screens/help_screen.dart' deferred as screen;

bool _loaded = false;
Future<void>? _loading;

/// Fetches the help's library (once; a failed fetch is asked for again).
@visibleForTesting
Future<void> loadHelpLibrary() async {
  // A flag, not the finished future: a future keeps the zone it completed in, and a test's zone is gone by the next
  // test.
  if (_loaded) return;
  try {
    await (_loading ??= screen.loadLibrary());
    _loaded = true;
  } on Object {
    _loading = null;
    rethrow;
  }
}

/// How the help's library is fetched. Tests override it to hold or fail the fetch; an override that lets the help open
/// ends in [loadHelpLibrary], since the screen's code is reachable only once its library is loaded.
@visibleForTesting
final helpLibraryLoaderProvider = Provider<Future<void> Function()>(
  (ref) => loadHelpLibrary,
);

/// The help screen for [topic] and [anchor], once its library is there.
class HelpGate extends ConsumerStatefulWidget {
  const HelpGate({this.topic, this.anchor, super.key});

  static const Key loadingKey = Key('help-gate-loading');
  static const Key failedKey = Key('help-gate-failed');
  static const Key retryKey = Key('help-gate-retry');

  final String? topic;
  final String? anchor;

  @override
  ConsumerState<HelpGate> createState() => _HelpGateState();
}

class _HelpGateState extends ConsumerState<HelpGate> {
  late Future<void> _load = ref.read(helpLibraryLoaderProvider)();

  void _retry() {
    final again = ref.read(helpLibraryLoaderProvider)();
    setState(() {
      _load = again;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _load,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(
          body: Center(
            child: CircularProgressIndicator(key: HelpGate.loadingKey),
          ),
        );
      }
      if (snapshot.hasError) {
        return Scaffold(
          appBar: AppBar(),
          body: Center(
            key: HelpGate.failedKey,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    context.l10n.helpLoadFailed,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  FilledButton(
                    key: HelpGate.retryKey,
                    onPressed: _retry,
                    child: Text(context.l10n.commonRetry),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      return screen.HelpScreen(topic: widget.topic, anchor: widget.anchor);
    },
  );
}
