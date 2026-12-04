// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3828 -- a page whose code is a separate download on the web (a deferred library). Until [DeferredGate.load]
// completes the page shows the loading view; a failed fetch shows the shared read-failure banner with Try again, which
// fetches again. On the other platforms a deferred library is part of the binary and the fetch completes at once.
import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import 'async_read_body.dart';
import 'kit/page_back_button.dart';
import 'loading_view.dart';

/// [builder]'s page, once [load] has fetched the code it needs.
class DeferredGate extends StatefulWidget {
  const DeferredGate({
    required this.load,
    required this.builder,
    required this.loadingKey,
    required this.failedKey,
    required this.retryKey,
    super.key,
  });

  /// Fetches the page's library; asked again by Try again after a failure.
  final Future<void> Function() load;
  final WidgetBuilder builder;
  final Key loadingKey;
  final Key failedKey;
  final Key retryKey;

  @override
  State<DeferredGate> createState() => _DeferredGateState();
}

class _DeferredGateState extends State<DeferredGate> {
  late Future<void> _load = widget.load();

  void _retry() {
    final again = widget.load();
    setState(() {
      _load = again;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _load,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return Scaffold(body: LoadingView(key: widget.loadingKey));
      }
      if (snapshot.hasError) {
        final failed = ReadFailureBanner(
          error: snapshot.error!,
          onRetry: _retry,
          retryKey: widget.retryKey,
        );
        return Scaffold(
          appBar: AppBar(
        // #4618 -- a page reached by a link has a way back
        leading: PageBackButton.fallback(context),),
          body: Center(
            key: widget.failedKey,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: failed,
            ),
          ),
        );
      }
      return widget.builder(context);
    },
  );
}
