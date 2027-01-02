// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A screen reader hears the field of a conversation by its own name, and the sentence about screenshots as a sentence of
// its own: neither is the name of the other.
import 'package:deskilo/core/capture/capture_protection.dart';
import 'package:deskilo/core/capture/capture_providers.dart';
import 'package:deskilo/core/capture/capture_shield.dart';
import 'package:deskilo/features/workspace/presentation/widgets/conversation_thread/conversation_composer_section.dart';
import 'package:deskilo/l10n/app_localizations_fr.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

void main() {
  testWidgets('the field is named for what is written, the warning stands alone', (tester) async {
    final handle = tester.ensureSemantics();
    final fr = AppLocalizationsFr();
    await pumpApp(
      tester,
      Scaffold(
        body: ProviderScope(
          // a browser, which cannot refuse a screenshot and says so
          overrides: [
            captureProtectionProvider.overrideWithValue(CaptureProtection(web: true, webObscured: const Stream.empty())),
            captureReaderNameProvider.overrideWithValue(''),
          ],
          child: CaptureShield(
            child: ConversationComposerSection(
              conversationId: 'c-1',
              frame: null,
              quote: (quoted: null, cancel: () {}),
              view: (hub: true, closed: false, mentions: const [], seedBody: null),
              onSend: (_) async => true,
            ),
          ),
        ),
      ),
      locale: const Locale('fr'),
      overrides: standardTestOverrides(),
    );
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    expect(tester.getSemantics(field).label, 'Écrire un message');
    await tester.enterText(field, 'Bonjour');
    await tester.pump();
    expect(tester.getSemantics(field).label, 'Écrire un message', reason: 'it keeps its name once something is written');
    final notice = tester.getSemantics(find.text(fr.captureWebNotice));
    expect(notice.label, fr.captureWebNotice);
    expect(notice.childrenCount, 0, reason: 'the warning encloses nothing');
    handle.dispose();
  });
}
