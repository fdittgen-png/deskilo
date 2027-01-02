// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 (cut 2) -- the seller's customer quotes.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/active_settings.dart';
import '../application/customer_quote_commands.dart';
import '../application/quote_deposit_commands.dart';
import '../data/supabase_customer_quote_repository.dart';
import '../data/supabase_quote_deposits.dart';
import '../domain/customer_quote.dart';
import '../domain/quote_validity.dart';
import 'credit_providers.dart';

final customerQuoteRepositoryProvider = Provider<CustomerQuoteRepository>(
  (ref) => SupabaseCustomerQuoteRepository(ref.watch(moneyClientProvider)),
);

/// What the issuer does to a quote.
final customerQuoteCommandProvider = Provider<CustomerQuoteCommands>(
  (ref) => CustomerQuoteCommands(ref.watch(customerQuoteRepositoryProvider)),
);

/// The deposits of accepted quotes.
final quoteDepositPortProvider = Provider<QuoteDepositPort>(
  (ref) => SupabaseQuoteDeposits(ref.watch(moneyClientProvider)),
);

/// What the issuer does about the deposit of a quote.
final quoteDepositCommandProvider = Provider<QuoteDepositCommands>(
  (ref) => QuoteDepositCommands(ref.watch(quoteDepositPortProvider), ref.watch(customerQuoteCommandProvider)),
);

/// One quote with its revisions, as the server answers it now.
final customerQuoteProvider = FutureProvider.autoDispose
    .family<CustomerQuote, ({String workspaceId, String quoteId})>(
      (ref, key) => ref
          .watch(customerQuoteRepositoryProvider)
          .quote(key.workspaceId, key.quoteId),
      retry: (_, _) => null,
      name: 'customerQuoteProvider',
    );

/// #4291 -- how long a new quote stays valid and the longest it may, from the
/// business's own settings (the registry default until it sets them).
final quoteValidityProvider = Provider.autoDispose<QuoteValidity>(
  (ref) => QuoteValidity.fromSettings(ref.watch(activeSettingsProvider)),
);
