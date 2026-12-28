// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4164 A2 -- the billing customers over the RPCs of 0821. A server refusal
// becomes a typed [BillingCustomerRefusal]; a transport failure passes through
// untouched (a write is never retried here: the editor offers the retry).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/dk_code.dart';
import '../domain/billing_customer.dart';
import '../domain/customer_vat_number.dart';
import '../domain/sales_policy.dart';
import 'supabase_customer_address_repository.dart';
import 'supabase_customer_group_repository.dart';
import 'supabase_customer_vat_number_repository.dart';
import 'supabase_sales_policy_repository.dart';

class SupabaseBillingCustomerRepository implements BillingCustomerRepository {
  const SupabaseBillingCustomerRepository(this._client);

  final SupabaseClient _client;

  @override
  CustomerGroupRepository get groups => SupabaseCustomerGroupRepository(_client);

  @override
  CustomerAddressRepository get addresses => SupabaseCustomerAddressRepository(_client);

  @override
  CustomerVatNumberRepository get vatNumbers => SupabaseCustomerVatNumberRepository(_client);

  @override
  SalesPolicyRepository get policies => SupabaseSalesPolicyRepository(_client);

  @override
  Future<List<BillingParty>> fetch(String workspaceId, {bool includeOneTime = false}) async {
    final rows = await _asRefusal(
      () => _client.rpc<Object?>(
        'billing_customers_v1',
        // the option is sent only when asked, so the call stays the one an older server answers
        params: {'p_workspace': workspaceId, if (includeOneTime) 'p_include_one_time': true},
      ),
    );
    if (rows is! List) return const [];
    return [for (final row in rows) BillingParty.fromJson(row)];
  }

  /// Keeps the one-time customer [subjectId] as a regular one (1253).
  @override
  Future<void> keepOneTime(String workspaceId, String subjectId) => _asRefusal(
    () => _client.rpc<Object?>(
      'keep_one_time_customer_v1',
      params: {'p_workspace': workspaceId, 'p_member_id': subjectId},
    ),
  );

  @override
  Future<String> create(
    String workspaceId,
    BillingPartyDraft draft, {
    required String requestId,
    String? capacity,
  }) async {
    // #4641 -- once per request (1099): a create sent again after a lost
    // answer is answered with the first customer
    final answer = await _asRefusal(
      () => _client.rpc<Object?>(
        'billing_customer_create_once',
        params: {
          'p_workspace': workspaceId,
          'p_party': draft.toWire(),
          'p_request_id': requestId,
          'p_capacity': ?capacity,
        },
      ),
    );
    return (answer! as Map<String, Object?>)['id']! as String;
  }

  @override
  Future<void> archive(
    String workspaceId,
    String subjectId, {
    required bool archived,
    required int expectedRevision,
  }) => _asRefusal(
    () => _client.rpc<Object?>(
      'billing_customer_archive_v1',
      params: {
        'p_workspace': workspaceId,
        'p_subject': subjectId,
        'p_archived': archived,
        'p_expected_revision': expectedRevision,
      },
    ),
  );

  /// Makes the customer a member (1410), once per [requestId].
  @override
  Future<void> becomeMember(
    String workspaceId,
    String subjectId, {
    required int expectedRevision,
    required String requestId,
    bool? keepAccess,
  }) => _asRefusal(
    () => _client.rpc<Object?>(
      'billing_customer_becomes_member_v1',
      params: {
        'p_workspace': workspaceId,
        'p_subject': subjectId,
        'p_expected_revision': expectedRevision,
        'p_request_id': requestId,
        'p_keep_access': ?keepAccess,
      },
    ),
  );

  /// What is known of a member who leaves or left (1433).
  @override
  Future<FormerMemberFacts> formerMemberFacts(String workspaceId, String memberId) async => FormerMemberFacts.fromJson(
    await _asRefusal(
      () => _client.rpc<Object?>(
        'former_member_customer_facts_v1',
        params: {'p_workspace': workspaceId, 'p_member': memberId},
      ),
    ),
  );

  /// Keeps somebody who left as a customer (1433), once per [requestId].
  @override
  Future<bool> staysCustomer(
    String workspaceId,
    String memberId, {
    required int expectedRevision,
    required String requestId,
  }) async {
    final answer = await _asRefusal(
      () => _client.rpc<Object?>(
        'former_member_stays_customer_v1',
        params: {
          'p_workspace': workspaceId,
          'p_member': memberId,
          'p_expected_revision': expectedRevision,
          'p_request_id': requestId,
        },
      ),
    );
    return JsonReader.of(answer, context: 'former_member_stays_customer').isTrue('waits');
  }

  @override
  Future<BillingParty> save(
    String workspaceId,
    String subjectId,
    BillingPartyDraft draft, {
    required int expectedRevision,
    String? capacity,
  }) async {
    final row = await _asRefusal(
      () => _client.rpc<Object?>(
        'billing_party_save_v1',
        params: {
          'p_workspace': workspaceId,
          'p_subject': subjectId,
          'p_party': draft.toWire(),
          'p_expected_revision': expectedRevision,
          'p_capacity': ?capacity,
        },
      ),
    );
    return BillingParty.fromJson(row);
  }

  @override
  Future<void> setPaymentMethod(String workspaceId, String subjectId, PaymentMethod? method) => _asRefusal(
    () => _client.rpc<Object?>(
      'set_customer_payment_method_v1',
      params: {'p_workspace': workspaceId, 'p_subject': subjectId, 'p_method': method?.wireName},
    ),
  );

  /// The server's refusals of 0821, by code: the permission refusal DKN01, the
  /// assistant's DKU02, the name DKU03, the unknown subject DKU04 and the stale
  /// revision DKU05, and of 1410 the archived customer DKU17 the one met once DKU18, the
  /// open question about the access to the invoices DKU19 and the member's missing name DKN02. A link's refusals of 1048 (#4168), DKU06 and DKU07, are
  /// read with the link itself, by `BillingPartyLinkRefusal`.
  Future<T> _asRefusal<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on PostgrestException catch (e, st) {
      // trace-exempt: a refusal is rethrown typed with its cause and stack; a
      // failure that is not one passes through untouched.
      final kind = switch (e.code) {
        DkCode.dkn01 || DkCode.dku02 => BillingCustomerRefusalKind.notAllowed,
        DkCode.dku05 => BillingCustomerRefusalKind.stale,
        DkCode.dku04 => BillingCustomerRefusalKind.unknownCustomer,
        DkCode.dku03 => BillingCustomerRefusalKind.nameNeeded,
        // a member needs a name too; the same code with another detail is a failure of another kind
        DkCode.dkn02 when e.details == 'name' => BillingCustomerRefusalKind.nameNeeded,
        DkCode.dku17 => BillingCustomerRefusalKind.archived,
        DkCode.dku18 => BillingCustomerRefusalKind.metOnce,
        DkCode.dku19 => BillingCustomerRefusalKind.accessUnanswered,
        // a member who leaves and stays a customer (1433)
        DkCode.dku20 => BillingCustomerRefusalKind.notLeft,
        DkCode.dku21 => BillingCustomerRefusalKind.erased,
        // a request id that holds another create (1099)
        DkCode.dkg30 => BillingCustomerRefusalKind.other,
        // a method off the list, or sales orders switched off, for a customer's usual method (1247)
        DkCode.dkq06 || DkCode.dkq10 => BillingCustomerRefusalKind.other,
        _ => null,
      };
      if (kind == null) rethrow;
      Error.throwWithStackTrace(BillingCustomerRefusal(kind, cause: e), st);
    }
  }
}
