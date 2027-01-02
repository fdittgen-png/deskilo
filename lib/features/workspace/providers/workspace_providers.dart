// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The workspace's providers, read through ONE import by every screen (#4746: one file per
// concern since the split, each with its own generated part; this door keeps every name).
export '../domain/own_records.dart' show JoinedBeside;
export '../domain/workspace_pair.dart' show otherSideOf;
export 'active_workspace_providers.dart';
export 'business_by_id_providers.dart';
export 'business_server_providers.dart';
export 'feature_choices_provider.dart';
export 'feature_records_provider.dart';
export 'go_live_providers.dart' show mayDeclareEnvironmentProvider;
export 'member_display_providers.dart' show accountMemberNameProvider, mayChangeLegalIdentityProvider, mayChangeSettingsProvider, mayIssueInvoicesProvider, mayManageBillingCustomersProvider, mayManageBillingProvider, mayManagePurchasesProvider, mayManageServicesProvider, maySeeAllPurchasesProvider, maySeeStockProvider, mayViewFinancesProvider, memberNameReads, memberNameSourcesProvider, memberNamesAsSentProvider, memberNamesProvider, memberProfileOnceProvider, memberProfileReads, memberProfilesAsSentProvider, memberProfilesProvider, memberProfilesReadAsSentProvider, membersWithoutAccountProvider;
export 'member_notes_providers.dart';
export 'my_business_kind_providers.dart' show businessIsAssociationProvider, kindFirstSessionOfferProvider; // #3641
export 'operation_context_providers.dart'; // #2561 C1: the contexts
export 'recorded_note_words.dart' show noteWordsShownProvider;
export 'test_side_mail_providers.dart' show mailsComeToSenderProvider;
export 'workspace_brand_providers.dart';
export 'workspace_core_providers.dart';
export 'workspace_directory_providers.dart';
export 'workspace_rules_providers.dart';
