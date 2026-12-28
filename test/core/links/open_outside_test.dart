// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A link that could not be opened is told to the person, and the trace keeps a fixed reason: the address may hold a number, an
// e-mail address or a text.

import 'dart:async';

import 'package:deskilo/core/links/link_launcher.dart';
import 'package:deskilo/core/links/open_outside.dart';
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _address = 'https://wa.me/33612345678?text=See+you+on+Monday';

/// Taps a link that [launch] answers, and gives back all that the trace holds then.
Future<String> _traceOf(WidgetTester tester, LinkLauncher launch) async {
  unawaited(TraceLogger.instance.clear());
  await tester.pumpWidget(ProviderScope(
    overrides: [linkLauncherProvider.overrideWithValue(launch)],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Consumer(
          builder: (context, ref, _) => TextButton(
            onPressed: () => unawaited(openOutside(context, ref, Uri.parse(_address), domain: 'members')),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return TraceLogger.instance.entries.map((e) => '${e.message} ${e.error} ${e.stack}').join('\n');
}

void main() {
  testWidgets('no app took it: the person is told, the trace has a reason and no address', (tester) async {
    final trace = await _traceOf(tester, (_) async => false);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(trace, contains('no app took the link'));
    expect(trace, isNot(anyOf(contains('wa.me'), contains('33612345678'), contains('Monday'))));
  });

  testWidgets('an error that repeats the address is kept by its kind alone', (tester) async {
    final trace = await _traceOf(tester, (_) async => throw PlatformException(code: 'ACTIVITY', message: _address));
    expect(find.byType(SnackBar), findsOneWidget);
    expect(trace, contains('PlatformException'));
    expect(trace, isNot(anyOf(contains('wa.me'), contains('33612345678'), contains('Monday'))));
  });
}
