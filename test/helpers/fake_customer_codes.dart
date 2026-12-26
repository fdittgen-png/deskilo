// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customers' codes of a test: a list in memory, a refusal of the test's own, and what each question was.
import 'package:deskilo/features/money/domain/customer_item_code.dart';

/// The article Mugs, counted in pieces.
const mugs = CodeArticle(id: 'i-mugs', name: 'Mugs', unit: 'piece');

/// The article Beans, counted in kilograms.
const beans = CodeArticle(id: 'i-beans', name: 'Beans', unit: 'kg');

/// A code [code] of Atelier Lumi, or of another customer.
CustomerItemCode customerCode(
  String code, {
  String customerId = 'c-lumi',
  String customerName = 'Atelier Lumi',
  CodeArticle article = mugs,
  CodeVariant? variant,
  String? unit,
  bool preferred = false,
  bool perUnit = false,
  bool active = true,
}) => CustomerItemCode(
  id: 'id-$code-$customerId',
  customerId: customerId,
  customerName: customerName,
  article: article,
  variant: variant,
  unit: unit,
  code: code,
  kind: CustomerCodeKind.reference,
  preferred: preferred,
  perUnit: perUnit,
  active: active,
  revision: 3,
);

/// The port over [all]; it saves nothing but remembers what was sent.
class FakeCustomerCodes implements CustomerItemCodesPort {
  FakeCustomerCodes([List<CustomerItemCode> codes = const []]) : all = [...codes];

  final List<CustomerItemCode> all;

  /// What the next saves are refused with; null: they go through.
  Object? refusal;

  /// What a read of the list fails with; null: it answers.
  Object? unread;

  /// What each code means on a document, by the code asked; an exception is thrown.
  final Map<String, Object> meanings = {};
  final List<({Map<String, Object?> sent, String? codeId, int? revision})> saves = [];
  final List<({String customerId, String code})> asked = [];
  int reads = 0;

  @override
  Future<List<CustomerItemCode>> codes(String workspaceId, {String? customerId, String? itemId}) async {
    reads++;
    if (unread case final failure?) Error.throwWithStackTrace(failure, StackTrace.current);
    return [for (final c in all) if (c.customerId == customerId || c.article.id == itemId) c];
  }

  @override
  Future<({String id, int revision})> save(
    String workspaceId,
    CustomerItemCodeDraft draft, {
    String? codeId,
    int? expectedRevision,
    required String requestId,
  }) async {
    saves.add((sent: draft.toJson(), codeId: codeId, revision: expectedRevision));
    if (refusal case final refused?) Error.throwWithStackTrace(refused, StackTrace.current);
    return (id: codeId ?? 'id-new', revision: (expectedRevision ?? 0) + 1);
  }

  @override
  Future<CodeMeaning> resolve(String workspaceId, String customerId, String code) async {
    asked.add((customerId: customerId, code: code));
    return switch (meanings[code]) {
      final CodeMeaning meaning => meaning,
      final Object failure => Error.throwWithStackTrace(failure, StackTrace.current),
      null => CodeMeaning(code: code),
    };
  }
}
