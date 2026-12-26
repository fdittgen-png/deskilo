#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Orders of two linked businesses, answered by many processes at once. pgTAP 1004 runs in one transaction and cannot show it;
# here each request is its own psql process on CI's disposable database.
#   (R) the seller revises its quote, sends it and proposes it again while the buyer accepts the older version three times at
#       once: either the order of the older terms is there once, the quote is accepted and was not revised, or there is no order
#       and the quote stands revised. Never an order from terms that are no longer the current ones;
#   (I) one line added to the buyer's items ten times at once, each time by another request: one item, one article of the
#       supplier, and every process is told that one.
# Nothing waits for a length of time: which of the two comes first is left to the database, and either is right. A deadlock or
# any other error fails the script. Fresh ids per run; the database is disposable: nothing is cleaned up.
set -euo pipefail
url=${1:?usage: linked_order_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
seller=$(uid); buyer=$(uid); owner=$(uid); clerk=$(uid); me=$(uid); customer=$(uid); supplier=$(uid); desk=$(uid)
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
      values ('$user', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$user@order-race.test', '', now(), now(), now());"
  done
  echo "insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, vat_id, legal_id,
        street, city, postal_code, address, feature_flags)
      select v.id::uuid, v.name, 'FR', 'EUR', 'Europe/Paris', v.by::uuid, 'vat_registered', 'FR40303265045', '30326504500014',
        '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas',
        '{\"invoicing\": true, \"standaloneInvoicing\": true, \"billingCustomers\": true, \"customerQuotes\": true, \"salesOrders\": true, \"purchases\": true,
          \"supplyExpenses\": true, \"purchaseOrders\": true, \"stockManagement\": true, \"interWorkspaceOrders\": true}'
        from (values ('$seller', 'Order seller', '$owner'), ('$buyer', 'Order buyer', '$clerk')) v(id, name, by);
    update public.workspaces set vat_regime_confirmed_at = now() where id in ('$seller', '$buyer');
    insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
      ('$me', '$seller', '$owner', true, true, 'active'), ('$(uid)', '$buyer', '$clerk', true, true, 'active');
    insert into public.members (id, workspace_id, status) values ('$customer', '$seller', 'customer');
    insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
      values ('$seller', 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
    insert into public.suppliers (id, workspace_id, supplier_number, name) values ('$supplier', '$buyer', '1', 'Order seller');
    insert into public.services (id, workspace_id, name, price_cents, stockable) values ('$desk', '$seller', 'Oak desk', 10000, true);
    insert into public.item_codes (workspace_id, item_id, code, kind) values ('$seller', '$desk', 'OAK-1', 'own');
    insert into public.billing_party_links (workspace_id, member_id, target_workspace_id, state, request_id, requested_by, decided_at)
      values ('$seller', '$customer', '$buyer', 'confirmed', gen_random_uuid(), '$me', now());
    insert into public.party_links (workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id, requested_by, decided_at)
      select '$buyer', 'supplier', '$supplier', '$seller', 'confirmed', gen_random_uuid(), m.id, now()
        from public.members m where m.workspace_id = '$buyer' and m.user_id = '$clerk';"
} | psql "$url" -X -q -v ON_ERROR_STOP=1

# runs SQL as this person, in one transaction
as_person() { # USER SQL
  q "select set_config('request.jwt.claim.sub', '$1', true),
            set_config('request.jwt.claims', '{\"sub\": \"$1\", \"role\": \"authenticated\", \"aal\": \"aal2\"}', true); $2" | tail -n 1
}
as_person "$owner" "select public.billing_party_save_v1('$seller', '$customer',
  '{\"company\": \"Order buyer\", \"street\": \"1 rue du Port\", \"postal_code\": \"34120\", \"city\": \"Pézenas\", \"country_code\": \"FR\"}')" >/dev/null

# the quote's draft (a new quote without an id) saved at this price; prints the quote's id
save() { # QUOTE PRICE
  as_person "$owner" "select public.save_customer_quote_draft_v1('$seller', nullif('$1', '')::uuid,
    (select r.draft_version from public.customer_quote_revisions r where r.quote_id = nullif('$1', '')::uuid and r.status = 'draft'), '$customer',
    public.workspace_today('$seller'), public.workspace_today('$seller') + 30, '', '', '',
    jsonb_build_array(jsonb_build_object('line_id', '$desk', 'description', 'Oak desk', 'quantity', '1', 'unit_price', '$2', 'basis', 'net', 'supply', 'goods',
      'item_id', '$desk', 'base_quantity', '1', 'unit', '{\"code\": \"piece\", \"label\": \"piece\"}'::jsonb))) ->> 'quote_id'"
}
# sends the quote's draft
send() { # QUOTE
  as_person "$owner" "select public.send_customer_quote_v1('$seller', '$1', r.revision, r.draft_version) from public.customer_quote_revisions r
    where r.quote_id = '$1' and r.status = 'draft'"
}
# proposes a revision of the quote to the buyer; prints the id of the linked order
propose() { # QUOTE REVISION
  as_person "$owner" "select public.propose_counterpart_v1('$seller', 'quote', '$1', '$buyer', $2, gen_random_uuid()) ->> 'id'"
}
# what the seller does to a quote it changes, each step a request of its own as in the app; the first refusal ends it
revise() { # QUOTE
  as_person "$owner" "select public.amend_customer_quote_v1('$seller', '$1')" && save "$1" 90 && send "$1" && propose "$1" 2
}
pids=()
all_ended() { local pid; for pid in "${pids[@]}"; do wait "$pid"; done; pids=(); }

# (R)
before=0; after=0
for ((i = 0; i < n; i++)); do
  quote=$(save '' 100)
  send "$quote" >/dev/null
  order=$(propose "$quote" 1)
  # whoever comes second is refused, which is an error of its own process
  { revise "$quote" || true; } >"$scratch/revise.$i" 2>&1 & pids+=($!)
  for k in 1 2 3; do
    { as_person "$clerk" "select public.accept_counterpart_v1('$buyer', '$order', 1, gen_random_uuid()) ->> 'document_id'" || true; } >"$scratch/accept.$i.$k" 2>&1 & pids+=($!)
  done
  all_ended
  [[ $(cat "$scratch/revise.$i" "$scratch/accept.$i".* | grep -c 'deadlock' || true) == 0 ]] || { cat "$scratch/revise.$i" "$scratch/accept.$i".* >&2; exit 1; }
  # the quote, its current revision, the linked order, and the purchase order with its total
  got=$(q "select concat_ws(' ', q.status, r.revision, o.state, o.version, p.state,
      (select sum(l.quantity * l.unit_price_cents)::bigint from public.purchase_order_lines l where l.order_id = p.id))
    from public.customer_quotes q join public.customer_quote_revisions r on r.quote_id = q.id and r.status = 'sent' and r.superseded_at is null
    join public.interworkspace_orders o on o.quote_id = q.id left join public.purchase_orders p on p.id = o.purchase_order_id where q.id = '$quote'")
  if [[ "$got" == accepted* ]]; then
    before=$((before + 1))
    expect "(R) quote $i accepted before it was revised" "$got" 'accepted 1 linked 1 sent 10000'
    expect "(R) answers to quote $i" "$(cat "$scratch/accept.$i".* | sort -u)" "$(q "select purchase_order_id from public.interworkspace_orders where id = '$order'")"
  else
    after=$((after + 1))
    expect "(R) quote $i revised before it was accepted" "$got" 'sent 2 proposed 2'
    expect "(R) refusals of quote $i" "$(cat "$scratch/accept.$i".* | grep -c 'ERROR: .*changed since it was read' || true)" 3
  fi
  expect "(R) orders after quote $i" "$(q "select count(*) from public.purchase_orders where workspace_id = '$buyer'")" "$before"
done

# (I)
quote=$(save '' 100)
send "$quote" >/dev/null
order=$(propose "$quote" 1)
for ((i = 0; i < n / 2; i++)); do
  as_person "$clerk" "select public.add_counterpart_item_v1('$buyer', '$order', 1, '$desk', gen_random_uuid()) ->> 'item_id'" >"$scratch/item.$i" & pids+=($!)
done
all_ended
expect "(I) items" "$(q "select count(*) from public.services where workspace_id = '$buyer' and name = 'Oak desk'")" 1
expect "(I) articles of the supplier" "$(q "select count(*) from public.supplier_item_mappings where workspace_id = '$buyer'")" 1
expect "(I) answers" "$(cat "$scratch"/item.* | sort -u)" "$(q "select item_id from public.supplier_item_mappings where workspace_id = '$buyer'")"

echo "linked order race: $before accepted first, $after revised first, no order from terms that were no longer current, and one item per line"
