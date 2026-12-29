#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Orders of two linked businesses, answered by many processes at once. pgTAP 1004 runs in one transaction and cannot show it;
# here each request is its own psql process on CI's disposable database.
#   (R) the seller revises its quote, sends it and proposes it again while the buyer accepts the older version three times at
#       once: either the order of the older terms is there once, the quote is accepted and was not revised, or there is no order
#       and the quote stands revised. Never an order from terms that are no longer the current ones;
#   (I) one line added to the buyer's items ten times at once, each time by another request: one item, one article of the
#       supplier, and every process is told that one;
#   (C) the seller confirms a new price while the buyer accepts the one before it: the older price is written and the new one
#       waits, or the acceptance is refused as stale and nothing is written;
#   (B) the seller confirms a price while the buyer wishes a quantity: both wait, and one after the other makes the two equal;
#   (H) a bill is handed in while the buyer accepts a price: the price is written and the bill charges it, or the bill is there
#       first and the order keeps its price;
#   (X) the buyer cancels while the seller confirms a price: the cancellation waits for the seller, the price for nobody.
#   (A) both sides take over by themselves what the other sends: the buyer wishes a quantity while the seller confirms a price, and
#       cancels while the seller delivers: each command goes through, and what could not be taken over waits.
#   (D) the seller delivers and says the day it ships while the buyer accepts a price, cancels, or records a receipt: every command
#       goes through, and the buyer has the delivery once, or not at all where it cancelled first;
#   (K) goods of one order come back while the next one leaves, and the function is switched on while the seller delivers: what
#       stands in the end is what the buyer was told;
#   (G) refused goods come back to be sent again: while the seller sends others, which leave once the goods are back and not before,
#       and while the buyer enters that it refused them, all or some: the order is open again for just these goods on both sides,
#       whichever comes first. The three orders in which the two miss each other are not left to chance: one of them is held open
#       until the other waits for it.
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
          \"supplyExpenses\": true, \"purchaseOrders\": true, \"stockManagement\": true, \"goodsDelivery\": true, \"stockReturns\": true, \"interWorkspaceOrders\": true}'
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

# the quote's draft (a new quote without an id) saved at this price, for one desk or as many as said; prints the quote's id
save() { # QUOTE PRICE [DESKS]
  as_person "$owner" "select public.save_customer_quote_draft_v1('$seller', nullif('$1', '')::uuid,
    (select r.draft_version from public.customer_quote_revisions r where r.quote_id = nullif('$1', '')::uuid and r.status = 'draft'), '$customer',
    public.workspace_today('$seller'), public.workspace_today('$seller') + 30, '', '', '',
    jsonb_build_array(jsonb_build_object('line_id', '$desk', 'description', 'Oak desk', 'quantity', '${3:-1}', 'unit_price', '$2', 'basis', 'net', 'supply', 'goods',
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

# joins a new order at 100, of one desk or as many as said: a quote the buyer accepted, made into the seller's confirmed order; prints the
# joined order's id
joined() { # [DESKS]
  local quote order
  quote=$(save '' 100 "${1:-1}")
  send "$quote" >/dev/null
  order=$(propose "$quote" 1)
  as_person "$clerk" "select public.accept_counterpart_v1('$buyer', '$order', 1, gen_random_uuid())" >/dev/null
  as_person "$owner" "select public.create_order_from_quote_v1('$seller', '$quote')" >/dev/null
  confirm "$order" >/dev/null
  echo "$order"
}
# the seller confirms the draft of its order
confirm() { # ORDER
  as_person "$owner" "select public.confirm_customer_order_v1('$seller', r.order_id, r.revision, r.draft_version) from public.customer_order_revisions r
    join public.interworkspace_orders o on o.sales_order_id = r.order_id where o.id = '$1' and r.status = 'draft'"
}
# the seller opens a draft of its order at this price, not confirmed
reprice() { # ORDER PRICE
  as_person "$owner" "select public.amend_customer_order_v1('$seller', o.sales_order_id) from public.interworkspace_orders o where o.id = '$1'" >/dev/null
  as_person "$owner" "select public.save_customer_order_draft_v1('$seller', r.order_id, r.draft_version, '$customer', r.ordered_on, r.requested_on, '', '',
      (select jsonb_agg(l.e || '{\"unit_price\": \"$2\"}'::jsonb order by l.i) from jsonb_array_elements(r.lines) with ordinality l(e, i)))
    from public.customer_order_revisions r join public.interworkspace_orders o on o.sales_order_id = r.order_id where o.id = '$1' and r.status = 'draft'" >/dev/null
}
# a person accepts the change of the other side with this id and number
agree() { # PERSON WORKSPACE CHANGE NUMBER
  as_person "$1" "select public.accept_counterpart_change_v1('$2', '$3', $4, gen_random_uuid()) ->> 'state'"
}
# the id and the number of the change of a side that waits
waiting() { # ORDER SIDE
  q "select c.id || ' ' || c.number from public.interworkspace_changes c where c.order_id = '$1' and c.side = '$2' and c.state = 'pending'"
}
# how a joined order stands: its two documents, their price and quantity, and what waits
standing() { # ORDER
  q "select concat_ws(' ', o.sync_state, p.state, (select string_agg(trim_scale(l.quantity) || 'x' || l.unit_price_cents, ',') from public.purchase_order_lines l where l.order_id = p.id),
      (select string_agg(c.side || ':' || c.kind, ',' order by c.side) from public.interworkspace_changes c where c.order_id = o.id and c.state = 'pending'))
    from public.interworkspace_orders o join public.purchase_orders p on p.id = o.purchase_order_id where o.id = '$1'"
}
# no process of this round met a deadlock
no_deadlock() { # FILES
  [[ $(cat "$@" | grep -c 'deadlock' || true) == 0 ]] || { cat "$@" >&2; exit 1; }
}

written=0; billed=0
for ((i = 0; i < n / 2; i++)); do
  # (C)
  order=$(joined)
  reprice "$order" 90
  confirm "$order" >/dev/null
  read -r change number <<<"$(waiting "$order" seller)"
  reprice "$order" 80
  confirm "$order" >"$scratch/confirm.$i" 2>&1 & pids+=($!)
  for k in 1 2; do
    { agree "$clerk" "$buyer" "$change" "$number" || true; } >"$scratch/agree.$i.$k" 2>&1 & pids+=($!)
  done
  all_ended
  no_deadlock "$scratch/confirm.$i" "$scratch/agree.$i".*
  if [[ $(sort -u "$scratch/agree.$i".*) == applied ]]; then
    written=$((written + 1))
    expect "(C) order $i, accepted first" "$(standing "$order")" 'pending_buyer sent 1x9000 seller:revise'
  else
    expect "(C) refusals of order $i" "$(cat "$scratch/agree.$i".* | grep -c 'ERROR: .*replaced since it was read' || true)" 2
    expect "(C) order $i, confirmed first" "$(standing "$order")" 'pending_buyer sent 1x10000 seller:revise'
  fi
  read -r change number <<<"$(waiting "$order" seller)"
  agree "$clerk" "$buyer" "$change" "$number" >/dev/null
  expect "(C) order $i in the end" "$(standing "$order")" 'in_sync sent 1x8000'

  # (B)
  reprice "$order" 70
  confirm "$order" >"$scratch/both.$i.seller" 2>&1 & pids+=($!)
  as_person "$clerk" "select public.change_counterpart_v1('$buyer', o.id, p.revision, jsonb_build_array(jsonb_build_object('id', l.id, 'quantity', '2')), null, gen_random_uuid())
    from public.interworkspace_orders o join public.purchase_orders p on p.id = o.purchase_order_id join public.purchase_order_lines l on l.order_id = p.id where o.id = '$order'" >"$scratch/both.$i.buyer" 2>&1 & pids+=($!)
  all_ended
  expect "(B) order $i, both wait" "$(standing "$order" | cut -d' ' -f2-)" 'sent 1x8000 buyer:revise,seller:revise'
  read -r change number <<<"$(waiting "$order" seller)"
  agree "$clerk" "$buyer" "$change" "$number" >/dev/null
  read -r change number <<<"$(waiting "$order" buyer)"
  agree "$owner" "$seller" "$change" "$number" >/dev/null
  confirm "$order" >/dev/null
  expect "(B) order $i in the end" "$(standing "$order")" 'in_sync sent 2x7000'

  # (H)
  reprice "$order" 60
  confirm "$order" >/dev/null
  read -r change number <<<"$(waiting "$order" seller)"
  bill=$(uid)
  q "insert into public.purchase_documents (id, workspace_id, kind, supplier_id, original_reference, currency, submitter_member_id, payer_kind, purchase_order_id)
      select '$bill', '$buyer', 'bill', '$supplier', 'R-$i', 'EUR', m.id, 'unpaid', o.purchase_order_id
        from public.interworkspace_orders o, public.members m where o.id = '$order' and m.workspace_id = '$buyer' and m.user_id = '$clerk'"
  q "update public.purchase_documents set state = 'pending' where id = '$bill'" >"$scratch/bill.$i" 2>&1 & pids+=($!)
  agree "$clerk" "$buyer" "$change" "$number" >"$scratch/price.$i" 2>&1 & pids+=($!)
  all_ended
  if [[ $(cat "$scratch/price.$i") == applied ]]; then
    expect "(H) order $i, accepted first" "$(standing "$order")" 'in_sync sent 2x6000'
  else
    billed=$((billed + 1))
    expect "(H) answer to order $i, billed first" "$(cat "$scratch/price.$i")" refused
    expect "(H) order $i, billed first" "$(standing "$order")" 'diverged sent 2x7000'
  fi

  # (X)
  order=$(joined)
  reprice "$order" 90
  confirm "$order" >"$scratch/cancel.$i.seller" 2>&1 & pids+=($!)
  as_person "$clerk" "select public.cancel_purchase_order_v1('$buyer', p.id, p.revision, 'Not needed', gen_random_uuid())
    from public.interworkspace_orders o join public.purchase_orders p on p.id = o.purchase_order_id where o.id = '$order'" >"$scratch/cancel.$i.buyer" 2>&1 & pids+=($!)
  all_ended
  expect "(X) order $i" "$(standing "$order")" 'pending_seller cancelled 1x10000 buyer:cancel'
done


# (D)
as_person "$owner" "select public.stock_move_v1('$seller', gen_random_uuid(), jsonb_build_array(jsonb_build_object('item_id', '$desk', 'quantity', '500',
  'from', (select l.id from public.stock_locations l where l.workspace_id = '$seller' and l.kind = 'supplier' order by l.created_datetime limit 1),
  'to', (select l.id from public.stock_locations l where l.workspace_id = '$seller' and l.code = 'MAIN'))), 'receipt')" >/dev/null
# the seller delivers the desk of the order, or as many as said
deliver() { # ORDER [DESKS]
  as_person "$owner" "select public.deliver_goods_v1('$seller', 'order', o.sales_order_id, '[{\"line_id\": \"$desk\", \"quantity\": \"${2:-1}\"}]', gen_random_uuid()) ->> 'replayed'
    from public.interworkspace_orders o where o.id = '$1'"
}
# the seller says it ships the order in this many days
ships() { # ORDER DAYS
  as_person "$owner" "select public.set_order_ship_dates_v1('$seller', c.id, c.ship_dates_version, public.workspace_today('$seller') + $2)
    from public.interworkspace_orders o join public.customer_orders c on c.id = o.sales_order_id where o.id = '$1'"
}
# what the buyer was told: how many deliveries, how many desks came back of them, and in how many days the order ships
told() { # ORDER
  q "select concat_ws(' ', (select count(*) from public.interworkspace_deliveries d where d.order_id = o.id),
      (select coalesce(sum((e ->> 'taken_back')::numeric), 0) from public.interworkspace_deliveries d cross join jsonb_array_elements(d.lines) e where d.order_id = o.id),
      coalesce((p.seller_ships_on - public.workspace_today('$seller'))::text, 'none'))
    from public.interworkspace_orders o join public.purchase_orders p on p.id = o.purchase_order_id where o.id = '$1'"
}
untold=0
for ((i = 0; i < n / 2; i++)); do
  # beside the acceptance of a price
  order=$(joined)
  reprice "$order" 90
  confirm "$order" >/dev/null
  read -r change number <<<"$(waiting "$order" seller)"
  deliver "$order" >"$scratch/ship.$i.1" 2>&1 & pids+=($!)
  ships "$order" 7 >"$scratch/ship.$i.2" 2>&1 & pids+=($!)
  agree "$clerk" "$buyer" "$change" "$number" >"$scratch/ship.$i.3" 2>&1 & pids+=($!)
  all_ended
  expect "(D) order $i, priced and delivered" "$(standing "$order") / $(told "$order")" 'in_sync sent 1x9000 / 1 0 7'

  # beside a cancellation of the buyer
  order=$(joined)
  deliver "$order" >"$scratch/ship.$i.4" 2>&1 & pids+=($!)
  as_person "$clerk" "select public.cancel_purchase_order_v1('$buyer', p.id, p.revision, 'Not needed', gen_random_uuid())
    from public.interworkspace_orders o join public.purchase_orders p on p.id = o.purchase_order_id where o.id = '$order'" >"$scratch/ship.$i.5" 2>&1 & pids+=($!)
  all_ended
  expect "(D) order $i, cancelled and delivered" "$(standing "$order")" 'pending_seller cancelled 1x10000 buyer:cancel'
  if [[ $(told "$order") == '0 0 none' ]]; then untold=$((untold + 1)); else expect "(D) order $i, delivered first" "$(told "$order")" '1 0 none'; fi

  # beside a receipt: received first the order takes no day any more
  order=$(joined)
  deliver "$order" >"$scratch/ship.$i.6" 2>&1 & pids+=($!)
  ships "$order" 7 >"$scratch/ship.$i.7" 2>&1 & pids+=($!)
  # the revision read is that of the order as it is: a ship day does not move it
  as_person "$clerk" "select public.record_purchase_order_receipt_v1('$buyer', p.id, p.revision, public.workspace_today('$buyer'), '[{\"line_no\": 1, \"quantity\": \"1\"}]', '', gen_random_uuid()) ->> 'state'
    from public.interworkspace_orders o join public.purchase_orders p on p.id = o.purchase_order_id where o.id = '$order'" >"$scratch/ship.$i.8" 2>&1 & pids+=($!)
  all_ended
  expect "(D) order $i, received" "$(cat "$scratch/ship.$i.8") $(standing "$order") / $(told "$order" | cut -d' ' -f1,2)" 'received in_sync received 1x10000 / 1 0'

  # (K)
  first=$(joined); order=$(joined)
  deliver "$first" >/dev/null
  as_person "$owner" "select public.stock_return_v1('$seller', gen_random_uuid(), gen_random_uuid(), 'correction',
      jsonb_build_array(jsonb_build_object('return_line_id', gen_random_uuid(), 'source_movement_id', gm.movement_id, 'quantity', '1')))
    from public.interworkspace_orders o join public.goods_deliveries d on d.source_id = o.sales_order_id join public.goods_delivery_lines l on l.delivery_id = d.id
    join public.goods_delivery_movements gm on gm.delivery_line_id = l.id where o.id = '$first'" >"$scratch/back.$i.1" 2>&1 & pids+=($!)
  deliver "$order" >"$scratch/back.$i.2" 2>&1 & pids+=($!)
  all_ended
  expect "(K) order $i, back and gone" "$(told "$first") / $(told "$order")" '1 1 none / 1 0 none'
  order=$(joined)
  as_person "$clerk" "select public.set_feature_flags('$buyer', '{\"interWorkspaceOrders\": false}')" >/dev/null
  as_person "$clerk" "select public.set_feature_flags('$buyer', '{\"interWorkspaceOrders\": true}')" >"$scratch/back.$i.3" 2>&1 & pids+=($!)
  deliver "$order" >"$scratch/back.$i.4" 2>&1 & pids+=($!)
  all_ended
  expect "(K) order $i, switched on and delivered" "$(told "$order")" '1 0 none'
done

# the seller takes back what it sent on a joined order, to send others
back_again() { # ORDER
  as_person "$owner" "select public.stock_return_v1('$seller', gen_random_uuid(), gen_random_uuid(), 'customer',
      jsonb_build_array(jsonb_build_object('return_line_id', gen_random_uuid(), 'source_movement_id', m.id, 'location', m.from_location_id, 'quantity', '1', 'again', true)))
    from public.interworkspace_orders o join public.goods_deliveries d on d.source_id = o.sales_order_id join public.goods_delivery_lines l on l.delivery_id = d.id
    join public.goods_delivery_movements gm on gm.delivery_line_id = l.id join public.stock_movements m on m.id = gm.movement_id where o.id = '$1'"
}
# the seller corrects that return: the goods never came back
corrects() { # ORDER
  as_person "$owner" "select public.stock_return_v1('$seller', gen_random_uuid(), gen_random_uuid(), 'correction',
      jsonb_build_array(jsonb_build_object('return_line_id', gen_random_uuid(), 'source_movement_id', r.movement_id, 'quantity', '1')))
    from public.interworkspace_orders o join public.goods_deliveries d on d.source_id = o.sales_order_id join public.goods_delivery_lines l on l.delivery_id = d.id
    join public.goods_delivery_movements gm on gm.delivery_line_id = l.id join public.stock_reversals r on r.source_movement_id = gm.movement_id where o.id = '$1'"
}
# the seller cancels its order
cancels() { # ORDER
  as_person "$owner" "select public.cancel_customer_order_v1('$seller', o.sales_order_id, 'No good ones left') from public.interworkspace_orders o where o.id = '$1'"
}
# the buyer enters what arrived
arrives() { # ORDER ACCEPTED REFUSED
  as_person "$clerk" "select public.record_purchase_order_receipt_v1('$buyer', p.id, p.revision, public.workspace_today('$buyer'),
      jsonb_build_array(jsonb_build_object('line_no', 1, 'quantity', '$2', 'rejected_quantity', '$3', 'rejection_reason', case when $3 > 0 then 'Scratched' else '' end)), '', gen_random_uuid()) ->> 'state'
    from public.interworkspace_orders o join public.purchase_orders p on p.id = o.purchase_order_id where o.id = '$1'"
}
# the state of the purchase order, and of its line what was accepted, what was refused and for how much of that others come
arrived() { # ORDER
  q "select concat_ws(' ', p.state, trim_scale(l.received_quantity), trim_scale(l.rejected_quantity), trim_scale(l.replaced_quantity))
    from public.interworkspace_orders o join public.purchase_orders p on p.id = o.purchase_order_id join public.purchase_order_lines l on l.order_id = p.id where o.id = '$1'"
}
# how many desks each side still has open: the seller to send, the buyer to receive
open_on_both() { # ORDER
  q "select concat_ws(' ', (select trim_scale(sum(g.quantity_left)) from public.order_goods_left(o.sales_order_id) g),
      (select trim_scale(sum(l.quantity - l.received_quantity - l.rejected_quantity + l.replaced_quantity)) from public.purchase_order_lines l where l.order_id = o.purchase_order_id))
    from public.interworkspace_orders o where o.id = '$1'"
}
# Two commands of which the first is still open when the second comes: the first is written and not committed, the second starts, and
# only once it waits for the first, or has ended by itself, the first is committed. Each command is one function of this script with
# its arguments in one word.
one_held_open() { # NAME FIRST SECOND
  local go="$scratch/$1.go" first="$scratch/$1.first" second="$scratch/$1.second" runs
  mkfifo "$go"
  (
    # the same command as ever, but its transaction ends when something is written to the pipe
    as_person() {
      { echo "begin; select set_config('request.jwt.claim.sub', '$1', true), set_config('request.jwt.claims', '{\"sub\": \"$1\", \"role\": \"authenticated\", \"aal\": \"aal2\"}', true);"
        echo "$2;"; echo '\echo held open'; cat "$go"; echo 'commit;'; } | psql "$url" -X -qAt -v ON_ERROR_STOP=1
    }
    $2
  ) >"$first" 2>&1 & pids+=($!)
  until grep -q 'held open' "$first"; do
    ! grep -q 'ERROR' "$first" || { cat "$first" >&2; exit 1; }
    sleep 0.05
  done
  PGAPPNAME="$1" $3 >"$second" 2>&1 & runs=$!; pids+=("$runs")
  while kill -0 "$runs" 2>/dev/null && [[ $(q "select count(*) from pg_stat_activity a where a.application_name = '$1' and cardinality(pg_blocking_pids(a.pid)) > 0") == 0 ]]; do
    sleep 0.05
  done
  echo >"$go"
  all_ended
  no_deadlock "$first" "$second"
}
# (G)
order=$(joined)
deliver "$order" >/dev/null
one_held_open receipt-open "arrives $order 0 1" "back_again $order"
expect "(G) the return comes while the receipt is open" "$(told "$order") / $(arrived "$order")" '1 1 none / partly_received 0 1 1'
deliver "$order" >/dev/null
expect "(G) and what is sent again is accepted" "$(arrives "$order" 1 0) $(arrived "$order")" 'received received 1 1 1'

order=$(joined)
deliver "$order" >/dev/null
one_held_open return-open "back_again $order" "arrives $order 0 1"
expect "(G) the receipt comes while the return is open" "$(told "$order") / $(arrived "$order")" '1 1 none / partly_received 0 1 1'

# the return was a mistake: the refused desk is not sent again, and the buyer waits for nothing
order=$(joined)
deliver "$order" >/dev/null
back_again "$order" >/dev/null
one_held_open receipt-open-2 "arrives $order 0 1" "corrects $order"
expect "(G) the return is corrected while the receipt is open" "$(told "$order") / $(arrived "$order")" '1 0 none / received 0 1 0'

early=0
for ((i = 0; i < n / 2; i++)); do
  # (G)
  order=$(joined)
  deliver "$order" >/dev/null
  arrives "$order" 0 1 >/dev/null
  back_again "$order" >"$scratch/again.$i.back" 2>&1 & pids+=($!)
  { deliver "$order" || true; } >"$scratch/again.$i.sent" 2>&1 & pids+=($!)
  all_ended
  no_deadlock "$scratch/again.$i".*
  # sent before the goods were back, the others were refused, and leave now
  if grep -q 'ERROR: .*more than is left to deliver' "$scratch/again.$i.sent"; then
    early=$((early + 1))
    expect "(G) order $i, back and not sent" "$(told "$order") / $(arrived "$order")" '1 1 none / partly_received 0 1 1'
    deliver "$order" >/dev/null
  fi
  expect "(G) order $i, sent again" "$(told "$order") / $(arrived "$order")" '2 1 none / partly_received 0 1 1'
  { deliver "$order" || true; } >"$scratch/again.$i.third" 2>&1
  expect "(G) order $i, sent no third time" "$(grep -c 'ERROR: .*more than is left to deliver' "$scratch/again.$i.third" || true)" 1

  order=$(joined)
  deliver "$order" >/dev/null
  back_again "$order" >"$scratch/refused.$i.back" 2>&1 & pids+=($!)
  arrives "$order" 0 1 >"$scratch/refused.$i.entered" 2>&1 & pids+=($!)
  all_ended
  no_deadlock "$scratch/refused.$i".*
  expect "(G) order $i, refused and back" "$(told "$order") / $(arrived "$order")" '1 1 none / partly_received 0 1 1'
  deliver "$order" >/dev/null
  expect "(G) order $i, accepted" "$(arrives "$order" 1 0) $(arrived "$order")" 'received received 1 1 1'

  # the buyer enters two accepted and one refused while the seller takes that one back: the return reads what the buyer accepted with the
  # buyer's order held, so whichever comes first, one desk is open on both sides
  order=$(joined 3)
  deliver "$order" 3 >/dev/null
  arrives "$order" 2 1 >"$scratch/held.$i.entered" 2>&1 & pids+=($!)
  back_again "$order" >"$scratch/held.$i.back" 2>&1 & pids+=($!)
  all_ended
  no_deadlock "$scratch/held.$i".*
  expect "(G) order $i, one of three back" "$(open_on_both "$order") / $(arrived "$order")" '1 1 / partly_received 2 1 1'

  # the return was a mistake, says one; cancel the order, says another: one of the two happens
  order=$(joined)
  deliver "$order" >/dev/null
  back_again "$order" >/dev/null
  { corrects "$order" || true; } >"$scratch/undone.$i.back" 2>&1 & pids+=($!)
  { cancels "$order" || true; } >"$scratch/undone.$i.cancelled" 2>&1 & pids+=($!)
  all_ended
  no_deadlock "$scratch/undone.$i".*
  expect "(G) order $i, corrected or cancelled" "$(cat "$scratch/undone.$i".* | grep -c 'ERROR: .*\(nothing more is delivered on this document\|goods were delivered from this order\)' || true)" 1
done

# (A)
as_person "$owner" "select public.set_counterpart_auto_v1('$seller', l.id, true, gen_random_uuid()) from public.billing_party_links l
  where l.workspace_id = '$seller' and l.target_workspace_id = '$buyer' and l.state = 'confirmed'" >/dev/null
as_person "$clerk" "select public.set_counterpart_auto_v1('$buyer', l.id, true, gen_random_uuid()) from public.party_links l
  where l.workspace_id = '$buyer' and l.target_workspace_id = '$seller' and l.state = 'confirmed'" >/dev/null
# a limit that no change here goes beyond: up to where is tested in pgTAP
as_person "$owner" "select public.set_counterpart_limit_v1('$seller', l.id, 100, null, gen_random_uuid()) from public.billing_party_links l
  where l.workspace_id = '$seller' and l.target_workspace_id = '$buyer' and l.state = 'confirmed'" >/dev/null
as_person "$clerk" "select public.set_counterpart_limit_v1('$buyer', l.id, 100, null, gen_random_uuid()) from public.party_links l
  where l.workspace_id = '$buyer' and l.target_workspace_id = '$seller' and l.state = 'confirmed'" >/dev/null
for ((i = 0; i < n / 2; i++)); do
  order=$(joined)
  reprice "$order" 90
  confirm "$order" >"$scratch/self.$i.seller" 2>&1 & pids+=($!)
  { as_person "$clerk" "select public.change_counterpart_v1('$buyer', o.id, p.revision, jsonb_build_array(jsonb_build_object('id', l.id, 'quantity', '2')), null, gen_random_uuid())
    from public.interworkspace_orders o join public.purchase_orders p on p.id = o.purchase_order_id join public.purchase_order_lines l on l.order_id = p.id where o.id = '$order'" || true; } >"$scratch/self.$i.buyer" 2>&1 & pids+=($!)
  all_ended
  no_deadlock "$scratch/self.$i".*
  # the price is taken over by itself; the wish waits, or it is refused because the order it was read from has changed
  if grep -q 'ERROR: .*changed since it was read' "$scratch/self.$i.buyer"; then
    expect "(A) order $i, priced first" "$(standing "$order")" 'in_sync sent 1x9000'
  else
    expect "(A) order $i, wished" "$(standing "$order")" 'pending_seller sent 1x9000 buyer:revise'
  fi

  order=$(joined)
  as_person "$clerk" "select public.cancel_purchase_order_v1('$buyer', p.id, p.revision, 'Not needed', gen_random_uuid())
    from public.interworkspace_orders o join public.purchase_orders p on p.id = o.purchase_order_id where o.id = '$order'" >"$scratch/drop.$i.buyer" 2>&1 & pids+=($!)
  q "with s as (select c.id from public.customer_orders c join public.interworkspace_orders o on o.sales_order_id = c.id where o.id = '$order' and c.status = 'confirmed' for update of c)
    insert into public.goods_deliveries (workspace_id, source_kind, source_id, request_id, delivered_by_member_id)
      select '$seller', 'order', s.id, gen_random_uuid(), m.id from s, public.members m where m.workspace_id = '$seller' and m.user_id = '$owner'" >"$scratch/drop.$i.seller" 2>&1 & pids+=($!)
  all_ended
  no_deadlock "$scratch/drop.$i".*
  # delivered first the cancellation waits for the seller; cancelled first both are, and nothing is delivered
  if [[ $(standing "$order") == in_sync* ]]; then
    expect "(A) order $i, cancelled first" "$(standing "$order")" 'in_sync cancelled 1x10000'
  else
    expect "(A) order $i, delivered first" "$(standing "$order")" 'pending_seller cancelled 1x10000 buyer:cancel'
  fi
done

echo "linked order race: $before accepted first, $after revised first, no order from terms that were no longer current, and one item per line;" \
  "of $((n / 2)) changes $written were accepted before the next was confirmed, and $billed bills came before the price; $untold orders were cancelled before their delivery, and $early times others were sent before the refused goods were back"
