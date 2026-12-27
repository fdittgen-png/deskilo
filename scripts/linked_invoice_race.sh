#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Invoices delivered to a linked business by many processes at once. pgTAP 1001 runs in one transaction and cannot show it;
# here each request is its own psql process on CI's disposable database.
#   (D) one invoice delivered twenty times at once: one entry, one delivery kept, and every process is told the same;
#   (F) one invoice delivered ten times while its file is uploaded: one entry, which has the original and the lines;
#   (E) an invoice delivered while the buyer ends the link: delivered and there, or not delivered and nowhere;
#   (C) one invoice of a customer linked with two businesses, delivered to both at once by many processes, and an invoice to
#       one while its credit note goes to the other: one business has one entry, the other has none and its processes are
#       told other_business with the name of the first;
#   (T) one entry taken over ten times at once: one draft, linked to it, and every process is told that one;
#   (R) an entry taken over while it is rejected: a draft and the entry open, or no draft and the entry rejected.
# A deadlock or any other error fails the script. Fresh ids per run; the database is disposable: nothing is cleaned up.
set -euo pipefail
url=${1:?usage: linked_invoice_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
seller=$(uid); buyer=$(uid); owner=$(uid); clerk=$(uid); me=$(uid); customer=$(uid); supplier=$(uid)
other=$(uid); both=$(uid); other_clerk=$(uid); other_supplier=$(uid) # the second business, and the customer linked with both
n=20
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"

{
  for user in "$owner" "$clerk"; do
    echo "insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
      values ('$user', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$user@linked-race.test', '', now(), now(), now());"
  done
  echo "insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_id, feature_flags) values
      ('$seller', 'Linked seller', 'DE', 'EUR', 'Europe/Berlin', '$owner', 'DE123456789', '{\"invoicing\": true, \"billingCustomers\": true}'),
      ('$buyer', 'Linked buyer', 'DE', 'EUR', 'Europe/Berlin', '$clerk', 'DE987654321',
       '{\"invoicing\": true, \"supplyExpenses\": true, \"purchases\": true, \"einvoiceCustomerDelivery\": true}'),
      ('$other', 'Linked other', 'DE', 'EUR', 'Europe/Berlin', '$clerk', 'DE192837465',
       '{\"invoicing\": true, \"supplyExpenses\": true, \"purchases\": true, \"einvoiceCustomerDelivery\": true}');
    insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
      ('$me', '$seller', '$owner', true, true, 'active'), ('$(uid)', '$buyer', '$clerk', true, true, 'active'),
      ('$other_clerk', '$other', '$clerk', true, true, 'active');
    insert into public.members (id, workspace_id, status) values ('$customer', '$seller', 'customer'), ('$both', '$seller', 'customer');
    insert into public.suppliers (id, workspace_id, supplier_number, name, tax_id_entered, tax_identifier)
      values ('$supplier', '$buyer', '1', 'Linked seller', 'DE123456789', 'DE123456789'),
             ('$other_supplier', '$other', '1', 'Linked seller', 'DE123456789', 'DE123456789');
    insert into public.billing_party_links (workspace_id, member_id, target_workspace_id, state, request_id, requested_by, decided_at)
      values ('$seller', '$customer', '$buyer', 'confirmed', gen_random_uuid(), '$me', now()),
             ('$seller', '$both', '$buyer', 'confirmed', gen_random_uuid(), '$me', now()),
             ('$seller', '$both', '$other', 'confirmed', gen_random_uuid(), '$me', now());
    insert into public.party_links (workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id, requested_by, decided_at)
      values ('$other', 'supplier', '$other_supplier', '$seller', 'confirmed', gen_random_uuid(), '$other_clerk', now());"
} | psql "$url" -X -q -v ON_ERROR_STOP=1

# the buyer's confirmed link to the seller, new; prints its id
link() {
  local id; id=$(uid)
  q "insert into public.party_links (id, workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id, requested_by, decided_at)
       select '$id', '$buyer', 'supplier', '$supplier', '$seller', 'confirmed', gen_random_uuid(), m.id, now()
         from public.members m where m.workspace_id = '$buyer' and m.user_id = '$clerk'"
  echo "$id"
}
# an issued invoice of 120.00 with this number, to the customer of one business unless another is named, or the credit note of an
# invoice; prints its id
issue() { # NUMBER [CUSTOMER [CREDITED_INVOICE]]
  local id sign=1 credits=null; id=$(uid)
  if [[ -n "${3:-}" ]]; then sign=-1; credits="'$3'"; fi
  q "insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
       workspace_name, issuer_name, signature, period, kind, issued_at, due_on, service_date, vat_totals, parties, source, credit_of_invoice_id)
     values ('$id', '$seller', '${2:-$customer}', '$me', '$1', 't', '[{\"kind\": \"service\", \"label\": \"A\", \"quantity\": 1, \"amount_cents\": $((sign * 12000)), \"vat_percent\": 20}]',
       $((sign * 12000)), 'EUR', 'Linked buyer', 'Linked seller', 'O', 'sig', null, 'full', '2026-12-01 12:00+01', '2027-01-05', '2026-12-01',
       '[{\"percent\": 20, \"net_cents\": $((sign * 10000)), \"vat_cents\": $((sign * 2000)), \"gross_cents\": $((sign * 12000))}]', '{\"seller\": {\"name\": \"Linked seller\", \"vat_id\": \"DE123456789\"}}', 'standalone', $credits)"
  echo "$id"
}
# runs SQL as this person, in one transaction
as_person() { # USER SQL
  q "select set_config('request.jwt.claim.sub', '$1', true),
            set_config('request.jwt.claims', '{\"sub\": \"$1\", \"role\": \"authenticated\"}', true); $2" | tail -n 1
}
# the seller delivers this invoice, to the business named when there is one
deliver() { # INVOICE [BUSINESS]
  local to=''
  if [[ -n "${2:-}" ]]; then to=", '$2'"; fi
  as_person "$owner" "select public.deliver_linked_invoice_v1('$1', gen_random_uuid()$to)"
}
pids=()
all_ended() { local pid; for pid in "${pids[@]}"; do wait "$pid"; done; pids=(); }
entries() { q "select count(*) from public.einvoice_inbox where workspace_id = '$buyer' and invoice_number = '$1'"; }
current=$(link)

# (D)
invoice=$(issue D-1)
for ((i = 0; i < n; i++)); do deliver "$invoice" >"$scratch/d.$i" & pids+=($!); done
all_ended
expect "(D) entries" "$(entries D-1)" 1
expect "(D) deliveries kept" "$(q "select count(*) from public.invoice_link_deliveries where invoice_id = '$invoice'")" 1
expect "(D) answers" "$(cat "$scratch"/d.* | sort -u)" '{"state": "delivered"}'

# (F)
invoice=$(issue F-1)
for ((i = 0; i < n / 2; i++)); do deliver "$invoice" >"$scratch/f.$i" & pids+=($!); done
as_person "$clerk" "select public.ingest_einvoice('$buyer', 'ubl', '<ubl/>', '{\"number\": \"F-1\", \"issue_date\": \"2026-12-01\", \"currency\": \"EUR\",
  \"supplier_name\": \"Linked seller\", \"supplier_vat_id\": \"DE123456789\", \"net_cents\": 10000, \"tax_cents\": 2000, \"gross_cents\": 12000}')" >"$scratch/file" & pids+=($!)
all_ended
expect "(F) entries" "$(entries F-1)" 1
expect "(F) with original and lines" "$(q "select count(*) from public.einvoice_inbox where invoice_number = 'F-1' and workspace_id = '$buyer'
  and source_xml is not null and lines is not null and source_invoice_id = '$invoice'")" 1

# (C) each round sends one document to the buyer and one to the other business, by n / 2 processes each; at first the two are
# the same invoice, then an invoice and its credit note, which change sides from round to round
both_at_once() { # ROUND TO_BUYER TO_OTHER
  local p first
  for ((p = 0; p < n / 2; p++)); do
    deliver "$2" "$buyer" >"$scratch/c.$1.buyer.$p" & pids+=($!)
    deliver "$3" "$other" >"$scratch/c.$1.other.$p" & pids+=($!)
  done
  all_ended
  # the business of every entry of the two documents: one name, once
  first=$(q "select string_agg(w.name, ',') from public.einvoice_inbox i join public.workspaces w on w.id = i.workspace_id
    where i.source_invoice_id in ('$2', '$3')")
  case "$first" in
    'Linked buyer') winner=buyer; loser=other ;;
    'Linked other') winner=other; loser=buyer ;;
    *) echo "::error::(C) round $1: expected one entry at one business, got '$first'" >&2; exit 1 ;;
  esac
  expect "(C) deliveries kept of round $1" "$(q "select count(*) from public.invoice_link_deliveries where invoice_id in ('$2', '$3')")" 1
  expect "(C) answers at the first of round $1" "$(cat "$scratch/c.$1.$winner".* | sort -u)" '{"state": "delivered"}'
  expect "(C) answers at the second of round $1" "$(cat "$scratch/c.$1.$loser".* | sort -u)" \
    "{\"state\": \"not_delivered\", \"reason\": \"other_business\", \"business\": \"$first\"}"
}
for ((i = 0; i < n / 4; i++)); do
  invoice=$(issue "C-$i" "$both")
  both_at_once "same-$i" "$invoice" "$invoice"
  invoice=$(issue "CI-$i" "$both")
  credit=$(issue "CN-$i" "$both" "$invoice")
  if ((i % 2)); then both_at_once "credit-$i" "$credit" "$invoice"; else both_at_once "credit-$i" "$invoice" "$credit"; fi
done

# (T)
invoice=$(issue T-1)
deliver "$invoice" >/dev/null
entry=$(q "select id from public.einvoice_inbox where workspace_id = '$buyer' and invoice_number = 'T-1'")
for ((i = 0; i < n / 2; i++)); do
  as_person "$clerk" "select public.take_over_einvoice_v1('$buyer', '$entry', '{\"original_reference\": \"T-1\", \"original_date\": \"2026-12-01\",
    \"lines\": [{\"gross_cents\": 12000, \"net_cents\": 10000, \"tax_cents\": 2000, \"tax_rate_percent\": 20}]}', gen_random_uuid()) ->> 'purchase_id'" >"$scratch/t.$i" & pids+=($!)
done
all_ended
expect "(T) drafts" "$(q "select count(*) from public.purchase_documents where workspace_id = '$buyer' and original_reference = 'T-1'")" 1
expect "(T) answers" "$(cat "$scratch"/t.* | sort -u)" \
  "$(q "select purchase_id from public.purchase_sources where workspace_id = '$buyer' and source_kind = 'inbox' and source_id = '$entry'")"

# (R)
for ((i = 0; i < n; i++)); do
  invoice=$(issue "R-$i")
  deliver "$invoice" >/dev/null
  entry=$(q "select id from public.einvoice_inbox where workspace_id = '$buyer' and invoice_number = 'R-$i'")
  # one of the two is refused, which is an error of its own process
  { as_person "$clerk" "select public.take_over_einvoice_v1('$buyer', '$entry', '{\"original_reference\": \"R-$i\", \"original_date\": \"2026-12-01\",
    \"lines\": [{\"gross_cents\": 12000, \"net_cents\": 10000, \"tax_cents\": 2000, \"tax_rate_percent\": 20}]}', gen_random_uuid()) ->> 'state'" || true; } >"$scratch/r.$i" 2>&1 & pids+=($!)
  { as_person "$clerk" "select public.reject_einvoice('$entry', 'not ours')" || true; } >"$scratch/no.$i" 2>&1 & pids+=($!)
  all_ended
  expect "(R) refused of entry $i" "$(cat "$scratch/r.$i" "$scratch/no.$i" | grep -c 'ERROR: .*already decided' || true)" 1
  expect "(R) entry $i and its drafts" "$(q "select i.status || ' ' || (select count(*) from public.purchase_documents d where d.workspace_id = '$buyer' and d.original_reference = 'R-$i')
    from public.einvoice_inbox i where i.id = '$entry'")" "$(grep -q '^draft' "$scratch/r.$i" && echo 'received 1' || echo 'rejected 0')"
done

# (E)
for ((i = 0; i < n; i++)); do
  invoice=$(issue "E-$i")
  deliver "$invoice" >"$scratch/e.$i" & pids+=($!)
  as_person "$clerk" "select public.revoke_party_link_v1('$current') ->> 'state'" >"$scratch/end.$i" & pids+=($!)
  all_ended
  told=$(grep -c '"delivered"' "$scratch/e.$i" || true)
  expect "(E) entries of invoice $i, as told" "$(entries "E-$i")" "$told"
  current=$(link)
done

echo "linked invoice race: one entry per invoice, at one business, one draft per entry, and none after the link ended"
