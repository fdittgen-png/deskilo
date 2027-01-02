// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What leaves the app while it is being filmed: the pages show invented people, and a proforma, a delivery note and a
// stored note carry the true ones. Each value is read once without recording and once with it, and has to be the same;
// the quick view, which would show the document itself on the page, does not open.
import 'dart:typed_data';

import 'package:deskilo/core/demo/data/profile_repository.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/core/share/file_sharer.dart';
import 'package:deskilo/features/money/presentation/document_policies.dart';
import 'package:deskilo/features/money/presentation/invoice_pdf_actions.dart';
import 'package:deskilo/features/money/presentation/invoice_proforma.dart';
import 'package:deskilo/features/money/presentation/report_facts_of.dart';
import 'package:deskilo/features/money/presentation/sent_invoice.dart';
import 'package:deskilo/features/money/providers/invoice_book_providers.dart';
import 'package:deskilo/features/money/providers/recorded_invoices.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/profile/domain/profile.dart';
import 'package:deskilo/features/workspace/domain/member_note_refs.dart';
import 'package:deskilo/features/workspace/presentation/member_admin/member_terms_actions.dart';
import 'package:deskilo/features/workspace/presentation/widgets/member_note_composer.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_workspace_context.dart';

/// The archive of one invoice to the member, issued by them too.
final _invoice = Invoice(
  id: 'i-1',
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: 'F-0001',
  issuedAt: DateTime.utc(2026, 12),
  title: '2026-11',
  lines: const [],
  totalCents: 1200,
  currency: 'EUR',
  memberName: _colette,
  memberAddress: '1 rue du Port',
  workspaceName: 'Le Hameau',
  workspaceAddress: '2 place Haute',
  issuerName: _colette,
  signature: '',
);

/// The true name of the one member.
const _colette = 'Colette Marchand';

/// The profile of every account asked for: the same person.
class _Profiles extends FakeProfileRepository {
  @override
  Future<List<Profile>> fetchProfiles(String workspaceId, List<String> userIds) async => [
    for (final id in userIds)
      Profile(
        id: id,
        displayName: _colette,
        identity: const PersonalInfo(firstName: 'Colette', lastName: 'Marchand'),
      ),
  ];
}

/// A month with one line to invoice.
class _Money extends DemoMoney {
  @override
  DemoInvoiceQueries get invoiceQueries => _Preview(this);
}

class _Preview extends DemoInvoiceQueries {
  // ignore: use_super_parameters
  _Preview(DemoMoney money) : super(money);

  @override
  Future<({List<InvoiceLine> lines, int totalCents})> previewInvoice({
    required String workspaceId,
    required String memberId,
    required String period,
  }) async => (lines: const [InvoiceLine(label: 'Desk', amountCents: 1200)], totalCents: 1200);
}

/// The business, whose member has a name.
FakeWorkspaceRepository _business() => FakeWorkspaceRepository.withWorkspace()..memberNames['member-1'] = _colette;

/// Runs [action] from a button of a page over one issued invoice, filmed or not, and answers what it gave.
Future<T> _act<T>(
  WidgetTester tester,
  Future<T> Function(BuildContext context, WidgetRef ref) action, {
  required bool recording,
  FileSharer? share,
}) async {
  late T given;
  await tester.pumpWidget(const SizedBox());
  await pumpApp(
    tester,
    Scaffold(
      body: Consumer(
        builder: (context, ref, _) {
          // the page that starts the action shows the people of the business, read before it is tapped
          ref
            ..watch(currentWorkspaceProvider)
            ..watch(memberNamesProvider)
            ..watch(memberProfilesProvider);
          return TextButton(
            key: const ValueKey('go'),
            onPressed: () async => given = await action(context, ref),
            child: const Text('go'),
          );
        },
      ),
    ),
    overrides: [
      ...standardTestOverrides(money: _Money(), workspace: _business(), profile: _Profiles(), fileSharer: share),
      invoicesProvider.overrideWith((ref) async => [_invoice]),
      testReadyWorkspaceContext(),
      recordingPrivacyProvider.overrideWithValue(recording),
    ],
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('go')));
  await tester.pumpAndSettle();
  return given;
}

void main() {
  testWidgets('the proforma of a month names the true customer', (tester) async {
    Future<Invoice?> month(BuildContext context, WidgetRef ref) =>
        proformaForMonth(ref, memberId: 'member-1', period: '2026-11');
    final plain = (await _act(tester, month, recording: false))!;
    final filmed = (await _act(tester, month, recording: true))!;
    expect(plain.memberName, isNotEmpty);
    expect(
      (filmed.memberName, filmed.memberAddress, filmed.buyerParty),
      (plain.memberName, plain.memberAddress, plain.buyerParty),
    );
    expect(filmed.memberName, isNot(recordingName('member-1', plain.memberName)));
  });

  testWidgets('a delivery note names the true customer of the invoice a page shows', (tester) async {
    Future<(String, String?)> customer(BuildContext context, WidgetRef ref) async {
      final shown = (await ref.read(shownInvoicesReadProvider)).single;
      if (!context.mounted) return (shown.memberName, null);
      return (shown.memberName, (await SentInvoice(context, ref).customerOf(shown))?.name);
    }

    final (_, plain) = await _act(tester, customer, recording: false);
    final (page, printed) = await _act(tester, customer, recording: true);
    expect(plain, isNotEmpty);
    expect(printed, plain);
    expect(page, isNot(plain));
  });

  testWidgets('a printed invoice names the true person who issued it', (tester) async {
    Future<String> issuer(BuildContext context, WidgetRef ref) async {
      await readDocumentPolicies(ref);
      final members = await ref.read(workspaceMembersProvider.future);
      final invoice = (await ref.read(shownInvoicesReadProvider)).single;
      final issuedBy = members.firstWhere((m) => m.userId.isNotEmpty).id;
      // for somebody else: a document its own customer bought names the business
      return invoicePrintPeopleOf(ref, invoice.copyWith(issuerMemberId: issuedBy, memberId: 'member-other')).issuedBy;
    }

    final plain = await _act(tester, issuer, recording: false);
    expect(plain, 'Colette MARCHAND');
    expect(await _act(tester, issuer, recording: true), plain);
  });

  testWidgets('the agreement of a member is printed with the true name, whatever the page calls them', (tester) async {
    Future<({String fileName, String text})> agreement({required bool recording}) async {
      late ({String fileName, String text}) saved;
      await _act(tester, (context, ref) async {
        final members = await ref.read(workspaceMembersProvider.future);
        final member = members.firstWhere((m) => m.id == 'member-1');
        final page = (await ref.read(memberNamesProvider.future))[member.id]!;
        expect(page, recording ? recordingName(member.id, _colette) : _colette);
        if (context.mounted) await sendMemberAgreement(context, ref, member, page);
      }, recording: recording, share: ({required bytes, required fileName, required mimeType, text}) async {
        saved = (fileName: fileName, text: pdfPageLines(Uint8List.fromList(bytes)).join('\n'));
        return FileShareOutcome.sent;
      });
      return saved;
    }

    final plain = await agreement(recording: false);
    expect(plain.text, contains('Colette'));
    final filmed = await agreement(recording: true);
    expect(filmed.fileName, plain.fileName);
    expect(filmed.text, plain.text);
  });

  testWidgets('an export reads the true names of the members', (tester) async {
    Future<Map<String, String>> names(BuildContext context, WidgetRef ref) => ref.read(memberNamesAsSentProvider);
    final plain = await _act(tester, names, recording: false);
    expect(plain, isNotEmpty);
    expect(await _act(tester, names, recording: true), plain);
  });

  testWidgets('the quick view does not open while the page is filmed, and the person is told', (tester) async {
    Future<void> view(BuildContext context, WidgetRef ref) async {
      final shown = (await ref.read(shownInvoicesReadProvider)).single;
      if (context.mounted) await quickViewInvoice(context, ref, shown);
    }

    await _act(tester, view, recording: true);
    expect(find.byKey(const ValueKey('report-quick-preview')), findsNothing);
    expect(find.text(AppLocalizationsEn().recordingPrivacyDocumentRefused), findsOneWidget);
  });

  testWidgets('a note stores the true name of the member it mentions, and the page writes the invented one', (
    tester,
  ) async {
    final names = await _act(tester, (_, ref) => ref.read(memberNamesAsSentProvider), recording: false);
    final MapEntry(key: id, value: name) = names.entries.firstWhere((e) => e.value.isNotEmpty);
    final invented = recordingName(id, name);
    String? stored;
    await tester.pumpWidget(const SizedBox());
    await pumpApp(
      tester,
      Scaffold(
        body: Consumer(
          builder: (_, ref, _) {
            // a conversation shows the names of its people
            ref.watch(memberNamesProvider);
            return MemberNoteComposer(
              autofocus: false,
              referencesAllowed: false,
              mentionCandidates: [(id: id, name: invented)],
              mentionTokens: true,
              onSend: (body) async {
                stored = body;
                return true;
              },
            );
          },
        ),
      ),
      overrides: [
        ...standardTestOverrides(workspace: _business()),
        recordingPrivacyProvider.overrideWithValue(true),
      ],
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('member-note-mention')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('mention-$invented')));
    await tester.pumpAndSettle();
    expect(find.textContaining(invented), findsWidgets);
    expect(find.textContaining(name), findsNothing);
    await tester.tap(find.byKey(const ValueKey('member-note-send')));
    await tester.pumpAndSettle();
    expect(stored?.trim(), mentionToken(id, name));
  });
}
