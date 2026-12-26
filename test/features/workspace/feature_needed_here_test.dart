// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A button whose work needs a second function: it says what it needs while that is off, whoever may switch functions
// switches it on there and goes on with what was typed, and everybody else reads who can. Switched off meanwhile, the same
// sentence comes instead of an error.
import 'package:deskilo/core/navigation/needed_function.dart';
import 'package:deskilo/core/trace/guarded.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The invoices to customers switched off.
const _off = {'standaloneInvoicing': false};

const _needs = 'Needs Standalone invoices, which is switched off.';

final _button = find.byKey(const ValueKey('send'));
final _switchOn = find.byKey(const ValueKey('feature-needed-switch-on-standaloneInvoicing'));

/// A page with something typed and a button that needs the invoices to customers. [refuses]: what the server answers.
class _Page extends ConsumerWidget {
  const _Page({required this.sent, this.refuses, this.align = CrossAxisAlignment.start});

  /// What was sent.
  final List<String> sent;
  final Error? Function()? refuses;
  final CrossAxisAlignment align;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TextField(key: ValueKey('typed')),
          NeedsFunction(
            function: NeededFunction.customerInvoices,
            align: align,
            button: (context, {required ready}) => FilledButton(
              key: const ValueKey('send'),
              onPressed: ready
                  ? () => runGuarded(
                      context,
                      domain: 'money',
                      message: 'send failed',
                      errorText: 'It was not sent.',
                      action: () => writeNeeding(ref, NeededFunction.customerInvoices, () async {
                        if (refuses?.call() case final refusal?) throw refusal;
                        sent.add('sent');
                      }),
                    )
                  : null,
              child: const Text('Send'),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Opens the page in a business with [flags]; [may] is what the person may do, everything as its owner without it.
Future<FakeWorkspaceRepository> _open(
  WidgetTester tester,
  Map<String, bool> flags,
  _Page page, {
  Set<WorkspacePermission>? may,
  Size size = const Size(390, 844),
  Locale? locale,
  double? textScale,
}) async {
  SharedPreferences.setMockInitialValues({});
  final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: flags);
  await pumpApp(
    tester,
    page,
    overrides: [
      ...standardTestOverrides(workspace: workspace),
      if (may != null) myPermissionsProvider.overrideWithValue(may),
    ],
    size: size,
    locale: locale,
    textScale: textScale,
  );
  await tester.pumpAndSettle();
  return workspace;
}

/// Whether the button can be pressed.
bool _active(WidgetTester tester) => tester.widget<FilledButton>(_button).enabled;

void main() {
  testWidgets('the button says what it needs, and works after switching it on', (tester) async {
    final sent = <String>[];
    final workspace = await _open(tester, _off, _Page(sent: sent));
    expect(find.text(_needs), findsOneWidget);
    expect(_active(tester), isFalse);
    await tester.enterText(find.byKey(const ValueKey('typed')), 'three hours');
    await tester.tap(_switchOn);
    await tester.pumpAndSettle();
    expect(workspace.flagWrites.single, {'standaloneInvoicing': true});
    expect(find.text(_needs), findsNothing);
    expect(find.text('three hours'), findsOneWidget, reason: 'what was typed stays');
    await tester.tap(_button);
    await tester.pumpAndSettle();
    expect(sent, ['sent']);
  });

  testWidgets('who may not switch functions reads who can, and is offered no switch', (tester) async {
    await _open(tester, _off, const _Page(sent: []), may: {WorkspacePermission.issueInvoices});
    expect(
      find.text('The owner of the business can switch it on, or a person with the right “Manage the configuration”.'),
      findsOneWidget,
    );
    expect(_switchOn, findsNothing);
    expect(_active(tester), isFalse);
  });

  testWidgets('with the function on nothing is said', (tester) async {
    final sent = <String>[];
    await _open(tester, {'standaloneInvoicing': true}, _Page(sent: sent));
    expect(find.textContaining('Needs '), findsNothing);
    expect(_switchOn, findsNothing);
    await tester.tap(_button);
    await tester.pumpAndSettle();
    expect(sent, ['sent']);
  });

  testWidgets('switched off meanwhile, the sentence comes instead of an error', (tester) async {
    late final FakeWorkspaceRepository workspace;
    final sent = <String>[];
    var off = true;
    workspace = await _open(
      tester,
      {'standaloneInvoicing': true},
      _Page(sent: sent, refuses: () => off ? StateError('switched off') : null),
    );
    await tester.enterText(find.byKey(const ValueKey('typed')), 'three hours');
    // somebody else switches it off, and this page has not heard of it
    await workspace.setFeatureFlags('ws-1', _off);
    await tester.tap(_button);
    await tester.pumpAndSettle();
    expect(find.text(_needs), findsOneWidget);
    expect(find.text('It was not sent.'), findsNothing);
    expect(sent, isEmpty);
    // and from there it goes on
    off = false;
    await tester.tap(_switchOn);
    await tester.pumpAndSettle();
    await tester.tap(_button);
    await tester.pumpAndSettle();
    expect(sent, ['sent']);
    expect(find.text('three hours'), findsOneWidget);
  });

  testWidgets('any other refusal is still said', (tester) async {
    await _open(tester, {'standaloneInvoicing': true}, _Page(sent: const [], refuses: () => StateError('something else')));
    await tester.tap(_button);
    await tester.pumpAndSettle();
    expect(find.text('It was not sent.'), findsOneWidget);
    expect(find.textContaining('Needs '), findsNothing);
  });

  testWidgets('a function that is on beneath one that is off names the one to switch on', (tester) async {
    final workspace = await _open(tester, {'standaloneInvoicing': true, 'invoicing': false}, const _Page(sent: []));
    expect(find.text('Needs Invoices, which is switched off.'), findsOneWidget);
    await tester.tap(_switchOn);
    await tester.pumpAndSettle();
    expect(workspace.flagWrites.single, {'invoicing': true});
    expect(_active(tester), isTrue);
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    for (final align in [CrossAxisAlignment.start, CrossAxisAlignment.end, CrossAxisAlignment.stretch]) {
      testWidgets('at ${width.toInt()} px in German, with larger text, everything is in reach: ${align.name}', (tester) async {
        await _open(
          tester,
          _off,
          _Page(sent: const [], align: align),
          size: Size(width, 844),
          locale: const Locale('de'),
          textScale: 1.3,
        );
        expect(find.text('Braucht die Funktion „Einzelrechnungen“, die ausgeschaltet ist.'), findsOneWidget);
        expect(_switchOn.hitTestable(), findsOneWidget);
        expect(find.text('Einschalten'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
