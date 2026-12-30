// SPDX-License-Identifier: AGPL-3.0-or-later
//
// For a page that takes its first day or month from the clock once, when it opens. Opened by its address, it may be there before the
// date of a test business is, and would start with the real one.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../time/clock.dart';
import 'loading_view.dart';

/// Shows [child] once the time of the selected business is known. In a real business that is at once.
class WithBusinessTime extends ConsumerWidget {
  const WithBusinessTime({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(businessTimeKnownProvider) ? child : const Scaffold(body: LoadingView());
}
