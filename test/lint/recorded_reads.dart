// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the rules about recording mode share: the reads that answer with a person, and where a page takes one that is not
// the invented one, or keeps the one it showed before the recording started.

/// The repository reads that answer with a person, a customer or a supplier.
const Map<String, String> personalReads = {
  'fetchMemberNames': 'member id → display name, for every map and grid',
  'fetchMyProfile': 'my own name, address, telephone number and identity',
  'fetchProfiles': 'the directory: names, status lines, numbers, photos',
  'fetchAvatarBytes': 'a photograph identifies as well as a name',
  'managedIdentityOf': 'the whole contact block of a managed member',
  'fetchMembers': 'the addressee line and the managed identity on a row',
  'fetchMyMember': 'the same two, on my own row',
  'watch(billingCustomerRepositoryProvider).fetch': 'the billing customers',
  'fetchSuppliers': 'the suppliers with their address and contact',
  'fetchReviews': 'the names suppliers were entered under',
  'fetchBankHistory': 'the holder of a supplier account',
  'fetchOrders': 'the supplier of each purchase order',
  'fetchSends': 'the address an order was mailed to',
  'fetchDetail': 'the supplier of a purchase',
  'fetchPayables': 'whom the business owes',
  'fetchInbox': 'the senders of the received invoices',
  'fetchLeases': 'the lessors of the premises',
  'fetchOverview': 'the lessors of the rented rooms',
  'fetchAssets': 'the sellers of the equipment',
  'fetchCandidateLines': 'the sellers of equipment not registered yet',
  'practitioners': 'the teachers',
};

/// The reads the pages show people from. They answer invented people while the app is filmed, and read again when that
/// changes: until the new answer is there a page must not take the old one.
const Set<String> shownPeopleReads = {
  'assetCandidateLinesProvider',
  'billingCustomersProvider',
  'billingCustomersWithOneTimeProvider',
  'eInvoiceInboxProvider',
  'memberLabelsProvider',
  'memberNamesProvider',
  'memberProfilesProvider',
  'myFeeStatementsProvider',
  'payablesProvider',
  'premisesLeasesProvider',
  'purchaseApprovalDetailProvider',
  'purchaseDetailProvider',
  'purchaseOrderSendsProvider',
  'purchaseOrdersProvider',
  'roomRentalsProvider',
  'sessionEntryLeadersProvider',
  'sessionFeeMonthProvider',
  'sessionPractitionersProvider',
  'supplierBankHistoryProvider',
  'supplierContactsProvider',
  'supplierFeesProvider',
  'supplierPayablesPageProvider',
  'supplierReviewsProvider',
  'suppliersProvider',
  'workspaceAssetsProvider',
};

/// The reads of people that answer the server's own words at all times; a page that shows them invents the names itself.
const Set<String> _ownWordsReads = {
  'customerAddressesProvider',
  'customerContactsProvider',
  'customerVatNumbersProvider',
  'orderContactSuggestionsProvider',
};

/// The end of the call whose opening bracket stands at [open] in [text].
int _callEnd(String text, int open) {
  var depth = 0;
  for (var i = open; i < text.length; i++) {
    if (text[i] == '(') depth++;
    if (text[i] == ')' && --depth == 0) return i;
  }
  return text.length - 1;
}

/// Where the page [source] takes the name of a person past the seam, by line: it reads the server's own words, or takes
/// what a shown read held before the recording was switched. The words of a comment do not count.
List<({int line, String read})> namesPastTheSeam(String source) {
  final text = source.split('\n').map((l) => l.trimLeft().startsWith('//') ? '' : l).join('\n');
  final found = <({int at, String read})>[];
  final repositoryRead = RegExp('\\.(${personalReads.keys.where((r) => !r.contains('(')).join('|')})\\(');
  for (final m in repositoryRead.allMatches(text)) {
    found.add((at: m.start, read: m.group(1)!));
  }
  for (final m in RegExp(r'\b(?:read|watch|listen|listenManual)\(\s*(?:_?ref,\s*)?(\w+Provider)\b').allMatches(text)) {
    final read = m.group(1)!;
    if (read.endsWith('AsSentProvider') || _ownWordsReads.contains(read)) {
      found.add((at: m.start, read: read));
      continue;
    }
    if (!shownPeopleReads.contains(read) || m.group(0)!.startsWith('listen')) continue;
    final open = text.indexOf('(', m.start);
    final end = _callEnd(text, open);
    // an awaited read is the present answer
    if (RegExp(r'\.future\s*,?\s*$').hasMatch(text.substring(open, end))) continue;
    final taken = RegExp(r'^\s*\.(shownRead\(|settled)').hasMatch(text.substring(end + 1));
    final forForm = RegExp(r'partiesForForm\(\s*\w+\.$').hasMatch(text.substring(0, m.start));
    if (!taken && !forForm) found.add((at: m.start, read: read));
  }
  found.sort((a, b) => a.at.compareTo(b.at));
  return [for (final f in found) (line: '\n'.allMatches(text.substring(0, f.at)).length + 1, read: f.read)];
}
