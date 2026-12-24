// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A page keeps a state in its address, and only the page on top writes: one below, told of a change while another page
// lies on it, does not put its own address in the place of that page.
import 'dart:async';

import 'package:deskilo/core/navigation/address_query.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// Shows the face its address names and writes each one it is told of, as the money page does.
class _Faces extends StatefulWidget {
  const _Faces(this.told);

  final ValueNotifier<String> told;

  @override
  State<_Faces> createState() => _FacesState();
}

class _FacesState extends State<_Faces> {
  void _write() => setAddressQuery(context, {'face': widget.told.value});

  @override
  void initState() {
    super.initState();
    widget.told.addListener(_write);
  }

  @override
  void dispose() {
    widget.told.removeListener(_write);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text('face ${addressQuery(context, 'face')}');
}

void main() {
  testWidgets('a state that is removed leaves the bare address, the last one too', (tester) async {
    late BuildContext page;
    final router = GoRouter(
      initialLocation: '/money?face=costs',
      routes: [
        GoRoute(
          path: '/money',
          builder: (context, _) {
            page = context;
            return Text('face ${addressQuery(context, 'face')}');
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump();
    expect(setAddressQuery(page, {'face': null}), isTrue);
    await tester.pump();
    await tester.pump();
    expect(router.state.uri.toString(), '/money');
    expect(find.text('face null'), findsOneWidget);
  });

  testWidgets('the page on top writes its state; one below leaves the page over it alone', (tester) async {
    final told = ValueNotifier('invoices');
    addTearDown(told.dispose);
    final router = GoRouter(
      initialLocation: '/money?face=overview',
      routes: [
        ShellRoute(
          builder: (_, _, child) => Scaffold(body: child),
          routes: [
            GoRoute(path: '/money', builder: (_, _) => _Faces(told)),
            GoRoute(path: '/settings', builder: (_, _) => const Text('the settings')),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    told.value = 'costs';
    await tester.pumpAndSettle();
    expect(find.text('face costs'), findsOneWidget);
    expect(router.state.uri.toString(), '/money?face=costs');

    unawaited(router.push('/settings'));
    await tester.pumpAndSettle();
    told.value = 'invoices';
    await tester.pumpAndSettle();
    expect(find.text('the settings'), findsOneWidget);
    expect(router.state.uri.toString(), '/settings');

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('face costs'), findsOneWidget, reason: 'the page shows what its address names');

    // the same page opened over another one is the page on top, and writes
    router.go('/settings');
    unawaited(router.push('/money?face=costs'));
    await tester.pumpAndSettle();
    told.value = 'overview';
    await tester.pumpAndSettle();
    expect(find.text('face overview'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('the settings'), findsOneWidget, reason: 'writing made no page of its own');
  });
}
