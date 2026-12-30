// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1092 — a migration that re-creates a function FROM SCRATCH silently
// discards every anchored patch applied to it since.
//
// `CREATE OR REPLACE FUNCTION` replaces the whole body. When 0185
// re-created `create_workspace` to add `p_environment` and
// `p_with_twin`, it dropped both rules later migrations had patched in:
// 0165's founder `member_number` and 0166's "an owner must have an
// e-mail address". Neither was noticed for weeks, because nothing looks
// at a function's history — and the e-mail rule still held in
// `activate_co_owner`, patched by the same 0166 block, so it applied to
// a co-owner and not to the person creating the space.
//
// The same class cost this project a day once already (#960/0175, the
// detailed invoices). This is the guard: adding a wholesale re-creation
// of a previously-patched function fails the build and names it, so the
// author carries the patches forward deliberately instead of finding
// out from a field report.
//
// A pair here is NOT necessarily a bug — three of the four below were
// verified against the live database and had kept their patches. The
// set is frozen so that NEW pairs must be argued for; it may shrink,
// never grow.

import 'package:flutter_test/flutter_test.dart';
import 'lint_sources.dart';

/// `function` re-created after being patched, each verified by hand.
/// Recorded as `function@recreating-migration`. Closed at migration [_lastInlineReview]: a new pair goes into a file of
/// its own under [_reviewedFolder], so two migrations in flight never edit the same lines.
const _reviewed = {
  // 1261 restates save_customer_order_draft_v1 (1253, patched by 1256 and 1258) from its snapshot (supabase/schema/
  // functions, pg_get_functiondef of the replayed schema), which carries both patches (the line origins, the line
  // days); against it the change is the answer naming the draft's currency (3 lines). pgTAP 857 runs it; 850, 851,
  // 853 and 878 keep their answers.
  'save_customer_order_draft_v1@1261',
  // 1258 restates customer_order_json (1243, patched by 1248 and 1256) from its snapshot (supabase/schema/functions,
  // pg_get_functiondef of the replayed schema), which carries both patches (the payment, the line origins); against it
  // the change is the line days of each revision (1 line) and the order's ship day, its version and whether it is late
  // (4 lines). pgTAP 853 to 856 run it; 850, 872 to 882 keep their answers.
  'customer_order_json@1258',
  // 1256 restates create_order_from_quote_v1 (1122, patched by 1243 and 1248) from its snapshot (supabase/schema/
  // functions, pg_get_functiondef of the replayed schema), which carries both patches (the order's currency, the
  // customer's usual method); against it the change is the lines, each naming the quote line it came from (1 line).
  // pgTAP 850 and 851 run it; 721, 879 and 881 keep their answers.
  'create_order_from_quote_v1@1256',
  // 1257 restates session_notices_dispatch from its snapshot (pg_get_functiondef of the replayed schema), which carries
  // every patch since 1167 (the practitioner's kinds of 1254, the pass ending of 1255); against it the change is the
  // two decision kinds in the once-per-notice list and the decision (`request`) in the entry's payload.
  'session_notices_dispatch@1257',
  // 1253 restates save_customer_order_draft_v1 (1248, patched by 1250) and billing_customers_v1 (1102, patched by 1248)
  // from their snapshots (supabase/schema/functions, pg_get_functiondef of the replayed schema), which carry those
  // patches (the order's contact, the customer's usual method); against them the change is a new signature: the save
  // takes a one-time customer's party and its request, and the list leaves the one-time customers out unless asked.
  // pgTAP 897 to 899 run both; 881, 890 to 892 keep their answers.
  'save_customer_order_draft_v1@1253',
  'billing_customers_v1@1253',
  // 1248 restates save_customer_order_draft_v1 (1240, patched by 1242 and 1243) from its snapshot
  // (supabase/schema/functions, pg_get_functiondef of the replayed schema), which carries both patches; against it the
  // change is the first save of an order taking the header keys its customer gives (its usual method) for the keys the
  // save does not name (5 lines). pgTAP 881 runs it; 872 to 879 keep their answers.
  'save_customer_order_draft_v1@1248',
  // 1243 restates confirm_customer_order_v1 (1115, patched by 1240 and 1242) and customer_order_json (1161,
  // patched by 1240 and 1242) from their snapshots (supabase/schema/functions, pg_get_functiondef of the replayed
  // schema), which carry every one of those patches; against them the change is the order's currency: the confirmation
  // refuses a revision the issuer would price in another currency and freezes the currency in the header (14 lines),
  // the JSON says each revision's currency (1 line). pgTAP 878 and 879 run both; 872 to 877 keep their answers.
  'confirm_customer_order_v1@1243',
  'customer_order_json@1243',
  // 1235 restates invoice_lines_for(uuid, text) (0182, patched by 0403, 0467, 0688, 0738 and 0901) from its snapshot
  // (supabase/schema/functions, pg_get_functiondef of the replayed schema), which carries every one of those patches;
  // against it the change is the tax point read on the workspace's day (workspace_vat_tax_point). pgTAP 869 reads its
  // lines east and west of UTC; 35, 191 and 404 keep their answers.
  'invoice_lines_for@1235',
  // #5285: 1219 restates bank_statement_lines_v1 (1207, patched by 1208 and 1210) from its snapshot (supabase/schema/
  // functions, pg_get_functiondef of the replayed schema), which carries both patches; against it the change is the
  // line a transfer between own accounts pairs it with and the lines that could be, inserted before 'bill_payment'.
  // pgTAP 863 reads both; 857-860 keep their answers.
  'bank_statement_lines_v1@1219',
  // #5114: 1217 restates create_invoice (0142, patched 33 times since) from its snapshot (supabase/schema/functions,
  // pg_get_functiondef of the replayed schema), which carries every one of those patches; against it the change is the
  // gate read on the issue day (issuing_gate_on), the components read on the period's tax point, and the signature's
  // day read from one stamp taken at the start; its refusals keep their words and gain codes (#4415). pgTAP 806 issues
  // through it; 183, 150 and 425 keep their answers.
  'create_invoice@1217',
  // #5114: 1217 restates invoice_essentials_missing (0600, patched by 0701 and 1212) from its snapshot, which carries
  // those patches; against it the change is the gate and the default rate's validity read on the issue day
  // (workspace_today) instead of the database's day (2 lines, migration_share). pgTAP 806 issues through it.
  'invoice_essentials_missing@1217',
  // #5248: 1213 restates member_statement (whole in 1204) from its snapshot (supabase/schema/functions,
  // pg_get_functiondef of the replayed schema), which carries 1204's month units and its two DKN01 refusals; against that
  // body the change is the deal block alone, applied only while priceNegotiations is on (8 lines, migration_share).
  // pgTAP 930 runs it with the feature on and off.
  'member_statement@1213',
  // #5202: 1208 restates pay_bill_from_bank_line_v1 (1202, patched by 1207) and reconcile_bank_line_out_v1 (0603, patched
  // since) from their snapshots (supabase/schema/functions, pg_get_functiondef of the replayed schema), which carry
  // those patches; against them the change is a payment up to what is left of the line, the first in the column and
  // every further one in bank_line_payments, and a bill paid for the least of what is left and what remains of it.
  // pgTAP 859 runs both; 331, 853 and 858 keep their answers.
  'pay_bill_from_bank_line_v1@1208',
  'reconcile_bank_line_out_v1@1208',
  // BK1 (#5213, #5204): 1207 restates bank_statement_lines_v1 (0603, patched by 1202 and twice by 1207) from its
  // snapshot (supabase/schema/functions, pg_get_functiondef of the replayed schema), which carries every one of those
  // patches; against it the change is the declared payment of an attached line, the declared candidates and the refund
  // candidates inserted before 'bill_payment' (57 lines). pgTAP 858 reads all three; 855-857 keep their answers.
  'bank_statement_lines_v1@1207',
  // #5157/1204 restates assert_member_quota, member_statement and update_reservation from their snapshots (supabase/schema/
  // functions, pg_get_functiondef of the replayed schema, which carries every anchored patch since each one's last whole
  // definition); against those bodies the change is the month's units read from member_month_units (the guard, 10 of 372
  // lines of the statement, with its two refusals coded DKN01) and the edit's place check through assert_place_free.
  // pgTAP 803 and 804 run each, and
  // 405, 425 and 445 keep their answers (Tools · Database preview).
  'assert_member_quota@1204',
  'member_statement@1204',
  'update_reservation@1204',
  // 1204 restates create_series from its snapshot before patching it (#5158): the dev project's body had drifted from the
  // replay; the body is restated from the snapshot, with every anchored patch since 0079, with its refusals coded,
  // named exception classes and make_interval (#5247 for create_series).
  'create_series@1204',
  // #5136: 1202 restates customer_statement_items (0751, patched twice since) from its snapshot, which carries both
  // patches; against it the change is one more credit left out, a payment taken back from its bank movement (2 lines).
  'customer_statement_items@1202',
  // #5113: 1212 restates workspace_readiness (its third patch would pass the ceiling) from its snapshot
  // (supabase/schema/functions, pg_get_functiondef of the replayed schema), which carries every patch since 0399; against
  // that body the change is the legal identity step naming the sites that need a house and DKN01 on the refusal of a
  // caller who does not configure the business, its words unchanged (9 lines, migration_share). pgTAP 904 reads the
  // step; 73 and 250 keep their answers.
  'workspace_readiness@1212',
  // #4454: 1194 restates save_supplier_item_mapping_v1 (0837, patched by 0856 and 1007), save_stock_location_v1 (0836,
  // patched by 0847 and 0855) and save_stock_item_v1 (0836, patched eight times through 1035) from their snapshots
  // (supabase/schema/functions, pg_get_functiondef of the replayed schema), which carry every one of those patches; against
  // those bodies the change is the request store read and written through request_begin and request_finish (5 lines of
  // each, migration_share), and in save_stock_item_v1 the two factor casts' catch-alls named (invalid_text_representation
  // or numeric_value_out_of_range, the only errors a text-to-bigint cast raises; 7 lines). pgTAP 902 runs each; 487, 488
  // and 498 keep their answers.
  'save_supplier_item_mapping_v1@1194',
  'save_stock_location_v1@1194',
  'save_stock_item_v1@1194',
  // #4932: 1185 restates counter_readiness_v1 and counter_require_operation from their snapshots
  // (supabase/schema/functions, pg_get_functiondef of the replayed schema), which carry 1072's patch (the adapter switch,
  // counter_adapter_on); against those bodies the change is the mandatory operations and the commissioning (readiness) and
  // the commissioning check for issuing a receipt and settling an invoice (the gate). pgTAP 777 runs both.
  'counter_readiness_v1@1185',
  'counter_require_operation@1185',
  // #3636: 1167 restates session_generate from its snapshot (supabase/schema/functions, pg_get_functiondef of the
  // replayed schema), which carries 1105's patch (no shared-room refusal; a DKO15 occurrence skipped and reported as
  // `skipped`); against that body the change is p_booked (move / cancel of the booked sessions) and the `moved` and
  // `called_off` lists. pgTAP 760 runs, rolled back on dev over 1165..1167.
  'session_generate@1167',
  // #4904: 1183 restates apply_stock_on_confirm from its snapshot (supabase/schema/functions, pg_get_functiondef of the
  // replayed schema), which carries every patch since 0747; against that body the change is the consumption's place:
  // invoice_sale_place instead of MAIN, and DKI01 when it is no place to sell from. pgTAP 410 asserts both.
  'apply_stock_on_confirm@1183',
  // #5011: 1165 restates project_work_v1 from its snapshot (supabase/schema/functions, pg_get_functiondef of the replayed
  // schema through 1164), which carries 1162's minor digits, 1163's category_id and 1164's search_path; against that body
  // the change is the 'update' action. pgTAP 758 runs, rolled back on dev over 1156..1165.
  'project_work_v1@1165',
  // #5012: 1168 restates project_work_v1 from 1165, which carries 1162's minor digits, 1163's category_id and 1164's
  // search_path; its snapshot differs from 1165's only by the 'invoice' action and its two variables (CI's database job
  // confirms the replayed body). pgTAP 760 proves the action.
  'project_work_v1@1168',
  // #4971: 1156 restates counter_offline_sync_v1 from its snapshot (supabase/schema/functions, pg_get_functiondef of the
  // replayed schema), which carries 0957's per-device source and 0965's line prices; against that body the one line that
  // changes is the cash tender naming the cash given (`'cash_given_minor', v_given`). pgTAP 754 asserts it.
  'counter_offline_sync_v1@1156',
  // #4881: 1149 restates respond_to_event from pg_get_functiondef on the dev project (10 Dec), carrying every anchored
  // patch since 0101 (0742's codes, 0800, 0803's and 0804's reading rules, 0813); a line diff of the live body against
  // 1149's is the subject's say limited to another's act (v_subject_decides) and three refusals naming DKN01, nothing
  // else. pgTAP 749 runs.
  'respond_to_event@1149',
  // #2833 slice 2: 1142 restates public_workspace_offer from pg_get_functiondef on the dev project (10 Dec), carrying
  // 1022's patch (a stockable item is a product, never on the page, and the page's order and limit); a line diff of the
  // live body against 1142's is the five offer terms added to each service's card, nothing else. pgTAP 626 and 742 run.
  'public_workspace_offer@1142',
  // #3704 C3 part 2: 1141 restates mcp_execute_v1 from pg_get_functiondef on the dev project (10 Dec), carrying every
  // anchored patch through 1104 (the DKK, DKI, DKN01 and DKP03..08 catch lists); a line diff of the live body against
  // 1141's is DKS02 added to the invalid_parameter_value branch, nothing else. pgTAP 259 answers the same before and after.
  'mcp_execute_v1@1141',
  // #4735 M3: 1134 restates export_my_personal_data_v1 from pg_get_functiondef on the dev project (8 Dec), carrying
  // 0616's, 0670's and 0801's patches (presence, birthday, personal invoice groups); a line diff of the live body
  // against 1134's is the meetings and the invitations added at its end, nothing else.
  'export_my_personal_data_v1@1134',
  // #4736: 1126 restates standalone_invoice_issue_core from the snapshot of the LIVE body
  // (supabase/schema/functions/, written from pg_get_functiondef after 1114), carrying 1114's patch (the draft's payment
  // terms in force while the invoice is written: both set_config lines) and adding only the seller's sales order (BT-14);
  // the diff against the snapshot is that one expression. Not probed on dev: pgTAP 727 and the database job are the proof.
  'standalone_invoice_issue_core@1126',
  // #4718 P4: 1123 restates session_entitlement_take from the LIVE dev body (pg_get_functiondef at schema 1120, the
  // snapshot), carrying 1116's patch (only what is counted in sessions) and adding, with the catalogue on, the passes
  // counted in hours, spent by the session's length (price_units_in). Probed on dev with 724 (red first), 677, 679, 681,
  // 718 and the schema-wide set, rolled back.
  'session_entitlement_take@1123',
  // #4690 step 5: 1110 restates enforce_one_place from the LIVE dev body (pg_get_functiondef at schema 1108), carried
  // verbatim with every earlier patch, adding `not new.rented` and `not r.rented`: a booking of a place rented to a
  // billing customer neither meets the member's one-place rule nor counts against it. Probed on dev with 710 (red
  // first), 707, 240, 111, 114, 118, 119, 122, 143 and the schema-wide set, rolled back.
  'enforce_one_place@1110',
  // #3855/#4690 1107 restates event_type_view_permissions and event_type_waits_for_decision from the LIVE dev bodies
  // (pg_get_functiondef at schema 1105, the snapshots): carried verbatim with every earlier type, adding
  // supplier_party_link (managePurchases) and member_roles_left (manageMembers), neither waiting for a decision; and
  // erase_my_membership, carried verbatim with every earlier patch, adding the erasure flag the leaving rule reads.
  // Probed on dev with pgTAP 709, 653, 455, 350, 113, 414, 282 and the schema-wide set, rolled back.
  'event_type_view_permissions@1107',
  'event_type_waits_for_decision@1107',
  'erase_my_membership@1107',
  // #4690 step 3: 1108 restates the two from 1107's whole definitions (the snapshots predicted over 1107), carried
  // verbatim, adding party_link_requested (manageMembers, waits for no decision). Probed on dev with 711, 653, 709, 456
  // and the schema-wide set, rolled back.
  'event_type_view_permissions@1108',
  'event_type_waits_for_decision@1108',
  // #3635: 1178 restates event_type_view_permissions and event_type_waits_for_decision once, to read the rows of
  // event_type_entries (the event types as a registry, between the EVENT TYPE ROWS markers). The rows carry the live
  // bodies (supabase/schema/functions, pg_get_functiondef of the replayed schema: 1108 with 1166's and 1167's patches)
  // type for type, plus session_late_check_in; the bodies are short (no share line). pgTAP 775 compares, for every type
  // of events_type_check and for one with no row, the new answers against the old bodies copied verbatim. Neither
  // function is restated or patched again: event_type_registry_test fails any later migration that does.
  'event_type_view_permissions@1178',
  'event_type_waits_for_decision@1178',
  // #4648/1106 restates tax_reference_valid from the LIVE dev body (pg_get_functiondef at schema 1102, the snapshot):
  // every earlier patch is carried (0605's last whole text and the country branch of 0634); it adds the country's
  // wallets and names the two exceptions its checks catch (a date that does not parse, a pattern that does not
  // compile); probed on dev with pgTAP 707 and the tax reference files, rolled back.
  'tax_reference_valid@1106',
  // #4647/1104 restates mcp_execute_v1 from the LIVE dev body (pg_get_functiondef at schema 1101, the snapshot): the body
  // is carried verbatim with every earlier patch (the DKK, DKI/DKD and DKN lists); it adds the six DKP codes to the caught
  // list and gives 'not authenticated' its DKN01; probed on dev with pgTAP 328, 327, 59, 61, 406 and 409, rolled back.
  'mcp_execute_v1@1104',
  // #4996/1161 restates customer_quote_json and customer_quote_line_clean from the LIVE dev bodies (pg_get_functiondef at
  // schema 1154, the function snapshots of supabase/schema/functions): each body is carried verbatim, every earlier patch
  // with it (1114's payment terms and 1120's order on the quote, 0996's service on the line); they add only the line
  // numbers (`line_numbers`, `line_no`), and the predicted snapshots differ from the old ones by those lines alone;
  // probed on dev with pgTAP 755, rolled back.
  'customer_quote_json@1161',
  'customer_quote_line_clean@1161',
  // #3635/1097 restates has_permission_raw (and member_permission_raw) from the LIVE dev body (pg_get_functiondef at
  // schema 1092, the snapshot of 1055's text): the body is carried verbatim, every earlier patch with it; it only adds
  // viewRoster and checkInSessions to the admin defaults; probed on dev with pgTAP 474, 51 and 697, rolled back.
  'has_permission_raw@1097',
  // #3641/1090 restates workspace_setup_status from the LIVE dev body (pg_get_functiondef at schema 1085): its logic md5,
  // comments and whitespace aside, equals the snapshot's (3da40716…), so every earlier patch is carried; it adds the five
  // session detectors and codes the refusal DKN01 (sentence kept); probed on dev with pgTAP 691, rolled back.
  'workspace_setup_status@1090',
  // #4690/1113 restates workspace_setup_status from the LIVE dev body (pg_get_functiondef at schema 1108): its prosrc md5
  // (cd606b92…) equals 1090's text, so every earlier patch is carried; it adds the shared_roles, shared_room and
  // space_rental detectors; probed on dev with pgTAP 715, rolled back.
  'workspace_setup_status@1113',
  // #3636/1085 restates calendar_items from the LIVE dev body (pg_get_functiondef at schema 1080): its logic md5, comments
  // and whitespace aside, equals the snapshot's (9ad37e4e…), so every earlier patch is carried; it adds the kind
  // 'session', codes its two refusals (DKO12, DKO13, sentences kept) and revokes anon; probed on dev, rolled back.
  'calendar_items@1085',
  // #3632/1080 restates export_my_data from the LIVE dev body (pg_get_functiondef at schema 1077, md5
  // 79bc879977735a6a2c4066cd0f6fbc72): its logic equals the snapshot's (only comments differ), so every earlier patch is
  // carried; it adds the three session keys and the privacy refusal's DKZ01 (sentence kept); probed on dev, rolled back.
  'export_my_data@1080',
  // #3633/1081 restates export_my_data from 1080's whole body, whose base is the LIVE dev body that pair names (md5
  // 79bc879977735a6a2c4066cd0f6fbc72 again at schema 1079: no patch since); it adds only the six keys of what a person
  // holds (migration_share: 25 of 186 lines); probed on dev, rolled back.
  'export_my_data@1081',
  // #4352/1180 restates export_my_data from its live body (the snapshot of supabase/schema/functions at 1166: 1081 as
  // patched by 1159's class keys and 1166's notice keys), carrying both patches; it moves the 37 keys read whole to rows
  // of personal_export_tables that the function reads in one loop (migration_share: 24 of 140 lines), and every other key
  // is its code unchanged; pgTAP 766 compares the export with that body verbatim, rolled back.
  'export_my_data@1180',
  // #4668/1082 (ported from #4492's 0981) restates stock_record from the LIVE dev body (pg_get_functiondef at schema
  // 1081, md5 1eebb71866fb04dfe3edf876d398e87d: 0837 as patched by 0840, 0896 and 0941, unchanged since that port was
  // written) and adds only the two facts of a loss to the insert; probed on dev, rolled back.
  'stock_record@1082',
  // #4668/1084 (ported from #4492's 0980) restates counter_receipt_finalize_v1 from the LIVE dev body (pg_get_functiondef
  // at schema 1082, md5 ef62bdcefa83...: 0947 as patched by 0973's four anchors, unchanged since that port was written)
  // and changes only the place a goods line leaves from and a returned deposit comes back to: the selling place of the
  // receipt's till, planned over it and the places below it; probed on dev, rolled back.
  'counter_receipt_finalize_v1@1084',
  // #4614/1071 restates counter_cash_entry_v1 from the LIVE dev body (pg_get_functiondef at schema 1067, md5
  // 42339a6f0edaa283d05524b18ec7e1f6, equal to its snapshot: 0907's text with 0999's cash reasons carried) and adds only
  // the German TSE check before the insert and a DK code for a malformed request; probed on dev, rolled back.
  'counter_cash_entry_v1@1071',
  // #4614/1071 restates counter_refund_v1 from the LIVE dev body (pg_get_functiondef at schema 1067, md5
  // 5bdff69dd04a70347b6f4fa43d3dbbc2, equal to its snapshot: 0895's text with 0907's drawer session carried) and adds only
  // the German TSE check before the parts are written and a DK code for a malformed request; probed on dev, rolled back.
  'counter_refund_v1@1071',
  // #4611/1070 restates counter_receipt_correct_v1 from the LIVE dev body (pg_get_functiondef at schema 1067, md5
  // 181ef537604f6752554c59fef509a010, equal to its snapshot: 0894's text with 0973's returned-deposit negation carried) and
  // adds only the German TSE check before the insert and a DK code for a malformed request; probed on dev, rolled back.
  'counter_receipt_correct_v1@1070',
  // #4561/1068 restates standalone_invoice_goods_post from the LIVE dev body (pg_get_functiondef at schema 1066, md5
  // 01b4fa5ada72eb66a8b868ffef484419: 0942's text with 0945's track freeze and 0983's sale place carried) and adds only
  // the goodsDelivery skip after the goods_off refusal. The predicted snapshot differs from the live body by those four
  // lines only; the migration ran on dev with 1067, rolled back.
  'standalone_invoice_goods_post@1068',
  // #4561/1068 restates stock_apply_lines from the LIVE dev body (pg_get_functiondef at schema 1066, md5
  // f3bd637701b075bd3a82dc966412b15f: 0847's text with its seven anchored patches carried) and adds only a delivery as a
  // sale's document, counted only when the delivery command set `deskilo.delivery_links` and the delivery exists in the
  // space (pgTAP 670 shows stock_move_v1 refused with one); its two catch-all handlers now name the four piece refusals they
  // rewrite (DKG22/23/25/26), the same behaviour. The predicted snapshot differs from the live body by those lines only;
  // pgTAP 670 and the stock suites ran on dev with it, rolled back.
  'stock_apply_lines@1068',
  // #4522/1062 restates invoice_legal_snapshot from the LIVE dev body (pg_get_functiondef at schema 1059, md5
  // c29dbdeda64fbd531bcdcdeaffec1d3c, line for line 0794's text, so every rule an earlier patch carried into 0794 is in it)
  // and adds only the payment-term profile in force as `terms`. pgTAP 665 green on dev with 1062 (9 of 9), rolled back; the
  // predicted snapshot differs from 0794's by those lines only.
  'invoice_legal_snapshot@1062',
  // #4574/1057 restates counter_line_prices from 1055's body (its newest definition; supabase/schema/functions/ predicted
  // after 1055) and adds only the amount asked of a weighed item read into the quantity. pgTAP 661, 659, 657 and 656
  // green on dev with 1055 and 1057, rolled back.
  'counter_line_prices@1057',
  // #4681/1096 restates counter_line_prices from the LIVE dev body (pg_get_functiondef at schema 1092, the snapshot's 1057
  // text) and changes only the item's list price to its price of the day (item_promo_price, else price_cents) in the list
  // price, the weighed amount and the discount. pgTAP 696 and every counter suite that prices a line (520-532, 553-582,
  // 659, 661, 690) green on dev with it, rolled back.
  'counter_line_prices@1096',
  // #4583/1058 restates counter_receipt_draft_v1 from 1055's text (itself the LIVE dev body at schema 1053 with the
  // receipt named to the transaction) and adds only the customer's note: read, refused when longer than 500 characters or
  // holding a control character, kept on the receipt and answered back. pgTAP 660 green on dev with it, rolled back
  // (10 of 10); the predicted snapshot differs from 1055's by the note's lines only.
  'counter_receipt_draft_v1@1058',
  // #4554/1056 restates counter_cash_reason_save_v1 from the LIVE dev body (pg_get_functiondef at schema 1053: 0999 with
  // 1025's processes price_override and stock_count_difference) and changes only the update branch: a long name kept from
  // the old setting saves unchanged. pgTAP 607, 623 and 635 green on dev with it, rolled back.
  'counter_cash_reason_save_v1@1056',
  // #4575/1055 restates counter_line_prices from the LIVE dev body (pg_get_functiondef at schema 1053, 1053's text) and
  // changes only the discount above the limit: the cashier's approveCounterDiscounts or an approval of this receipt, item
  // and percent, stamped on the line; a body's approver taken out. has_permission_raw and member_permission_raw from their
  // live bodies (0964's text) with approveCounterDiscounts added to the admin defaults. pgTAP 659, 573, 474 and the
  // counter draft suites green on dev with it, rolled back.
  'counter_line_prices@1055',
  'has_permission_raw@1055',
  'member_permission_raw@1055',
  // #4575/1055 restates counter_receipt_draft_v1 from the LIVE dev body (pg_get_functiondef at schema 1053: 0894 with 0908's
  // session and 0965's line prices patched in) and adds only the receipt named to the transaction before its lines are
  // priced. pgTAP 659, 573, 520, 555 and the counter draft suites green on dev with it, rolled back.
  'counter_receipt_draft_v1@1055',
  // #4573/1053 restates counter_line_prices from the LIVE dev body (pg_get_functiondef at schema 1052: 0973 with 1025's
  // reason codes patched in; the snapshot's md5 equals the live one) and adds only one line, a body's age_confirmed_by
  // taken out. pgTAP 657 and every counter draft suite (520-587, 609, 612, 623, 650, 656) green on dev with it, rolled back.
  'counter_line_prices@1053',
  // #4168/1049 restates event_type_view_permissions and event_type_waits_for_decision from their LIVE definitions on dev
  // (pg_get_functiondef, every patch carried: 0802's lists and the later types up to einvoice_outcome_unknown), adding
  // billing_party_link_requested only; the predicted snapshots of both equal the live ones plus that type. pgTAP 653,
  // 13, 455 and 456 green on dev with it, rolled back.
  'event_type_view_permissions@1049',
  'event_type_waits_for_decision@1049',
  // #4162/1050 restates standalone_invoice_issue_core from the LIVE dev body (pg_get_functiondef at schema 1048: 0820 with
  // the anchored patches since) and adds only the legacy labels before the signature, the issue instant as v_issued and
  // its rate cast's named exception (invalid_text_representation, the only error the cast raises).
  // pgTAP 654, 473, 478, 479, 480, 494, 557, 562, 586, 644, 648 and 651 green on dev with 1050, rolled back.
  'standalone_invoice_issue_core@1050',
  // #4479/0992 restates item_group_param_kind from 0883's body as 0980 left it: the same three lists, the seven unit
  // parameters moved from 'proposal' to 'item'. pgTAP 600 and 588 green on dev with it, rolled back.
  'item_group_param_kind@0992',
  // #4479/0968 restates stock_to_inventory, stock_unit_factor and workspace_unit_convert from the bodies the earlier patches
  // left (0747/0836/0951 with 0952's item units and 0963's package dimension): the dimension step is replaced by
  // unit_factor/unit_convert, every other line is theirs. Proved on dev rolled back: 27 cases, parity table 15 cases.
  'stock_to_inventory@0968',
  'stock_unit_factor@0968',
  'workspace_unit_convert@0968',
  // #4448/0958 restates has_permission_raw from the LIVE dev definition (pg_get_functiondef at schema 956, the body every
  // later patch left: the custom roles branch, the co-owner, admin and member branches and the adminInvoicing grant) and
  // adds only 'configureTill' to the admin defaults; pgTAP 571 green on dev with 0958 and 0959, rolled back.
  'has_permission_raw@0958',
  // #4476/0964 restates has_permission_raw from 0958's text (the live dev body at schema 959, nothing patched it since) and
  // adds only 'overrideTillPrice' to the admin defaults; pgTAP 573 green on dev with 0964 and 0965, rolled back.
  'has_permission_raw@0964',
  // #4492/0976 restates counter_goods_return_v1 from the replayed body (the effective schema of Quality run 45834744067,
  // master at schema 974): 0897's text with the one condition 0973 patched in, a returned deposit refused, carried over.
  // What differs is the return itself: the sale's own movements, lot by lot, bounded by what is still out, recorded as
  // a reversal. pgTAP 587, 525, 580 and 581 green on the replay with it (Tools · Database preview).
  'counter_goods_return_v1@0976',
  // #4372/1066 restates counter_goods_return_v1 from 0976's text: the live dev body (pg_get_functiondef at schema 1063)
  // is 0976's, with 0973's returned-deposit condition carried; 1066 adds only the pieces a line names. pgTAP 669 green on
  // dev with 1066, rolled back.
  'counter_goods_return_v1@1066',
  // #4476/0965 patches counter_receipt_draft_v1 at one asserted anchor of its live dev body (0894 + 0908): its lines pass
  // counter_line_prices first. pgTAP 573 green, and every counter suite (520-532, 553-570) unchanged with it, rolled back.
  'counter_receipt_draft_v1@0965',
  // #4476/0965 patches counter_offline_sync_v1 at one asserted anchor of its live dev body (0944): before it drafts a sale it
  // marks its transaction (deskilo.counter_offline_sync), the only way a line keeps the offline price tolerance. 555 and 570
  // green with it, rolled back.
  'counter_offline_sync_v1@0965',
  // #4436/0947 restates counter_receipt_finalize_v1 from the LIVE dev body (pg_get_functiondef at schema 943:
  // md5(prosrc) 82076ff9fd420cc1a000a8265d50d298, the 0939 body, which carries 0908's share lock on the sale's till
  // session). The diff to it adds only the goods items' lock before their lots are planned and the plan around what
  // the earlier lines take; pgTAP 561, 553, 525 and 520 green on dev with 0947, rolled back.
  'counter_receipt_finalize_v1@0947',
  // #4433/0950 restates void_invoice from 0942; the LIVE dev body (md5(prosrc) ee1554f252cb3d770df13ae186c96155, schema
  // 943) is 0942's byte for byte, and 0950 differs only where an unknown invoice now meets issuing_member like a foreign one.
  'void_invoice@0950',
  // #4165/0901 restates settle_online_payment from the LIVE dev definition
  // (pg_get_functiondef, the 0797 body with 0393's gate and 0757's
  // captured/reversed return) and adds only the explicit branch: the
  // credit's posting day and mode. pgTAP 449, 419 and 527.
  'settle_online_payment@0901',
  // #4165/0901 restates move_payment_credit_v1 from the LIVE dev definition
  // (the 0690 body) and changes only the mode the moved credit and its
  // reversal carry and the invoiced-month guards for explicit credits.
  // pgTAP 364, 366 and 528.
  'move_payment_credit_v1@0901',
  // #4153/0809 carries the live mcp_read_v1 definition, including its
  // place, feature, consent-ceiling and event-type guards. Only booking
  // event visibility is added to validation reads; pgTAP 463 executes them.
  'mcp_read_v1@0809',
  // The live capacity reader keeps its history and analytics gates. Only
  // the live-floor visibility check excludes historical-only ids; pgTAP334.
  'kpi_seat_capacity@0809',
  // #3745/0721 restates start_space_inquiry and send_inquiry_message from
  // the LIVE dev definitions (0316 with 0324's feature_operation_allowed
  // gate) as start_space_inquiry_v1 / send_inquiry_message_v1, and the
  // older two delegate to them. pgTAP 390, 101 and 110.
  'start_space_inquiry@0721',
  'send_inquiry_message@0721',
  // #3671/0717 restates match_invoice from the LIVE dev definition
  // (pg_get_functiondef), so every earlier anchored rule is carried verbatim;
  // the change is the optional part (p_amount_cents) and "what is left of the
  // payment" in place of "the payment has a row". pgTAP 388 and 199.
  'match_invoice@0717',
  // #3671/0718 restates match_invoice from the LIVE dev definition (the
  // 0717 body, pg_get_functiondef) and changes only the locks (invoice,
  // aggregate, payment `for update`) and what is still due on a standing
  // partial (invoice_still_due_cents). pgTAP 389, 388 and 199.
  'match_invoice@0718',
  // #3556/0797 moves match_invoice's body, taken from the LIVE dev
  // definition (pg_get_functiondef, the 0718 body), into match_invoice_part
  // verbatim except the actor parameter and the claim_source in the event;
  // match_invoice keeps the permission check and calls it. open_payment_intent
  // and settle_online_payment are restated from their live definitions too
  // (0393's onlinePayments gate, 0757's captured/reversed return). pgTAP 449,
  // 388, 199 and 160.
  'match_invoice@0797',
  // #2356/0407 restates set_vat_rates from the LIVE dev definition
  // (pg_get_functiondef): 0170's anchored group_key / outside_base /
  // exemption_reason columns and 0180's has_permission('manageBilling')
  // are carried verbatim; the change is the DKV01 refusal of a new percent
  // on a rate in force while an invoice was issued. pgTAP 169 saves rates.
  'set_vat_rates@0407',
  // #2357/0402 restates mark_vat_declaration_submitted from the LIVE dev
  // definition (pg_get_functiondef): 0165's anchored DECL- number draw
  // (next_document_number when number = '') is carried verbatim; the
  // change is the channel (manual | export), the required receipt, the
  // prepared-only rule, the recompute check and the writer token.
  // pgTAP 166 files a return and asserts its DECL- number.
  'mark_vat_declaration_submitted@0402',
  // #2357/0406 restates it again from 0402's body (the LIVE dev
  // definition, md5-checked before the apply): 0165's DECL- draw is still
  // carried verbatim; the additions are the overlap refusal and the
  // vat_return_entries insert. pgTAP 166 and 169 file returns and assert
  // the number and the recorded entries.
  'mark_vat_declaration_submitted@0406',
  // #2145/0358 restates mcp_read_v1 whole. The LIVE dev body is 0275's
  // with 0345's one anchored change (free = mcp_seat_bookable(...) is
  // null), comments and blank lines aside; the new body keeps that verdict
  // and every other branch verbatim, and adds labels, the level/office
  // filters and an id-true cursor. pgTAP 144 drives availability paging,
  // the filters and the engine verdict.
  'mcp_read_v1@0358',
  // #2391/0411 restates mcp_read_v1 whole again from the LIVE dev body
  // (pg_get_functiondef, 0358's text): every branch verbatim except the
  // validation rows (own rows only under an `own` ceiling) and
  // availability over the four kinds, whose verdict moves from
  // mcp_seat_bookable to mcp_place_bookable (the same engine probe for any
  // kind). pgTAP 170 drives both; 129 pins the engine call.
  'mcp_read_v1@0411',
  // #2631/0442 restates mcp_read_v1 whole from the LIVE dev body
  // (pg_get_functiondef after 0411): every branch verbatim; the changes are
  // the two new availability kinds (room, parking) and the seat branch's
  // kind column read from seats.resource_kind behind resource_kind_enabled.
  // pgTAP 194 drives room availability; 144/170 drive the seat kinds.
  'mcp_read_v1@0442',
  // #2137/0361 restates create_invitation from the LIVE dev definition
  // (pg_get_functiondef), so every earlier anchored patch (environments,
  // handover, prod access) is carried; the one change is that a member
  // invitation also accepts manageMembers. pgTAP 146 drives it.
  'create_invitation@0361',
  // #1922/0334 restates sweep_payment_reminders and record_invoice_reminder
  // once more, from 0331's bodies (the live dev definitions): the row
  // lock, the feature gate and the shared invoice_dunning_state_core are
  // unchanged; the push moved into reminder_queue_push so its outcome is
  // recorded instead of swallowed. pgTAP 120 drives both paths.
  'sweep_payment_reminders@0334',
  'record_invoice_reminder@0334',
  // #1913/0331 restates sweep_payment_reminders and record_invoice_reminder
  // around the shared invoice_dunning_state_core. Both new bodies were
  // built from pg_get_functiondef on the LIVE dev project, which already
  // carried 0162's per-invoice row lock and 0227's feature_effective_in
  // gate; both are kept verbatim, and pgTAP 117 drives the sweep and the
  // manual path under real authenticated roles.
  'sweep_payment_reminders@0331',
  'record_invoice_reminder@0331',
  // #1276 S3/0230 re-creates preview_deployment as a caller of
  // configuration_change_set. The body was read from pg_get_functiondef on
  // the LIVE project, so 0190's design-image additions are carried forward
  // verbatim. A rolled-back harness captured the old output for all eight
  // live and fixture pair directions, applied 0230, and compared: identical.
  // The one deliberate difference is number series, which the old
  // entity_row_key misreported as removed and re-added.
  'preview_deployment@0230',
  // #1276 S1/0219 restates deployable_entities to add `merge_policy` and
  // `group` to each of the eighteen entities. The new body was built FROM
  // `pg_get_functiondef` on the live project — the post-patch state by
  // definition — and a rolled-back harness asserted that all five
  // pre-existing keys (key, kind, requires, workspace_keys, tables)
  // survive on all eighteen, so nothing an earlier migration established
  // was dropped. The function is pure data with no logic to lose.
  'deployable_entities@0219',
  // #1320/0217 restates next_document_number from pg_get_functiondef on
  // the LIVE project (post-patch by definition): the defaults upsert, the
  // gapless row lock and number_sequence_format are carried unchanged;
  // only the restart decision and the re-key were changed, and a
  // rolled-back pgTAP run drew every scenario of 15_number_series.sql.
  'next_document_number@0217',
  // 0185 lost BOTH patches. Restored by 0192, with a live harness.
  'create_workspace@0185',
  // 0180/0185 kept the 0139/0154 permission additions — verified in
  // pg_get_functiondef on the live project.
  'has_permission@0180',
  'has_permission@0185',
  // 0182 rewrote both for #985 (dated rate versions) and kept the
  // earlier rules; the 2-arg invoice_lines_for body still carries
  // 0156's credit-VAT coalesce, and set_vat_rates still carries
  // 0170's group_key / outside_base / exemption_reason.
  'invoice_lines_for@0182',
  'set_vat_rates@0182',
  // #1110/0200 adds `origin` to the three paths that create a member.
  // The bodies were not taken from an earlier migration file — they were
  // read out of `pg_get_functiondef` on the LIVE project, which is the
  // post-patch state by definition, and the one line each was added to
  // them. That is the only way to re-create a patched function without
  // guessing, and unlike carrying patches forward by hand it cannot
  // silently miss one.
  //
  // Verified afterwards by reading the live definitions back:
  // create_workspace still carries 0166's `user_has_email` and 0165's
  // `next_document_number`; join_workspace still carries 0165's numbering,
  // 0153's managed-identity claim and the member_join event;
  // create_managed_member still carries 0153's identity row and 0161's
  // data_access_log write.
  'create_workspace@0200',
  'join_workspace@0200',
  'create_managed_member@0200',
  // #1119/0201 adds the environment choice to create_invitation. Same
  // method as 0200's three: the body came out of `pg_get_functiondef`
  // on the live project, not from an older file. The old five-argument
  // signature is DROPPED in the same migration — an overload whose
  // extra parameter has a default is ambiguous against an exact-arity
  // sibling, and leaving both would have broken every existing caller.
  //
  // `join_workspace` is NOT in this list for 0201: that one is a
  // genuine anchored patch, with four asserted anchors and four
  // post-conditions, precisely so that this function is not re-created
  // twice in two migrations.
  'create_invitation@0201',
  // #1063/0202 gives create_workspace the feature flags to write at
  // creation. Body from `pg_get_functiondef` on the live project again,
  // and verified after applying: it still carries 0166's
  // `user_has_email`, 0165's numbering and #1110's 'founder'.
  //
  // The six-argument signature is dropped in the same migration, for
  // the reason 0201 discovered: an overload whose extra parameter has a
  // default is ambiguous against an exact-arity sibling, and the harness
  // reproduced the refusal ("function ... is not unique") before the
  // drop was added.
  'create_workspace@0202',
  // #4397: restated whole from the live definition on dev (0133 + the anchored patches of 0137, 0139 and 0161 as dev holds them);
  // pgTAP 475 and 640 prove the body.
  'who_can_access_me@1034',
  // 1264 restates join_workspace (whole in 0200, patched by 0201, 0221, 0781 and 0782, past the ceiling) from its
  // snapshot (supabase/schema/functions, pg_get_functiondef of the replayed schema), which carries every one of those
  // patches; against it the change is the claimed identity's country, copied only when the postal list holds it, and
  // its refusals keep their words and gain codes (11 lines, migration_share). pgTAP 890 claims managed profiles
  // through it; 441 and 438 keep their answers.
  'join_workspace@1264',
};

/// #4397 -- what the guard found when it learned to see a patch written as `pg_get_functiondef('public.<name>(…)'`
/// (before it saw only `proname = '…'`, and found none of these). Each pair is a whole re-creation AFTER an in-place
/// patch, not yet argued against the live body. Recorded so that no NEW pair can join: the set may shrink (argue a pair
/// against `pg_get_functiondef` on the live project, move it to `_reviewed` with what you checked), never grow.
const _foundWhenWidened = {
  'mcp_execute_v1@0411',
  'mcp_execute_v1@0412',
  'mcp_target@0759',
  'member_has_permission@0804',
  'member_profile_projection@0712',
  'member_profile_projection@0788',
  'member_profile_purposes@0713',
  'preview_my_member_profile@0712',
  'set_personal_preferences@0578',
  'set_personal_preferences@0715',
  'set_personal_preferences@0737',
  'set_seat_block@0809',
  // #4397: found when a re-creation is matched in any case (a body restated from pg_get_functiondef reads
  // `CREATE OR REPLACE FUNCTION`), recorded on the same terms
  'mcp_execute_v1@0739',
  'mcp_execute_v1@0742',
  'mcp_execute_v1@0745',
  'mcp_read_v1@0739',
  'mcp_read_v1@0742',
  'mcp_read_v1@0745',
  'mcp_read_v1@0803',
  'mcp_target@0804',
  'mcp_target@0809',
  'open_payment_intent@0797',
};

/// A function whose generator restates it whole every time it changes (`tool/build_template_field_registry_sql.dart`):
/// its history is restatements by design, and #4396 turns it into rows. Exempt until then.
const _generatedWhole = {'template_field_registry'};

/// One text file per item that restates a patched function, named after the item (`draft-order-currency.txt`): what was
/// checked on lines that start with `#`, then one `function@migration` per line.
const _reviewedFolder = 'test/lint/anchored_patch_reviewed';

/// The last migration whose reviewed pairs stand in [_reviewed] itself.
const _lastInlineReview = '1264';

/// The pairs of one file of [_reviewedFolder], or a complaint for each line that is neither a pair nor a note and for a
/// file that says nothing about what was checked.
({Set<String> pairs, List<String> complaints}) reviewedPairsOf(String name, String text) {
  final pairs = <String>{};
  final complaints = <String>[];
  var noted = false;
  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    if (line.startsWith('#')) {
      noted = true;
    } else if (RegExp(r'^\w+@\d{4}$').hasMatch(line)) {
      pairs.add(line);
    } else {
      complaints.add('$name: "$line" is no function@migration');
    }
  }
  if (!noted) complaints.add('$name: say on a # line what was checked');
  return (pairs: pairs, complaints: complaints);
}

/// Every file of [_reviewedFolder], read once: its name and its text. The folder's README keeps it in the repository
/// while no item has written one.
final Map<String, String> _reviewedFiles = {
  for (final f in filesWithExtension(_reviewedFolder, '.txt')) f.uri.pathSegments.last: f.readAsStringSync(),
};

/// All reviewed pairs: the closed list and the files.
final Set<String> _allReviewed = {
  ..._reviewed,
  for (final e in _reviewedFiles.entries) ...reviewedPairsOf(e.key, e.value).pairs,
};
/// A whole definition of a public function, in any case (a body restated from `pg_get_functiondef` reads `CREATE OR REPLACE FUNCTION`).
final _definition = RegExp(r'create\s+(?:or\s+replace\s+)?function\s+public\.(\w+)\s*\(', caseSensitive: false);

/// #4397 -- in-place patches a function may take since its last whole definition; the next change past it restates the function.
const _patchCeiling = 2;

/// #4397 -- the functions past [_patchCeiling] when the ceiling came in, with their count then. A count may only fall; an entry that
/// falls to the ceiling leaves the list. A NEW patch of one of these restates it instead (from the live definition).
const _overPatchCeiling = <String, int>{
  // 1551 patches buy_package (no price, no purchase) and sell_credit (no charge of zero) once more, one place each, for
  // the reason below: their refusals stay as the apps in use read them.
  // 1428 patches these five, and settle_invoices below, once more: one word each, the server's day for the business's.
  // Restated whole they would have to refuse with codes of their own (refusal_codes_test), and the apps in use read
  // their refusals as they are.
  'buy_package': 4,
  'offset_member_claim_v1': 3,
  'propose_price_negotiation': 3,
  'sell_credit': 4,
  'set_vat_rates': 3,
  // 1358 adds two figures and keeps version 1 of a third for an app already installed. That app knows a refusal of the
  // batch by 42501 alone; a restatement has to refuse with a DK code, which it would show as a broken read. 1361
  // adds six figures the same way, for the same app; 1367 the five on the classes held, with the second right a
  // teacher's figure asks for, which that app too has to see as a refusal of the batch; 1370 the three amounts of the
  // classes, asked and refused the same way; 1443 the hours and the margin of the projects, for the same app, which has
  // to see a missing right as the refusal of the batch.
  'bi_query_batch_v1': 7,
  // #5158/1204 patched it once more (one call to assert_place_free); #5247 restates it with named exceptions.
  'create_sample_data': 3,
  'delete_plan_object': 3,
  'deployable_entities': 7,
  'export_workspace_configuration': 15,
  'import_floor_plan_v3': 3,
  'item_group_check_value': 5,
  'item_group_params': 3,
  'item_group_save_core': 3,
  'join_by_invitation': 3,
  'set_role_permissions': 3,
  'settle_invoices': 4,
  'template_publication_rules': 5,
};

/// For each patched function, the in-place patches it has taken since its last whole definition. [sources] maps a migration's
/// four-digit number to its text, in any order.
Map<String, int> patchesSinceDefinition(Map<String, String> sources) {
  final out = <String, int>{};
  for (final number in sources.keys.toList()..sort()) {
    final source = sources[number]!;
    final defined = {for (final m in _definition.allMatches(source)) m.group(1)!};
    for (final name in defined) {
      out[name] = 0;
    }
    for (final name in patchedFunctions(source)) {
      if (!defined.contains(name)) out[name] = (out[name] ?? 0) + 1;
    }
  }
  out.removeWhere((name, count) => count == 0 || _generatedWhole.contains(name));
  return out;
}

/// `function: count` for each function past the ceiling that is not recorded, or past its recorded count.
List<String> overPatchCeiling(Map<String, int> counts, {Map<String, int> recorded = _overPatchCeiling}) => [
  for (final e in counts.entries)
    if (e.value > (recorded[e.key] ?? _patchCeiling)) '${e.key}: ${e.value} (allowed ${recorded[e.key] ?? _patchCeiling})',
]..sort();


/// #2392 — from the facade's restatement on, an MCP function changes by
/// a whole new definition (a new `mcp_op_<id>` for a new operation), never
/// by an anchored patch of its live text. [sources] maps a migration's
/// four-digit number to its text; answers the offending numbers.
List<String> mcpAnchorPatches(Map<String, String> sources, {String since = '0412'}) => [
  for (final e in sources.entries)
    if (e.key.compareTo(since) >= 0 &&
        RegExp(r"pg_get_functiondef\(\s*'public\.mcp_|proname\s*=\s*'mcp_")
            .hasMatch(e.value))
      e.key,
]..sort();

/// The functions a migration's text patches in place: it reads the live body (`pg_get_functiondef`, by the name
/// in the call or by `proname = '…'`) and rewrites it at an anchor (#4397 -- every form, not only `proname`).
Set<String> patchedFunctions(String source) => {
  for (final m in RegExp(r"proname\s*=\s*'(\w+)'").allMatches(source)) m.group(1)!,
  for (final m in RegExp(r"pg_get_functiondef\(\s*'(?:public\.)?(\w+)\s*\(").allMatches(source)) m.group(1)!,
};

/// `function@migration` for each wholesale re-creation of a function AFTER the last migration that patched it, that
/// is not in [_allReviewed] (nor, unless [withBaseline], in `_foundWhenWidened`). [sources] maps a migration's four-digit number to its text.
List<String> recreatedAfterPatch(Map<String, String> sources, {bool withBaseline = false}) {
  final patchedIn = <String, List<String>>{};
  final recreatedIn = <String, List<String>>{};
  for (final MapEntry(key: number, value: source) in sources.entries) {
    for (final name in patchedFunctions(source)) {
      (patchedIn[name] ??= []).add(number);
    }
    for (final m in _definition.allMatches(source)) {
      (recreatedIn[m.group(1)!] ??= []).add(number);
    }
  }
  final offenders = <String>[];
  for (final entry in patchedIn.entries) {
    if (_generatedWhole.contains(entry.key)) continue;
    final lastPatch = entry.value.reduce((a, b) => a.compareTo(b) > 0 ? a : b);
    for (final recreation in recreatedIn[entry.key] ?? const <String>[]) {
      if (recreation.compareTo(lastPatch) <= 0) continue;
      final key = '${entry.key}@$recreation';
      if (!_allReviewed.contains(key) && (withBaseline || !_foundWhenWidened.contains(key))) offenders.add(key);
    }
  }
  return offenders..sort();
}

void main() {
  test('#2392 no migration anchors a patch into an mcp_ function', () {
    final sources = {
      for (final f in sqlFiles('supabase/migrations'))
        f.uri.pathSegments.last.substring(0, 4): f.readAsStringSync(),
    };
    expect(mcpAnchorPatches(sources), isEmpty,
        reason: 'An MCP operation is a catalogue entry and its own '
            'mcp_op_<id> function; gates change in a whole mcp_authorize.');
  });

  test('#2392 the MCP anchor guard can fail', () {
    const fixture = '''
select pg_temp.anchor_replace(pg_get_functiondef('public.mcp_authorize(uuid, uuid, text)'::regprocedure),
  'if v_grant.id is null then', 'if false then');''';
    expect(mcpAnchorPatches({'0500': fixture, '0300': fixture}), ['0500']);
    expect(mcpAnchorPatches({'0500': "select proname = 'mcp_execute_v1'"}), ['0500']);
    expect(mcpAnchorPatches({'0500': 'create or replace function public.mcp_op_x(c public.mcp_call_context, p_args jsonb)'}),
        isEmpty);
  });

  test('no migration re-creates a function a later-unreviewed patch owns',
      () {
    final offenders = recreatedAfterPatch({
      for (final f in sqlFiles('supabase/migrations'))
        f.uri.pathSegments.last.substring(0, 4): f.readAsStringSync(),
    });

    expect(offenders, isEmpty,
        reason: 'These functions are re-created wholesale AFTER a '
            'migration patched them at an anchor, so the patch is gone '
            'unless the new body repeats it:\n  ${offenders.join('\n  ')}\n'
            'Carry the earlier rules forward, verify against the LIVE '
            'function with pg_get_functiondef — not against the migration '
            'text — and then add the pair, with what you checked, to a '
            'file of its own in $_reviewedFolder.');
  });

  test('#4397 the guard sees a patch however it reads the live body, and can fail', () {
    const byDef = '''
do \$p\$ declare v_def text := pg_get_functiondef('public.stock_apply_lines(uuid, uuid, uuid, jsonb, text, timestamptz, jsonb, text)'::regprocedure);
begin execute pg_temp.anchor_replace(v_def, 'a', 'b'); end \$p\$;''';
    const byName = "select pg_get_functiondef(p.oid) from pg_proc p where p.proname = 'stock_apply_lines'";
    const recreate = 'create or replace function public.stock_apply_lines(p_workspace_id uuid) returns void';
    for (final patch in [byDef, byName]) {
      expect(recreatedAfterPatch({'0100': patch, '0200': recreate}), ['stock_apply_lines@0200']);
      expect(recreatedAfterPatch({'0100': recreate, '0200': patch}), isEmpty, reason: 'a patch after the definition is the normal order');
    }
    expect(recreatedAfterPatch({'0100': byDef, '0200': recreate.replaceAll('stock_apply_lines', 'other_fn')}), isEmpty);
    expect(patchedFunctions("pg_get_functiondef('public.f(uuid)'::regprocedure) pg_get_functiondef('g(int)'::regprocedure)"),
        {'f', 'g'});
  });

  test('#4397 the recorded set only shrinks: each pair in it is still found', () {
    final all = recreatedAfterPatch({
      for (final f in sqlFiles('supabase/migrations'))
        f.uri.pathSegments.last.substring(0, 4): f.readAsStringSync(),
    }, withBaseline: true).toSet();
    expect(_foundWhenWidened.difference(all), isEmpty,
        reason: 'these pairs no longer exist: remove them from _foundWhenWidened');
  });

  test('the reviewed set has not gone stale', () {
    // Every entry must still describe a real pair; a removed migration
    // or a renamed function should shrink this list, not be forgotten.
    final numbers = sqlFiles('supabase/migrations')
        .map((f) => f.uri.pathSegments.last.substring(0, 4))
        .toSet();
    for (final key in {..._allReviewed, ..._foundWhenWidened}) {
      expect(numbers, contains(key.split('@').last),
          reason: '$key names a migration that no longer exists');
    }
  });

  test('a new reviewed pair stands in a file of its own, with what was checked', () {
    expect([for (final e in _reviewedFiles.entries) ...reviewedPairsOf(e.key, e.value).complaints], isEmpty);
    expect(_reviewed.where((key) => key.split('@').last.compareTo(_lastInlineReview) > 0), isEmpty,
        reason: 'the inline list is closed: write $_reviewedFolder/<item>.txt instead');
  });

  test('a file of reviewed pairs is read line by line, and can fail', () {
    final good = reviewedPairsOf('a.txt', '# pgTAP 850 runs it\njoin_workspace@1270\n\nkiosk_act@1270\n');
    expect(good.pairs, {'join_workspace@1270', 'kiosk_act@1270'});
    expect(good.complaints, isEmpty);
    expect(reviewedPairsOf('b.txt', 'join_workspace@1270').complaints, ['b.txt: say on a # line what was checked']);
    expect(reviewedPairsOf('c.txt', '# read\njoin_workspace').complaints, ['c.txt: "join_workspace" is no function@migration']);
  });

  test('#4397 a function takes at most two patches since its last whole definition (the recorded ones only fall)', () {
    final counts = patchesSinceDefinition({
      for (final f in sqlFiles('supabase/migrations')) f.uri.pathSegments.last.substring(0, 4): f.readAsStringSync(),
    });
    expect(overPatchCeiling(counts), isEmpty,
        reason: 'restate the function whole from its live definition (pg_get_functiondef on dev), with "-- restates NNNN"');
    final stale = [
      for (final e in _overPatchCeiling.entries)
        if ((counts[e.key] ?? 0) <= _patchCeiling || (counts[e.key] ?? 0) < e.value) '${e.key}: now ${counts[e.key] ?? 0}',
    ];
    expect(stale, isEmpty, reason: 'lower these in _overPatchCeiling, or remove them once at the ceiling or under it');
  });

  test('#4397 the patch ceiling can fail, and a whole definition in any case resets it', () {
    const patch = "select pg_get_functiondef('public.f(uuid)'::regprocedure)";
    expect(patchesSinceDefinition({'0100': 'create or replace function public.f(p uuid)', '0101': patch, '0102': patch, '0103': patch}), {'f': 3});
    expect(overPatchCeiling({'f': 3}, recorded: const {}), ['f: 3 (allowed 2)']);
    expect(patchesSinceDefinition({'0100': patch, '0101': patch, '0102': 'CREATE OR REPLACE FUNCTION public.f(p_x uuid)', '0103': patch}), {'f': 1});
    expect(recreatedAfterPatch({'0100': patch, '0200': 'CREATE OR REPLACE FUNCTION public.f(p uuid)'}), ['f@0200'],
        reason: 'a restatement copied from pg_get_functiondef is a re-creation too');
  });
}
