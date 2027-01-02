// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- what a business sells to pay for its sessions (`session_entitlement_products`, 1073): a pass of
// a number of sessions, a trial, a single session, or a membership (unlimited, or a quota per week or month). Whoever manages
// the services writes them while the session passes are on; the server keeps the same rules as [SessionProductRules].
// Nothing is deleted: a product is archived, and what a person already holds keeps the product as it was sold (its
// snapshot), so a change applies to the next sale only.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import '../../../core/codes/pg_code.dart';
import '../../../core/use_terms/use_validity.dart';

export '../../../core/use_terms/use_validity.dart' show Validity;

/// What a product is.
enum SessionProductKind {
  sessionPass('session_pass'),
  trial('trial'),
  singleSession('single_session'),
  membership('membership');

  const SessionProductKind(this.wire);

  final String wire;

  /// Whether it is a number of sessions (every kind but the membership).
  bool get counted => this != membership;

  static SessionProductKind? of(String wire) =>
      values.where((k) => k.wire == wire).firstOrNull;
}

/// The period a membership's quota counts in.
enum SessionQuotaPeriod { week, month }

/// The bounds the server keeps (1073's checks).
abstract final class SessionProductLimits {
  static const nameMaxLength = 120;
  static const maxSessions = 1000;
  static const maxQuota = 1000;
  static const maxValidityDays = 3660;
}

/// A product of the business.
@immutable
class SessionProduct {
  const SessionProduct({
    required this.id,
    required this.kind,
    required this.name,
    required this.priceMinor,
    required this.currency,
    this.sessions,
    this.quotaPeriod,
    this.quota,
    this.validityDays,
    this.categoryIds = const {},
    this.catalogueItemId,
    this.active = true,
    this.revision = 1,
    this.unit = 'session',
    this.validity = Validity.days,
    this.validityMonths,
    this.sharePct,
    this.feeRule = 'price',
  });

  /// A row of `session_entitlement_products`; null when its kind is one this app does not know.
  static SessionProduct? fromRow(Map<String, Object?> row) {
    final r = JsonReader.of(row, context: 'session_entitlement_products');
    final kind = SessionProductKind.of(r.stringOr('kind'));
    if (kind == null) return null;
    final period = r.stringOrNull('quota_period');
    return SessionProduct(
      id: r.string('id'),
      kind: kind,
      name: r.string('name'),
      sessions: r.intOrNull('sessions'),
      quotaPeriod: SessionQuotaPeriod.values
          .where((p) => p.name == period)
          .firstOrNull,
      quota: r.intOrNull('quota'),
      validityDays: r.intOrNull('validity_days'),
      categoryIds: {
        for (final c in r.listOrAbsent('category_ids'))
          if (c is String) c,
      },
      priceMinor: r.intOrNull('price_minor') ?? 0,
      currency: r.stringOr('currency'),
      catalogueItemId: r.stringOrNull('catalogue_item_id'),
      active: r.boolOr('active', fallback: true),
      revision: r.intOrNull('revision') ?? 1,
      unit: r.stringOr('unit', 'session'),
      validity: Validity.of(r.stringOrNull('validity_rule')),
      validityMonths: r.intOrNull('validity_months'),
      sharePct: r.intOrNull('share_pct'),
      feeRule: r.stringOr('fee_rule', 'price'),
    );
  }

  final String id;
  final SessionProductKind kind;
  final String name;

  /// The sessions it pays for; null for a membership.
  final int? sessions;

  /// A membership's quota: [quota] sessions per [quotaPeriod]; both null when it is unlimited.
  final SessionQuotaPeriod? quotaPeriod;
  final int? quota;

  /// The days it is valid from its activation; null for a membership (it runs while it is paid).
  final int? validityDays;

  /// The service categories it covers; empty: every session service.
  final Set<String> categoryIds;

  final int priceMinor;
  final String currency;

  /// The services-catalogue item the till sells it as (#4185), if any.
  final String? catalogueItemId;

  final bool active;

  /// Raised by every change: a sale keeps the revision it was sold at.
  final int revision;

  /// #4799 -- the terms of the one catalogue (1116), as their columns name them: what one use is, how long a pass stays
  /// valid ([Validity]) and for how many months, a membership's share of the month's open
  /// half days, and how it is priced (`price`, `share_band`, `rule`). The catalogue edits them (use_catalogue.dart).
  final String unit;
  final Validity validity;
  final int? validityMonths;
  final int? sharePct;
  final String feeRule;

  /// Whether its price is asked every month: a membership with a price is sold as a monthly subscription.
  bool get monthly => kind == SessionProductKind.membership && priceMinor > 0;

  /// Whether this page's sheet holds every term of the product: a session counted with its own price, a fixed quota, and
  /// a pass valid for a number of days. Any other product is edited in the catalogue; saving it from here would write
  /// terms it does not have.
  bool get editableHere =>
      unit == 'session' &&
      feeRule == 'price' &&
      sharePct == null &&
      (kind == SessionProductKind.membership || validity == Validity.days);

  SessionProductDraft get draft => SessionProductDraft(
    kind: kind,
    name: name,
    sessions: sessions,
    quotaPeriod: quotaPeriod,
    quota: quota,
    validityDays: validityDays,
    categoryIds: categoryIds,
    priceMinor: priceMinor,
    currency: currency,
    catalogueItemId: catalogueItemId,
  );
}

/// What a person saves of a product.
@immutable
class SessionProductDraft {
  const SessionProductDraft({
    required this.kind,
    required this.name,
    required this.priceMinor,
    required this.currency,
    this.sessions,
    this.quotaPeriod,
    this.quota,
    this.validityDays,
    this.categoryIds = const {},
    this.catalogueItemId,
  });

  final SessionProductKind kind;
  final String name;
  final int? sessions;
  final SessionQuotaPeriod? quotaPeriod;
  final int? quota;
  final int? validityDays;
  final Set<String> categoryIds;
  final int priceMinor;
  final String currency;
  final String? catalogueItemId;

  /// The draft as its kind keeps it: a single session is one session, a membership counts none and has no validity, and
  /// only a membership has a quota.
  SessionProductDraft get normalised {
    final membership = kind == SessionProductKind.membership;
    return SessionProductDraft(
      kind: kind,
      name: name.trim(),
      sessions: membership
          ? null
          : (kind == SessionProductKind.singleSession ? 1 : sessions),
      quotaPeriod: membership && quota != null ? quotaPeriod : null,
      quota: membership && quotaPeriod != null ? quota : null,
      validityDays: membership ? null : validityDays,
      categoryIds: categoryIds,
      priceMinor: priceMinor,
      currency: currency,
      catalogueItemId: catalogueItemId,
    );
  }

  /// The columns written (the business, the id, `active` and `revision` are the repository's).
  Map<String, Object?> toRow() {
    final d = normalised;
    return {
      'kind': d.kind.wire,
      'name': d.name,
      'sessions': d.sessions,
      'quota_period': d.quotaPeriod?.name,
      'quota': d.quota,
      'validity_days': d.validityDays,
      'category_ids': [...d.categoryIds],
      'price_minor': d.priceMinor,
      'currency': d.currency,
      'catalogue_item_id': d.catalogueItemId,
    };
  }
}

/// What can be wrong with a product before it is saved.
enum SessionProductProblem { name, sessions, quota, validity, price }

/// #4803 -- what a new product starts from: the business's own products, or nothing.
typedef SessionProductLike = ({int? sessions, int? validityDays, int? quota});

/// The numbers a product starts with: its sessions and its days, each null where the kind has none.
typedef SessionProductStart = ({int? sessions, int? validityDays});

/// The numbers a product's form asks and a person may have typed.
enum SessionProductNumber { sessions, validityDays }

/// What a new product of a kind starts with when the business sells none like it yet; every number may be changed.
abstract final class SessionProductStarts {
  static const SessionProductStart pass = (sessions: 10, validityDays: 180);

  /// A trial and a single session alike.
  static const SessionProductStart one = (sessions: 1, validityDays: 30);
}

/// The rules of a product, the same as the table's checks (1073).
abstract final class SessionProductRules {
  /// #4803 -- the sessions and days of the first active pass of [catalogue] (read by name), and the quota of its first active
  /// membership that has one.
  static SessionProductLike like(List<SessionProduct> catalogue) {
    final pass = catalogue.where((p) => p.active && p.kind == SessionProductKind.sessionPass).firstOrNull;
    final membership = catalogue.where((p) => p.active && p.kind == SessionProductKind.membership && p.quota != null).firstOrNull;
    return (sessions: pass?.sessions, validityDays: pass?.validityDays, quota: membership?.quota);
  }

  /// The numbers a new product of [kind] starts with: a pass follows the business's own pass in [like].
  static SessionProductStart startOf(SessionProductKind kind, SessionProductLike like) => switch (kind) {
    SessionProductKind.sessionPass => (
      sessions: like.sessions ?? SessionProductStarts.pass.sessions,
      validityDays: like.validityDays ?? SessionProductStarts.pass.validityDays,
    ),
    SessionProductKind.trial || SessionProductKind.singleSession => SessionProductStarts.one,
    SessionProductKind.membership => (sessions: null, validityDays: null),
  };

  /// The numbers after the kind became [kind]: its start, except those the person [typed], which stay as [shown].
  static SessionProductStart restart(
    SessionProductKind kind,
    SessionProductLike like, {
    required SessionProductStart shown,
    required Set<SessionProductNumber> typed,
  }) {
    final start = startOf(kind, like);
    return (
      sessions: typed.contains(SessionProductNumber.sessions) ? shown.sessions : start.sessions,
      validityDays: typed.contains(SessionProductNumber.validityDays) ? shown.validityDays : start.validityDays,
    );
  }

  static Set<SessionProductProblem> problems(SessionProductDraft draft) {
    final d = draft.normalised;
    bool within(int? v, int max) => v != null && v >= 1 && v <= max;
    return {
      if (d.name.isEmpty || d.name.length > SessionProductLimits.nameMaxLength)
        SessionProductProblem.name,
      if (d.kind.counted &&
          !within(d.sessions, SessionProductLimits.maxSessions))
        SessionProductProblem.sessions,
      if (d.quota != null && !within(d.quota, SessionProductLimits.maxQuota))
        SessionProductProblem.quota,
      // #4796 -- a membership with a period and no quota is not unlimited: the period asks for its number
      if (draft.kind == SessionProductKind.membership &&
          draft.quotaPeriod != null &&
          draft.quota == null)
        SessionProductProblem.quota,
      if (d.kind.counted &&
          !within(d.validityDays, SessionProductLimits.maxValidityDays))
        SessionProductProblem.validity,
      if (d.priceMinor < 0) SessionProductProblem.price,
    };
  }
}

/// The repository of a business's products. The Demo keeps them in memory.
abstract interface class SessionProductRepository {
  /// The products of [workspaceId], archived ones included.
  Future<List<SessionProduct>> products(String workspaceId);

  /// A new product (no [id]), or the new terms of [id] at the [expectedRevision] the person read; answers it as saved. A
  /// change over a revision that moved is refused with [sessionProductMovedCode].
  Future<SessionProduct> saveProduct(
    String workspaceId,
    SessionProductDraft draft, {
    String? id,
    int? expectedRevision,
  });

  /// Archives the product [id] (no new sale), or brings it back, at the [expectedRevision] the person read.
  Future<SessionProduct> setProductActive(
    String workspaceId,
    String id, {
    required bool active,
    required int expectedRevision,
  });
}

/// The code a change of a product made over a revision that moved is refused with (someone else changed it since it was
/// read): the update matched no row at that revision.
const sessionProductMovedCode = PgCode.objectNotInPrerequisiteState;
