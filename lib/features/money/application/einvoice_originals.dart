// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every original of the invoices a business received, read for an archive: one file after the other, and what cannot be
// read is named with its reason and stops nothing.
import 'dart:typed_data';

import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/einvoice_original.dart';

/// Why an original, or the list of them, is missing from an archive.
enum MissingOriginal {
  /// The file could not be read.
  notRead('not_read'),

  /// The server knows it no longer, or not for this person.
  gone('gone'),

  /// The server holds no content for it.
  empty('empty'),

  /// The list could not be read to its end: more originals than the named ones may be missing.
  listNotRead('list_not_read'),

  /// The server does not hand out the originals yet.
  notYet('not_yet_possible');

  const MissingOriginal(this.key);

  /// How a manifest calls the reason, the same in every language.
  final String key;
}

/// What was read for an archive: the files by their names in it, and what is missing; an empty name stands for the list
/// itself.
typedef ReceivedOriginals = ({
  List<({String name, Uint8List bytes})> files,
  List<({String name, MissingOriginal reason})> missing,
});

/// Reads the originals of a business.
class EInvoiceOriginals {
  const EInvoiceOriginals(this._repository, {this.pageSize = 500});

  final EInvoiceOriginalsRepository _repository;

  /// How many lines of the list are asked for at a time.
  final int pageSize;

  /// Reads the list page by page, then each file, never two at once: an original can weigh ten megabytes. Nothing that
  /// fails here is thrown.
  Future<ReceivedOriginals> readAll(String workspaceId) async {
    final files = <({String name, Uint8List bytes})>[];
    final missing = <({String name, MissingOriginal reason})>[];
    final (originals, listProblem) = await _list(workspaceId);
    if (listProblem != null) missing.add((name: '', reason: listProblem));
    for (final original in originals) {
      try {
        final bytes = await _repository.fetchOriginalBytes(original);
        if (bytes == null) {
          missing.add((name: original.fileName, reason: MissingOriginal.empty));
        } else {
          files.add((name: original.fileName, bytes: bytes));
        }
      } on Object catch (e, st) {
        TraceLogger.instance.warn('money', 'an original was not read for the export', error: e, stackTrace: st);
        missing.add((name: original.fileName, reason: _reasonOf(e, otherwise: MissingOriginal.notRead)));
      }
    }
    return (files: files, missing: missing);
  }

  /// The originals there are, as far as the list could be read, and why it could not be read to its end.
  Future<(List<EInvoiceOriginal>, MissingOriginal?)> _list(String workspaceId) async {
    final found = <EInvoiceOriginal>[];
    final names = <String>{};
    try {
      while (true) {
        final page = await _repository.fetchOriginals(workspaceId, after: found.lastOrNull, limit: pageSize);
        final fresh = [for (final o in page) if (names.add(o.fileName)) o];
        found.addAll(fresh);
        if (page.length < pageSize) return (found, null);
        // a full page without anything new would be asked for again and again
        if (fresh.isEmpty) return (found, MissingOriginal.listNotRead);
      }
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the originals were not listed for the export', error: e, stackTrace: st);
      return (found, _reasonOf(e, otherwise: MissingOriginal.listNotRead));
    }
  }

  /// The reason [error] stands for; [otherwise] where the server did not say one.
  static MissingOriginal _reasonOf(Object error, {required MissingOriginal otherwise}) => switch (serverErrorCode(error)) {
    PgCode.pgrstFunctionNotFound => MissingOriginal.notYet,
    DkCode.dkn01 when otherwise == MissingOriginal.notRead => MissingOriginal.gone,
    _ => otherwise,
  };
}
