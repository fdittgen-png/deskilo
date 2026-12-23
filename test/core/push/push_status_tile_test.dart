// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where no notifications come through, the line speaks of the device in hand and offers "Allow" only while asking can
// still change something.
import 'package:deskilo/core/browser/browser_notices.dart';
import 'package:deskilo/core/notifications/browser_notification_service.dart';
import 'package:deskilo/core/notifications/notice_device.dart';
import 'package:deskilo/core/notifications/notification_providers.dart';
import 'package:deskilo/core/notifications/notification_service.dart';
import 'package:deskilo/core/push/push_providers.dart';
import 'package:deskilo/core/push/push_status_tile.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_notification_service.dart';
import '../../helpers/pump_app.dart';

/// What each device says when it shows no notifications, per language.
const _titles = {
  'en': {
    NoticeDevice.browser: 'This browser does not show notifications for DesKilo',
    NoticeDevice.android: 'Android is blocking DesKilo notifications',
    NoticeDevice.iphone: 'This iPhone or iPad does not show notifications for DesKilo',
    NoticeDevice.desktop: 'This computer does not show notifications for DesKilo',
  },
  'de': {
    NoticeDevice.browser: 'Dieser Browser zeigt keine Benachrichtigungen von DesKilo',
    NoticeDevice.android: 'Android blockiert DesKilo-Benachrichtigungen',
    NoticeDevice.iphone: 'Dieses iPhone oder iPad zeigt keine Benachrichtigungen von DesKilo',
    NoticeDevice.desktop: 'Dieser Computer zeigt keine Benachrichtigungen von DesKilo',
  },
  'fr': {
    NoticeDevice.browser: "Ce navigateur n'affiche pas les notifications de DesKilo",
    NoticeDevice.android: 'Android bloque les notifications de DesKilo',
    NoticeDevice.iphone: "Cet iPhone ou iPad n'affiche pas les notifications de DesKilo",
    NoticeDevice.desktop: "Cet ordinateur n'affiche pas les notifications de DesKilo",
  },
  'es': {
    NoticeDevice.browser: 'Este navegador no muestra las notificaciones de DesKilo',
    NoticeDevice.android: 'Android está bloqueando las notificaciones de DesKilo',
    NoticeDevice.iphone: 'Este iPhone o iPad no muestra las notificaciones de DesKilo',
    NoticeDevice.desktop: 'Este ordenador no muestra las notificaciones de DesKilo',
  },
  'it': {
    NoticeDevice.browser: 'Questo browser non mostra le notifiche di DesKilo',
    NoticeDevice.android: 'Android sta bloccando le notifiche di DesKilo',
    NoticeDevice.iphone: 'Questo iPhone o iPad non mostra le notifiche di DesKilo',
    NoticeDevice.desktop: 'Questo computer non mostra le notifiche di DesKilo',
  },
};

const _allow = ValueKey('push-allow');

/// Pumps the line on [device] with [service] as the system's answer.
Future<void> _pump(
  WidgetTester tester, {
  required NoticeDevice device,
  required NotificationService service,
  String language = 'en',
}) async {
  await pumpApp(
    tester,
    const Scaffold(body: PushStatusTile()),
    locale: Locale(language),
    overrides: [
      noticeDeviceProvider.overrideWithValue(device),
      notificationServiceProvider.overrideWithValue(service),
      pushBootstrapProvider.overrideWith((ref) async => null),
    ],
  );
  await tester.pumpAndSettle();
}

/// Every text of the line, in one string.
String _said(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(find.descendant(of: find.byType(PushStatusTile), matching: find.byType(Text))))
    text.data,
].join(' | ');

void main() {
  for (final MapEntry(key: language, value: titles) in _titles.entries) {
    for (final MapEntry(key: device, value: title) in titles.entries) {
      testWidgets('$language, ${device.name}: the line names this device and no other', (tester) async {
        await _pump(tester, device: device, language: language, service: FakeNotificationService()..enabled = false);
        expect(find.text(title), findsOneWidget);
        if (device != NoticeDevice.android) expect(_said(tester), isNot(contains('Android')));
        if (device != NoticeDevice.iphone) expect(_said(tester), isNot(contains('iPhone')));
        expect(find.byKey(_allow), findsOneWidget);
      });
    }
  }

  testWidgets('a browser that was never asked can be asked, once', (tester) async {
    var answer = BrowserNoticeAnswer.notAsked;
    var asked = 0;
    await _pump(
      tester,
      device: NoticeDevice.browser,
      service: BrowserNotificationService(
        answer: () => answer,
        ask: () async {
          asked++;
          answer = BrowserNoticeAnswer.refused;
        },
      ),
    );
    await tester.tap(find.byKey(_allow));
    await tester.pumpAndSettle();

    expect(asked, 1);
    // Told no: the button would do nothing now, so the line says where the browser keeps its answer.
    expect(find.byKey(_allow), findsNothing);
    expect(find.text(_titles['en']![NoticeDevice.browser]!), findsOneWidget);
    expect(find.textContaining('does not ask again'), findsOneWidget);
    expect(find.textContaining('beside its address'), findsOneWidget);
  });

  testWidgets('a browser that shows them, or knows none, gets no line', (tester) async {
    for (final answer in [BrowserNoticeAnswer.allowed, null]) {
      await _pump(
        tester,
        device: NoticeDevice.browser,
        service: BrowserNotificationService(answer: () => answer, ask: () async {}),
      );
      expect(find.byType(ListTile), findsNothing, reason: '$answer');
      await tester.pumpWidget(const SizedBox());
    }
  });

  test('the platform decides the device', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    for (final (platform, device) in const [
      (TargetPlatform.android, NoticeDevice.android),
      (TargetPlatform.iOS, NoticeDevice.iphone),
      (TargetPlatform.macOS, NoticeDevice.desktop),
      (TargetPlatform.windows, NoticeDevice.desktop),
      (TargetPlatform.linux, NoticeDevice.desktop),
    ]) {
      debugDefaultTargetPlatformOverride = platform;
      final container = ProviderContainer();
      expect(container.read(noticeDeviceProvider), device);
      container.dispose();
    }
  });
}
