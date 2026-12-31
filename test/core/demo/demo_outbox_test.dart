// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3960 — the Demo's outbox: e-mail of invoices and reminders is recorded in
// memory and answered as the server answers; the refusals are the server's;
// nothing leaves the device and nothing is shared between sessions.
// #3639 -- and what the server's session outbox told the Demo person, in their account: a place held for them from the
// waiting list, a class called off, a pass ending soon, each as the Demo's classes and holdings stand.
import 'package:deskilo/core/demo/data/demo_class_week.dart';
import 'package:deskilo/core/demo/data/money/demo_outbox.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_flags.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/settings/setting_defaults.g.dart';
import 'package:deskilo/features/events/domain/session_notice_from_json.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_destination.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/invoice_mail.dart';
import 'package:deskilo/features/money/domain/reminder_mail.dart';
import 'package:deskilo/features/money/providers/invoice_mail_providers.dart';
import 'package:deskilo/features/money/providers/reminder_mail_providers.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_outbox_journeys.dart';

const _letter = ReminderMailLetter(
  language: 'fr',
  subject: 'S',
  text: 'T',
  pdfBase64: 'JVBERi0=',
  fileName: 'f.pdf',
);

void main() {
  test('both e-mail features are on in the reference business', () {
    expect(
      demoFeaturesLeftOff,
      isNot(contains(WorkspaceFeature.reminderEmail)),
    );
    expect(demoFeaturesLeftOff, isNot(contains(WorkspaceFeature.invoiceEmail)));
  });

  test(
    'the Demo opens with one invoice and one reminder already sent',
    () async {
      await withDemoSession((f, outbox, c) async {
        expect(outbox.sent.singleWhere((r) => r.state == ReminderMailState.unconfirmed).invoiceId, demoUnconfirmedMailInvoice);
        final sent = [for (final r in outbox.sent) if (r.state == ReminderMailState.accepted) r];
        expect(sent.map((r) => r.kind), [
          DemoMailKind.invoice,
          DemoMailKind.reminder,
        ]);
        expect(sent.every((r) => r.invoiceId == sentInvoice), isTrue);
        expect(
          sent.first.at,
          f.money.invoices.firstWhere((i) => i.id == sentInvoice).issuedAt,
        );
        expect(
          sent.every((r) => r.recipient.endsWith('@example.test')),
          isTrue,
        );
        final lines = await c.read(reminderMailProvider).lines('ws-1', [
          sentInvoice,
          dueReminderInvoice,
          noAddressInvoice,
        ]);
        expect(lines[sentInvoice]!.sentAt(1), isNotNull);
        expect(lines[dueReminderInvoice]!.lastSend, isNull);
        expect(
          lines[noAddressInvoice]!.target.reason,
          ReminderMailUnavailable.noAddress,
        );
      });
    },
  );

  test('the e-mail nobody can confirm is decided once, and only then the invoice goes out again', () async {
    await withDemoSession((f, outbox, c) async {
      final mail = c.read(invoiceMailProvider);
      Future<InvoiceMailSend> send(String attempt) => mail.send(
        workspaceId: 'ws-1',
        invoiceId: demoUnconfirmedMailInvoice,
        kind: InvoiceMailKind.first,
        attemptId: attempt,
        letter: _letter,
      );
      final waiting = (await mail.state('ws-1', demoUnconfirmedMailInvoice)).latest!;
      expect(waiting.awaitsDecision, isTrue);
      await expectLater(send('u1'), throwsA(isA<ReminderMailAwaitsDecision>()));
      expect((await mail.resolve('ws-1', waiting.id, delivered: false)).state, ReminderMailState.notDelivered);
      expect((await mail.resolve('ws-1', waiting.id, delivered: true)).state, ReminderMailState.notDelivered, reason: 'decided once');
      expect((await send('u2')).state, ReminderMailState.accepted);
    });
  });

  test('the owner records a reminder and an invoice', () async {
    expect(await reminderEmailJourney(), isTrue);
    expect(await invoiceEmailJourney(), isTrue);
  });

  test(
    'a customer without an address is refused in the server\'s words',
    () async {
      await withDemoSession((f, outbox, c) async {
        await expectLater(
          c
              .read(reminderMailProvider)
              .send(
                workspaceId: 'ws-1',
                invoiceId: noAddressInvoice,
                level: 1,
                attemptId: 'a1',
                letter: _letter,
              ),
          throwsA(
            isA<ReminderMailRefused>().having(
              (e) => e.message,
              'message',
              DemoOutbox.noAddressMessage,
            ),
          ),
        );
        await expectLater(
          c
              .read(invoiceMailProvider)
              .send(
                workspaceId: 'ws-1',
                invoiceId: noAddressInvoice,
                kind: InvoiceMailKind.first,
                attemptId: 'a2',
                letter: _letter,
              ),
          throwsA(isA<ReminderMailRefused>()),
        );
        final view = await c
            .read(invoiceMailProvider)
            .state('ws-1', noAddressInvoice);
        expect(view.available, isFalse);
        expect(view.reason, InvoiceMailUnavailable.noAddress);
        expect(outbox.sent.length, 3, reason: 'a refusal records nothing');
      });
    },
  );

  test('a customer without an account gets the invoice at the address of their billing record', () async {
    await withDemoSession((f, outbox, c) async {
      // the first read of the quotes asks the deposit of Atelier Lumi, a customer who has no account
      await f.stores.at(DemoSpaceKey.home).customerQuotes.quotes(demoFirstSpaceId);
      final deposit = f.money.invoices.firstWhere((i) => i.memberId == 'demo-customer-lumi');
      final mail = c.read(invoiceMailProvider);
      expect((await mail.state(demoFirstSpaceId, deposit.id)).recipient, 'compta@lumi.example');
      final sent = await mail.send(
        workspaceId: demoFirstSpaceId,
        invoiceId: deposit.id,
        kind: InvoiceMailKind.first,
        attemptId: 'lumi-1',
        letter: _letter,
      );
      expect((sent.recipient, outbox.sent.last.recipient), ('compta@lumi.example', 'compta@lumi.example'));
    });
  });

  test('the address follows the server\'s order, and half an address is named, never passed over', () async {
    await withDemoSession((f, outbox, c) async {
      final customers = f.stores.at(DemoSpaceKey.home).billingCustomers.of(demoFirstSpaceId);
      final ada = f.money.invoices.firstWhere((i) => i.id == dueReminderInvoice);
      final account = f.workspaces.memberEmails[ada.memberId]!;
      // the invoice, the reminder and the list of reminders, for one invoice
      Future<Set<(String, String)>> says(String invoiceId) async {
        final page = await c.read(invoiceMailProvider).state(demoFirstSpaceId, invoiceId);
        final reminder = await c.read(reminderMailProvider).target(demoFirstSpaceId, invoiceId);
        final line = (await c.read(reminderMailProvider).lines(demoFirstSpaceId, [invoiceId]))[invoiceId]!.target;
        return {
          (page.recipient, page.addressProblem),
          (reminder.recipient, reminder.addressProblem),
          (line.recipient, line.addressProblem),
        };
      }

      void bill(String email) => customers
        ..removeWhere((p) => p.subjectId == ada.memberId)
        ..add(BillingParty(subjectId: ada.memberId, revision: 1, draft: BillingPartyDraft(company: 'Ada SARL', email: email)));

      expect(await says(dueReminderInvoice), {(account, '')}, reason: 'only an account');
      bill('office@ada.example');
      expect(await says(dueReminderInvoice), {('office@ada.example', '')}, reason: 'entered for invoices, it goes first');
      bill(' ');
      expect(await says(dueReminderInvoice), {(account, '')}, reason: 'an empty field asks the account');
      bill('ada@');
      expect(await says(dueReminderInvoice), {('', 'ada@')});

      expect(await says(noAddressInvoice), {('', '')});
      f.workspaces.managedIdentities[demoMemberWithoutAddress] = const PersonalInfo(email: 'kept@business.example');
      expect(await says(noAddressInvoice), {('kept@business.example', '')}, reason: 'the profile the business keeps');
    });
  });

  test('a send is once per level, and its attempt id replays it', () async {
    await withDemoSession((f, outbox, c) async {
      final mail = c.read(reminderMailProvider);
      Future<ReminderMailSend> send(String attempt, {int level = 1}) =>
          mail.send(
            workspaceId: 'ws-1',
            invoiceId: dueReminderInvoice,
            level: level,
            attemptId: attempt,
            letter: _letter,
          );
      final first = await send('r1');
      final again = await send('r1');
      expect(again.id, first.id);
      expect(outbox.sent.length, 4);
      await expectLater(send('r2'), throwsA(isA<ReminderMailRefused>()));
      expect((await send('r3', level: 2)).level, 2);

      final invoices = c.read(invoiceMailProvider);
      Future<InvoiceMailSend> sendInvoice(String attempt, InvoiceMailKind k) =>
          invoices.send(
            workspaceId: 'ws-1',
            invoiceId: sentInvoice,
            kind: k,
            attemptId: attempt,
            letter: _letter,
          );
      await expectLater(
        sendInvoice('i1', InvoiceMailKind.first),
        throwsA(isA<ReminderMailRefused>()),
      );
      expect(
        (await sendInvoice('i2', InvoiceMailKind.resend)).kind,
        InvoiceMailKind.resend,
      );
    });
  });

  test(
    'a paid invoice is not reminded, another business is not offered',
    () async {
      await withDemoSession((f, outbox, c) async {
        final mail = c.read(reminderMailProvider);
        await expectLater(
          mail.send(
            workspaceId: 'ws-1',
            invoiceId: 'demo-invoice-chiara',
            level: 1,
            attemptId: 'p1',
            letter: _letter,
          ),
          throwsA(isA<ReminderMailRefused>()),
        );
        final other = await mail.target('ws-2', dueReminderInvoice);
        expect(other.available, isFalse);
        expect(other.reason, ReminderMailUnavailable.featureOff);
      });
    },
  );

  test('the person is told of a place from the waiting list, a class called off and a pass ending soon', () async {
    await withDemoSession((f, outbox, c) async {
      final mine = [
        for (final e in f.events.events)
          if (e.workspaceId == 'ws-1' && e.subjectMemberId == 'member-1') e,
      ];
      expect({for (final e in mine) e.id}, hasLength(mine.length), reason: 'each notice is one entry');
      final offered = mine.singleWhere((e) => e.type == EventType.sessionPlaceOffered);
      final calledOff = mine.singleWhere((e) => e.type == EventType.sessionCalledOff);
      final ending = mine.singleWhere((e) => e.type == EventType.sessionPassEnding);

      // the place held from the waiting list is the one they took, told booked after it was offered
      final classes = demoClassesOf(f.money).book;
      final bookings = await classes.bookingsOf('ws-1', 'member-1');
      final taken = bookings.singleWhere((b) => b.sessionId == noticeSessionIdOf(offered));
      expect(taken.state, SessionBookingState.booked);
      final booked = mine.singleWhere(
        (e) => e.type == EventType.sessionBooked && noticeSessionIdOf(e) == noticeSessionIdOf(offered),
      );
      expect(offered.createdAt.isBefore(booked.createdAt), isTrue);

      // the class called off is no longer offered, their booking of it stands cancelled, and what paid came back
      final off = noticeSessionIdOf(calledOff)!;
      expect(bookings.singleWhere((b) => b.sessionId == off).state, SessionBookingState.cancelled);
      final now = f.money.clock();
      final offeredNow = await classes.upcoming('ws-1', from: now, to: now.add(const Duration(days: 15)));
      expect([for (final s in offeredNow) s.id], isNot(contains(off)));
      expect(noticePaidBackOf(calledOff), isTrue);

      // the pass is the one the server's rule picks among what they hold, by its name and last day
      final today = demoDateOf(now);
      final soon = demoSessionHoldings(today).endingSoonOn(today, SettingDefaults.sessionsPassEndingLeadDays);
      expect([for (final e in soon) e.id], [ending.payload['entitlement_id']]);
      expect(noticePassNameOf(ending), soon.single.name);
      expect(noticePassEndOf(ending), soon.single.validUntil);
      expect(eventDestination(ending), Routes.sessionHoldings);
      expect(ending.createdAt.isAfter(now), isFalse);
    });
  });

  test('two sessions never share an outbox', () async {
    await withDemoSession((f, outbox, c) async {
      await c
          .read(reminderMailProvider)
          .send(
            workspaceId: 'ws-1',
            invoiceId: dueReminderInvoice,
            level: 1,
            attemptId: 'x',
            letter: _letter,
          );
    });
    await withDemoSession((f, outbox, c) async {
      expect(outbox.sent.length, 3);
    });
  });
}
