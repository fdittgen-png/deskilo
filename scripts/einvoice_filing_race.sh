#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Suppliers' documents filed in the inbox by many processes at once. pgTAP 999 runs in one transaction and cannot show it;
# here each request is its own psql process on CI's disposable database.
#   (F) two people file one document twenty times at once: one entry, and every process is told the same;
#   (H) one document filed ten times while it is uploaded by hand ten times: one entry. An upload either makes it or is
#       refused as already in the inbox, and every filing names it;
#   (N) twenty documents with one supplier number and one invoice number: one is filed, the others are set aside;
#   (S) one set-aside document filed all the same twenty times: one entry, and every process is told the same.
# A deadlock or any other error fails the script. Fresh ids per run; the database is disposable: nothing is cleaned up.
set -euo pipefail
url=${1:?usage: einvoice_filing_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
ws=$(uid); users=("$(uid)" "$(uid)")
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
  for user in "${users[@]}"; do
    echo "insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
      values ('$user', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$user@filing-race.test', '', now(), now(), now());"
  done
  echo "insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_id, feature_flags)
    values ('$ws', 'Filing race', 'FR', 'EUR', 'Europe/Paris', '${users[0]}', 'FR40303265045',
            '{\"invoicing\": true, \"standaloneInvoicing\": true, \"einvoiceCustomerDelivery\": true}');
    insert into public.members (workspace_id, user_id, is_owner, is_admin, status) values
      ('$ws', '${users[0]}', true, true, 'active'), ('$ws', '${users[1]}', false, true, 'active');"
} | psql "$url" -X -q -v ON_ERROR_STOP=1

# stores one document as the platform's job does and prints its id
deliver() { # XML
  local id; id=$(uid)
  q "insert into public.einvoice_deliveries (id, workspace_id, provider, account_hash, flow_id, document_hash, file_name, file_type, source_bytes)
       values ('$id', '$ws', 'fr_pa', repeat('a', 64), '$id', encode(sha256(convert_to('$1', 'UTF8')), 'hex'), 'a.xml', 'xml', convert_to('$1', 'UTF8'))"
  echo "$id"
}
# what the app read of a document, as SQL
parsed() { # NUMBER [BUYER_VAT]
  echo "'{\"number\": \"$1\", \"issue_date\": \"2026-12-01\", \"currency\": \"EUR\", \"supplier_name\": \"Fournil\", \"supplier_vat_id\": \"FR83404833048\",
    \"net_cents\": 100, \"tax_cents\": 20, \"gross_cents\": 120, \"buyer_vat_id\": \"${2:-}\"}'::jsonb"
}
# runs SQL as one of the two people, in one transaction
as_person() { # INDEX SQL
  q "select set_config('request.jwt.claim.sub', '${users[$(($1 % 2))]}', true),
            set_config('request.jwt.claims', '{\"sub\": \"${users[$(($1 % 2))]}\", \"role\": \"authenticated\"}', true); $2" | tail -n 1
}
file_sql() { # ID PARSED [ALL_THE_SAME]
  echo "select public.einvoice_delivery_file_into_inbox_v1('$1', 'cii', $2, ${3:-false})"
}
pids=()
all_ended() { local pid; for pid in "${pids[@]}"; do wait "$pid"; done; pids=(); }
answers() { cat "$scratch/$1".* | sort -u | wc -l | tr -d ' '; }
entries() { q "select count(*) from public.einvoice_inbox where workspace_id = '$ws' and invoice_number = '$1'"; }

# (F)
doc=$(deliver '<cii n="F"/>')
for ((i = 0; i < n; i++)); do
  as_person "$i" "$(file_sql "$doc" "$(parsed F-1)")" >"$scratch/f.$i" & pids+=($!)
done
all_ended
expect "(F) entries" "$(entries F-1)" 1
expect "(F) different answers" "$(answers f)" 1
expect "(F) the document" "$(q "select state from public.einvoice_deliveries where id = '$doc'")" filed

# (H)
doc=$(deliver '<cii n="H"/>')
for ((i = 0; i < n / 2; i++)); do
  as_person "$i" "$(file_sql "$doc" "$(parsed H-1)")" >"$scratch/h.$i" & pids+=($!)
  { as_person "$i" "select public.ingest_einvoice('$ws', 'cii', '<cii n=\"H\"/>', $(parsed H-1))" 2>&1 || true; } >"$scratch/hand.$i" & pids+=($!)
done
all_ended
expect "(H) entries" "$(entries H-1)" 1
expect "(H) different answers" "$(answers h)" 1
expect "(H) uploads that failed otherwise" "$(cat "$scratch"/hand.* | grep ERROR | grep -vc 'already in the inbox' || true)" 0
expect "(H) the document names the entry" "$(q "select count(*) from public.einvoice_deliveries d join public.einvoice_inbox i on i.id = d.inbox_id
  where d.id = '$doc' and i.invoice_number = 'H-1'")" 1

# (N)
docs=()
for ((i = 0; i < n; i++)); do docs+=("$(deliver "<cii n=\"N$i\"/>")"); done
for ((i = 0; i < n; i++)); do
  as_person "$i" "$(file_sql "${docs[i]}" "$(parsed N-1)")" >"$scratch/n.$i" & pids+=($!)
done
all_ended
expect "(N) entries" "$(entries N-1)" 1
expect "(N) set aside" "$(cat "$scratch"/n.* | grep -c already_here)" $((n - 1))

# (S)
doc=$(deliver '<cii n="S"/>')
expect "(S) set aside first" "$(as_person 0 "$(file_sql "$doc" "$(parsed S-1 FR83404833048)")" | grep -c other_company)" 1
for ((i = 0; i < n; i++)); do
  as_person "$i" "$(file_sql "$doc" "$(parsed S-1 FR83404833048)" true)" >"$scratch/s.$i" & pids+=($!)
done
all_ended
expect "(S) entries" "$(entries S-1)" 1
expect "(S) different answers" "$(answers s)" 1

echo "e-invoice filing race: one entry per document, one answer for everybody"
