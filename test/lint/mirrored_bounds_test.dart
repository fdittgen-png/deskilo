// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4419 -- a limit that lives on the server and in the app cannot differ between them, and a new
// copy cannot be added without saying where its source is. `_mirrors` pairs a Dart constant with
// its source: the SQL (the latest migration that states it) or the edge function that holds it;
// each pair is compared. A TypeScript `MAX_…` or `…_LIMIT` constant of supabase/functions is a row
// or carries the marker; the ones several functions share live once in _shared/limits.ts.
// Pinned elsewhere, with a shape a row does not have: a definer's text clip
// (text_limits_pinned_test) and the payment resend windows, which are settings
// (payment_resend_window_test). A
// numeric constant in a `*Limits` class, or named like a bound (`max…Length`, `…MaxBytes`, `…Limit`), that
// has no row below and no `// not-mirrored: <why>` on its line or the line above is counted;
// the count only falls (a row or a marker takes a constant out of it).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// One Dart constant and the SQL it mirrors: the constant [name] of [dartFile] is compared with the number
/// [sql] captures in group 1, read in the latest migration that matches it.
class Mirror {
  const Mirror(this.label, this.dartFile, this.name, this.sql, {this.migration, this.source});
  final String label;
  /// The migration (its number, `0089`) the bound is read in; null: the latest one that matches [sql].
  final String? migration;
  /// A file that holds the source instead of a migration (an edge function, or the till board's C header); [sql] is
  /// read there.
  final String? source;
  final String dartFile;
  final String name;
  final String sql;

  RegExp get dart => RegExp('const\\s+(?:(?:int|double|num)\\s+)?$name\\s*=\\s*([0-9]+);');
}

const _text = 'lib/core/text/text_limits.dart';
const _service = 'lib/features/money/domain/service_item.dart';
const _drawer = 'lib/features/money/domain/till_drawer_rules.dart';
const _board = 'lib/features/money/domain/till_board_bounds.dart';
const _boardC = 'firmware/till/main/board_layout.h';

const _mirrors = <Mirror>[
  // The note beside a room's reservation, as its field counts it and as the server refuses it.
  Mirror('_noteMax (reserve_session_room_once)', 'lib/features/sessions/presentation/session_room_reserve_sheet.dart',
      '_noteMax', r'char_length\(v_note\) > (\d+) then[^;]*the note is longer than'),
  Mirror('counterSlipReferenceMaxLength (counter_receipt_end_v1)', 'lib/features/money/domain/counter_hanging.dart', 'counterSlipReferenceMaxLength',
      r'char_length\(v_ref\) not between 1 and (\d+)'),
  // #4448 -- the till layout's bounds, the same in the app's validation and the server's (0959).
  Mirror('tillLayoutMaxGridSide (till_layout_max_grid_side())', 'lib/features/money/domain/till_layout.dart', 'tillLayoutMaxGridSide',
      r'function public\.till_layout_max_grid_side\(\)[^$]*\$fn\$\s*select\s+(\d+)\s*\$fn\$', migration: '0959'),
  Mirror('tillLayoutMaxBytes (till_layout_max_bytes())', 'lib/features/money/domain/till_layout.dart', 'tillLayoutMaxBytes',
      r'function public\.till_layout_max_bytes\(\)[^$]*\$fn\$\s*select\s+(\d+)\s*\$fn\$', migration: '0959'),
  // #4452 -- what a till board draws of a published layout: the app says it before the board refuses it.
  Mirror('TillBoardBounds.maxPages (BL_MAX_PAGES)', _board, 'maxPages', r'#define BL_MAX_PAGES (\d+)', source: _boardC),
  Mirror('TillBoardBounds.maxKeys (BL_MAX_CELLS)', _board, 'maxKeys', r'#define BL_MAX_CELLS (\d+)', source: _boardC),
  Mirror('TillBoardBounds.maxGridSide (BL_MAX_GRID)', _board, 'maxGridSide', r'#define BL_MAX_GRID (\d+)', source: _boardC),
  Mirror('MemberNoteRules.maxLength (0089)', 'lib/features/workspace/domain/member_note.dart', 'maxLength',
      r'length\(btrim\(body\)\) between 1 and (\d+)', migration: '0089'),
  Mirror('StatusTextRules.maxLength (0029)', 'lib/features/profile/domain/profile.dart', 'maxLength',
      r'char_length\(status_text\) <= (\d+)'),
  Mirror('ServiceLimits.minMinutes (0711)', _service, 'minMinutes', r'duration_minutes between (\d+) and \d+'),
  Mirror('ServiceLimits.maxMinutes (0711)', _service, 'maxMinutes', r'duration_minutes between \d+ and (\d+)'),
  Mirror('ServiceLimits.descriptionMaxLength (0711)', _service, 'descriptionMaxLength', r'char_length\(description\) <= (\d+)'),
  Mirror('ServiceLimits.categoryMaxLength (0711)', _service, 'categoryMaxLength', r'char_length\(category\) between 1 and (\d+)'),
  Mirror('kTillNameMaxLength (0907)', _drawer, 'kTillNameMaxLength', r'name text not null check \(char_length\(btrim\(name\)\) between 1 and (\d+)\)',
      migration: '0907'),
  // #4514 -- a business's own cash reason is a name of at most this many characters; a difference names a reason. #4554:
  // the column keeps an old setting's longer words, so the bound a typed name meets is the save's (1056).
  Mirror('kCashReasonNameMaxLength (1056)', 'lib/features/money/domain/cash_reason.dart', 'kCashReasonNameMaxLength',
      r'if v_name is null or char_length\(v_name\) > (\d+) then', migration: '1056'),
  // #4530 -- a till category's name is at most this many characters, checked before the save.
  Mirror('kTillCategoryNameMaxLength (1019)', 'lib/features/money/domain/till_category.dart', 'kTillCategoryNameMaxLength',
      r'name text not null check \(char_length\(btrim\(name\)\) between 1 and (\d+)\)', migration: '1019'),
  // #4668 -- the note of a loss: the app refuses a longer one under its field, the table refuses it whatever door is used.
  Mirror('kStockLossNoteMaxLength (1082)', 'lib/features/stock/domain/stock_operations.dart', 'kStockLossNoteMaxLength',
      r'char_length\(loss_note\) between 1 and (\d+)', migration: '1082'),
  // #3556 -- the app refuses a selection over the payment function's limit before anything is sent.
  Mirror('maxClaimedInvoices (create-payment-order)', 'lib/features/money/domain/payment_claims.dart',
      'maxClaimedInvoices', r'export const MAX_CLAIMED_INVOICES = (\d+);',
      source: 'supabase/functions/create-payment-order/request.ts'),
  // #4318 -- the public services a public page carries.
  Mirror('publicPageServiceLimit (public_page_service_limit())', 'lib/features/money/domain/public_page.dart',
      'publicPageServiceLimit', r'function public\.public_page_service_limit\(\)[^$]*\$\$\s*select\s+(\d+)\s*\$\$'),
  // #4420 -- a customer id an accounting export refuses when longer than the target's field.
  Mirror('Sage contact reference (accounting_sage.ts)', 'lib/features/money/domain/accounting_targets_sage.dart',
      '_contactReferenceLength', r'export const CONTACT_REFERENCE_LENGTH = (\d+);',
      source: 'supabase/functions/_shared/accounting_sage.ts'),
  Mirror('Business Central party number (accounting_business_central.ts)',
      'lib/features/money/domain/accounting_targets_business_central.dart', '_partyNumberLength',
      r'export const PARTY_NUMBER_LENGTH = (\d+);', source: 'supabase/functions/_shared/accounting_business_central.ts'),
  // #4420 -- a text field's width is the server's cap on the same text.
  Mirror('TextLimits.addressRegion (0785)', _text, 'addressRegion', r"subdivision ~ '\^\[A-Z0-9-\]\{0,(\d+)\}\$'", migration: '0785'),
  Mirror('TextLimits.profileAddress (0060)', _text, 'profileAddress', r'check \(char_length\(address\) <= (\d+)\)', migration: '0060'),
  Mirror('TextLimits.moveEndReason (1513)', _text, 'moveEndReason', r'char_length\(v_reason\) not between 3 and (\d+) then', migration: '1513'),
  Mirror('TextLimits.reservationDeletionReason (0121)', _text, 'reservationDeletionReason', r"'reason', left\(coalesce\(p_reason, ''\), (\d+)\)", migration: '0121'),
  Mirror('TextLimits.instanceGrantReason (0360)', _text, 'instanceGrantReason', r'length\(v_reason\) > (\d+) then', migration: '0360'),
  Mirror('TextLimits.rightsRequestDetails (0327)', _text, 'rightsRequestDetails', r"details text not null default '' check \(char_length\(details\) <= (\d+)\)", migration: '0327'),
  Mirror('TextLimits.privacyIncidentNote (0666)', _text, 'privacyIncidentNote', r'if length\(v_note\) > (\d+) then', migration: '0666'),
  Mirror('TextLimits.accessoryName (0022)', _text, 'accessoryName', r'name text not null check \(char_length\(name\) between 1 and (\d+)\)', migration: '0022'),
  Mirror('TextLimits.conversationGroupTitle (0384)', _text, 'conversationGroupTitle', r'p_title is null or char_length\(btrim\(p_title\)\) not between 1 and (\d+)', migration: '0384'),
  Mirror('TextLimits.publicPageField (0812)', _text, 'publicPageField', r"length\(v #>> '\{\}'\)>(\d+)", migration: '0812'),
  Mirror('TextLimits.lotCode (0747)', _text, 'lotCode', r"lot_code text not null default '' check \(char_length\(lot_code\) <= (\d+)\)", migration: '0747'),
  Mirror('TextLimits.dunningHoldNote (0331)', _text, 'dunningHoldNote', r"note text not null default '' check \(char_length\(note\) <= (\d+)\)", migration: '0331'),
  Mirror('TextLimits.refundNote (0181)', _text, 'refundNote', r"'note', left\(coalesce\(p_note, ''\), (\d+)\)", migration: '0181'),
  Mirror('TextLimits.quoteSetAsideReason (1566)', _text, 'quoteSetAsideReason', r'char_length\(set_aside_reason\) between 1 and (\d+)', migration: '1566'),
  Mirror('TextLimits.salesOrderCancelReason (1115)', _text, 'salesOrderCancelReason', r"cancel_reason text not null default '' check \(char_length\(cancel_reason\) <= (\d+)\)", migration: '1115'),
  Mirror('TextLimits.writeOffReason (0144)', _text, 'writeOffReason', r"'reason', left\(coalesce\(p_reason, ''\), (\d+)\)", migration: '0144'),
  Mirror('TextLimits.vatExemptionReason (0182)', _text, 'vatExemptionReason', r"vat_exemption_reason = left\(coalesce\(p_reason, ''\), (\d+)\)", migration: '0182'),
  Mirror('TextLimits.einvoiceRejectReason (0415)', _text, 'einvoiceRejectReason', r'char_length\(v_reason\) not between 1 and (\d+)', migration: '0415'),
  Mirror('TextLimits.periodReopenReason (0504)', _text, 'periodReopenReason', r'reopen_reason = left\(v_reason, (\d+)\)', migration: '0504'),
  Mirror('TextLimits.supplierName (0458)', _text, 'supplierName', r'check \(char_length\(btrim\(name\)\) between 1 and (\d+)\)', migration: '0458'),
  Mirror('TextLimits.supplierNumber (0458)', _text, 'supplierNumber', r'char_length\(supplier_number\) between 1 and (\d+)', migration: '0458'),
  Mirror('TextLimits.supplierTaxIdEntered (0789)', _text, 'supplierTaxIdEntered', r'tax_id_entered = left\(v_entered, (\d+)\)', migration: '0789'),
  Mirror('TextLimits.supplierStreet (0458)', _text, 'supplierStreet', r'char_length\(street\) <= (\d+)', migration: '0458'),
  Mirror('TextLimits.supplierPostalCode (0458)', _text, 'supplierPostalCode', r'char_length\(postal_code\) <= (\d+)', migration: '0458'),
  Mirror('TextLimits.supplierCity (0458)', _text, 'supplierCity', r'char_length\(city\) <= (\d+)', migration: '0458'),
  Mirror('TextLimits.supplierContact (0458)', _text, 'supplierContact', r'char_length\(contact\) <= (\d+)', migration: '0458'),
  Mirror('TextLimits.bankAccountHolder (0458)', _text, 'bankAccountHolder', r'char_length\(account_holder\) <= (\d+)', migration: '0458'),
  Mirror('TextLimits.bankIban (0458)', _text, 'bankIban', r'char_length\(iban\) <= (\d+)', migration: '0458'),
  Mirror('TextLimits.bankBic (0458)', _text, 'bankBic', r'char_length\(bic\) <= (\d+)', migration: '0458'),
  Mirror('TextLimits.purchaseReference (0590)', _text, 'purchaseReference', r"left\(coalesce\(p_payload ->> 'original_reference', ''\), (\d+)\)", migration: '0590'),
  Mirror('TextLimits.purchaseLineDescription (0461)', _text, 'purchaseLineDescription', r"description text not null default '' check \(char_length\(description\) <= (\d+)\)", migration: '0461'),
  Mirror('TextLimits.purchaseRejectReason (0468)', _text, 'purchaseRejectReason', r'decision_reason = left\(btrim\(p_reason\), (\d+)\)', migration: '0468'),
  Mirror('TextLimits.allocationReverseReason (0468)', _text, 'allocationReverseReason', r'v_ledger, left\(btrim\(p_reason\), (\d+)\)', migration: '0468'),
  Mirror('TextLimits.paymentReference (0468)', _text, 'paymentReference', r"left\(coalesce\(p_reference, ''\), (\d+)\)", migration: '0468'),
  Mirror('TextLimits.orderRecipientEmail (0681)', _text, 'orderRecipientEmail', r'char_length\(recipient_email\) <= (\d+)', migration: '0681'),
  Mirror('TextLimits.orderNote (0681)', _text, 'orderNote', r"left\(coalesce\(p_payload ->> 'note', ''\), (\d+)\)", migration: '0681'),
  Mirror('TextLimits.orderLineDescription (0681)', _text, 'orderLineDescription', r'left\(v_desc, (\d+)\)', migration: '0681'),
  Mirror('TextLimits.orderCancelReason (0681)', _text, 'orderCancelReason', r"v_reason = '' or char_length\(v_reason\) > (\d+)", migration: '0681'),
  Mirror('TextLimits.goodsReceiptNote (0684)', _text, 'goodsReceiptNote', r"left\(btrim\(coalesce\(p_note, ''\)\), (\d+)\)", migration: '0684'),
  Mirror('TextLimits.goodsReceiptRejectionReason (1152)', _text, 'goodsReceiptRejectionReason',
      r"left\(btrim\(coalesce\(e ->> 'rejection_reason', ''\)\), (\d+)\)", migration: '1152'),
  Mirror('TextLimits.purchaseHoldReleaseReason (1152)', _text, 'purchaseHoldReleaseReason',
      r'release_reason = left\(btrim\(p_reason\), (\d+)\)', migration: '1152'),
  Mirror('TextLimits.mailSenderEmail (0730)', _text, 'mailSenderEmail', r'char_length\(v_email\) > (\d+)', migration: '0730'),
  Mirror('TextLimits.mailSenderName (0730)', _text, 'mailSenderName', r'char_length\(v_name\) > (\d+)', migration: '0730'),
  Mirror('TextLimits.mailApiKey (0730)', _text, 'mailApiKey', r"\{8,(\d+)\}\$'", migration: '0730'),
  Mirror('TextLimits.leasePremises (0474)', _text, 'leasePremises', r'premises text not null check \(char_length\(btrim\(premises\)\) between 1 and (\d+)\)', migration: '0474'),
  Mirror('TextLimits.leaseIndexationNote (0474)', _text, 'leaseIndexationNote', r'char_length\(indexation_note\) <= (\d+)', migration: '0474'),
  Mirror('TextLimits.leaseNoticeReason (0474)', _text, 'leaseNoticeReason', r'termination_reason = left\(btrim\(p_reason\), (\d+)\)', migration: '0474'),
  Mirror('TextLimits.leaseTermLabel (0474)', _text, 'leaseTermLabel', r"label text not null default '' check \(char_length\(label\) <= (\d+)\)", migration: '0474'),
  Mirror('TextLimits.commitmentReverseReason (0479)', _text, 'commitmentReverseReason', r'left\(btrim\(p_reason\), (\d+)\)', migration: '0479'),
  Mirror('TextLimits.equipmentName (0491)', _text, 'equipmentName', r'left\(v_description, (\d+)\)', migration: '0491'),
  Mirror('TextLimits.assetDecisionBasis (0491)', _text, 'assetDecisionBasis', r'decision_basis = left\(v_basis, (\d+)\)', migration: '0491'),
  Mirror('TextLimits.externalAssetId (0491)', _text, 'externalAssetId', r"external_asset_id = left\(btrim\(coalesce\(p_external_asset_id, ''\)\), (\d+)\)", migration: '0491'),
  Mirror('TextLimits.valuationSourceSystem (0500)', _text, 'valuationSourceSystem', r'source_system[^,]*between 1 and (\d+)', migration: '0500'),
  Mirror('TextLimits.valuationSourceReference (0500)', _text, 'valuationSourceReference', r'char_length\(source_reference\) <= (\d+)', migration: '0500'),
  Mirror('TextLimits.valuationConfirmReason (0500)', _text, 'valuationConfirmReason', r"reason text not null default '' check \(char_length\(reason\) <= (\d+)\)", migration: '0500'),
  Mirror('TextLimits.accountingConnectionName (0595)', _text, 'accountingConnectionName', r'char_length\(display_name\) <= (\d+)', migration: '0595'),
  Mirror('TextLimits.accountingTenant (0595)', _text, 'accountingTenant', r'char_length\(remote_tenant_id\) <= (\d+)', migration: '0595'),
  Mirror('TextLimits.accountingRemoteCode (0595)', _text, 'accountingRemoteCode', r'char_length\(remote_code\) <= (\d+)', migration: '0595'),
  Mirror('TextLimits.accountingRemoteId (0595)', _text, 'accountingRemoteId', r'char_length\(remote_id\) <= (\d+)', migration: '0595'),
  Mirror('TextLimits.accountingRemoteName (0595)', _text, 'accountingRemoteName', r'char_length\(remote_name\) <= (\d+)', migration: '0595'),
  Mirror('TextLimits.documentTitle (0099)', _text, 'documentTitle', r'title text not null check \(char_length\(title\) between 1 and (\d+)\)', migration: '0099'),
  Mirror('TextLimits.inviteCode (0051)', _text, 'inviteCode', r'\^\[A-Z0-9\]\{4,(\d+)\}\$', migration: '0051'),
  Mirror('TextLimits.lexiconTerm (0223)', _text, 'lexiconTerm', r'length\(p_text\) > (\d+)', migration: '0223'),
  Mirror('TextLimits.applicationMessage (0303)', _text, 'applicationMessage', r'char_length\(btrim\(p_body\)\) not between 1 and (\d+)', migration: '0303'),
  Mirror('TextLimits.accountMessage (0388)', _text, 'accountMessage', r'length\(btrim\(p_body\)\) not between 1 and (\d+)', migration: '0388'),
  Mirror('TextLimits.applicationComment (0303)', _text, 'applicationComment', r'char_length\(p_comment\)>(\d+)', migration: '0303'),
  Mirror('TextLimits.conversationDescription (0383)', _text, 'conversationDescription', r"description = left\(btrim\(coalesce\(p_description, ''\)\), (\d+)\)", migration: '0383'),
  Mirror('TextLimits.workspaceSymbol (0397)', _text, 'workspaceSymbol', r'\[\[:alnum:\]\]\{1,(\d+)\}\$', migration: '0397'),
  Mirror('TextLimits.organisationName (0775)', _text, 'organisationName', r"length\(btrim\(coalesce\(p_name, ''\)\)\) not between 1 and (\d+)", migration: '0775'),
  Mirror('TextLimits.allocationRuleBasis (0531)', _text, 'allocationRuleBasis', r'basis text not null check \(char_length\(btrim\(basis\)\) between 1 and (\d+)\)', migration: '0531'),
  Mirror('TextLimits.projectTimeWords (project_entries.label)', _text, 'projectTimeWords',
      r'label text not null check\(length\(trim\(label\)\) between 1 and (\d+)\)', migration: '1155'),
  Mirror('TextLimits.declineReason (decline_event_v1)', _text, 'declineReason', r'char_length\(v_words\) > (\d+)', migration: '1407'),
  // the widths of a project's task, as its form counts them and its table refuses them
  Mirror('TextLimits.projectTaskTitle (project_tasks.title)', _text, 'projectTaskTitle',
      r'title text not null check\(length\(trim\(title\)\) between 1 and (\d+)\)', migration: '1360'),
  Mirror('TextLimits.projectTaskPhase (project_tasks.phase)', _text, 'projectTaskPhase',
      r"phase text not null default '' check\(length\(phase\)<=(\d+)\)"),
  Mirror('BiSavedView.maxName (0588)', 'lib/features/workspace/domain/bi_saved_view.dart', 'maxName',
      r'char_length\(btrim\(p_name\)\) not between 1 and (\d+)', migration: '0588'),
  // A notice of withdrawal: the person's own words, and the note the business sends with its answer.
  Mirror('withdrawalStatementMaxLength', 'lib/features/money/domain/withdrawal_notices.dart', 'withdrawalStatementMaxLength',
      r"statement text not null default '' check \(char_length\(statement\) <= (\d+)\)"),
  Mirror('withdrawalNoteMaxLength', 'lib/features/money/domain/withdrawal_notices.dart', 'withdrawalNoteMaxLength',
      r"char_length\(v_note\) > (\d+) or \(p_action in \('decline', 'by_hand'\)"),
  // #4420 -- a paged read asks for the server's largest page.
  Mirror('PageSizes.templateSearchMax (0283)', 'lib/core/data/page_sizes.dart', 'templateSearchMax',
      r'least\(greatest\(coalesce\(p_limit, 25\), 1\), (\d+)\)', migration: '0283'),
  Mirror('PageSizes.stockPageMax (0833)', 'lib/core/data/page_sizes.dart', 'stockPageMax',
      r'p_limit < 1 or p_limit > (\d+)', migration: '0833'),
  // #4570 -- a form stops where the column's check would refuse the save.
  Mirror('TextLimits.vatRateLabel (0072)', _text, 'vatRateLabel',
      r'label text not null check \(char_length\(label\) between 1 and (\d+)\)', migration: '0072'),
  Mirror('TextLimits.houseName (0001)', _text, 'houseName',
      r'name text not null check \(char_length\(name\) between 1 and (\d+)\)', migration: '0001'),
  // #4571 -- a series' end is offered no later than create_series accepts.
  Mirror('BookingPolicies.defaultMaxSeriesDays (0079)', 'lib/features/workspace/domain/booking_policies.dart',
      'defaultMaxSeriesDays', r"coalesce\(\(v_rules->>'max_series_days'\)::int, (\d+)\)", migration: '0079'),
  // #1870 -- the exact range of an amount, on the edge money boundary.
  Mirror('maxSafeMinor (money.ts)', 'packages/deskilo_money_kernel/lib/src/accounting_amount.dart', 'maxSafeMinor',
      r'MAX_SAFE_MINOR = (\d+)n;', source: 'supabase/functions/_shared/money.ts'),
  // #2833 -- the party a public price holds for, the check of 1142 on services
  Mirror('ServiceOfferLimits.maxPartySize (1142)', _serviceOffer, 'maxPartySize',
      r'offer_party_size between 1 and (\d+)', migration: '1142'),
  // #3630 -- how a service is offered as a session, the checks of 1065 on services
  Mirror('ServiceSessionFacts.maxUsualCapacity (1065)', _serviceSession, 'maxUsualCapacity',
      r'usual_capacity int check \(usual_capacity between 1 and (\d+)\)', migration: '1065'),
  Mirror('ServiceSessionFacts.labelMaxLength (1065)', _serviceSession, 'labelMaxLength',
      r'level text check \(char_length\(btrim\(level\)\) between 1 and (\d+)\)', migration: '1065'),
  // #4355 -- what an adjustment or a correction of a fee statement says, the check of 1327
  Mirror('feeLabelMaxLength (1327)', 'lib/features/sessions/domain/session_fee_port.dart', 'feeLabelMaxLength',
      r'label text check \(char_length\(btrim\(label\)\) between 1 and (\d+)\)', migration: '1327'),
  // #3630 -- a room's and a practitioner's bounds, the checks of 1065
  Mirror('SessionResourceLimits.nameMaxLength (1065)', _sessions, 'nameMaxLength',
      r'name text not null check \(char_length\(btrim\(name\)\) between 1 and (\d+)\)', migration: '1065'),
  Mirror('SessionResourceLimits.kindMaxLength (1065)', _sessions, 'kindMaxLength',
      r'kind text check \(char_length\(btrim\(kind\)\) between 1 and (\d+)\)', migration: '1065'),
  Mirror('SessionResourceLimits.publicLinesMaxLength (1065)', _sessions, 'publicLinesMaxLength',
      r"public_lines text not null default '' check \(char_length\(public_lines\) <= (\d+)\)", migration: '1065'),
  Mirror('SessionResourceLimits.travelMinutesMax', _sessions, 'travelMinutesMax',
      r'session_practitioner_travel_minutes check \(minutes between 1 and (\d+)\)'),
  Mirror('SessionResourceLimits.maxCapacity (1065)', _sessions, 'maxCapacity',
      r'capacity int not null default 1 check \(capacity between 1 and (\d+)\)', migration: '1065'),
  // #4803 -- the smallest room, the lower bound of the same check
  Mirror('SessionResourceLimits.minCapacity (1065)', _sessions, 'minCapacity',
      r'capacity int not null default 1 check \(capacity between (\d+) and \d+\)', migration: '1065'),
  // #4803 -- how many weeks ahead the sessions are made (1074)
  Mirror('TimetableLimits.minWeeksAhead (1074)', _timetable, 'minWeeksAhead',
      r'generate_weeks_ahead int not null check \(generate_weeks_ahead between (\d+) and \d+\)', migration: '1074'),
  Mirror('TimetableLimits.maxWeeksAhead (1074)', _timetable, 'maxWeeksAhead',
      r'generate_weeks_ahead int not null check \(generate_weeks_ahead between \d+ and (\d+)\)', migration: '1074'),
  // #3631 -- a timetable entry's bounds, the checks of 1074
  Mirror('TimetableLimits.maxCapacity (1074)', _timetable, 'maxCapacity',
      r'capacity int not null check \(capacity between 1 and (\d+)\)', migration: '1074'),
  Mirror('TimetableLimits.minDurationMinutes (1074)', _timetable, 'minDurationMinutes',
      r'duration_minutes int not null check \(duration_minutes between (\d+) and \d+\)', migration: '1074'),
  Mirror('TimetableLimits.maxDurationMinutes (1074)', _timetable, 'maxDurationMinutes',
      r'duration_minutes int not null check \(duration_minutes between \d+ and (\d+)\)', migration: '1074'),
  // a course of a timetable entry: the checks of 1323
  Mirror('TimetableCourseLimits.maxTitle (1323)', _course, 'maxTitle',
      r'coalesce\(char_length\(v_title\), 0\) not between 1 and (\d+)', migration: '1323'),
  Mirror('TimetableCourseLimits.minOccurrences (1323)', _course, 'minOccurrences',
      r'coalesce\(v_occurrences, 0\) not between (\d+) and \d+', migration: '1323'),
  Mirror('TimetableCourseLimits.maxOccurrences (1323)', _course, 'maxOccurrences',
      r'coalesce\(v_occurrences, 0\) not between \d+ and (\d+)', migration: '1323'),
  Mirror('PurchaseOrderLimits.maxLines (0681)', _order, 'maxLines',
      r"jsonb_array_length\(p_payload -> 'lines'\) not between 1 and (\d+)"),
  Mirror('PurchaseOrderLimits.maxQuantity (0681)', _order, 'maxQuantity',
      r'quantity numeric not null check \(quantity > 0 and quantity <= (\d+)\)', migration: '0681'),
  // the scale of a stored quantity: the stock ledger's numeric(18, 6)
  Mirror('exactQuantityScale (0847)', 'packages/deskilo_money_kernel/lib/src/exact_quantity.dart',
      'exactQuantityScale', r'loaded numeric\(18, (\d+)\)', migration: '0847'),
  // #5255 -- the note a practitioner sends with a request for a substitute
  Mirror('substituteNoteMaxLength (1221)', 'lib/features/sessions/domain/session_substitute.dart',
      'substituteNoteMaxLength', r'char_length\(v_note\) > (\d+)', migration: '1221'),
  // #5253 -- the logistical note a session keeps
  Mirror('sessionNoteMaxLength (1230)', 'lib/features/sessions/domain/session_note.dart',
      'sessionNoteMaxLength', r'char_length\(body\) between 1 and (\d+)', migration: '1230'),
];

const _order = 'lib/features/money/domain/purchase_order.dart';
const _sessions = 'lib/features/sessions/domain/session_resources.dart';
const _serviceSession = 'lib/features/money/domain/service_session_facts.dart';
const _serviceOffer = 'lib/features/money/domain/service_offer_terms.dart';
const _timetable = 'lib/features/sessions/domain/session_timetable.dart';
const _course = 'lib/features/sessions/domain/timetable_course.dart';

final _tsBound = RegExp(r'^\s*(?:export\s+)?const\s+(MAX_\w+|\w+_LIMIT)\s*=\s*[0-9]');

/// The TypeScript bound constants of [source] with no `// not-mirrored:` marker on their line or above.
List<String> unlistedTsBounds(String source) {
  final lines = source.split('\n');
  return [
    for (var i = 0; i < lines.length; i++)
      if (_tsBound.firstMatch(lines[i]) case final m?
          when !lines[i].contains('not-mirrored:') && !(i > 0 && lines[i - 1].contains('not-mirrored:')))
        m.group(1)!,
  ];
}

/// RATCHET: numeric bound constants of `lib/` with no mirror row and no `// not-mirrored:` marker.
/// Only falls: give a constant its row (its SQL source), or the marker with the reason it has none.
const _unlistedBudget = 11;

final _bound = RegExp(
  r'^\s*(?:static\s+)?const\s+(?:int|double|num)\s+(\w+)\s*=\s*([0-9][0-9_.]*);',
);
// a bound is a count the server may also check: a length, a size in bytes or rows, a number of lines, items or
// pages, a quantity, a span of minutes or days (a width or a scale of the screen is the app's own)
final _boundName = RegExp(
  r'((^max|Max).*(Length|Chars|Bytes|Rows|Count|Lines|Items|Entries|Pages|Minutes|Days|Quantity|Size)|Limits?$|Limit[A-Z0-9])',
);
final _limitsClass = RegExp(r'^(?:abstract final |final |abstract )?class \w*Limits\b');

/// The `(name, line)` of the bound-like numeric constants of [source] without a marker.
List<(String, int)> unlistedBounds(String source) {
  final lines = source.split('\n');
  final out = <(String, int)>[];
  var inLimits = false;
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (_limitsClass.hasMatch(line)) inLimits = true;
    if (inLimits && line == '}') inLimits = false;
    final m = _bound.firstMatch(line);
    if (m == null) continue;
    if (!inLimits && !_boundName.hasMatch(m.group(1)!)) continue;
    final marked = line.contains('not-mirrored:') ||
        (i > 0 && lines[i - 1].contains('not-mirrored:'));
    if (!marked) out.add((m.group(1)!, i + 1));
  }
  return out;
}

int _number(String text, Pattern pattern, String what) {
  final m = pattern.matchAsPrefix(text) ?? pattern.allMatches(text).firstOrNull;
  expect(m, isNotNull, reason: '$what: the pattern $pattern finds nothing');
  return int.parse(m!.group(1)!);
}

void main() {
  test('a bound constant with no row and no marker is seen', () {
    expect(unlistedBounds('abstract final class FooLimits {\n  static const int cap = 5;\n}\n'), [('cap', 2)]);
    expect(unlistedBounds('const int maxRows = 100;'), [('maxRows', 1)]);
    expect(unlistedBounds('// not-mirrored: a UI choice\nconst int maxRows = 100;'), isEmpty);
    expect(unlistedBounds('const int maxRows = 100; // not-mirrored: a UI choice'), isEmpty);
    expect(unlistedBounds('const int pageSize = 20;'), isEmpty);
    expect(unlistedBounds('class Other {\n  static const int cap = 5;\n}'), isEmpty);
  });

  test('every mirrored bound equals its SQL source', () {
    final all = sqlFiles('supabase/migrations').reversed.toList();
    for (final m in _mirrors) {
      final migrations = m.migration == null
          ? all
          : all.where((f) => f.uri.pathSegments.last.startsWith('${m.migration}_')).toList();
      final dart = _number(File(m.dartFile).readAsStringSync(), m.dart, m.label);
      File? source = m.source == null ? null : File(m.source!);
      for (final f in source == null ? migrations : const <File>[]) {
        if (RegExp(m.sql).hasMatch(f.readAsStringSync())) {
          source = f;
          break;
        }
      }
      expect(source, isNotNull, reason: '${m.label}: no migration states ${m.sql}');
      final sql = _number(source!.readAsStringSync(), RegExp(m.sql), m.label);
      expect(dart, sql, reason: '${m.label}: Dart $dart, SQL $sql (${source.uri.pathSegments.last})');
    }
  });

  test('a mirror row names a constant that exists', () {
    for (final m in _mirrors) {
      expect(m.dart.hasMatch(File(m.dartFile).readAsStringSync()), isTrue, reason: m.label);
    }
  });

  test('a TypeScript bound with no marker is seen', () {
    expect(unlistedTsBounds('export const MAX_PAGES = 10;\nconst PAGE_LIMIT = 5;'), ['MAX_PAGES', 'PAGE_LIMIT']);
    expect(unlistedTsBounds('export const MAX_PAGES = 10; // not-mirrored: a run budget'), isEmpty);
    expect(unlistedTsBounds('export const MAX_BODY_BYTES = MAIL_BODY_MAX_BYTES;'), isEmpty);
  });

  test('every TypeScript bound of an edge function is a row or says why it has none', () {
    // every TypeScript row names its constant (`NAME = (\d+)`), whatever the name's shape; each pair is
    // compared with its source by the test above
    final mirrored = <String>{};
    // a C row (the till board's defines) is compared above; only the edge functions' rows name a TypeScript constant
    for (final m in _mirrors.where((m) => m.source?.endsWith('.ts') ?? false)) {
      final constant = RegExp(r'([A-Z][A-Z0-9_]+) =').firstMatch(m.sql)?.group(1);
      expect(constant, isNotNull, reason: '${m.label}: the row\'s pattern names no TypeScript constant (NAME = ...)');
      mirrored.add('${m.source}:$constant');
    }
    final unlisted = [
      for (final f in filesWithExtension('supabase/functions', '.ts', recursive: true))
        if (!f.path.endsWith('_test.ts'))
          for (final name in unlistedTsBounds(f.readAsStringSync()))
            if (!mirrored.contains('${f.path.replaceAll('\\', '/')}:$name')) '${f.path}: $name',
    ];
    expect(unlisted, isEmpty, reason: 'give it a row in _mirrors, or a // not-mirrored: <why> marker');
  });

  test('the unlisted bound constants only fall', () {
    var unlisted = 0;
    final shown = <String>[];
    for (final f in handWrittenDartFiles('lib')) {
      final path = f.path.replaceAll('\\', '/');
      for (final (name, line) in unlistedBounds(f.readAsStringSync())) {
        if (_mirrors.any((m) => m.dartFile == path && m.name == name)) continue;
        unlisted++;
        if (shown.length < 25) shown.add('$path:$line $name');
      }
    }
    expect(unlisted, lessThanOrEqualTo(_unlistedBudget), reason: 'give it a row or a // not-mirrored: marker:\n${shown.join('\n')}');
    expect(unlisted, _unlistedBudget, reason: 'it fell: lower _unlistedBudget to $unlisted');
  });
}
