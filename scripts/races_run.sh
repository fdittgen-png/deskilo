#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# The scripts that need two real sessions, which no pgTAP file has (each is one
# transaction): one seat for two bookings, one last piece for two sales, one act
# for one request sent twice. Each script says at its top what it proves.
#
# Nearly all of their time is one session waiting for the other, so they run
# side by side, RACE_JOBS at a time, each on a copy of the database that no other
# script uses meanwhile (scripts/lib/db_copies.sh).
#
# Two of the list have a single session: scripts/posted_documents_check.sh, two
# minutes of work that would lengthen any job as a step of its own, and
# scripts/made_up_days_check.sh, half a minute on a merge and some minutes in the
# nightly run. Here they work while the others wait.
#
# The nightly run also starts the check of sizes and the upgrade that breaks, some
# minutes of one session each. They measure how long something takes, so they start
# when all the others are done.
#
#   scripts/races_run.sh <db-url>              every script
#   scripts/races_run.sh <db-url> <name>...    these only, by file name in scripts/
#
# Exit 1 when one fails; the last lines name it and what it said. On GitHub the
# full run writes a verdict for each row of the quality report as a step output:
# concurrency, flags, mcp, posted.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
. scripts/lib/db_copies.sh

# Every script, the longest first: one that starts last would run on alone. Each
# is named in full, because the change classifier follows these names to know
# what the database jobs run (tool/ci_classify/closure.dart), and a script that
# is missing here fails test/tool/races_run_test.dart.
ALL='
scripts/posted_documents_check.sh
scripts/made_up_days_check.sh
scripts/stock_transfer_race.sh
scripts/snapshot_concurrency_check.sh
scripts/db_race_check.sh
scripts/payment_claim_race.sh
scripts/concurrency_check.sh
scripts/hmrc_recovery_race.sh
scripts/invoice_goods_race.sh
scripts/invoice_twice_race.sh
scripts/number_boundary_race.sh
scripts/money_twice_race.sh
scripts/session_timetable_race.sh
scripts/session_price_race.sh
scripts/session_sale_share_race.sh
scripts/records_join_race.sh
scripts/membership_end_race.sh
scripts/session_place_settle_race.sh
scripts/session_course_race.sh
scripts/session_fee_race.sh
scripts/session_leaders_race.sh
scripts/member_absence_race.sh
scripts/client_record_disposal_race.sh
scripts/employment_terms_race.sh
scripts/session_room_reservation_race.sh
scripts/session_room_hire_race.sh
scripts/credit_note_cancel_race.sh
scripts/invoice_void_return_race.sh
scripts/counter_return_race.sh
scripts/till_second_person_race.sh
scripts/counter_tse_sweep_race.sh
scripts/take_on_race.sh
scripts/room_for_businesses_race.sh
scripts/open_orders_race.sh
scripts/reimbursement_offset_race.sh
scripts/supplier_credit_race.sh
scripts/supplier_refund_race.sh
scripts/till_money_race.sh
scripts/supplier_seen_race.sh
scripts/document_designs_race.sh
scripts/whatsapp_groups_race.sh
scripts/business_link_code_race.sh
scripts/business_exchange_check.sh
scripts/business_move_check.sh
scripts/business_move_in_check.sh
scripts/business_move_switch_check.sh
scripts/business_rest_race.sh
scripts/workspace_clock_race.sh
scripts/vat_rates_race.sh
scripts/purchase_decision_race.sh
scripts/credit_move_match_race.sh
scripts/order_deposit_race.sh
scripts/quote_aside_race.sh
scripts/collective_invoice_race.sh
scripts/bank_refund_part_race.sh
scripts/bank_line_spread_race.sh
scripts/bank_line_entry_race.sh
scripts/capability_state_race.sh
scripts/stock_variant_race.sh
scripts/stock_receipt_race.sh
scripts/till_last_lot_race.sh
scripts/billing_run_race.sh
scripts/composed_item_race.sh
scripts/till_last_weight_race.sh
scripts/till_paid_last_piece_race.sh
scripts/einvoice_claim_race.sh
scripts/einvoice_filing_race.sh
scripts/linked_invoice_race.sh
scripts/linked_order_race.sh
scripts/receipted_replay_race.sh
scripts/settlement_record_race.sh
scripts/feature_flags_race.sh
scripts/twice_is_once_check.sh
'
# What a file of a real size takes, an upgrade that breaks, and one that runs through against a new server: too long for every merge, and nothing two sessions decide.
NIGHTLY='scripts/take_on_volume_check.sh scripts/broken_upgrade_check.sh scripts/upgrade_equivalence_check.sh'
# The scripts that work on two databases at once: each gets two copies and both addresses.
TWO='scripts/business_exchange_check.sh scripts/business_move_check.sh scripts/business_move_in_check.sh scripts/business_move_switch_check.sh'
[ "${GITHUB_EVENT_NAME:-}" != schedule ] || ALL="$NIGHTLY $ALL"

DB_URL=${1:?usage: scripts/races_run.sh <db-url> [script name...]}; shift
JOBS=${RACE_JOBS:-6}

names=("$@")
[ $# -gt 0 ] || for f in $ALL; do names+=("${f#scripts/}"); done
for f in "${names[@]}"; do
  case "$f" in *[!A-Za-z0-9_.-]*) echo "::error::not a script name: $f"; exit 1 ;; esac
  [ -f "scripts/$f" ] || { echo "::error::no scripts/$f"; exit 1; }
done
[ ${#names[@]} -ge "$JOBS" ] || JOBS=${#names[@]}
copies=$JOBS
[ "$copies" -ge 2 ] || for f in "${names[@]}"; do case " $TWO " in *" scripts/$f "*) copies=2 ;; esac; done

work=$(mktemp -d); trap 'copies_drop; rm -rf "$work"' EXIT
copies_make "$DB_URL" "$copies" || { echo "::error::the copies of the database could not be made"; exit 1; }

# One script on a free copy, or on two: what it says goes to NAME.log, its verdict and its seconds to NAME.verdict.
race() {
  local start=$SECONDS verdict=success
  case " $TWO " in *" scripts/$1 "*) copies_take_two ;; *) copies_take; COPY_URL_2='' ;; esac
  bash "scripts/$1" "$COPY_URL" ${COPY_URL_2:+"$COPY_URL_2"} > "$work/$1.log" 2>&1 || verdict=failure
  echo "$verdict $((SECONDS - start))" > "$work/$1.verdict"
}
last=()
for f in "${names[@]}"; do
  case " $NIGHTLY " in *" scripts/$f "*) last+=("$f"); continue ;; esac
  while [ "$(jobs -rp | wc -l)" -ge "$JOBS" ]; do sleep .1; done
  race "$f" &
done
wait
# One after another, with nothing beside it: five others at work made one call of 2.6 s take 6.2 s.
for f in ${last[@]+"${last[@]}"}; do race "$f" & wait; done

failed=()
for f in "${names[@]}"; do
  read -r verdict seconds < "$work/$f.verdict" || verdict=failure
  echo "::group::$f: $verdict, ${seconds:-?} s"; cat "$work/$f.log"; echo "::endgroup::"
  [ "$verdict" = success ] || failed+=("$f")
done
for f in ${failed[@]+"${failed[@]}"}; do echo "::error::$f failed:"; tail -5 "$work/$f.log"; done
echo "races: ${#names[@]} scripts in $SECONDS s, ${#failed[@]} failed"

if [ $# -eq 0 ] && [ -n "${GITHUB_OUTPUT:-}" ]; then
  flags=success mcp=success posted=success concurrency=success
  for f in ${failed[@]+"${failed[@]}"}; do
    case "$f" in
      feature_flags_race.sh) flags=failure ;;
      db_race_check.sh) mcp=failure ;;
      posted_documents_check.sh) posted=failure ;;
      *) concurrency=failure ;;
    esac
  done
  printf '%s\n' "concurrency=$concurrency" "flags=$flags" "mcp=$mcp" "posted=$posted" >> "$GITHUB_OUTPUT"
fi
[ ${#failed[@]} -eq 0 ]
