// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'money_command_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// #1449 — the decision behind Register payment: the sheet says what was
/// chosen, this says which month it belongs to and whether there is
/// enough to send.

@ProviderFor(payments)
final paymentsProvider = PaymentsProvider._();

/// #1449 — the decision behind Register payment: the sheet says what was
/// chosen, this says which month it belongs to and whether there is
/// enough to send.

final class PaymentsProvider
    extends $FunctionalProvider<Payments, Payments, Payments>
    with $Provider<Payments> {
  /// #1449 — the decision behind Register payment: the sheet says what was
  /// chosen, this says which month it belongs to and whether there is
  /// enough to send.
  PaymentsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'paymentsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$paymentsHash();

  @$internal
  @override
  $ProviderElement<Payments> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  Payments create(Ref ref) {
    return payments(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Payments value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Payments>(value),
    );
  }
}

String _$paymentsHash() => r'4270a090a7f12843b7b9450d9140538a64f3fb8d';

/// #1449 — the decision behind the legal-identity Save: which of the two
/// aggregates is written first, and therefore which one can be left
/// behind alone.
/// #1449 — sharing a cost: the order of the two writes, and whether the
/// shares booked or are waiting on a validation rule.
/// #1449 — regrouping invoices: which may join, and the number the
/// person is told afterwards.

@ProviderFor(settlements)
final settlementsProvider = SettlementsProvider._();

/// #1449 — the decision behind the legal-identity Save: which of the two
/// aggregates is written first, and therefore which one can be left
/// behind alone.
/// #1449 — sharing a cost: the order of the two writes, and whether the
/// shares booked or are waiting on a validation rule.
/// #1449 — regrouping invoices: which may join, and the number the
/// person is told afterwards.

final class SettlementsProvider
    extends $FunctionalProvider<Settlements, Settlements, Settlements>
    with $Provider<Settlements> {
  /// #1449 — the decision behind the legal-identity Save: which of the two
  /// aggregates is written first, and therefore which one can be left
  /// behind alone.
  /// #1449 — sharing a cost: the order of the two writes, and whether the
  /// shares booked or are waiting on a validation rule.
  /// #1449 — regrouping invoices: which may join, and the number the
  /// person is told afterwards.
  SettlementsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'settlementsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$settlementsHash();

  @$internal
  @override
  $ProviderElement<Settlements> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  Settlements create(Ref ref) {
    return settlements(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Settlements value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Settlements>(value),
    );
  }
}

String _$settlementsHash() => r'242522bf8c92d7a09aa2cdaa3e97ba61084f17b1';

/// #2591 — the facade's one reader: a rule (billing) and money (expenses).

@ProviderFor(repartitions)
final repartitionsProvider = RepartitionsProvider._();

/// #2591 — the facade's one reader: a rule (billing) and money (expenses).

final class RepartitionsProvider
    extends $FunctionalProvider<Repartitions, Repartitions, Repartitions>
    with $Provider<Repartitions> {
  /// #2591 — the facade's one reader: a rule (billing) and money (expenses).
  RepartitionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'repartitionsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$repartitionsHash();

  @$internal
  @override
  $ProviderElement<Repartitions> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  Repartitions create(Ref ref) {
    return repartitions(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Repartitions value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Repartitions>(value),
    );
  }
}

String _$repartitionsHash() => r'c4f3d5ca84e49e9a7a601017e9f27436433042a6';

/// #1449 — what a VAT period declares on the basis the workspace
/// declares on, and whether the platform took it.

@ProviderFor(vatDeclarationCommand)
final vatDeclarationCommandProvider = VatDeclarationCommandProvider._();

/// #1449 — what a VAT period declares on the basis the workspace
/// declares on, and whether the platform took it.

final class VatDeclarationCommandProvider
    extends
        $FunctionalProvider<VatDeclarations, VatDeclarations, VatDeclarations>
    with $Provider<VatDeclarations> {
  /// #1449 — what a VAT period declares on the basis the workspace
  /// declares on, and whether the platform took it.
  VatDeclarationCommandProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vatDeclarationCommandProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vatDeclarationCommandHash();

  @$internal
  @override
  $ProviderElement<VatDeclarations> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  VatDeclarations create(Ref ref) {
    return vatDeclarationCommand(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(VatDeclarations value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<VatDeclarations>(value),
    );
  }
}

String _$vatDeclarationCommandHash() =>
    r'e6c5805a6a67a31b325f55a2a46fd0b854877a0f';

/// #1449 — a recurring expense: what may still be ended, and what
/// answering an occurrence at a different amount means.

@ProviderFor(expenseScheduleCommand)
final expenseScheduleCommandProvider = ExpenseScheduleCommandProvider._();

/// #1449 — a recurring expense: what may still be ended, and what
/// answering an occurrence at a different amount means.

final class ExpenseScheduleCommandProvider
    extends
        $FunctionalProvider<
          ExpenseSchedules,
          ExpenseSchedules,
          ExpenseSchedules
        >
    with $Provider<ExpenseSchedules> {
  /// #1449 — a recurring expense: what may still be ended, and what
  /// answering an occurrence at a different amount means.
  ExpenseScheduleCommandProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'expenseScheduleCommandProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$expenseScheduleCommandHash();

  @$internal
  @override
  $ProviderElement<ExpenseSchedules> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ExpenseSchedules create(Ref ref) {
    return expenseScheduleCommand(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ExpenseSchedules value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ExpenseSchedules>(value),
    );
  }
}

String _$expenseScheduleCommandHash() =>
    r'64108338baa771d7f2fb9125c98c9b4422a3c0a6';

/// #1449 — a consumed service: whether the shelf holds that many, and
/// which month's bill it lands on.

@ProviderFor(consumptions)
final consumptionsProvider = ConsumptionsProvider._();

/// #1449 — a consumed service: whether the shelf holds that many, and
/// which month's bill it lands on.

final class ConsumptionsProvider
    extends $FunctionalProvider<Consumptions, Consumptions, Consumptions>
    with $Provider<Consumptions> {
  /// #1449 — a consumed service: whether the shelf holds that many, and
  /// which month's bill it lands on.
  ConsumptionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'consumptionsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$consumptionsHash();

  @$internal
  @override
  $ProviderElement<Consumptions> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  Consumptions create(Ref ref) {
    return consumptions(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Consumptions value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Consumptions>(value),
    );
  }
}

String _$consumptionsHash() => r'6c76140fd99c3795c06cff81c07d65e5f8eff248';

/// #1449 — an expense, and whether it may be filed as typed.

@ProviderFor(expenses)
final expensesProvider = ExpensesProvider._();

/// #1449 — an expense, and whether it may be filed as typed.

final class ExpensesProvider
    extends $FunctionalProvider<Expenses, Expenses, Expenses>
    with $Provider<Expenses> {
  /// #1449 — an expense, and whether it may be filed as typed.
  ExpensesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'expensesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$expensesHash();

  @$internal
  @override
  $ProviderElement<Expenses> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  Expenses create(Ref ref) {
    return expenses(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Expenses value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Expenses>(value),
    );
  }
}

String _$expensesHash() => r'3dea99751ee7c704643b1ad320e7179417e051be';

@ProviderFor(legalIdentity)
final legalIdentityProvider = LegalIdentityProvider._();

final class LegalIdentityProvider
    extends $FunctionalProvider<LegalIdentity, LegalIdentity, LegalIdentity>
    with $Provider<LegalIdentity> {
  LegalIdentityProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'legalIdentityProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$legalIdentityHash();

  @$internal
  @override
  $ProviderElement<LegalIdentity> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  LegalIdentity create(Ref ref) {
    return legalIdentity(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(LegalIdentity value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<LegalIdentity>(value),
    );
  }
}

String _$legalIdentityHash() => r'900ca70148b320eb45c9e72edf4847e8d4b64bed';
