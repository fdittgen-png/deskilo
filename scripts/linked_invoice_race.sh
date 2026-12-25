#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Invoices delivered to a linked business by many processes at once. pgTAP 1001 runs in one transaction and cannot show it;
# here each request is its own psql process on CI's disposable database.
#   (D) one invoice delivered twenty times at once: one entry, one delivery kept, and every process is told the same;
#   (F) one invoice delivered ten times while its file is uploaded: one entry, which has the original and the lines;
#   (E) an invoice delivered while the buyer ends the link: delivered and there, or not delivered and nowhere;
#   (T) one entry taken over ten times at once: one draft, linked to it, and every process is told that one;
#   (R) an entry taken over while it is rejected: a draft and the entry open, or no draft and the entry rejected.
# A deadlock or any other error fails the script. Fresh ids per run; the database is disposable: nothing is cleaned up.
set -euo pipefail
url=${1:?usage: linked_invoice_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
seller=$(uid); buyer=$(uid); owner=$(uid); clerk=$(uid); me=$(uid); customer=$(uid); supplier=$(uid)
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
       '{\"invoicing\": true, \"supplyExpenses\": true, \"purchases\": true, \"einvoiceCustomerDelivery\": true}');
    insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
      ('$me', '$seller', '$owner', true, true, 'active'), ('$(uid)', '$buyer', '$clerk', true, true, 'active');
    insert into public.members (id, workspace_id, status) values ('$customer', '$seller', 'customer');
    insert into public.suppliers (id, workspace_id, supplier_number, name, tax_id_entered, tax_identifier)
      values ('$supplier', '$buyer', '1', 'Linked seller', 'DE123456789', 'DE123456789');
    insert into public.billing_party_links (workspace_id, member_id, target_workspace_id, state, request_id, requested_by, decided_at)
      values ('$seller', '$customer', '$buyer', 'confirmed', gen_random_uuid(), '$me', now());"
} | psql "$url" -X -q -v ON_ERROR_STOP=1

# the buyer's confirmed link to the seller, new; prints its id
link() {
  local id; id=$(uid)
  q "insert into public.party_links (id, workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id, requested_by, decided_at)
       select '$id', '$buyer', 'supplier', '$supplier', '$seller', 'confirmed', gen_random_uuid(), m.id, now()
         from public.members m where m.workspace_id = '$buyer' and m.user_id = '$clerk'"
  echo "$id"
}
# an issued invoice of 120.00 with this number; prints its id
issue() { # NUMBER
  local id; id=$(uid)
  q "insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
       workspace_name, issuer_name, signature, period, kind, issued_at, due_on, service_date, vat_totals, parties, source)
     values ('$id', '$seller', '$customer', '$me', '$1', 't', '[{\"kind\": \"service\", \"label\": \"A\", \"quantity\": 1, \"amount_cents\": 12000, \"vat_percent\": 20}]',
       12000, 'EUR', 'Linked buyer', 'Linked seller', 'O', 'sig', null, 'full', '2026-12-01 12:00+01', '2027-01-05', '2026-12-01',
       '[{\"percent\": 20, \"net_cents\": 10000, \"vat_cents\": 2000, \"gross_cents\": 12000}]', '{\"seller\": {\"name\": \"Linked seller\", \"vat_id\": \"DE123456789\"}}', 'standalone')"
  echo "$id"
}
# runs SQL as this person, in one transaction
as_person() { # USER SQL
  q "select set_config('request.jwt.claim.sub', '$1', true),
            set_config('request.jwt.claims', '{\"sub\": \"$1\", \"role\": \"authenticated\"}', true); $2" | tail -n 1
}
deliver() { as_person "$owner" "select public.deliver_linked_invoice_v1('$1', gen_random_uuid())"; }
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

echo "linked invoice race: one entry per invoice, one draft per entry, and none after the link ended"
