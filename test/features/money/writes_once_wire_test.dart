// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The id of ten more requests as it crosses the wire: the server knows a repeat by it. A new draft carries its id, a draft
// that is there is named by its own.
import 'dart:convert';

import 'package:deskilo/features/money/data/supabase_customer_order_repository.dart';
import 'package:deskilo/features/money/data/supabase_customer_quote_repository.dart';
import 'package:deskilo/features/money/data/supabase_invoice_commands.dart';
import 'package:deskilo/features/money/data/supabase_member_account_commands.dart';
import 'package:deskilo/features/money/data/supabase_standalone_invoice_commands.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/profile/data/supabase_profile_repository.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/workspace/data/supabase_workspace_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _saved = {'revision': 1, 'version': 1, 'missing': <String>[], 'lines': <Object>[]};

const _answers = <String, Object?>{
  'save_customer_order_draft_v1': {..._saved, 'order_id': 'o-1'},
  'save_customer_quote_draft_v1': {..._saved, 'quote_id': 'q-1'},
  'save_standalone_invoice_draft_v1': {..._saved, 'draft_id': 'd-1'},
  'create_managed_member': 'm-1',
  'record_invoice_reminder': null,
  'request_role_change': 'e-1',
  'request_subscription_change': {'pending': false, 'state': 'applied'},
  'request_usage_record_delete': 'e-2',
  'record_privacy_incident': 2,
};

void main() {
  late SupabaseClient client;
  late Map<String, Map<String, Object?>> sent;

  setUp(() {
    sent = {};
    client = SupabaseClient(
      'https://canonical.example',
      'test-key',
      httpClient: MockClient((request) async {
        final name = request.url.pathSegments.last;
        sent[name] = (jsonDecode(request.body) as Map).cast<String, Object?>();
        return http.Response(
          jsonEncode(_answers[name]),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);
  });

  Object? idOf(String function) => sent[function]!['p_request_id'];

  test('a new draft is saved under its request, a later save names the draft alone', () async {
    final orders = SupabaseCustomerOrderRepository(client);
    final quotes = SupabaseCustomerQuoteRepository(client);
    final invoices = SupabaseStandaloneInvoiceCommands(client);
    const order = OrderDraftInput(subjectId: 'c-1', lines: [], requestId: 'r-1');
    const quote = QuoteDraftInput(subjectId: 'c-1', lines: [], requestId: 'r-2');
    final invoice = StandaloneDraft(
      subjectMemberId: 'c-1',
      serviceDate: DateTime(2026, 12),
      dueOn: DateTime(2026, 12, 31),
      lines: const [],
      requestId: 'r-3',
    );

    await orders.saveDraft('ws-1', input: order);
    await quotes.saveDraft('ws-1', input: quote);
    final draft = await invoices.saveDraft(workspaceId: 'ws-1', draft: invoice);
    expect(idOf('save_customer_order_draft_v1'), 'r-1');
    expect(idOf('save_customer_quote_draft_v1'), 'r-2');
    expect(idOf('save_standalone_invoice_draft_v1'), 'r-3');

    await orders.saveDraft('ws-1', input: order, orderId: 'o-1', expectedVersion: 1);
    await quotes.saveDraft('ws-1', input: quote, quoteId: 'q-1', expectedVersion: 1);
    await invoices.saveDraft(workspaceId: 'ws-1', draft: invoice.on(draft));
    for (final MapEntry(key: name, value: params) in sent.entries) {
      expect(params, isNot(contains('p_request_id')), reason: name);
    }
    expect(sent['save_standalone_invoice_draft_v1']!['p_draft_id'], 'd-1');
  });

  test('a member without an account, a role change and a share', () async {
    final workspaces = SupabaseWorkspaceRepository(client);
    await workspaces.createManagedMember('ws-1', const PersonalInfo(lastName: 'Vogt'), requestId: 'r-1');
    expect(idOf('create_managed_member'), 'r-1');
    await workspaces.requestRoleChange('ws-1', memberId: 'm-1', makeAdmin: true, requestId: 'r-2');
    expect(idOf('request_role_change'), 'r-2');
    await workspaces.requestMemberShare('m-1', 50, requestId: 'r-3');
    expect(idOf('request_subscription_change'), 'r-3');
    await workspaces.updateMemberSubscription('m-1', 50, requestId: 'r-4');
    expect(idOf('request_subscription_change'), 'r-4');
  });

  test('a reminder, a usage record taken away and a privacy incident', () async {
    await SupabaseInvoiceCommands(client).remindInvoice('i-1', requestId: 'r-1');
    expect(idOf('record_invoice_reminder'), 'r-1');
    await SupabaseMemberAccountCommands(client).requestUsageRecordDelete('u-1', requestId: 'r-2');
    expect(idOf('request_usage_record_delete'), 'r-2');
    final told = await SupabaseProfileRepository(client).recordPrivacyIncident(
      workspaceId: 'ws-1',
      kind: 'data_breach',
      note: 'A list was sent to the wrong person',
      requestId: 'r-3',
    );
    expect(told, 2);
    expect(idOf('record_privacy_incident'), 'r-3');
  });
}
