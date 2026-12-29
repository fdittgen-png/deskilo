#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Cancelling a credit note beside somebody else who touches the same goods (migration 1507). Ten pieces are bought; an
# order of five and two sends the five, is invoiced, and a credit note takes two of the five back: seven on the shelf,
# three with the customer. Then two sessions at once:
#   (a) two people cancel the note of a closed order, saying "here" or "gone": one wins, the goods are marked or moved
#       once, "here" opens the order once and says so in one event, the other person is told it is cancelled already;
#   (b) the note is cancelled while the two of the second line are delivered: both go through whoever comes first; and a
#       delivery that waited for the closed order to be opened again sends what stayed here;
#   (c) the note is cancelled while its return is corrected at the stock door: the goods go out once.
# Each pair of (b) and (c) runs three ways: either one first, its transaction open while the other waits, and both begun
# while a third session holds the item, so that each has taken its first locks when the item is free. The third way
# is the one that shows locks taken in opposite orders (40P01). A session that never waited fails the script: nothing
# here passes empty. After every step the shelf and the customer are together what was bought.
# Fresh ids per run. The business stays: races_run.sh works on a copy of the database and throws the copy away.
set -euo pipefail
url=${1:?usage: credit_note_cancel_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
one=$(uid)
two=$(uid)
buyer=$(uid)
tag="note-race-$$"
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  touch "$scratch/go"
  wait || true
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
# as USER: the statements after it run as this person
as() {
  echo "select set_config('request.jwt.claims', '{\"sub\":\"$1\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
}
fixture=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select x.id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', x.id || '@note-race.test', '', now(), now(), now()
  from (values ('$one'::uuid), ('$two'), ('$buyer')) x(id);
begin;
$(as "$one")
select public.create_workspace('Note race', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null) as ws \gset
reset role;
commit;
update public.workspaces
   set feature_flags = coalesce(feature_flags, '{}'::jsonb)
         || '{"invoicing": true, "standaloneInvoicing": true, "services": true, "stockManagement": true, "stockReturns": true,
              "billingCustomers": true, "salesOrders": true, "goodsDelivery": true, "invoiceCreditNotes": true}',
       vat_regime = 'vat_registered', vat_regime_confirmed_at = now(), vat_id = 'FR40303265045', legal_id = '30326504500014',
       street = '4 avenue de Castelnau', city = 'Pézenas', postal_code = '34120', address = '4 avenue de Castelnau, 34120 Pézenas'
 where id = :'ws';
insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at) values (:'ws', '$two', true, true, 'active', '2026-01-01');
insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (:'ws', '$buyer', false, false, 'active', '2026-01-01') returning id as customer \gset
update public.profiles set display_name = 'Ana Martin', company = 'Martin SAS', street = '1 rue X',
       postal_code = '75001', city = 'Paris', country_code = 'FR', legal_id = '12345678900012'
 where id = '$buyer';
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
values (:'ws', 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
select id as main from public.stock_locations where workspace_id = :'ws' and code = 'MAIN' \gset
select id as supplier from public.stock_locations where workspace_id = :'ws' and kind = 'supplier' \gset
select public.workspace_today(:'ws') as today \gset
\echo :ws :customer :main :supplier :today
SQL
)
read -r ws customer main supplier today <<<"$fixture"
for v in "$ws" "$customer" "$main" "$supplier"; do
  [[ "$v" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::fixture incomplete: '$fixture'" >&2; exit 1; }
done

# order_with_note [closed]: an item of its own, the order, its delivery, its invoice and the note, as the head says.
# Sets item, order, first and second (its lines: the five, and the two still to be sent), note and line (the line of the note).
order_with_note() {
  local closing=''
  [[ "${1:-}" != closed ]] || closing="select public.close_customer_order_rest_v1('$ws', :'ordered', 1, 'No good ones left', gen_random_uuid());"
  first=$(uid); second=$(uid)
  item=$(q "insert into public.services (workspace_id, name, price_cents, active, inventory_unit, tracking, stockable)
            values ('$ws', 'Race desk $first', 1000, true, 'piece', 'none', true) returning id")
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/made" <<SQL
begin;
$(as "$one")
select public.stock_move_v1('$ws', gen_random_uuid(), jsonb_build_array(
  jsonb_build_object('item_id', '$item', 'quantity', 10, 'from', '$supplier', 'to', '$main')), 'receipt');
select public.save_customer_order_draft_v1('$ws', null, null, '$customer', null, null, 'PO', '',
  (select jsonb_agg(jsonb_build_object('line_id', x.id, 'description', 'Desk', 'quantity', x.qty, 'unit_price', '10', 'basis', 'net',
     'supply', 'goods', 'item_id', '$item', 'base_quantity', '1', 'unit', '{"code": "piece", "label": "pc", "un_ece_code": "C62"}'::jsonb) order by x.qty desc)
     from (values ('$first', '5'), ('$second', '2')) x(id, qty)))::jsonb ->> 'order_id' as ordered \gset
select public.confirm_customer_order_v1('$ws', :'ordered', 1, 1);
select public.deliver_goods_v1('$ws', 'order', :'ordered', '[{"line_id": "$first", "quantity": "5"}]', gen_random_uuid());
$closing
select v ->> 'draft_revision' as revision, coalesce(v ->> 'review_digest', '') as digest
  from (select public.prepare_order_invoice_v1('$ws', :'ordered', '$today'::date, '$today'::date + 30)::jsonb as v) x \gset
select public.invoice_customer_order_v1(p_workspace_id => '$ws', p_order_id => :'ordered', p_draft_revision => :'revision'::int,
  p_request_id => gen_random_uuid(), p_reviewed_digest => nullif(:'digest', ''))::jsonb ->> 'invoice_id' as invoiced \gset
select public.issue_invoice_credit_note_v1(p_workspace_id => '$ws', p_invoice_id => :'invoiced', p_request_id => gen_random_uuid(),
  p_lines => (select jsonb_build_array(jsonb_build_object('line_id', i.lines #>> '{0,commercial,line_id}', 'quantity', '2')) from public.invoices i where i.id = :'invoiced'),
  p_reason => 'Scratched', p_goods => '{"to": "origin"}')::jsonb ->> 'invoice_id' as credited \gset
reset role;
select i.lines #>> '{0,commercial,line_id}' as credited_line from public.invoices i where i.id = :'credited' \gset
commit;
\echo :ordered :credited :credited_line
SQL
  read -r order note line <<<"$(tail -1 "$scratch/made")"
  [[ "$line" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::order incomplete: '$(tail -3 "$scratch/made")'" >&2; exit 1; }
  came_in=$(q "select r.movement_id from public.stock_reversals r where r.return_id = md5('invoice_credit_return:$note')::uuid")
  expect "the fixture: seven here, three with the customer" "$(goods)" "7+3"
}
# goods: what is on the shelf and with the customer
goods() {
  q "select coalesce(sum(b.quantity) filter (where l.id = '$main'), 0)::int || '+' || coalesce(sum(b.quantity) filter (where l.kind = 'customer'), 0)::int
       from public.stock_balances b join public.stock_locations l on l.id = b.location_id where b.item_id = '$item'"
}
open_goods() { q "select coalesce(sum(quantity_left), 0)::int from public.order_goods_left('$order')"; }
marked() { q "select count(*) from public.stock_reversals where workspace_id = '$ws' and movement_id = '$came_in' and goods_again"; }
corrected() { q "select count(*) from public.stock_reversals where workspace_id = '$ws' and source_movement_id = '$came_in' and kind = 'correction'"; }
opened() {
  q "select (o.closed_at is null) || ' ' || (select count(*) from public.events e where e.workspace_id = o.workspace_id
       and e.payload #>> '{order_opened_again,order_id}' = o.id::text) from public.customer_orders o where o.id = '$order'"
}
cancelled() { q "select voided_at is not null from public.invoices where id = '$note'"; }

# What a session does, each ending in a word of its own: cancel USER here|gone, deliver LINE (two of it), correct
cancel() {
  echo "$(as "$1") select 'cancelled ' || (public.request_invoice_void_v1('$note', gen_random_uuid(), '', '[{\"line_id\": \"$line\", \"goods\": \"$2\"}]') ->> 'pending');"
}
deliver() {
  echo "$(as "$two") select 'delivered ' || (public.deliver_goods_v1('$ws', 'order', '$order', '[{\"line_id\": \"$1\", \"quantity\": \"2\"}]', gen_random_uuid()) ? 'delivery_id');"
}
correct() {
  echo "$(as "$two") select 'corrected ' || (public.stock_return_v1('$ws', gen_random_uuid(), gen_random_uuid(), 'correction', jsonb_build_array(
    jsonb_build_object('return_line_id', gen_random_uuid(), 'source_movement_id', '$came_in', 'quantity', '2'))) ->> 'kind');"
}
# session NAME SQL [hold]: the statements in a transaction of their own; with hold it stays open until released
session() {
  local hold=''
  [[ -z "${3:-}" ]] || hold="\\! i=0; while [ ! -e '$scratch/go' ] && [ \$i -lt 300 ]; do sleep 0.1; i=\$((i+1)); done"
  PGAPPNAME="$tag-$1" psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/$1" 2>&1 <<SQL
begin;
$2
reset role;
\! touch '$scratch/$1.ready'
$hold
commit;
SQL
}
wait_ready() {
  local i=0
  while (( i < 150 )); do [[ -e "$scratch/$1.ready" ]] && return 0; sleep 0.1; ((i+=1)); done
  echo "::error::$1 did not take its locks" >&2; cat "$scratch/$1" >&2; return 1
}
wait_lock() {
  local i=0
  while (( i < 150 )); do
    [[ "$(q "select count(*) from pg_stat_activity where application_name = '$tag-$1' and wait_event_type = 'Lock'")" != 0 ]] && return 0
    sleep 0.1; ((i+=1))
  done
  echo "::error::$1 did not wait on a lock" >&2; cat "$scratch/$1" >&2; return 1
}
# pair WAY FIRST SQL SECOND SQL: both at once, and what each said is in $scratch/NAME. WAY is "first" (the first one is
# done and still open when the second comes) or "middle" (both wait for the item, the first one ahead).
pair() {
  rm -f "$scratch"/*
  if [[ "$1" == middle ]]; then
    session item "select 1 from public.services where id = '$item' for update;" hold &
    wait_ready item
    session "$2" "$3" &
    wait_lock "$2"
  else
    session "$2" "$3" hold &
    wait_ready "$2"
  fi
  session "$4" "$5" &
  wait_lock "$4"
  touch "$scratch/go"
  wait
  if grep -l "40P01" "$scratch/$2" "$scratch/$4" >&2; then
    echo "::error::$2 and $4 ($1) took their locks in opposite orders" >&2; cat "$scratch/$2" "$scratch/$4" >&2; exit 1
  fi
}
# said NAME WORDS: the session answered this
said() { grep -q "$2" "$scratch/$1" || { echo "::error::$1 did not say '$2'" >&2; cat "$scratch/$1" >&2; exit 1; }; }

# (a) two people cancel the note of a closed order
for word in here gone; do
  order_with_note closed
  pair first winner "$(cancel "$one" "$word")" loser "$(cancel "$two" "$word")"
  said winner "^cancelled false"
  said loser "DKI03: invoice already voided"
  if [[ "$word" == here ]]; then want="7+3 1 0 true 1 2 t"; else want="5+5 0 1 false 0 0 t"; fi
  expect "(a) $word twice: goods, marked, moved, order open and told, to send, cancelled" \
    "$(goods) $(marked) $(corrected) $(opened) $(open_goods) $(cancelled)" "$want"
done

# (b) the note is cancelled beside a delivery of the same order
for word in here gone; do
  if [[ "$word" == here ]]; then want="5+5 2 t"; else want="3+7 0 t"; fi
  for way in first middle; do
    for ahead in cancel deliver; do
      order_with_note
      if [[ "$ahead" == cancel ]]; then pair "$way" cancel "$(cancel "$one" "$word")" deliver "$(deliver "$second")"
      else pair "$way" deliver "$(deliver "$second")" cancel "$(cancel "$one" "$word")"; fi
      said cancel "^cancelled false"
      said deliver "^delivered true"
      expect "(b) $word, $ahead ahead ($way): goods, to send, cancelled" "$(goods) $(open_goods) $(cancelled)" "$want"
    done
  done
done

order_with_note closed
pair first cancel "$(cancel "$one" here)" deliver "$(deliver "$first")"
said cancel "^cancelled false"
said deliver "^delivered true"
expect "(b) the two that stayed are sent by whoever waited: goods, to send, order open and told" "$(goods) $(open_goods) $(opened)" "5+5 0 true 1"

# (c) the note is cancelled beside a correction of its return; the two to send are those of the second line
for word in here gone; do
  for way in first middle; do
    for ahead in cancel correct; do
      order_with_note
      if [[ "$ahead" == cancel ]]; then pair "$way" cancel "$(cancel "$one" "$word")" correct "$(correct)"
      else pair "$way" correct "$(correct)" cancel "$(cancel "$one" "$word")"; fi
      said cancel "^cancelled false"
      # a correction that comes after "gone" finds nothing left to reverse; else it is the one that puts the two out
      if [[ "$word $ahead" == "gone cancel" ]]; then said correct "can still be reversed"; else said correct "^corrected correction"; fi
      expect "(c) $word, $ahead ahead ($way): goods, moved, to send, cancelled" "$(goods) $(corrected) $(open_goods) $(cancelled)" "5+5 1 2 t"
    done
  done
done
echo "credit note cancel race: the goods of a cancelled credit note are marked or moved once, whoever else is at them"
