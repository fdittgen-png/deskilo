<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->
# People

## Baseline

- Refs: #5571, #5603, #5448, #3855
- Who a person or a company is to the business, and what follows from it. A person is one identity with any number of
  relationships; none of them is a right. ADR 0014 puts a person's details on their profile, and a managed member's on the
  member record until it is claimed.

## Concepts and identity

| Concept | Meaning | Identity |
|---|---|---|
| Identity | Who somebody is, behind their account and their records | `directory_people.id`, named by `profiles.person_id`, `members.person_id` and `suppliers.person_id` |
| Relationship | What somebody is to this business: member, customer, client at the desk, teacher, employed here, supplier, contact of a customer or of a supplier | the record of each: `members`, `billing_parties`, `session_practitioners`, `suppliers`, `customer_contacts`, `supplier_contacts` |
| Role | What a member does here, as the business names it | `workspace_roles`, given in `workspace_role_members` |
| Right | What a role lets somebody read or do | the permissions of the role, asked through `has_permission` |
| Hit | A record that is, or could be, the person or company a form is about to make | no row of its own: answered by `same_person_v1` |
| Pair told apart | Two records somebody said are not the same | `people_told_apart`, the two ids in one order |
| Joining | Two records of one person or company, of which one stays | `record_joinings`; the record that went names the other in `members.joined_into` |

## Relationships and cardinalities

- A person has one identity and any number of relationships to a business, each with its own record and its own dates.
- A member, a client at the desk, a customer and somebody who left are one row of `members`; what a customer is invoiced as
  stands beside it, at most once.
- A customer or a supplier has any number of contacts; a contact belongs to exactly one of them.
- Two records stand in at most one pair told apart.

## States and transitions

Declared states: `open`, `told_apart`.

| from | event | guard | to | effects |
|---|---|---|---|---|
| `open` | "It is somebody else", once the new record is saved | the caller may make one of the records and reads both | `told_apart` | the pair is written; neither is a hit of the other any more |
| `told_apart` | either record is deleted, or its person's data are erased | always | `open` | the pair is deleted |

## Invariants

| invariant | enforcement |
|---|---|
| a hit is a question, never a decision: it joins nothing and stops nothing | `same_person_v1` is `stable` and writes nothing |
| two people may share an e-mail address or a telephone number: neither joins two records | `same_person_v1` answers with both; `directory_people` is merged only by `member_directory_person`, when an account claims its own member record |
| a person and a company are never the same | the `relation` of a hit in `same_person_v1`: `works_for` or `contact_of`, and `same` only between two of a kind; a supplier has one name for both and is taken for what is asked about |
| VAT number, registration number and e-mail address say "probably", telephone number and name with postal code "could be", the name alone is a quiet line | the `strength` of a hit in `same_person_v1` |
| facts are compared cleaned, a telephone number in international form with the country of its record | `person_compared_keys`, `phone_compared`, `name_compared` |
| an answer holds only what the caller reads anyway, and whoever reads a name alone is answered by the name that is shown | `same_person_v1` asks the rule of each kind: `billing_customers_readable`, `can_manage_managed_profile`, `member_profile_purposes`, `member_name_readable`, `session_teachers_v1`, `workspaces_permitting` |
| every column that refers to a member stays, moves or stops a joining | `member_column_decisions`, followed by `records_join_plan`; pgTAP 1441 is red for a column without a decision |
| what was issued, booked or paid keeps its record; whoever adds up a person's documents asks for all their records | `member_records` |
| a joined record takes no new row of its own; what belongs to something it has already is let through | the trigger `member_not_joined` on every column whose `new_row_when` in `member_column_decisions` is set; `scripts/records_join_race.sh` for two connections |
| a change of a member's status is asked for once: the same request gets its first answer, another one for the same status names the event that waits | `request_member_status_change` under the lock of the business; pgTAP `1448_membership_end_once`, `scripts/membership_end_race.sh` for two connections |
| what is still owed for something of before goes to the record that stays | `member_record_kept`, asked by whoever writes a new document for an old visit |
| nobody joins or separates their own record: somebody else decides | the reason `own_record` of `records_join_plan`, and `records_separate_v1` |
| a reason against a joining comes from details the reader reads; where one that decides is not read, the one reason is that somebody who reads it has to compare | the reason `details_not_seen` of `records_join_plan` |
| a joining gives no login, role or access to the other record | `records_join_v1`, the trigger `members_joined_frozen` |
| nothing is said about another business | every source of `same_person_v1` is of the business that asks |
| somebody whose data were erased is never named | `member_is_somebody`, `member_erased` |
| a line of a file is marked by the same comparison as a form, and nothing is joined, taken or refused by it | `take_on_remark` asks `same_person_hits`, the comparison behind `same_person_v1` |
| a file says of a record only what each of its readers reads | `take_on_rows.remarks` holds what everybody reads who may bring such a file; what one reader sees beyond that is in `take_on_row_remarks`, answered by `take_on_lines_v1` to that reader alone |
| who may make none of the records may not ask | `same_person_guard` |
| a pair told apart does not come again, and is lifted with either record | `people_told_apart`, the trigger `people_told_apart_lift` |
| a relationship is not a right: becoming a customer, teacher or supplier gives no access | rights come from `has_permission` alone |
| ending the membership does not end being a customer | `former_member_is_customer`, `billing_customer_ok` |
| the month somebody leaves in is invoiced once: the fee of its first day, none where they were paused on it, and the use as booked; the day of leaving counts, and no later month is invoiced | `member_there_in_month`, `member_billable_in`, asked by `preview_invoices_v1`, `create_invoice` and the run; pgTAP `1451_last_month_after_leaving` |
| a profile is written by its person only (ADR 0014) | the policies of `profiles` |
| a table that holds a person's name with an e-mail address or a telephone number says why it uses no record that exists | `test/lint/person_details_test.dart` |
| ending one role does not end another without saying so | not enforced: `member_roles_released` tells whoever manages the members afterwards |

## Processing

- A form asks when a field is left. It keeps the hits answered with "It is somebody else" until its record is saved, then
  calls `people_tell_apart_v1` with the new id, those hits and a request id. After a failure it sends the same request again;
  a request seen before is answered from the first. When it never comes to it, the question is asked once more.
- A form that opens a record that exists names it to `same_person_v1`, which leaves out the record itself and its pairs.

## Evidence

- `supabase/tests/database/1435_same_person.sql`: every reason with its strength, every kind with a reader who may and one who
  may not, the name shown, erased, archived, another business, and the pair.
- `supabase/tests/database/1433_former_member_customer.sql`: who left stays a customer, and gets nothing of a member.
- `supabase/tests/database/1441_records_join.sql`: the decisions, each refusal, the joining, the chain, taking it back, and a
  person's export and erasure over all their records.
- `1441_records_join_moves.sql`: a case for every column that moves or stops a joining, and who may ask.
  `1441_records_join_guard.sql`: what a joined record takes and what not. `1441_records_join_money.sql`: the bank, online payments,
  the figures, deposits, classes and courses.
- `scripts/records_join_race.sh`: two connections that join, separate, invoice and book for one record at the same moment.
- `scripts/membership_end_race.sh`: two connections that ask for the end of one membership at the same moment.
- `test/lint/person_details_test.dart`: the list of tables, red for a new one.
- No test: ending one role does not end another without saying so.
