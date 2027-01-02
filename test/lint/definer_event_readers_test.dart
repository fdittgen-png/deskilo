// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4143, #4144 -- every server function that reads events, bookings or
// places follows their reading rules or is listed with what it returns. The check runs on the
// replayed database (supabase/tests/database/456_definer_event_readers.sql),
// which sees every definer routine however it was written or patched. Its
// list of reasoned exceptions is the one list; this test checks that each
// signature in it is a definer routine of the effective contract
// (assets/instance/contract.txt), so a renamed or dropped function cannot
// linger there.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _listFile = 'supabase/tests/database/456_definer_event_readers.sql';

/// #4144 -- the readers of bookings and places, the same way.
const _placeListFile = 'supabase/tests/database/460_definer_place_readers.sql';

/// #4164 -- the readers of members, which a customer-only subject (status
/// 'customer', no login) must not reach unless the function says why it may.
const _memberListFile =
    'supabase/tests/database/475_definer_member_readers.sql';

/// The `(name, argument types)` of each `('<signature>', '<reason>')` entry
/// of the database test's list.
List<({String name, List<String> types, String reason})> listedReaders(
  String sql,
) => [
  for (final m in RegExp(
    r"\(\s*'(\w+)\(([^)]*)\)',\s*(?:'[a-z,]*',\s*)?'((?:[^']|'')+)'\s*\)",
  ).allMatches(sql))
    (
      name: m.group(1)!,
      types: m.group(2)!.isEmpty ? const [] : m.group(2)!.split(','),
      reason: m.group(3)!,
    ),
];

/// The definer routines of [contract]: name, then each argument as written
/// (`p_workspace_id uuid`).
Map<String, List<List<String>>> contractDefiners(String contract) {
  final out = <String, List<List<String>>>{};
  final line = RegExp(
    r'^routine public\.(\w+)\((.*?)\) -> .*? \| function \| definer \|',
  );
  for (final raw in contract.split('\n')) {
    final m = line.firstMatch(raw);
    if (m == null) continue;
    // a signature counts the arguments a caller passes, not the OUT ones
    final args = [
      for (final a
          in m.group(2)!.isEmpty ? const <String>[] : m.group(2)!.split(', '))
        if (!a.startsWith('OUT ')) a,
    ];
    out.putIfAbsent(m.group(1)!, () => []).add(args);
  }
  return out;
}

/// Whether a contract argument (`p_name type`, or the type alone) has [type].
bool _argIs(String arg, String type) => arg == type || arg.endsWith(' $type');

/// The listed signatures that are not a definer routine of [contract].
List<String> missingFromContract(
  List<({String name, List<String> types, String reason})> listed,
  Map<String, List<List<String>>> definers,
) => [
  for (final l in listed)
    if (!(definers[l.name] ?? const []).any(
      (args) =>
          args.length == l.types.length &&
          [for (var i = 0; i < args.length; i++) _argIs(args[i], l.types[i])]
              .every((ok) => ok),
    ))
      '${l.name}(${l.types.join(',')})',
];

void main() {
  test(
    'the parser reads entries and the contract, and tells a missing routine',
    () {
      final listed = listedReaders(
        "insert into listed (sig, reason) values\n"
        "  ('feed(uuid,timestamp with time zone)',\n   'callable by the service role only'),\n"
        "  ('gone(text)', 'seats,levels',\n   'the caller''s own');",
      );
      expect(listed.map((l) => l.name), ['feed', 'gone']);
      expect(listed.last.reason, "the caller''s own");
      final definers = contractDefiners(
        'routine public.feed(p_ws uuid, p_from timestamp with time zone) -> jsonb | function | definer | stable | exec:service_role | body:x\n'
        'routine public.gone(p text) -> jsonb | function | invoker | stable | exec:service_role | body:x',
      );
      expect(missingFromContract(listed, definers), ['gone(text)']);
    },
  );

  test('every reasoned exception of the places test is a definer routine of the contract', () {
    final listed = listedReaders(File(_placeListFile).readAsStringSync());
    // The bookings a business made as a linked customer, read by whoever manages its purchases.
    // four of them: the rules of a new booking and what joining two records asks of a booking, each a yes, a no or a refusal
    // 103: leaving counts the own bookings ahead
    // 102: a configuration names the charging stations of its plan that stand here already (#5862)
    // 101: goods sent abroad ask for the postal code of the place they leave from; only server functions read it
    expect(listed, hasLength(103)); // the country of the site the sale place stands on; the paths of the plan a configuration names a place by, to other functions alone; the site of a floor on a day and the sites the floors had, by id and name, to other functions alone; the way up from a place, by id and name, to other functions alone; the offices of a site, by id, over which the share of a site is spread; what stands on the places of a lease, by time and place without the person, and whether a place can be booked at all; a lease names the places it covers, to who may read or write it; the setup's check asks whether a place could be booked: the word for what is missing, and yes or no; whether a series left standing is a rented one, told to the person whose series it is; whether the booking of a charge is a place rented out, yes or no; the setup guide asks whether a place has a price, yes or no; what is told of a changed booking, and the assistant's own booking read for its invoice; the bills of a month ask whether a person has a booking near it, yes or no; the dates a rental series would book, free or taken; #4994 the whole-site rental books every floor of a building; #4761 the kiosk's read of its level; #4690 the rental's two commands read the places; #4718 the catalogue's carnet use mirror and its rebalance; #4720 the rate card's place check; #4735 the person's own calendar; #3637 the free times see a booking of a shared room's place
    expect(listed.every((l) => l.reason.trim().isNotEmpty), isTrue);
    final definers = contractDefiners(
      File('assets/instance/contract.txt').readAsStringSync(),
    );
    expect(missingFromContract(listed, definers), isEmpty);
  });

  test('every reasoned exception of the database test is a definer routine of the contract', () {
    final listed = listedReaders(File(_listFile).readAsStringSync());
    // 75: an agreement on an expense and a request for more half days find the same one of the caller that still waits
    // 73: the state of an invoice and whether it is paid leave out a request that waits; only server functions read them
    // 78: the days a payout is for and the payments recorded in them are read by when they were approved, and what the caller has asked already is found while it waits
    // 79: a pause called off while its request waits takes that request back
    expect(listed, hasLength(79)); // a change of a role finds the same change that still waits, to name it again (two functions, to other functions alone); a change of a member's status finds the one that waits, to name it again; the command that keeps a member who leaves as a customer finds the leaving that still waits, to write the choice on it; the month's invoice reads which service a charge names, for whether it sells goods; a quote's deposit asks whether a payment recorded for it still waits for its decision, yes or no; the account a received invoice names is compared with the last bill decided, for which the time of its approval is read; where many bank movements stand says whether a match on one waits (service only); taking back a payment of a bank movement reads who assigned the one that takes its place; the one balance of an invoice adds up its payments that wait, and what customers owe reads it there (service only); new times ask whether a decision on the booking is pending; the payment recorded on its invoice in one step answers with the request it waits for; the payments behind the receipts of the books read when a payment was decided (service only); whether paying a credit note back needs a second person; what was recorded for people without a login: its confirmation and its list (both service only); the check of a period reads when payments were decided, in two service-only parts; the plans nobody chose: whether a change of share is on record, and the command that ends them; the record of a decision taken alone names its request, and whoever asked takes a request back; #4970 the till payment of an invoice: its confirmation (service only); #5031 its reversal; a booking moved by its member refuses on a pending decision; the undoing of one part of a receipt: its core (service only) reads the match's decision, no longer the undoing of a whole line, and the command reads which parts a customer declared; an absence names the request it waits for: the answer of its commands (service only), its list and the classes it touches, for whoever reads the absence
    expect(listed.every((l) => l.reason.trim().isNotEmpty), isTrue);
    final definers = contractDefiners(
      File('assets/instance/contract.txt').readAsStringSync(),
    );
    expect(missingFromContract(listed, definers), isEmpty);
  });

  test('every reasoned exception of the members test is a definer routine of the contract', () {
    final listed = listedReaders(File(_memberListFile).readAsStringSync());
    // 128: a client ends the own subscription, read by their own member or guest row
    expect(listed, hasLength(128)); // who waits on the roster of a class is named for whoever reads it, a customer without a login among them; the charges that stand on no bill name the person each is of, and the month whose bill takes a charge is asked for one person; the page about the old records of a business that moved counts the people who still have a sign-in there, for its owner; the three steps of an owner after a move read the record they are about, held or free; the VAT numbers of a customer in other countries, written for a customer without an account too; the page of a supplier names the member or customer they are, and the record that stays for a joined one; the three commands that join two records of one person: the two people are their purpose; the records joined into the caller's own membership, by login; the two functions of a member who leaves and stays a customer read that person under the rights to manage customers and members; the counts of a function's records tell the customers met once from those on file; the command that makes a member of a customer reads the customer under the rights to manage customers and members; a rental to be invoiced names the member who rents; a customer's own code of an item is saved for a customer, whose row is locked, and its meaning on an order asks whether the customer is the business's; the split of a bank movement names the customer it is recorded for in its refusal; the four functions of an employment lock or place the member they are asked about; the two changes of a booking read its holder and who acts; the bills of a month name the people the seller asks for, a customer without a login among them; a booking made for somebody asks whether they have a login; the command that ends the plans nobody chose reads the people of the list it was shown; a customer's addresses are listed, saved and archived under its rights; the group command puts one customer in a group under the manage right; the configured price of a line checks that its customer is of the business; the requests to join a class name their people; #4993 the class feed names a class's teacher, the class booking reads the caller's own member or guest row; #5136 the bank line names whose payment it is; #5256 the walk-in, the roster and the appointment for a client read their people through service-only cores; the order history names the member who acted; the customer list and the keep action read customers under the manage right, the order save names its one-time customer; the passes the caller bought are found by their own member or guest row; the list of absences names who is away, and the classes one touches name the people booked under the rights that see bookings; the list of who read a client's record names the reader under a right of its own; the list of holds names the client each held record is about, to whoever administers the records; the customers of the classes, a booking at the desk and the passes about to end name a customer whom the business may book; what the returns hold of the till asks only whether a named customer is a business or a private person; an owner who takes the till of a declared period into the next return is read once more to see that they are an owner; the people of the made-up businesses a visitor sees, for a visitor's call alone; the operator names whose sight such a business lends
    expect(listed.every((l) => l.reason.trim().isNotEmpty), isTrue);
    final definers = contractDefiners(
      File('assets/instance/contract.txt').readAsStringSync(),
    );
    expect(missingFromContract(listed, definers), isEmpty);
  });
}
