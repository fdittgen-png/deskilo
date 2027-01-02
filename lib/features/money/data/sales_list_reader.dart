// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reads a list of sales documents a page at a time. A server that does not know the question is asked for every document whole, and
// the same page is made of them. Only that one answer leads there: a refusal, a time limit and a lost connection stay what they are.
import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart' show serverErrorCode;
import '../../../core/trace/trace_logger.dart';
import '../domain/sales_list.dart';

/// The pages of one list, of documents [W] shown as rows [R].
class SalesListReader<W, R> {
  SalesListReader({required this.function, required this.askPage, required this.askWhole, required this.pageOf});

  /// The function of the server that answers a page.
  final String function;

  /// Asks the server for a page with the parameters of [function].
  final Future<SalesListPage<R>> Function(Map<String, Object?> params) askPage;

  /// Asks for every document of a business, newest first.
  final Future<List<W>> Function(String workspaceId) askWhole;

  /// Makes the page of whole documents.
  final SalesListPage<R> Function(
    List<W> all,
    SalesListQuery query, {
    Map<String, Object?>? after,
    int limit,
    SalesListKnown known,
  })
  pageOf;

  /// Whether the server said that it does not know [function]: it is not asked again while the app is connected to it.
  bool _older = false;

  /// What an older server answered last, for the next page of it and for another question about it.
  ({String workspaceId, List<W> all})? _last;

  /// The page of [query]; see the lists' own repositories for what each part means.
  Future<SalesListPage<R>> page(
    String workspaceId,
    SalesListQuery query, {
    required Map<String, Object?>? after,
    required int limit,
    required SalesListKnown known,
    required bool fresh,
  }) async {
    if (!_older) {
      try {
        return await askPage({
          'p_workspace_id': workspaceId,
          'p_query': query.toWire(),
          'p_limit': limit,
          'p_after': ?after,
        });
      } on Object catch (e, st) {
        if (serverErrorCode(e) != PgCode.pgrstFunctionNotFound) rethrow;
        TraceLogger.instance.log(TraceLevel.info, 'money', 'the server does not know $function', error: e, stackTrace: st);
        _older = true;
      }
    }
    final last = _last;
    final List<W> all;
    if (last != null && last.workspaceId == workspaceId && (after != null || !fresh)) {
      all = last.all;
    } else {
      all = await askWhole(workspaceId);
      _last = (workspaceId: workspaceId, all: all);
    }
    return pageOf(all, query, after: after, limit: limit, known: known);
  }
}
