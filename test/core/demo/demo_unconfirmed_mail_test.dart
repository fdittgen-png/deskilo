// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo holds one invoice e-mail nobody can confirm: the owner meets it under What needs you, opens the invoice from there, says
// that it arrived, and the line is gone. Who may not issue invoices is not told.
import 'package:deskilo/core/demo/data/money/demo_outbox.dart';
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_practice_owner_walk.dart';

/// Lets the page and its reads settle; the Demo animates, so it is never still.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

/// The lines about e-mails of invoices that [container] has now.
Future<List<Attention>> _mails(ProviderContainer container) async => [
  for (final l in await container.read(attentionProvider.future))
    if (l.source == 'invoiceMails') l,
];

void main() {
  testWidgets('the owner finds the invoice e-mail without an answer, says that it arrived, and the line goes', (tester) async {
    final (journey, container, router) = await openDemoSpaceAsOwner(tester, space: 'pezenas', size: const Size(1440, 900));
    final keep = container.listen(attentionProvider, (_, _) {});
    addTearDown(keep.close);
    router.go('/attention');
    await _settle(tester);
    final line = (await _mails(container)).single;
    final invoice = journey.fixture.money.invoices.firstWhere((i) => i.id == demoUnconfirmedMailInvoice);
    expect((line.action, line.number, line.route), (AttentionAction.sayWhetherMailArrived, invoice.number, '/invoices/${invoice.id}'));

    router.go(line.route!);
    await _settle(tester);
    final arrived = find.byKey(const ValueKey('invoice-email-arrived'));
    await tester.ensureVisible(arrived);
    await tester.tap(arrived);
    await _settle(tester);
    expect(arrived, findsNothing);
    expect(await _mails(container), isEmpty);
  });

  testWidgets('a member is told nothing of it', (tester) async {
    final (_, container, _) = await openDemoSpaceAsOwner(tester, space: 'pezenas', persona: 'member', size: const Size(1440, 900));
    expect(await _mails(container), isEmpty);
  });
}
