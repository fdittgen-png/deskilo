// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Workspace settings seed from the workspace and save identity, languages,
// invitation templates and currency (#486, #711).
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/ui/async_read_body.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/workspace/domain/new_member_defaults.dart';
import 'package:deskilo/features/workspace/domain/overage_policy.dart';
import 'package:deskilo/features/workspace/presentation/screens/workspace_settings_screen.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_money.dart';
import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/real_async.dart';
import '../../helpers/screens/workspace_settings_screen.dart' show pumpWorkspaceSettings;
import '../../helpers/section_jump.dart';
import '../../helpers/settings_sections.dart';
import '../../helpers/workspace_settings_groups.dart';

/// #1563 — the new-member defaults are read separately from the workspace
/// row, so the form can render — and save — before they arrive. This fake
/// holds that read open, which the other tests here settle first.
class _GatedDefaults extends FakeWorkspaceRepository {
  _GatedDefaults() : super.withWorkspace();

  Completer<NewMemberDefaults> gate = Completer<NewMemberDefaults>();
  int reads = 0;

  @override
  Future<NewMemberDefaults> fetchNewMemberDefaults(String workspaceId) {
    reads++;
    return gate.future;
  }
}


/// The texts of the settings page from the top, without the list of the sections beside the one shown.
List<String> _pageTexts(WidgetTester tester) {
  final list = find.byKey(const ValueKey('workspace-sections'));
  final edge = list.evaluate().isEmpty ? 0.0 : tester.getRect(list).right;
  final texts = find.descendant(of: find.byType(WorkspaceSettingsScreen), matching: find.byType(Text));
  final placed = [
    for (final e in texts.evaluate())
      if (tester.getRect(find.byWidget(e.widget)).left >= edge)
        (tester.getRect(find.byWidget(e.widget)).top, (e.widget as Text).data ?? ''),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final p in placed) p.$2];
}

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('a chosen section starts at the top of the page at ${width.toInt()}', (tester) async {
      await pumpWorkspaceSettings(tester, expand: false, size: Size(width, 900));
      await tapSection(tester, 'workspace-section-payments');
      await tester.pump(const Duration(milliseconds: 400));
      expect(_pageTexts(tester).take(2), ['Payments & billing', 'Payment instructions'],
          reason: 'its title, then its first row');
      for (final row in const ['business-kind-tile', 'workspace-settings-portal-publication']) {
        expect(find.byKey(ValueKey(row)), findsNothing, reason: '$row belongs to Business');
      }
    });
  }

  testWidgets('Reports opens the document designer and Back keeps its Templates tab', (tester) async {
    await pumpWorkspaceSettings(tester, reports: true);
    await tapSection(tester, 'workspace-section-templates');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reports-templates')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('report-editor-page')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reports-templates')), findsOneWidget);
  });

  testWidgets('the dangerous section stays red in the list; reports leave configuration', (tester) async {
    await pumpWorkspaceSettings(tester, expand: false);
    final row = find.byKey(const ValueKey('workspace-section-danger'));
    final tile = tester.widget<ListTile>(row);
    final error = Theme.of(tester.element(row)).colorScheme.error;
    expect(tile.textColor, error);
    expect(tile.iconColor, error);
    await tapSection(tester, 'workspace-section-tools');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('workspaceSettingsExportPdf')), findsNothing);
    expect(find.byKey(const Key('workspaceSettingsExportXml')), findsOneWidget);
    await tapSection(tester, 'workspace-section-payments');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('workspaceSettingsReports')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('workspaceSettingsSave')), findsNothing);
    expect(find.byKey(const Key('workspaceSettingsExportXml')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('workspace-section-documents')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('workspaceSettingsExportPdf')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('workspace-section-finance')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reports-register')));
    await tester.pumpAndSettle();
    expect(find.text('Invoice register'), findsOneWidget);
  });

  testWidgets('a field refused in a section that was left is brought back with it', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final workspace = await pumpWorkspaceSettings(tester, expand: false, size: const Size(320, 1100));
    expect(find.byKey(const Key('workspaceSettingsWhatsappGroup')), findsNothing);
    await tapSection(tester, 'workspace-section-community');
    await tester.pumpAndSettle();
    final whatsapp = find.byKey(const Key('workspaceSettingsWhatsappGroup'));
    await tester.ensureVisible(whatsapp);
    await tester.pumpAndSettle();
    await tester.enterText(whatsapp, 'https://example.invalid/');
    await tester.pump();
    expect(tester.getRect(find.byKey(const Key('workspaceSettingsSave'))).bottom, lessThanOrEqualTo(1100));
    final invitation = find.byKey(const Key('workspaceSettingsInvitationTemplate'));
    await tester.ensureVisible(invitation);
    await tester.pumpAndSettle();
    await tester.enterText(invitation, 'Hello {firstname}');
    await toggleWorkspaceSettingsGroup(tester, 'community');
    expect(find.byKey(const Key('workspaceSettingsWhatsappGroup')), findsNothing);
    await tester.tap(find.byKey(const Key('workspaceSettingsSave')));
    await tester.pumpAndSettle();
    expect(find.text('Must be a chat.whatsapp.com invite link'), findsOneWidget);
    expect(tester.getRect(whatsapp).top, greaterThanOrEqualTo(0));
    expect(tester.getRect(whatsapp).bottom, lessThan(1100));
    expect(workspace.settingsSaves, isEmpty);
    expect(tester.widget<TextField>(find.descendant(of: invitation, matching: find.byType(TextField), matchRoot: true)).controller!.text, 'Hello {firstname}');
    await tester.enterText(whatsapp, '');
    await tester.pump();
    await tester.tap(find.byKey(const Key('workspaceSettingsSave')));
    await tester.pumpAndSettle();
    expect(workspace.settingsSaves, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('configuration export uses its saved template and workspace image',
      (tester) async {
    final money = DemoMoney()
      ..pdfTemplate = InvoicePdfTemplate.empty.withDoc('workspace_configuration',
          const ReportBands(header: '![company-logo]\n# Custom configuration',
              body: '{{ workspace }}'));
    money.reportImages['company-logo'] = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAACklEQVR4nGMAAQAABQABDQottAAAAABJRU5ErkJggg==');
    var saved = false;
    await pumpWorkspaceSettings(tester, money: money, reports: true,
        floorPlan: FakeFloorPlanRepository()..seedSmallPlan(),
        saver: ({required bytes, required fileName}) async {
          expect(latin1.decode(bytes), matches(RegExp(r'/Subtype\s*/Image')));
          saved = true;
          return '/local/$fileName';
        });
    // #2898 — the level plans are drawn off-screen: real time.
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('workspaceSettingsExportPdf')));
      await untilReal(() async {
        await tester.pump();
        return saved;
      }, what: 'the configuration PDF');
    });
    await tester.pumpAndSettle();
    expect(saved, isTrue);
  });

  testWidgets(
      'the invitation template rides the same Save and a tag chip inserts '
      'its tag (0049)', (tester) async {
    final workspace = await pumpWorkspaceSettings(tester, section: 'community');
    await tester.enterText(
      find.byKey(const Key('workspaceSettingsInvitationTemplate')),
      'Join {workspaceName}: ',
    );
    // The {workspaceId} chip appends at the cursor.
    await tester.tap(find.byKey(const ValueKey('invitation-tag-{workspaceId}')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('workspaceSettingsSave')));
    await tester.pumpAndSettle();

    // #486 — templates are PER LANGUAGE now: the visible draft saves
    // under its language key and the legacy single template is cleared.
    expect(
      workspace.workspaces[0].invitationTemplates,
      {'en': 'Join {workspaceName}: {workspaceId}'},
    );
    expect(workspace.workspaces[0].invitationTemplate, '');
  });

  testWidgets(
      'the language chips page through per-language drafts and every '
      'draft saves under its own key (#486)', (tester) async {
    final workspace = await pumpWorkspaceSettings(tester, section: 'community');
    await tester.enterText(
      find.byKey(const Key('workspaceSettingsInvitationTemplate')),
      'Hello {firstName}',
    );
    await tester.ensureVisible(
        find.byKey(const ValueKey('workspace-invitation-lang-fr')));
    await tester
        .tap(find.byKey(const ValueKey('workspace-invitation-lang-fr')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('workspaceSettingsInvitationTemplate')),
      'Bonjour {firstName}',
    );
    await tester.tap(find.byKey(const Key('workspaceSettingsSave')));
    await tester.pumpAndSettle();

    expect(workspace.workspaces[0].invitationTemplates, {
      'en': 'Hello {firstName}',
      'fr': 'Bonjour {firstName}',
    });
  });

  testWidgets(
      'the two language controls say which is which (#1269)',
      (tester) async {
    await pumpWorkspaceSettings(tester, section: 'community');
    // The report: "Selecting the language (from English to French) and
    // save did not change the language. Closing the form and reopening
    // did display again English." What was selected was the chip row —
    // English / Français / Deutsch / Español / Italiano, unlabelled,
    // in a settings form. It picks which invitation DRAFT is on screen,
    // it is re-derived from the workspace language on every open, and
    // nothing about it is saved. It now says so.
    await tester.ensureVisible(
        find.byKey(const ValueKey('workspace-invitation-lang-fr')));
    expect(find.text('Message language'), findsOneWidget);

    // And the workspace language names the thing it is NOT, because
    // that is the setting the reader was actually looking for.
    await openWorkspaceSettingsGroups(tester);
    expect(find.textContaining('Your own app language is in Settings'),
        findsOneWidget);
  });

  testWidgets(
      'the workspace language dropdown saves default_locale (#486)',
      (tester) async {
    final workspace = await pumpWorkspaceSettings(tester);
    await tester.tap(find.byKey(const Key('workspaceSettingsLanguage')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Français').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('workspaceSettingsSave')));
    await tester.pumpAndSettle();

    expect(workspace.workspaces[0].defaultLocale, 'fr');
  });

  testWidgets(
      'a country that does not offer a feature that is on asks first; '
      'declining leaves the country, the currency and the time zone (#2454)',
      (tester) async {
    final workspace = await pumpWorkspaceSettings(tester);

    await pickWorkspaceCountry(tester, 'Switzerland', confirm: false);

    expect(find.textContaining('CHF'), findsNothing);
    expect(find.text('Europe/Berlin'), findsOneWidget);
    await tester.tap(find.byKey(const Key('workspaceSettingsSave')));
    await tester.pumpAndSettle();
    expect(workspace.lastLocaleUpdate?[1], isNot('CH'));
  });

  testWidgets(
      'a manual currency override typed after the country pick is saved '
      'verbatim (owner-overridable, spec §3)', (tester) async {
    final workspace = await pumpWorkspaceSettings(tester);

    await pickWorkspaceCountry(tester, 'Switzerland');

    // Owner overrides the CHF default with EUR before saving.
    // #711 — a picker now: the override is a pick, not a keystroke.
    await tester.tap(find.byKey(const Key('workspaceSettingsCurrency')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('EUR ·').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('workspaceSettingsSave')));
    await tester.pumpAndSettle();

    expect(workspace.lastLocaleUpdate,
        ['ws-1', 'CH', 'EUR', 'Europe/Zurich']);
  });

  testWidgets('the currency picker cannot hold a malformed code (#711)',
      (tester) async {
    final workspace = await pumpWorkspaceSettings(tester);

    // #711 — the picker cannot hold a malformed code at all: every
    // option it offers is three capitals and a symbol, and the row
    // constraint (0132) refuses anything else that reaches it.
    await tester.tap(find.byKey(const Key('workspaceSettingsCurrency')));
    await tester.pumpAndSettle();
    // Text only: the country lookup's own field also shows "name · code".
    final offered = find.textContaining(' · ').evaluate()
        .map((e) => e.widget)
        .whereType<Text>()
        .map((t) => t.data ?? '')
        .where((t) => RegExp(r'^[A-Z]{3} · ').hasMatch(t));
    expect(offered, isNotEmpty);
    expect(find.text('EU'), findsNothing);
    expect(workspace.lastLocaleUpdate, isNull);
  });

  testWidgets(
      '#4647 a mistyped IBAN is refused under its field and nothing is saved; '
      'typed right, it is saved', (tester) async {
    final workspace = await pumpWorkspaceSettings(tester, section: 'payments');
    await _openPaymentMethods(tester);
    final iban = find.byKey(const Key('workspaceSettingsIban'));
    final save = find.byKey(const ValueKey('payment-methods-save'));

    await tester.enterText(iban, 'DE89 3704 0044 0532 0130 01');
    await tester.pump();
    await tester.ensureVisible(save);
    await tester.pump();
    await tester.tap(save);
    await _frames(tester);

    expect(workspace.lastPaymentInstructions, isNull);
    expect(find.descendant(of: iban, matching: find.textContaining('check digits of this IBAN')), findsOneWidget);

    await tester.enterText(iban, 'DE89 3704 0044 0532 0130 00');
    await tester.pump();
    // the refused field's message fades out with the field's own animation
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('check digits of this IBAN'), findsNothing,
        reason: 'typed again, the field is no longer the refused one');
    await tester.ensureVisible(save);
    await tester.pump();
    await tester.tap(save);
    await _frames(tester);

    expect(workspace.lastPaymentInstructions?.iban, 'DE89 3704 0044 0532 0130 00');
    expect(find.text('Payment instructions saved.'), findsOneWidget, reason: '#4646 the confirmation names what was saved');
  });

  testWidgets('#4647 an IBAN the server refuses (its country\'s length) shows its problem under the field, '
      'and nothing says it was saved', (tester) async {
    final workspace = await pumpWorkspaceSettings(tester, section: 'payments');
    workspace.paymentInstructionsRefusal =
        const PostgrestException(message: 'not an IBAN of its country', code: DkCode.dkp03, details: '{"field": "iban"}');
    await _openPaymentMethods(tester);
    final iban = find.byKey(const Key('workspaceSettingsIban'));
    await tester.enterText(iban, 'DE89 3704 0044 0532 0130 00');
    await tester.pump();
    final save = find.byKey(const ValueKey('payment-methods-save'));
    await tester.ensureVisible(save);
    await tester.pump();
    await tester.tap(save);
    await _frames(tester);

    expect(find.descendant(of: iban, matching: find.textContaining('This is not an IBAN')), findsOneWidget);
    expect(find.text('Workspace saved.'), findsNothing);
    expect(workspace.lastPaymentInstructions, isNull);
  });

  testWidgets(
      'the payment-instructions fields moved to their OWN screen (#486) '
      'and save through the repository (#155)', (tester) async {
    // #4648 -- a French business: its payers use Lydia and Wero, so every field of the blob is offered
    final repository = FakeWorkspaceRepository.withWorkspace();
    repository.workspaces[0] = repository.workspaces[0].copyWith(countryCode: 'FR');
    final workspace = await pumpWorkspaceSettings(tester, section: 'payments', repository: repository);
    // The form links there — payments are a screen, not form fields.
    await tester.ensureVisible(
        find.byKey(const Key('workspaceSettingsPaymentMethods')));
    await tester
        .tap(find.byKey(const Key('workspaceSettingsPaymentMethods')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('workspaceSettingsIban')),
      'DE89 3704 0044 0532 0130 00',
    );
    await tester.enterText(
      find.byKey(const Key('workspaceSettingsPaypalMe')),
      'deskilo',
    );
    await tester.enterText(
      find.byKey(const Key('workspaceSettingsReference')),
      'DesKilo member period',
    );
    // #192 — Wero / Lydia / Wise ride the same blob and Save.
    await tester.enterText(
      find.byKey(const Key('workspaceSettingsWero')),
      '+49 170 0000000',
    );
    await tester.enterText(
      find.byKey(const Key('workspaceSettingsLydia')),
      '+33 6 00 00 00 00',
    );
    await tester.enterText(
      find.byKey(const Key('workspaceSettingsWise')),
      '@deskilo',
    );
    await tester.ensureVisible(
        find.byKey(const ValueKey('payment-methods-save')));
    await tester.tap(find.byKey(const ValueKey('payment-methods-save')));
    await tester.pumpAndSettle();

    final saved = workspace.lastPaymentInstructions;
    expect(saved, isNotNull);
    expect(saved!.iban, 'DE89 3704 0044 0532 0130 00');
    expect(saved.paypalMe, 'deskilo');
    expect(saved.reference, 'DesKilo member period');
    expect(saved.paypalMeUri.toString(), 'https://paypal.me/deskilo');
    expect(saved.wero, '+49 170 0000000');
    expect(saved.lydia, '+33 6 00 00 00 00');
    expect(saved.wise, '@deskilo');
  });

  testWidgets(
      'a valid WhatsApp group link rides the same Save through the '
      'repository (#231)', (tester) async {
    final workspace = await pumpWorkspaceSettings(tester, section: 'community');
    await tester.enterText(
      find.byKey(const Key('workspaceSettingsWhatsappGroup')),
      'https://chat.whatsapp.com/AbCdEf123456',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('workspaceSettingsSave')));
    await tester.pumpAndSettle();

    expect(
      workspace.lastWhatsappGroup,
      'https://chat.whatsapp.com/AbCdEf123456',
    );
    // The fake writes it back onto the workspace — the saved link
    // re-seeds the field on reload.
    expect(
      workspace.workspaces[0].whatsappGroup,
      'https://chat.whatsapp.com/AbCdEf123456',
    );
    expect(find.text('Workspace saved.'), findsOneWidget);
  });

  testWidgets('non-owners see no Workspace entry in settings',
      (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.myMember =
        workspace.myMember.copyWith(isOwner: false, isAdmin: false);
    await tester.pumpWidget(
      ProviderScope(
        overrides: standardTestOverrides(workspace: workspace),
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await showWorkspaceSettings(tester);

    expect(find.text('Workspace'), findsNothing);
    expect(find.byKey(const ValueKey('settings-reports')), findsNothing);
  });

  testWidgets(
      'the owner exports the configuration as a PDF saved locally (not shared)',
      (tester) async {
    final saved = <String>[];
    final floorPlan = FakeFloorPlanRepository()..seedSmallPlan();
    await pumpWorkspaceSettings(
      tester,
      floorPlan: floorPlan,
      reports: true,
      saver: ({required bytes, required fileName}) async {
        saved.add(fileName);
        // #2898 — no library image here: the picture is the level's plan.
        expect(latin1.decode(bytes), matches(RegExp(r'/Subtype\s*/Image')));
        return '/local/$fileName';
      },
    );

    final button = find.byKey(const Key('workspaceSettingsExportPdf'));
    expect(button, findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(button);
      await untilReal(() async {
        await tester.pump();
        return saved.isNotEmpty;
      }, what: 'the configuration PDF');
    });
    await tester.pumpAndSettle();

    // Saved to a local path and confirmed — no share sheet.
    expect(saved, ['test-space-configuration.pdf']);
    expect(
      find.textContaining('/local/test-space-configuration.pdf'),
      findsOneWidget,
    );
  });

  testWidgets(
      '#584 — the space-code export asks size + info first: cancel saves '
      'nothing; small size with the chair line dropped still saves the PDF',
      (tester) async {
    final saved = <String>[];
    final floorPlan = FakeFloorPlanRepository()..seedSmallPlan();
    await pumpWorkspaceSettings(
      tester,
      reports: true,
      floorPlan: floorPlan,
      saver: ({required bytes, required fileName}) async {
        saved.add(fileName);
        expect(bytes, isNotEmpty);
        return '/local/$fileName';
      },
    );

    final tile = find.byKey(const Key('workspaceSettingsSpaceCodes'));
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();

    // Cancelling the options dialog generates nothing.
    expect(find.byKey(const Key('space-codes-export')), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(saved, isEmpty);

    // Again: small card, LARGE code (#596 — the barcode sizes on its
    // own), drop the chair line, export.
    await tester.tap(tile);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('space-card-size-small')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('space-qr-size-large')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('space-card-info-chair')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('space-codes-export')));
    await tester.pumpAndSettle();

    expect(saved, ['test-space-space-codes.pdf']);
  });

  testWidgets(
      'reset workspace is gated on typing the confirm phrase, then calls the '
      'repository', (tester) async {
    final workspace = await pumpWorkspaceSettings(tester, section: 'danger');

    // Open the destructive dialog from the Danger zone.
    final resetTile = find.byKey(const Key('workspaceSettingsReset'));
    await tester.ensureVisible(resetTile);
    await tester.tap(resetTile);
    await tester.pumpAndSettle();

    // The confirm button is disabled until the exact phrase is typed.
    FilledButton confirmButton() => tester.widget<FilledButton>(
          find.byKey(const Key('workspaceResetConfirm')),
        );
    expect(confirmButton().onPressed, isNull);
    expect(workspace.resetWorkspaceCalls, isEmpty);

    // The phrase unlocks it (which phrases do: the decisions table).
    await tester.enterText(
      find.byKey(const Key('workspaceResetConfirmField')),
      'I AGREE',
    );
    await tester.pump();
    expect(confirmButton().onPressed, isNotNull);

    await tester.tap(find.byKey(const Key('workspaceResetConfirm')));
    await tester.pumpAndSettle();

    expect(workspace.resetWorkspaceCalls, ['ws-1']);
    expect(find.text('Workspace reset.'), findsOneWidget);
  });

  testWidgets('the desk transparency slider saves through the repository',
      (tester) async {
    final workspace = await pumpWorkspaceSettings(tester, section: 'appearance');

    final slider = find.byKey(const Key('workspaceSettingsDeskOpacity'));
    await tester.ensureVisible(slider);
    // Drag the thumb left to lower the opacity.
    await tester.drag(slider, const Offset(-200, 0));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('workspaceSettingsSave')));
    await tester.pumpAndSettle();

    // Persisted a lower opacity than the default 100.
    expect(workspace.lastDeskOpacity, isNotNull);
    expect(workspace.lastDeskOpacity, lessThan(100));
    expect(workspace.lastDeskOpacity, greaterThanOrEqualTo(20));
  });

  testWidgets(
      'the address documents print is shown, not typed, in the settings', (tester) async {
    final workspace = await pumpWorkspaceSettings(tester);
    // the address is shown as documents print it and changed elsewhere: a Save of this form leaves it alone
    final row = find.byKey(const Key('workspaceSettingsAddress'));
    await tester.ensureVisible(row);
    expect(find.descendant(of: row, matching: find.byType(EditableText)), findsNothing);
    expect(
      find.descendant(of: row, matching: find.text('No address yet. The owner enters it under Legal identity.')),
      findsOneWidget,
    );
    expect(workspace.workspaces[0].address, isEmpty);
  });

  testWidgets('cancelling the reset dialog does nothing', (tester) async {
    final workspace = await pumpWorkspaceSettings(tester, section: 'danger');
    final resetTile = find.byKey(const Key('workspaceSettingsReset'));
    await tester.ensureVisible(resetTile);
    await tester.tap(resetTile);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(workspace.resetWorkspaceCalls, isEmpty);
  });

  group('#1451 — one Save, one command, all or nothing', () {
    Future<void> pickSwitzerland(WidgetTester tester) =>
        pickWorkspaceCountry(tester, 'Switzerland');

    Future<void> tapSave(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('workspaceSettingsSave')));
      await tester.pumpAndSettle();
    }

    testWidgets('the form seeds from the workspace, a country re-defaults '
        'currency and zone (#153), and Save sends every field as ONE '
        'command against the version the form opened on', (tester) async {
      // A stamped row, so the version the Save carries is a real one.
      final stamped = FakeWorkspaceRepository.withWorkspace();
      stamped.workspaces[0] = stamped.workspaces[0]
          .copyWith(system: SystemColumns(modifiedAt: kTestNow));
      // chosen, so it is a field to send
      stamped.newMemberDefaults['ws-1'] =
          const NewMemberDefaults(subscriptionPct: 50, configured: true);
      final workspace =
          await pumpWorkspaceSettings(tester, repository: stamped);
      final opened = workspace.workspaces.first.system.modifiedAt;
      expect(opened, isNotNull);
      // Seeded from ws-1 (DE / EUR / Europe/Berlin).
      expect(find.textContaining('EUR'), findsOneWidget);
      expect(find.text('Europe/Berlin'), findsOneWidget);

      // Picking Switzerland re-defaults currency + time zone (spec §3).
      await pickSwitzerland(tester);
      expect(find.textContaining('CHF'), findsOneWidget);
      expect(find.text('Europe/Zurich'), findsOneWidget);
      await tapSave(tester);

      expect(workspace.lastLocaleUpdate,
          ['ws-1', 'CH', 'CHF', 'Europe/Zurich']);
      expect(workspace.settingsSaves, hasLength(1));
      final save = workspace.settingsSaves.single;
      expect(save.expectedModifiedAt, opened);
      expect(save.timezone, 'Europe/Zurich');
      expect(save.toSettings().keys, containsAll(<String>[
        'country_code', 'currency_code', 'timezone', 'whatsapp_group',
        'address', 'default_locale', 'desk_opacity', 'invitation_templates',
        'new_member_defaults',
      ]));
      expect(find.text('Workspace saved.'), findsOneWidget);
    });

    testWidgets('a conflict writes nothing, says so, and keeps what was typed',
        (tester) async {
      final workspace = await pumpWorkspaceSettings(tester)
        ..settingsConflictNext = true;
      await pickSwitzerland(tester);
      await tapSave(tester);

      expect(find.textContaining('Someone changed these settings'), findsOneWidget);
      expect(find.text('Workspace saved.'), findsNothing);
      expect(workspace.lastLocaleUpdate, isNull, reason: 'nothing was written');
      expect(find.text('Europe/Zurich'), findsOneWidget, reason: 'the edit stays');
    });

    testWidgets('a failed Save shows no success and keeps the input',
        (tester) async {
      final workspace = await pumpWorkspaceSettings(tester)
        ..settingsFailure = Exception('check constraint');
      await pickSwitzerland(tester);
      await tapSave(tester);

      expect(find.text('Workspace saved.'), findsNothing);
      expect(workspace.lastLocaleUpdate, isNull);
      expect(find.text('Europe/Zurich'), findsOneWidget);
    });
  });

  group('#1563 — an unloaded new-member default is never saved', () {
    const configured = NewMemberDefaults(
      subscriptionPct: 50,
      overagePolicy: OveragePolicy.payg,
      configured: true,
    );

    Future<_GatedDefaults> open(WidgetTester tester) async {
      final workspace = _GatedDefaults();
      workspace.newMemberDefaults['ws-1'] = configured;
      await pumpWorkspaceSettings(tester,
          repository: workspace, settle: false);
      return workspace;
    }

    Future<void> saveAnUnrelatedField(WidgetTester tester) async {
      await openWorkspaceSettingsGroups(tester, ids: const ['community']);
      final field = find.byKey(const Key('workspaceSettingsWhatsappGroup'));
      await tester.ensureVisible(field);
      await tester.enterText(field, 'https://chat.whatsapp.com/abc123');
      await tester.pump();
      await tester.tap(find.byKey(const Key('workspaceSettingsSave')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('a Save while the defaults read is in flight sends no '
        'defaults at all', (tester) async {
      final workspace = await open(tester);
      await openWorkspaceSettingsGroups(tester, ids: const ['membership']);
      expect(find.byKey(const ValueKey('new-member-pct-down')), findsNothing,
          reason: 'nothing to change before the value has arrived');

      await saveAnUnrelatedField(tester);

      final sent = workspace.settingsSaves.single;
      expect(sent.newMemberDefaults, isNull);
      expect(sent.toSettings().containsKey('new_member_defaults'), isFalse,
          reason: 'the server keeps what it has when the key is absent');
      expect(workspace.newMemberDefaults['ws-1'], configured,
          reason: 'the configured 50 % / pay-as-you-go survived the Save');
      expect(workspace.workspaces[0].whatsappGroup, 'https://chat.whatsapp.com/abc123',
          reason: 'the field that WAS edited still saved');
    });

    testWidgets('a failed read says so, offers the read again, and an '
        'intentional edit afterwards saves normally', (tester) async {
      final workspace = await open(tester);
      workspace.gate.completeError(Exception('offline'));
      await tester.pumpAndSettle();
      await openWorkspaceSettingsGroups(tester, ids: const ['membership']);
      expect(find.byType(ReadFailureBanner), findsOneWidget);

      // Saving over a FAILED read sends nothing either.
      await saveAnUnrelatedField(tester);
      expect(workspace.settingsSaves.single.newMemberDefaults, isNull);
      expect(workspace.newMemberDefaults['ws-1'], configured);

      await openWorkspaceSettingsGroups(tester, ids: const ['membership']);
      // Try again: this time the server answers, and the controls appear
      // on the configured value rather than on the product fallback.
      workspace.gate = Completer<NewMemberDefaults>();
      await tester.tap(find.text('Try again'));
      workspace.gate.complete(configured);
      await tester.pumpAndSettle();
      expect(workspace.reads, greaterThan(1));
      expect(find.text('50%'), findsOneWidget);

      final down = find.byKey(const ValueKey('new-member-pct-down'));
      await tester.ensureVisible(down);
      await tester.tap(down);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('workspaceSettingsSave')));
      await tester.pumpAndSettle();

      expect(workspace.newMemberDefaults['ws-1']?.subscriptionPct, 45);
      expect(workspace.newMemberDefaults['ws-1']?.overagePolicy,
          OveragePolicy.payg);
    });

    testWidgets('a default nobody chose is not written by another change',
        (tester) async {
      final workspace = _GatedDefaults()..gate.complete(const NewMemberDefaults());
      await pumpWorkspaceSettings(tester, repository: workspace);
      await saveAnUnrelatedField(tester);
      expect(workspace.settingsSaves.single.newMemberDefaults, isNull);
    });

    testWidgets('the start can go down to no plan, and pay as you go with it '
        'is not offered', (tester) async {
      final workspace = _GatedDefaults()
        ..gate.complete(const NewMemberDefaults(
          subscriptionPct: 5,
          overagePolicy: OveragePolicy.payg,
          configured: true,
        ));
      await pumpWorkspaceSettings(tester, section: 'membership', repository: workspace);
      final down = find.byKey(const ValueKey('new-member-pct-down'));
      await tester.ensureVisible(down);
      await tester.tap(down);
      await tester.pumpAndSettle();
      expect(find.text('No plan'), findsOneWidget);
      expect(tester.widget<IconButton>(down).onPressed, isNull);
      await tester.tap(find.byKey(const Key('workspaceSettingsSave')));
      await tester.pumpAndSettle();
      final sent = workspace.settingsSaves.single.newMemberDefaults;
      expect(sent?.subscriptionPct, 0);
      expect(sent?.overagePolicy, OveragePolicy.blocked);
    });
  });
}

/// #4647 -- opens the payment methods page from the settings.
Future<void> _openPaymentMethods(WidgetTester tester) async {
  final entry = find.byKey(const Key('workspaceSettingsPaymentMethods'));
  await tester.ensureVisible(entry);
  await tester.tap(entry);
  await _frames(tester);
}

/// Frames enough for a save to answer and its page to draw (a fixed span of fake time, not a wait).
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}
