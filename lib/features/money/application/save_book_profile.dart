// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/trace/trace_logger.dart';
import '../domain/book_chart.dart';
import '../domain/book_profile_repository.dart';

/// What became of a save.
enum BookSaveOutcome {
  saved,

  /// Someone saved the same version since it was read; nothing written.
  stale,

  /// The profile breaks a rule; nothing sent.
  invalid,

  /// #1869 B — a local book whose required roles are not mapped for its
  /// first day; nothing sent.
  unmapped,

  /// #4645 — the code is another account's of the issuer; nothing saved.
  codeTaken,

  /// #4645 — an entry kind uses the account: its code, type and posting
  /// flag are kept and it is not removed; nothing saved.
  inUse,

  /// The day lies in a closed period, or before one: what was filed does not
  /// change; nothing saved.
  periodClosed,
}

BookSaveOutcome _refused(BookChartRefused e) => switch (e.reason) {
  BookChartRefusal.codeTaken => BookSaveOutcome.codeTaken,
  BookChartRefusal.inUse => BookSaveOutcome.inUse,
  BookChartRefusal.periodClosed => BookSaveOutcome.periodClosed,
};

/// #1869 — saving a book profile: never sends one that breaks a rule,
/// and tells a stale save apart from a saved one.
class BookProfiles {
  const BookProfiles(this._repository);

  final BookProfileRepository _repository;

  /// Throws whatever the repository throws; the caller reports it.
  Future<BookSaveOutcome> save(
    BookProfile draft, {
    List<BookMapping> mappings = const [],
  }) async {
    if (validateBookProfile(draft).isNotEmpty) return BookSaveOutcome.invalid;
    if (draft.authority == BookAuthority.localBook &&
        missingForLocalBook(
          mappings,
          draft.issuerSiteId,
          draft.effectiveFrom,
        ).isNotEmpty) {
      return BookSaveOutcome.unmapped;
    }
    final saved = await _repository.saveBookProfile(draft);
    return saved == null ? BookSaveOutcome.stale : BookSaveOutcome.saved;
  }

  /// #1869 B — an account, checked before it is sent.
  Future<BookSaveOutcome> saveAccount(BookAccount account) async {
    if (validateBookAccount(account).isNotEmpty) return BookSaveOutcome.invalid;
    return _answered(() async {
      final saved = await _repository.saveBookAccount(account);
      return saved == null ? BookSaveOutcome.stale : BookSaveOutcome.saved;
    });
  }

  /// #4645 — [write]'s outcome, or the refusal the person can act on as one.
  static Future<BookSaveOutcome> _answered(Future<BookSaveOutcome> Function() write) async {
    try {
      return await write();
    } on BookChartRefused catch (e, st) {
      TraceLogger.instance.warn('money', 'book chart save refused: ${e.reason.name}', error: e, stackTrace: st);
      return _refused(e);
    }
  }

  /// #4645 — an account no entry kind uses, removed; one in use is kept.
  Future<BookSaveOutcome> removeAccount(
    BookAccount account, {
    required List<BookMapping> mappings,
  }) async {
    if (bookAccountInUse(account, mappings)) return BookSaveOutcome.inUse;
    return _answered(() async {
      final removed = await _repository.deleteBookAccount(account);
      return removed ? BookSaveOutcome.saved : BookSaveOutcome.stale;
    });
  }

  /// #1869 B — the account [role] (for the rate group [qualifier]) books to
  /// from [effectiveFrom]: a new version, or the correction of the version
  /// of that very day.
  Future<BookSaveOutcome> saveMapping({
    required BookRole role,
    required BookAccount account,
    required DateTime effectiveFrom,
    required List<BookMapping> current,
    String? qualifier,
  }) async {
    if (mappingProblem(role, account, account.issuerSiteId) != null) {
      return BookSaveOutcome.invalid;
    }
    final day = DateTime.utc(
      effectiveFrom.year,
      effectiveFrom.month,
      effectiveFrom.day,
    );
    final sameDay = current.where(
      (m) =>
          m.issuerSiteId == account.issuerSiteId &&
          m.role == role &&
          m.qualifier == qualifier &&
          DateTime.utc(
                m.effectiveFrom.year,
                m.effectiveFrom.month,
                m.effectiveFrom.day,
              ) ==
              day,
    );
    return _answered(() async {
      final saved = await _repository.saveBookMapping(
        workspaceId: account.workspaceId,
        issuerSiteId: account.issuerSiteId,
        role: role,
        accountId: account.id,
        effectiveFrom: day,
        expectedRevision: sameDay.isEmpty ? 0 : sameDay.first.revision,
        qualifier: qualifier,
      );
      return saved == null ? BookSaveOutcome.stale : BookSaveOutcome.saved;
    });
  }

  /// The kinds of entry [moved] mapped to the same accounts from [day] on;
  /// stops at the first save that does not go through. The later versions
  /// stay as they are.
  Future<BookSaveOutcome> applyFrom(
    DateTime day, {
    required List<BookMapping> moved,
    required List<BookAccount> accounts,
    required List<BookMapping> current,
  }) async {
    for (final m in moved) {
      final account = accounts.where((a) => a.id == m.accountId).firstOrNull;
      if (account == null) return BookSaveOutcome.invalid;
      final outcome = await saveMapping(
        role: m.role, qualifier: m.qualifier, account: account, effectiveFrom: day, current: current);
      if (outcome != BookSaveOutcome.saved) return outcome;
    }
    return BookSaveOutcome.saved;
  }

  /// #2365 — the suggested chart taken in one go: each account saved, then
  /// the role it is proposed for mapped to it from [effectiveFrom]. Stops at
  /// the first save that does not go through. An account the chart lists
  /// twice is saved once and takes both roles; a role the chart proposes
  /// twice is mapped to its first account, the later ones are only offered
  /// (#2377: the KMU chart's 6500 and 6000 are both expenses).
  /// #4645 — a run that stopped half-way is resumed: an account of [existing]
  /// with the same code is kept as it is, and a role mapped in [current]
  /// (for the same rate group) is left alone; only what is missing is saved.
  Future<BookSaveOutcome> adoptSuggested(
    List<SuggestedAccount> suggested, {
    required DateTime effectiveFrom,
    required List<BookMapping> current,
    List<BookAccount> existing = const [],
  }) async {
    final savedByCode = <String, BookAccount>{
      for (final a in existing)
        if (suggested.any((s) => s.account.issuerSiteId == a.issuerSiteId)) a.code: a,
    };
    final roles = <String>{
      for (final m in current)
        if (suggested.any((s) => s.account.issuerSiteId == m.issuerSiteId)) '${m.role.wire}:${m.qualifier}',
    };
    for (final s in suggested) {
      if (validateBookAccount(s.account).isNotEmpty) {
        return BookSaveOutcome.invalid;
      }
      var outcome = BookSaveOutcome.saved;
      BookAccount? saved = savedByCode[s.account.code];
      if (saved == null) {
        outcome = await _answered(() async {
          saved = await _repository.saveBookAccount(s.account);
          return saved == null ? BookSaveOutcome.stale : BookSaveOutcome.saved;
        });
      }
      final kept = saved;
      if (outcome != BookSaveOutcome.saved) return outcome;
      if (kept == null) return BookSaveOutcome.stale;
      savedByCode[s.account.code] = kept;
      if (!roles.add('${s.role.wire}:${s.qualifier}')) continue;
      final mapped = await saveMapping(
        role: s.role,
        qualifier: s.qualifier,
        account: kept,
        effectiveFrom: effectiveFrom,
        current: current,
      );
      if (mapped != BookSaveOutcome.saved) return mapped;
    }
    return BookSaveOutcome.saved;
  }
}
