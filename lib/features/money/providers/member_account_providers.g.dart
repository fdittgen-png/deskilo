// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'member_account_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The signed-in member's statement for a period ('yyyy-MM').

@ProviderFor(myStatement)
final myStatementProvider = MyStatementFamily._();

/// The signed-in member's statement for a period ('yyyy-MM').

final class MyStatementProvider
    extends
        $FunctionalProvider<
          AsyncValue<Statement?>,
          Statement?,
          FutureOr<Statement?>
        >
    with $FutureModifier<Statement?>, $FutureProvider<Statement?> {
  /// The signed-in member's statement for a period ('yyyy-MM').
  MyStatementProvider._({
    required MyStatementFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'myStatementProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$myStatementHash();

  @override
  String toString() {
    return r'myStatementProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<Statement?> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<Statement?> create(Ref ref) {
    final argument = this.argument as String;
    return myStatement(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is MyStatementProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$myStatementHash() => r'a1ef93b449c2d3d82e102145480236b2233be31b';

/// The signed-in member's statement for a period ('yyyy-MM').

final class MyStatementFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<Statement?>, String> {
  MyStatementFamily._()
    : super(
        retry: null,
        name: r'myStatementProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The signed-in member's statement for a period ('yyyy-MM').

  MyStatementProvider call(String period) =>
      MyStatementProvider._(argument: period, from: this);

  @override
  String toString() => r'myStatementProvider';
}

/// The signed-in member's full ledger, newest first.

@ProviderFor(myLedger)
final myLedgerProvider = MyLedgerProvider._();

/// The signed-in member's full ledger, newest first.

final class MyLedgerProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<LedgerEntry>>,
          List<LedgerEntry>,
          FutureOr<List<LedgerEntry>>
        >
    with
        $FutureModifier<List<LedgerEntry>>,
        $FutureProvider<List<LedgerEntry>> {
  /// The signed-in member's full ledger, newest first.
  MyLedgerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myLedgerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myLedgerHash();

  @$internal
  @override
  $FutureProviderElement<List<LedgerEntry>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<LedgerEntry>> create(Ref ref) {
    return myLedger(ref);
  }
}

String _$myLedgerHash() => r'eb6ffac15a8a1a9e6aece83e18be96c2236bc905';

/// #1637 — the signed-in member's own online-payment attempts, newest
/// first. A session the provider never confirmed is PENDING and a
/// refused one FAILED; neither is paid, which only the ledger credit the
/// webhook posts can say. Keyed on the workspace and the member, so a
/// switch of either drops the previous account's rows instead of
/// showing them under the next one.

@ProviderFor(myPaymentIntents)
final myPaymentIntentsProvider = MyPaymentIntentsProvider._();

/// #1637 — the signed-in member's own online-payment attempts, newest
/// first. A session the provider never confirmed is PENDING and a
/// refused one FAILED; neither is paid, which only the ledger credit the
/// webhook posts can say. Keyed on the workspace and the member, so a
/// switch of either drops the previous account's rows instead of
/// showing them under the next one.

final class MyPaymentIntentsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<PaymentIntent>>,
          List<PaymentIntent>,
          FutureOr<List<PaymentIntent>>
        >
    with
        $FutureModifier<List<PaymentIntent>>,
        $FutureProvider<List<PaymentIntent>> {
  /// #1637 — the signed-in member's own online-payment attempts, newest
  /// first. A session the provider never confirmed is PENDING and a
  /// refused one FAILED; neither is paid, which only the ledger credit the
  /// webhook posts can say. Keyed on the workspace and the member, so a
  /// switch of either drops the previous account's rows instead of
  /// showing them under the next one.
  MyPaymentIntentsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myPaymentIntentsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myPaymentIntentsHash();

  @$internal
  @override
  $FutureProviderElement<List<PaymentIntent>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<PaymentIntent>> create(Ref ref) {
    return myPaymentIntents(ref);
  }
}

String _$myPaymentIntentsHash() => r'19bdc19b6140d00f6bafbedcf3bc7aa18768da56';

/// ONE MEMBER's money, for the dossier on their profile (#704).
///
/// The `my*` providers above answer "mine"; these answer "theirs", and
/// the server decides whether the asker may know. `member_account`,
/// `member_statement` and the RLS on `ledger_entries` / `invoices` all
/// apply the same rule — self, or an admin of that workspace — so these
/// providers add no authority of their own. The UI gate that hides the
/// card is a courtesy, not the boundary.

@ProviderFor(memberAccount)
final memberAccountProvider = MemberAccountFamily._();

/// ONE MEMBER's money, for the dossier on their profile (#704).
///
/// The `my*` providers above answer "mine"; these answer "theirs", and
/// the server decides whether the asker may know. `member_account`,
/// `member_statement` and the RLS on `ledger_entries` / `invoices` all
/// apply the same rule — self, or an admin of that workspace — so these
/// providers add no authority of their own. The UI gate that hides the
/// card is a courtesy, not the boundary.

final class MemberAccountProvider
    extends
        $FunctionalProvider<
          AsyncValue<MemberAccount>,
          MemberAccount,
          FutureOr<MemberAccount>
        >
    with $FutureModifier<MemberAccount>, $FutureProvider<MemberAccount> {
  /// ONE MEMBER's money, for the dossier on their profile (#704).
  ///
  /// The `my*` providers above answer "mine"; these answer "theirs", and
  /// the server decides whether the asker may know. `member_account`,
  /// `member_statement` and the RLS on `ledger_entries` / `invoices` all
  /// apply the same rule — self, or an admin of that workspace — so these
  /// providers add no authority of their own. The UI gate that hides the
  /// card is a courtesy, not the boundary.
  MemberAccountProvider._({
    required MemberAccountFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'memberAccountProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$memberAccountHash();

  @override
  String toString() {
    return r'memberAccountProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<MemberAccount> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<MemberAccount> create(Ref ref) {
    final argument = this.argument as String;
    return memberAccount(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is MemberAccountProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$memberAccountHash() => r'79499db70cdd8b0f8963f6a5e53322816895bb89';

/// ONE MEMBER's money, for the dossier on their profile (#704).
///
/// The `my*` providers above answer "mine"; these answer "theirs", and
/// the server decides whether the asker may know. `member_account`,
/// `member_statement` and the RLS on `ledger_entries` / `invoices` all
/// apply the same rule — self, or an admin of that workspace — so these
/// providers add no authority of their own. The UI gate that hides the
/// card is a courtesy, not the boundary.

final class MemberAccountFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<MemberAccount>, String> {
  MemberAccountFamily._()
    : super(
        retry: null,
        name: r'memberAccountProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// ONE MEMBER's money, for the dossier on their profile (#704).
  ///
  /// The `my*` providers above answer "mine"; these answer "theirs", and
  /// the server decides whether the asker may know. `member_account`,
  /// `member_statement` and the RLS on `ledger_entries` / `invoices` all
  /// apply the same rule — self, or an admin of that workspace — so these
  /// providers add no authority of their own. The UI gate that hides the
  /// card is a courtesy, not the boundary.

  MemberAccountProvider call(String memberId) =>
      MemberAccountProvider._(argument: memberId, from: this);

  @override
  String toString() => r'memberAccountProvider';
}

/// One member's statement for a period ('yyyy-MM').

@ProviderFor(memberStatement)
final memberStatementProvider = MemberStatementFamily._();

/// One member's statement for a period ('yyyy-MM').

final class MemberStatementProvider
    extends
        $FunctionalProvider<
          AsyncValue<Statement?>,
          Statement?,
          FutureOr<Statement?>
        >
    with $FutureModifier<Statement?>, $FutureProvider<Statement?> {
  /// One member's statement for a period ('yyyy-MM').
  MemberStatementProvider._({
    required MemberStatementFamily super.from,
    required (String, String) super.argument,
  }) : super(
         retry: null,
         name: r'memberStatementProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$memberStatementHash();

  @override
  String toString() {
    return r'memberStatementProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<Statement?> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<Statement?> create(Ref ref) {
    final argument = this.argument as (String, String);
    return memberStatement(ref, argument.$1, argument.$2);
  }

  @override
  bool operator ==(Object other) {
    return other is MemberStatementProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$memberStatementHash() => r'b8abd42a3d0f59e7d0021b3c4beeaa5cc315fbee';

/// One member's statement for a period ('yyyy-MM').

final class MemberStatementFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<Statement?>, (String, String)> {
  MemberStatementFamily._()
    : super(
        retry: null,
        name: r'memberStatementProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// One member's statement for a period ('yyyy-MM').

  MemberStatementProvider call(String memberId, String period) =>
      MemberStatementProvider._(argument: (memberId, period), from: this);

  @override
  String toString() => r'memberStatementProvider';
}

/// One member's ledger, newest first — where their PAYMENTS are.

@ProviderFor(memberLedger)
final memberLedgerProvider = MemberLedgerFamily._();

/// One member's ledger, newest first — where their PAYMENTS are.

final class MemberLedgerProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<LedgerEntry>>,
          List<LedgerEntry>,
          FutureOr<List<LedgerEntry>>
        >
    with
        $FutureModifier<List<LedgerEntry>>,
        $FutureProvider<List<LedgerEntry>> {
  /// One member's ledger, newest first — where their PAYMENTS are.
  MemberLedgerProvider._({
    required MemberLedgerFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'memberLedgerProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$memberLedgerHash();

  @override
  String toString() {
    return r'memberLedgerProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<List<LedgerEntry>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<LedgerEntry>> create(Ref ref) {
    final argument = this.argument as String;
    return memberLedger(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is MemberLedgerProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$memberLedgerHash() => r'1e6a0d6c3f50f3360447b1ae8dae5f1b3ffd230f';

/// One member's ledger, newest first — where their PAYMENTS are.

final class MemberLedgerFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<List<LedgerEntry>>, String> {
  MemberLedgerFamily._()
    : super(
        retry: null,
        name: r'memberLedgerProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// One member's ledger, newest first — where their PAYMENTS are.

  MemberLedgerProvider call(String memberId) =>
      MemberLedgerProvider._(argument: memberId, from: this);

  @override
  String toString() => r'memberLedgerProvider';
}

/// One member's invoices, newest first, with those of the records joined
/// into theirs.
///
/// Filtered from the workspace list rather than fetched per member: an
/// admin already holds all of them, and a plain member's copy already
/// contains only their own — RLS saw to that before it arrived.

@ProviderFor(memberInvoices)
final memberInvoicesProvider = MemberInvoicesFamily._();

/// One member's invoices, newest first, with those of the records joined
/// into theirs.
///
/// Filtered from the workspace list rather than fetched per member: an
/// admin already holds all of them, and a plain member's copy already
/// contains only their own — RLS saw to that before it arrived.

final class MemberInvoicesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Invoice>>,
          List<Invoice>,
          FutureOr<List<Invoice>>
        >
    with $FutureModifier<List<Invoice>>, $FutureProvider<List<Invoice>> {
  /// One member's invoices, newest first, with those of the records joined
  /// into theirs.
  ///
  /// Filtered from the workspace list rather than fetched per member: an
  /// admin already holds all of them, and a plain member's copy already
  /// contains only their own — RLS saw to that before it arrived.
  MemberInvoicesProvider._({
    required MemberInvoicesFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'memberInvoicesProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$memberInvoicesHash();

  @override
  String toString() {
    return r'memberInvoicesProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<List<Invoice>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<Invoice>> create(Ref ref) {
    final argument = this.argument as String;
    return memberInvoices(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is MemberInvoicesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$memberInvoicesHash() => r'11fbdb486e02bf9ca7901f2c178be901fa142d22';

/// One member's invoices, newest first, with those of the records joined
/// into theirs.
///
/// Filtered from the workspace list rather than fetched per member: an
/// admin already holds all of them, and a plain member's copy already
/// contains only their own — RLS saw to that before it arrived.

final class MemberInvoicesFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<List<Invoice>>, String> {
  MemberInvoicesFamily._()
    : super(
        retry: null,
        name: r'memberInvoicesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// One member's invoices, newest first, with those of the records joined
  /// into theirs.
  ///
  /// Filtered from the workspace list rather than fetched per member: an
  /// admin already holds all of them, and a plain member's copy already
  /// contains only their own — RLS saw to that before it arrived.

  MemberInvoicesProvider call(String memberId) =>
      MemberInvoicesProvider._(argument: memberId, from: this);

  @override
  String toString() => r'memberInvoicesProvider';
}

/// The member's REAL cross-month position (#512): credit on account,
/// open remainders from any month, refunds due, net. Watches the
/// archive, the matches and the ledger so every settlement action
/// refreshes it.

@ProviderFor(myAccount)
final myAccountProvider = MyAccountProvider._();

/// The member's REAL cross-month position (#512): credit on account,
/// open remainders from any month, refunds due, net. Watches the
/// archive, the matches and the ledger so every settlement action
/// refreshes it.

final class MyAccountProvider
    extends
        $FunctionalProvider<
          AsyncValue<MemberAccount>,
          MemberAccount,
          FutureOr<MemberAccount>
        >
    with $FutureModifier<MemberAccount>, $FutureProvider<MemberAccount> {
  /// The member's REAL cross-month position (#512): credit on account,
  /// open remainders from any month, refunds due, net. Watches the
  /// archive, the matches and the ledger so every settlement action
  /// refreshes it.
  MyAccountProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myAccountProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myAccountHash();

  @$internal
  @override
  $FutureProviderElement<MemberAccount> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<MemberAccount> create(Ref ref) {
    return myAccount(ref);
  }
}

String _$myAccountHash() => r'8a8cce74cf418500e85e999420f5c3c93833696d';
