-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release asks for the card and then finalizes as before: it hears a refusal it already knows
-- earlier, before the card is charged, and a sale whose card was accepted is no longer refused for what changed since)
--
-- A sale is checked before the card is charged, and a sale whose card was accepted can always be finished or given back.
-- The card is asked for only when the sale could be issued at that moment: the request runs the sale itself and takes
-- everything back. Once the card paid, the receipt takes its lines from what was asked. Goods that are gone by then do
-- not stop it: what is on hand leaves, the rest is written down as goods to be counted. A paid sale that nobody can or
-- wants to finish is ended by recording that the card payment was given back at the terminal.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text
language sql as $$
  select case when position(p_old in p_def) > 0 then replace(p_def, p_old, p_new) end
$$;

-- ── a draft that ends without a sale, and a card payment given back ───────────────────────────────────────────────
alter table public.counter_receipts drop constraint counter_receipts_state_check;
alter table public.counter_receipts add constraint counter_receipts_state_check check (state in ('draft', 'finalized', 'ended'));
-- a card payment given back at the terminal, as a person recorded it: when, by whom and the reference on the terminal's slip
-- audience: all row readers
alter table public.counter_tenders
  add column given_back_at timestamptz,
  add column given_back_by_member_id uuid,
  add column given_back_ref text check (given_back_ref is null or char_length(given_back_ref) between 1 and 200);
alter table public.counter_tenders add constraint counter_tenders_given_back check (
  (given_back_at is null) = (given_back_by_member_id is null) and (given_back_at is null) = (given_back_ref is null)
  and (given_back_at is null or (kind = 'card' and state = 'accepted')));
alter table public.counter_tenders add constraint counter_tenders_given_back_by_fkey
  foreign key (workspace_id, given_back_by_member_id) references public.members (workspace_id, id);

-- An ended draft is kept as it ended, and what was recorded about money given back is never changed.
do $patch$
declare
  v_def text := pg_get_functiondef('public.counter_frozen_guard()'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$      if old.state = 'finalized' then
        raise exception 'a finalized receipt is never deleted'$a$, $b$      if old.state in ('finalized', 'ended') then
        raise exception 'a finalized receipt is never deleted'$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$    if old.state = 'finalized' then
      raise exception 'a finalized receipt is never edited$a$, $b$    if old.state in ('finalized', 'ended') then
      raise exception 'a finalized receipt is never edited$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$where r.state = 'finalized'$a$, $b$where r.state in ('finalized', 'ended')$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$    v_old := to_jsonb(old) - v_sys - array['state',$a$, $b$    -- given back once, as a whole (when, by whom, with which reference), and only a card payment that was accepted before
    if (new.given_back_at, new.given_back_by_member_id, new.given_back_ref)
         is distinct from (old.given_back_at, old.given_back_by_member_id, old.given_back_ref)
       and (old.given_back_at is not null or old.kind <> 'card' or old.state <> 'accepted' or new.state <> 'accepted'
            or num_nulls(new.given_back_at, new.given_back_by_member_id, new.given_back_ref) > 0) then
      raise exception 'a card payment given back is recorded once, as a whole, after it was accepted' using errcode = 'DKL03';
    end if;
    v_old := to_jsonb(old) - v_sys - array['state',$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$'authorized_minor']$a$, $b$'authorized_minor', 'given_back_at', 'given_back_by_member_id', 'given_back_ref']$b$);
  if v_def is null then
    raise exception 'counter_frozen_guard is not the expected text' using errcode = 'P0001';
  end if;
  execute v_def;
end;
$patch$;

-- ── the goods a paid sale could not take ─────────────────────────────────────────────────────────────────────────
-- One row says: this receipt sold this much of this article, and the stock did not have it at this place (or, for a
-- deposit brought back, could not take it in). Somebody counts it; a count recorded later answers the row.
create table public.counter_goods_short (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  receipt_id uuid not null,
  receipt_line_id uuid not null,
  item_id uuid not null,
  variant_id uuid,
  lot_id uuid,
  -- the piece the line named by its tag or serial number, when that is what was missing
  piece text check (piece is null or char_length(piece) <= 200),
  location_id uuid,
  direction text not null default 'out' check (direction in ('out', 'back')),
  quantity numeric(18, 6) not null check (quantity > 0),
  unit text not null,
  reason text not null check (reason in ('not_enough', 'lot', 'piece', 'not_kept', 'ledger_off', 'no_place', 'refused')),
  unique (workspace_id, id),
  foreign key (workspace_id, receipt_id) references public.counter_receipts (workspace_id, id) on delete cascade,
  foreign key (workspace_id, receipt_line_id) references public.counter_receipt_lines (workspace_id, id) on delete cascade,
  foreign key (workspace_id, item_id) references public.services (workspace_id, id) on delete cascade,
  foreign key (workspace_id, variant_id) references public.item_variants (workspace_id, id) on delete cascade,
  foreign key (workspace_id, lot_id) references public.stock_lots (workspace_id, id) on delete cascade,
  foreign key (workspace_id, location_id) references public.stock_locations (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('counter_goods_short');
select public.ensure_table_guards('public.counter_goods_short', array['viewStock', 'manageStock', 'approveStockAdjustments', 'issueInvoices'], null);
create index counter_goods_short_item on public.counter_goods_short (workspace_id, item_id);
create index counter_goods_short_receipt on public.counter_goods_short (receipt_id);

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('counter_goods_short', null);
-- END EXPORT TABLE ROWS

-- ── what the sale is made of ─────────────────────────────────────────────────────────────────────────────────────
-- The lines of a receipt as they were asked, in the shape counter_lines_of answers: nothing is worked out again.
create or replace function public.counter_lines_asked(p_receipt_id uuid, p_currency text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  return (select jsonb_build_object(
      'lines', coalesce(jsonb_agg(jsonb_build_object('input', x.frozen -> 'input', 'line', x.frozen - 'input', 'item_id', x.item_id,
                                                     'variant_id', x.variant_id) order by x.line_no), '[]'::jsonb),
      'missing', '[]'::jsonb,
      'tax_point', max(x.frozen #>> '{commercial,tax_facts,tax_point}'),
      'totals', jsonb_build_object('net_minor', coalesce(sum(x.net_minor), 0)::text, 'tax_minor', coalesce(sum(x.tax_minor), 0)::text,
                                   'gross_minor', coalesce(sum(x.gross_minor), 0)::text, 'currency', p_currency))
    from public.counter_receipt_lines x where x.receipt_id = p_receipt_id);
end;
$fn$;
revoke execute on function public.counter_lines_asked(uuid, text) from public, anon, authenticated;

-- Where the goods of these lines leave from and where a returned deposit goes: the movements, planned and not yet made.
-- A line may carry its own line_no when it is planned alone.
create or replace function public.counter_goods_plan(p_workspace_id uuid, p_receipt_id uuid, p_till_id uuid, p_lines jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  r jsonb;
  p jsonb;
  v_goods jsonb := '[]'::jsonb;
  v_back jsonb := '[]'::jsonb;
  v_main uuid;
  v_gno int := 0;
  v_line_id uuid;
  v_taken jsonb := '{}'::jsonb;
  v_key text;
  v_below boolean;
  v_place uuid;
begin
  for r in select value from jsonb_array_elements(p_lines) loop
    v_gno := coalesce((r ->> 'line_no')::int, v_gno + 1);
    -- a returned deposit comes back into stock, from the customer to the selling place itself
    if r #>> '{line,supply}' = 'goods' and r #>> '{line,kind}' = 'deposit_return' then
      if not public.feature_effective(p_workspace_id, 'stockManagement') then
        raise exception 'goods are not sold here: the goods ledger is off' using errcode = 'DKL07', detail = 'goods_off';
      end if;
      v_main := coalesce(nullif(r #>> '{input,from_location_id}', '')::uuid, public.counter_selling_place(p_workspace_id, p_till_id));
      if v_main is null then
        raise exception 'no place to take the goods back to' using errcode = 'DKL07', detail = 'from_place';
      end if;
      select x.id into v_line_id from public.counter_receipt_lines x where x.receipt_id = p_receipt_id and x.line_no = v_gno;
      v_back := v_back || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
        'item_id', r ->> 'item_id', 'quantity', r #>> '{line,commercial,quantity}', 'unit', r #>> '{line,commercial,unit,code}',
        'from', public.stock_place(p_workspace_id, 'customer'), 'to', v_main, 'counter_line_id', v_line_id)));
    elsif r #>> '{line,supply}' = 'goods' then
      if not public.feature_effective(p_workspace_id, 'stockManagement') then
        raise exception 'goods are not sold here: the goods ledger is off' using errcode = 'DKL07', detail = 'goods_off';
      end if;
      v_main := coalesce(nullif(r #>> '{input,from_location_id}', '')::uuid, public.counter_selling_place(p_workspace_id, p_till_id));
      if v_main is null then
        raise exception 'no place to take the goods from' using errcode = 'DKL07', detail = 'from_place';
      end if;
      select x.id into v_line_id from public.counter_receipt_lines x where x.receipt_id = p_receipt_id and x.line_no = v_gno;
      -- a line that names its place leaves from that place alone; any other from the selling place and every place
      -- below it. What the earlier lines of this sale already take at each place is planned around, not drawn twice
      v_below := nullif(r #>> '{input,from_location_id}', '') is null;
      for p in select value from jsonb_array_elements(public.counter_line_parts(p_workspace_id, (r ->> 'item_id')::uuid,
                 nullif(r #>> '{input,variant_id}', '')::uuid, v_main, r #>> '{line,commercial,quantity}',
                 r #>> '{line,commercial,unit,code}', r -> 'input', v_taken, v_below)) loop
        v_place := coalesce(nullif(p ->> 'from', '')::uuid, v_main);
        if p ? 'taken' then
          v_key := v_place::text || ':' || coalesce(p ->> 'lot_id',
            '-' || coalesce(p ->> 'item_id', r ->> 'item_id')
                || coalesce(case when p ? 'item_id' then p ->> 'variant_id' else nullif(r #>> '{input,variant_id}', '') end, ''));
          v_taken := v_taken || jsonb_build_object(v_key, (coalesce((v_taken ->> v_key)::numeric, 0) + (p ->> 'taken')::numeric)::text);
        end if;
        v_goods := v_goods || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
          -- a component of a composed line names itself
          'item_id', coalesce(p ->> 'item_id', r ->> 'item_id'),
          'variant_id', case when p ? 'item_id' then p ->> 'variant_id' else nullif(r #>> '{input,variant_id}', '') end,
          'quantity', p ->> 'quantity', 'unit', p ->> 'unit',
          'from', v_place, 'to', public.stock_place(p_workspace_id, 'customer'), 'lot_id', p ->> 'lot_id',
          'units', p -> 'units', 'composition_id', p ->> 'composition_id', 'counter_line_id', v_line_id)));
      end loop;
    end if;
  end loop;
  return jsonb_build_object('goods', v_goods, 'back', v_back);
end;
$fn$;
revoke execute on function public.counter_goods_plan(uuid, uuid, uuid, jsonb) from public, anon, authenticated;

-- Makes the planned movements of a receipt through the one stock path.
create or replace function public.counter_goods_move(p_workspace_id uuid, p_me uuid, p_request_id uuid, p_receipt_id uuid, p_plan jsonb)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  -- under a request id of their own, derived from the sale's: a movement is keyed by its request and line
  if jsonb_array_length((p_plan -> 'back')) > 0 then
    perform set_config('deskilo.counter_links', 'on', true);
    perform public.stock_apply_lines(p_workspace_id, p_me, md5(p_request_id::text || ':deposit_return')::uuid, (p_plan -> 'back'), 'return_in', public.business_now(p_workspace_id),
                                     jsonb_build_object('counter_receipt_id', p_receipt_id), 'generic');
    perform set_config('deskilo.counter_links', 'off', true);
  end if;
  if jsonb_array_length((p_plan -> 'goods')) > 0 then
    perform set_config('deskilo.counter_links', 'on', true);
    perform public.stock_apply_lines(p_workspace_id, p_me, p_request_id, (p_plan -> 'goods'), 'sale', public.business_now(p_workspace_id),
                                     jsonb_build_object('counter_receipt_id', p_receipt_id), 'generic');
    perform set_config('deskilo.counter_links', 'off', true);
  end if;
end;
$fn$;
revoke execute on function public.counter_goods_move(uuid, uuid, uuid, uuid, jsonb) from public, anon, authenticated;

-- The goods of a sale the card already paid. Each line leaves as any sale's does; where it cannot, what is on hand of it
-- leaves and the rest is written down to be counted. It never refuses for goods, and never picks another lot or piece
-- than the one the line named.
create or replace function public.counter_goods_leave_paid(p_workspace_id uuid, p_me uuid, p_request_id uuid, p_receipt_id uuid, p_till_id uuid, p_lines jsonb)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  r jsonb;
  c jsonb;
  u jsonb;
  b record;
  v_no int := 0;
  v_step int;
  v_line jsonb;
  v_comps jsonb;
  v_line_id uuid;
  v_main uuid;
  v_places uuid[];
  v_item public.services;
  v_variant uuid;
  v_lot uuid;
  v_qty numeric;
  v_left numeric;
  v_take numeric;
  v_code text;
  v_reason text;
  v_day date := public.counter_sale_day(p_workspace_id);
  v_ledger boolean := public.feature_effective(p_workspace_id, 'stockManagement');
begin
  for r in select value from jsonb_array_elements(p_lines) loop
    v_no := v_no + 1;
    continue when r #>> '{line,supply}' is distinct from 'goods';
    v_line := r || jsonb_build_object('line_no', v_no);
    v_code := null;
    begin
      perform public.counter_goods_move(p_workspace_id, p_me, md5(p_request_id::text || ':line:' || v_no)::uuid, p_receipt_id,
        public.counter_goods_plan(p_workspace_id, p_receipt_id, p_till_id, jsonb_build_array(v_line)));
      continue;
    exception when sqlstate 'DK000' then
      -- a refusal of the stock is written down below; a fault stops the sale as anywhere else
      v_code := sqlstate;
    end;
    select x.id into v_line_id from public.counter_receipt_lines x where x.receipt_id = p_receipt_id and x.line_no = v_no;
    v_main := coalesce(nullif(r #>> '{input,from_location_id}', '')::uuid, public.counter_selling_place(p_workspace_id, p_till_id));
    v_variant := nullif(r #>> '{input,variant_id}', '')::uuid;
    v_places := case when v_main is null then '{}'::uuid[]
                     when nullif(r #>> '{input,from_location_id}', '') is not null then array[v_main]
                     else array(select t.id from public.stock_place_tree(p_workspace_id, v_main) with ordinality t (id, depth, ord) order by t.ord) end;
    -- what the line is made of, in the unit each article is kept in; a line nobody can take apart stands as it was sold
    v_comps := null;
    begin
      if exists (select 1 from public.item_composition_in_use((r ->> 'item_id')::uuid, v_variant, v_day)) then
        select jsonb_agg(jsonb_build_object('item_id', s.item_id, 'variant_id', s.variant_id, 'quantity', s.quantity, 'composition_id', s.composition_id))
          into v_comps
          from public.sold_components((r ->> 'item_id')::uuid, v_variant, r #>> '{line,commercial,unit,code}', (r #>> '{line,commercial,quantity}')::numeric, v_day) s;
      else
        v_comps := jsonb_build_array(jsonb_build_object('item_id', r -> 'item_id', 'variant_id', v_variant, 'own', true,
          'quantity', public.stock_to_inventory((r ->> 'item_id')::uuid, r #>> '{line,commercial,unit,code}', (r #>> '{line,commercial,quantity}')::numeric)));
      end if;
    exception when sqlstate 'DK000' then
      null; -- v_comps stays empty: the line is written down whole
    end;
    if v_comps is null or r #>> '{line,kind}' = 'deposit_return' then
      v_comps := jsonb_build_array(jsonb_build_object('item_id', r -> 'item_id', 'variant_id', v_variant, 'whole', true,
        'quantity', r #>> '{line,commercial,quantity}', 'unit', r #>> '{line,commercial,unit,code}'));
    end if;
    for c in select value from jsonb_array_elements(v_comps) loop
      select * into v_item from public.services s where s.id = (c ->> 'item_id')::uuid and s.workspace_id = p_workspace_id;
      v_qty := (c ->> 'quantity')::numeric;
      v_left := v_qty;
      v_step := 0;
      -- a lot is the line's own, never a component's
      v_lot := case when c ? 'composition_id' then null
                    else (select l.id from public.stock_lots l where l.workspace_id = p_workspace_id and l.id::text = lower(r #>> '{input,lot_id}')) end;
      v_reason := case when not v_ledger then 'ledger_off' when v_main is null then 'no_place'
                       when not v_item.stockable then 'not_kept' when v_code in ('DKG22', 'DKG23', 'DKG25', 'DKG26') then 'piece'
                       when v_lot is not null then 'lot' when v_code = 'DKG03' then 'not_enough' else 'refused' end;
      if v_ledger and v_main is not null and v_item.stockable and not c ? 'whole' then
        if c ? 'own' and jsonb_typeof(r #> '{input,units}') = 'array' then
          -- named pieces go one by one: those still here leave, each one gone is written down by its name
          for u in select value from jsonb_array_elements(r #> '{input,units}') loop
            exit when v_left <= 0;
            v_step := v_step + 1;
            v_take := least(v_left, 1);
            begin
              perform public.counter_goods_move(p_workspace_id, p_me, md5(p_request_id::text || ':line:' || v_no || ':piece:' || v_step)::uuid, p_receipt_id,
                public.counter_goods_plan(p_workspace_id, p_receipt_id, p_till_id, jsonb_build_array(
                  jsonb_set(jsonb_set(jsonb_set(v_line, '{line,commercial,quantity}', '"1"'), '{line,commercial,unit,code}', to_jsonb(v_item.inventory_unit)),
                            '{input,units}', jsonb_build_array(u)))));
            exception when sqlstate 'DK000' then
              insert into public.counter_goods_short (workspace_id, receipt_id, receipt_line_id, item_id, variant_id, lot_id, piece, location_id, quantity, unit, reason)
              values (p_workspace_id, p_receipt_id, v_line_id, v_item.id, v_variant, v_lot, left(coalesce(nullif(u ->> 'tag', ''), u ->> 'piece_id'), 200),
                      v_main, v_take, v_item.inventory_unit, 'piece');
            end;
            v_left := v_left - v_take;
          end loop;
        else
          -- by place, the selling place first; an article kept by lot leaves lot by lot, the first to expire first, and
          -- none past its date unless the line named it
          for b in
            select s.location_id as place, case when v_item.tracking <> 'none' or v_lot is not null then s.lot_id end as lot,
                   sum(greatest(public.stock_hu_loose(p_workspace_id, v_item.id, s.variant_id, s.lot_id, s.location_id), 0)) as quantity
              from public.stock_balances s
              join unnest(v_places) with ordinality pl (id, ord) on pl.id = s.location_id
              left join public.stock_lots l on l.id = s.lot_id
             where s.workspace_id = p_workspace_id and s.item_id = v_item.id
               and s.variant_id is not distinct from nullif(c ->> 'variant_id', '')::uuid and s.quantity > 0
               and (v_lot is null or s.lot_id = v_lot)
               and (v_lot is not null or v_item.tracking = 'none' or l.id is null or not public.stock_lot_expired(l.id, v_day))
             group by 1, 2 order by min(l.expires_on) nulls last, min(pl.ord), min(l.created_datetime), 2 -- real time: which lot was recorded first
          loop
            exit when v_left <= 0;
            continue when b.quantity <= 0;
            v_take := least(b.quantity, v_left);
            v_step := v_step + 1;
            begin
              -- the goods are in the customer's hands: a date passed since is no reason to leave them on the shelf's books
              perform public.counter_goods_move(p_workspace_id, p_me,
                md5(p_request_id::text || ':line:' || v_no || ':' || v_item.id || ':' || v_step)::uuid, p_receipt_id,
                jsonb_build_object('back', '[]'::jsonb, 'goods', jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
                  'item_id', v_item.id, 'variant_id', nullif(c ->> 'variant_id', ''), 'quantity', trim_scale(v_take)::text, 'unit', v_item.inventory_unit,
                  'from', b.place, 'to', public.stock_place(p_workspace_id, 'customer'), 'lot_id', b.lot, 'expired_ack', true,
                  'composition_id', c ->> 'composition_id', 'counter_line_id', v_line_id)))));
              v_left := v_left - v_take;
            exception when sqlstate 'DK000' then
              null; -- this place gives nothing: the next one is tried
            end;
          end loop;
        end if;
      end if;
      if v_left > 0 then
        insert into public.counter_goods_short (workspace_id, receipt_id, receipt_line_id, item_id, variant_id, lot_id, location_id, direction, quantity, unit, reason)
        values (p_workspace_id, p_receipt_id, v_line_id, v_item.id, nullif(c ->> 'variant_id', '')::uuid, v_lot, v_main,
                case when r #>> '{line,kind}' = 'deposit_return' then 'back' else 'out' end, v_left, coalesce(c ->> 'unit', v_item.inventory_unit), v_reason);
      end if;
    end loop;
  end loop;
end;
$fn$;
revoke execute on function public.counter_goods_leave_paid(uuid, uuid, uuid, uuid, uuid, jsonb) from public, anon, authenticated;

-- Whether a card paid this draft as it stands: one accepted for the revision the draft has. A draft changed after its
-- card was accepted is checked in full again, like one nobody paid.
create or replace function public.counter_sale_paid(p_receipt_id uuid)
returns boolean language plpgsql stable security definer set search_path = public as $fn$
begin
  return exists (select 1 from public.counter_tenders t join public.counter_receipts r on r.id = t.receipt_id
                  where r.id = p_receipt_id and t.kind = 'card' and t.state = 'accepted' and t.offered_revision = r.revision);
end;
$fn$;
revoke execute on function public.counter_sale_paid(uuid) from public, anon, authenticated;

-- Every change of a draft marks the cards accepted on it for reconciling, those reconciled after an earlier change too.
do $patch$
declare
  v_def text := pg_get_functiondef('public.counter_receipt_draft_v1(uuid, uuid, uuid, integer, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$state = 'accepted' and reconciliation is null;$a$, $b$state = 'accepted' and reconciliation is distinct from 'needed';$b$);
  if v_def is null then
    raise exception 'counter_receipt_draft_v1 is not the expected text' using errcode = 'P0001';
  end if;
  execute v_def;
end;
$patch$;

-- ── the sale itself ──────────────────────────────────────────────────────────────────────────────────────────────
-- Issues the receipt of a draft: every check, the number, the tenders and the goods. The finalize calls it to keep it,
-- the check before a card calls it to take it back. A paid sale (p_paid: a card paid this very draft) is issued as it was
-- asked, and is refused only for what the law or its own state forbids.
create or replace function public.counter_receipt_issue(p_workspace_id uuid, p_me uuid, p_request_id uuid, p_receipt_id uuid, p_expected_revision integer, p_tenders jsonb, p_paid boolean)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_rec public.counter_receipts;
  v_op public.counter_country_operations;
  v_regime text;
  v_tp date;
  v_input jsonb := '[]'::jsonb;
  l public.counter_receipt_lines;
  v_calc jsonb;
  v_total bigint;
  v_tax bigint;
  v_net bigint;
  v_number text;
  v_frozen jsonb;
  v_breakdown jsonb;
  v_t jsonb;
  v_sum bigint := 0;
  v_part int := 0;
  v_kind text;
  v_other public.counter_receipts;
  v_result jsonb;
  r jsonb;
  v_no int := 0;
  v_named uuid[];
  v_tender public.counter_tenders;
  v_goods jsonb;
  v_sess public.counter_till_sessions;
  v_tracks jsonb := '[]'::jsonb;
  v_items uuid[];
  v_till uuid;
  v_open uuid;
  v_moves boolean;
begin
  select * into v_rec from public.counter_receipts x where x.id = p_receipt_id and x.workspace_id = p_workspace_id for update;
  if v_rec.id is null or v_rec.state <> 'draft' or v_rec.kind <> 'sale' then
    raise exception 'this receipt is not an open draft' using errcode = 'DKL04';
  end if;
  if p_expected_revision is distinct from v_rec.revision then
    raise exception 'this receipt changed meanwhile' using errcode = 'DKL10';
  end if;
  -- the session of the sale, share-locked: a close (for update) waits for this transaction, and a session closed first refuses it
  if public.feature_effective(p_workspace_id, 'counterTillSessions') then
    select * into v_sess from public.counter_till_sessions s where s.id = v_rec.till_session_id for share;
    -- the session of a sale a card paid was closed meanwhile: it is finished in the session its till has open today
    if v_sess.id is not null and v_sess.state <> 'open'
       and exists (select 1 from public.counter_tenders t where t.receipt_id = v_rec.id and t.kind = 'card' and t.state = 'accepted') then
      v_open := public.counter_open_session(p_workspace_id, v_sess.till_id::text);
      select * into v_sess from public.counter_till_sessions s where s.id = v_open for share;
      update public.counter_receipts set till_session_id = v_open where id = v_rec.id returning * into v_rec;
    end if;
    if v_sess.id is null or v_sess.state <> 'open' then
      raise exception 'open the till first' using errcode = 'DKL12',
        detail = jsonb_build_object('reason', case when v_sess.id is null then 'till_open_first' else 'closed' end, 'till_id', v_sess.till_id)::text;
    end if;
  end if;
  -- the country operation first: nothing is numbered and nothing is taken where it is not supported
  v_op := public.counter_require_operation(p_workspace_id, 'issue_receipt');
  perform public.counter_commissioning_require(p_workspace_id, v_sess.till_id, v_sess.app_release, 'issue_receipt');
  perform public.counter_tse_outage_require(p_workspace_id, v_sess.till_id);
  if jsonb_array_length(p_tenders) > 0 then
    perform public.counter_require_operation(p_workspace_id, 'reconcile_tender');
  end if;
  -- asked before the card was charged, never again once it paid
  if not p_paid and v_rec.financial_subject_id is null and coalesce(public.setting_value(p_workspace_id, 'counter.customerless_sales') #>> '{}', 'allowed') = 'refused' then
    raise exception 'this business names a customer on every sale' using errcode = 'DKL05';
  end if;
  if v_rec.source_ref <> '' then
    select * into v_other from public.counter_receipts o
     where o.workspace_id = p_workspace_id and o.source_kind = v_rec.source_kind and o.source_ref = v_rec.source_ref
       and o.state = 'finalized' and o.kind = 'sale';
    if v_other.id is not null then
      raise exception 'a receipt was already issued for this source' using errcode = 'DKL04',
        detail = jsonb_build_object('receipt_id', v_other.id, 'number', v_other.number)::text;
    end if;
  end if;
  v_tp := public.workspace_today(p_workspace_id);
  if p_paid then
    -- what the card paid is what was asked: lines, prices, VAT and the day they were taxed on, whatever changed since
    v_calc := public.counter_lines_asked(v_rec.id, v_rec.currency);
    v_tp := coalesce((v_calc ->> 'tax_point')::date, v_tp);
  else
    for l in select * from public.counter_receipt_lines x where x.receipt_id = v_rec.id order by x.line_no loop
      v_input := v_input || jsonb_build_array(l.frozen -> 'input');
    end loop;
    v_calc := public.counter_lines_of(p_workspace_id, v_input, v_rec.currency, v_rec.price_basis, v_tp);
  end if;
  if jsonb_array_length(v_calc -> 'missing') > 0 then
    raise exception 'receipt_essentials_missing' using errcode = 'DKL02',
      detail = (select string_agg(x, ',') from jsonb_array_elements_text(v_calc -> 'missing') x);
  end if;
  v_total := (v_calc #>> '{totals,gross_minor}')::bigint;
  v_tax := (v_calc #>> '{totals,tax_minor}')::bigint;
  v_net := (v_calc #>> '{totals,net_minor}')::bigint;
  if v_total <= 0 then
    raise exception 'receipt_essentials_missing' using errcode = 'DKL02', detail = 'total_not_positive';
  end if;
  -- a returned deposit taxed where the sale is not can make the tax negative; never beyond the total either way
  if abs(v_tax) > v_total then
    raise exception 'receipt_essentials_missing' using errcode = 'DKL02', detail = 'tax_beyond_total';
  end if;
  -- the tenders: the cash and other ones named here, each of its own part, and the card ones already accepted on this
  -- receipt (named by id), adding to the total exactly; an authorization still open (requested or unknown) is never
  -- passed over, a refused one is not paid
  if exists (select 1 from public.counter_tenders t where t.receipt_id = v_rec.id
                and (t.state in ('requested', 'unknown') or (t.state = 'accepted' and t.reconciliation = 'needed'))) then
    raise exception 'a card authorization of this sale is still open' using errcode = 'DKL06', detail = 'tender_open';
  end if;
  if jsonb_array_length(p_tenders) = 0 and not exists (select 1 from public.counter_tenders t where t.receipt_id = v_rec.id and t.state = 'accepted') then
    raise exception 'a sale is settled by its tenders' using errcode = 'DKL06', detail = 'tenders_missing';
  end if;
  v_named := array[]::uuid[];
  for v_t in select value from jsonb_array_elements(p_tenders) loop
    if v_t ? 'tender_id' then
      select * into v_tender from public.counter_tenders t
       where t.id = nullif(v_t ->> 'tender_id', '')::uuid and t.receipt_id = v_rec.id and t.workspace_id = p_workspace_id;
      if v_tender.id is null or v_tender.kind <> 'card' or v_tender.state <> 'accepted' or v_tender.reconciliation = 'needed' or v_tender.id = any (v_named) then
        raise exception 'this tender is not an accepted card tender of this sale' using errcode = 'DKL06', detail = 'tender_state';
      end if;
      v_named := v_named || v_tender.id;
      v_sum := v_sum + v_tender.amount_minor;
      continue;
    end if;
    v_kind := v_t ->> 'kind';
    if v_kind is null or v_kind not in ('cash', 'other') then
      raise exception 'this tender is not taken here' using errcode = 'DKL06', detail = 'tender_kind';
    end if;
    if coalesce(v_t ->> 'amount_minor', '') !~ '^[0-9]{1,12}$' or (v_t ->> 'amount_minor')::bigint <= 0 then
      raise exception 'this tender has no amount' using errcode = 'DKL06', detail = 'tender_amount';
    end if;
    -- the cash handed over, with a cash tender only, never short of it
    if v_t ? 'cash_given_minor' and (v_kind <> 'cash' or coalesce(v_t ->> 'cash_given_minor', '') !~ '^[0-9]{1,12}$'
        or (v_t ->> 'cash_given_minor')::bigint < (v_t ->> 'amount_minor')::bigint) then
      raise exception 'the cash given does not cover this tender' using errcode = 'DKL06', detail = 'cash_given';
    end if;
    v_sum := v_sum + (v_t ->> 'amount_minor')::bigint;
  end loop;
  -- an accepted card tender of this receipt that the caller did not name is still money taken: it counts
  v_sum := v_sum + coalesce((select sum(t.amount_minor) from public.counter_tenders t
                              where t.receipt_id = v_rec.id and t.state = 'accepted' and not (t.id = any (v_named))), 0);
  if v_sum <> v_total then
    raise exception 'the tenders do not add up to the total' using errcode = 'DKL06', detail = 'tender_sum';
  end if;
  -- everything is accepted: now the number
  v_number := public.next_document_number(p_workspace_id, 'receipt');
  select coalesce(jsonb_agg(jsonb_build_object('percent', g.pct, 'category', g.cat, 'gross_minor', g.gross::text,
                                               'net_minor', g.net::text, 'tax_minor', (g.gross - g.net)::text) order by g.pct desc, g.cat), '[]'::jsonb)
    into v_breakdown
    from (select (x #>> '{line,vat_percent}')::numeric pct, x #>> '{line,vat_category}' cat,
                 sum((x #>> '{line,commercial,amounts,gross_minor}')::bigint) gross,
                 sum((x #>> '{line,commercial,amounts,net_minor}')::bigint) net
            from jsonb_array_elements(v_calc -> 'lines') x group by 1, 2) g;
  v_regime := coalesce(public.setting_value(p_workspace_id, 'counter.fiscal_obligation') #>> '{}', 'register_required');
  v_frozen := jsonb_build_object(
    'version', 1, 'number', v_number, 'currency', v_rec.currency, 'price_basis', v_rec.price_basis,
    'issued_at', public.business_now(p_workspace_id), 'tax_point', v_tp,
    'lines', (select jsonb_agg(x -> 'line') from jsonb_array_elements(v_calc -> 'lines') x),
    'totals', v_calc -> 'totals', 'tax_breakdown', v_breakdown,
    'source', jsonb_build_object('kind', v_rec.source_kind, 'ref', v_rec.source_ref),
    'financial_subject_id', v_rec.financial_subject_id,
    'operation', jsonb_build_object('country', v_op.country_code, 'operation', v_op.operation, 'regime', v_op.regime,
      'specification', v_op.specification, 'specification_version', v_op.specification_version,
      'effective_from', v_op.effective_from, 'adapter', v_op.adapter, 'confirmed', v_op.confirmed),
    'corrects', null);
  for r in select value from jsonb_array_elements(v_calc -> 'lines') loop
    v_no := v_no + 1;
    update public.counter_receipt_lines set frozen = (r -> 'line') || jsonb_build_object('input', r -> 'input'),
           net_minor = (r #>> '{line,commercial,amounts,net_minor}')::bigint, tax_minor = (r #>> '{line,commercial,amounts,tax_minor}')::bigint,
           gross_minor = (r #>> '{line,commercial,amounts,gross_minor}')::bigint, quantity = (r #>> '{line,commercial,quantity}')::numeric
     where receipt_id = v_rec.id and line_no = v_no;
  end loop;
  select coalesce(max(t.part), 0) into v_part from public.counter_tenders t where t.receipt_id = v_rec.id;
  for v_t in select value from jsonb_array_elements(p_tenders) loop
    if v_t ? 'tender_id' then continue; end if;
    v_part := v_part + 1;
    insert into public.counter_tenders (workspace_id, receipt_id, part, kind, amount_minor, state, request_id, resolved_at, recorded_by_member_id,
                                        cash_given_minor, change_minor)
    values (p_workspace_id, v_rec.id, v_part, v_t ->> 'kind', (v_t ->> 'amount_minor')::bigint, 'accepted', p_request_id, public.business_now(p_workspace_id), p_me,
            (v_t ->> 'cash_given_minor')::bigint, (v_t ->> 'cash_given_minor')::bigint - (v_t ->> 'amount_minor')::bigint);
  end loop;
  -- goods: the movements of each goods line through the one stock path, in this transaction,
  -- linked to this receipt and to the line: a line that cannot leave (not enough, expired, a variant, a lot or the pieces
  -- to name) rolls the whole sale back, number included; issuing the receipt moves nothing else, and a replay answers
  -- without moving anything again. a lot-tracked line without a lot leaves from the lots on hand, one movement per lot.
  -- the place this sale takes from is its till's: the session of the receipt names the till; a receipt without a
  -- session sells from the business's selling place
  select s.till_id into v_till from public.counter_till_sessions s where s.id = v_rec.till_session_id;
  -- the goods items are locked BEFORE their lots are planned, in id order as the stock path locks them (0847): a sale on
  -- another till waits here, then plans from what the first one left, and two tills never draw the same lot twice
  v_items := array(select distinct (x ->> 'item_id')::uuid from jsonb_array_elements(v_calc -> 'lines') x
                    where x #>> '{line,supply}' = 'goods'
                      and coalesce(x ->> 'item_id', '') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
  perform public.sold_items_lock(p_workspace_id, (
    select jsonb_agg(jsonb_build_object('item_id', x ->> 'item_id', 'variant_id', x #>> '{input,variant_id}'))
      from jsonb_array_elements(v_calc -> 'lines') x where x #>> '{line,supply}' = 'goods' and (x ->> 'item_id') = any (v_items::text[])),
    public.counter_sale_day(p_workspace_id));
  if p_paid then
    v_moves := cardinality(v_items) > 0;
    perform public.counter_goods_leave_paid(p_workspace_id, p_me, p_request_id, v_rec.id, v_till, v_calc -> 'lines');
  else
    v_goods := public.counter_goods_plan(p_workspace_id, v_rec.id, v_till, v_calc -> 'lines');
    v_moves := jsonb_array_length(v_goods -> 'goods') > 0;
    perform public.counter_goods_move(p_workspace_id, p_me, p_request_id, v_rec.id, v_goods);
  end if;
  if v_moves then
    -- what each goods line took, frozen with it while the receipt is still a draft
    for l in select * from public.counter_receipt_lines x where x.receipt_id = v_rec.id and x.frozen ->> 'supply' = 'goods'
                       and x.frozen ->> 'kind' is distinct from 'deposit_return' order by x.line_no loop
      update public.counter_receipt_lines x
         set frozen = x.frozen || jsonb_build_object('tracks', public.stock_tracks_of(p_workspace_id,
               array(select m.id from public.stock_movements m
                      where m.workspace_id = p_workspace_id and m.counter_line_id = l.id and m.reason = 'sale')))
       where x.id = l.id
       returning * into l;
      v_tracks := v_tracks || jsonb_build_array(jsonb_build_object('line_no', l.line_no, 'line_id', l.id, 'tracks', l.frozen -> 'tracks'));
    end loop;
    v_frozen := jsonb_set(v_frozen, '{lines}',
      (select jsonb_agg(x.frozen - 'input' order by x.line_no) from public.counter_receipt_lines x where x.receipt_id = v_rec.id));
  end if;
  update public.counter_receipts set state = 'finalized', number = v_number, frozen = v_frozen, total_minor = v_total, tax_minor = v_tax,
         operation_id = v_op.id, fiscal_assumption = v_regime, finalized_by_member_id = p_me, finalized_at = public.business_now(p_workspace_id)
   where id = v_rec.id;
  v_result := jsonb_build_object('receipt_id', v_rec.id, 'number', v_number, 'currency', v_rec.currency,
    'totals', v_calc -> 'totals', 'tenders', (select count(*) from public.counter_tenders t where t.receipt_id = v_rec.id and t.state = 'accepted'),
    'lines', v_tracks, 'replayed', false);
  return v_result;
end;
$fn$;
revoke execute on function public.counter_receipt_issue(uuid, uuid, uuid, uuid, integer, jsonb, boolean) from public, anon, authenticated;

-- Finalizes a draft into a numbered receipt, once per request.
-- restates 1424
create or replace function public.counter_receipt_finalize_v1(p_workspace_id uuid, p_request_id uuid, p_receipt_id uuid, p_expected_revision integer, p_tenders jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_paid boolean;
begin
  v_me := public.counter_actor(p_workspace_id);
  if p_request_id is null or p_receipt_id is null or coalesce(jsonb_typeof(p_tenders), '') <> 'array' then
    perform public.refuse('DKL02', null, 'a receipt is finalized with a request id, its revision and its tenders');
  end if;
  v_digest := md5(p_receipt_id::text || '|' || coalesce(p_expected_revision::text, '') || '|' || p_tenders::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_finalize', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  -- the receipt first: an answer of the terminal still being written is seen, or waits for this sale
  perform 1 from public.counter_receipts x where x.id = p_receipt_id and x.workspace_id = p_workspace_id for update;
  v_paid := public.counter_sale_paid(p_receipt_id);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_finalize', v_digest,
    public.counter_receipt_issue(p_workspace_id, v_me, p_request_id, p_receipt_id, p_expected_revision, p_tenders, v_paid));
end;
$fn$;
revoke execute on function public.counter_receipt_finalize_v1(uuid, uuid, uuid, integer, jsonb) from public, anon;

-- ── passes and packages, for the trigger and for the check ───────────────────────────────────────────────────────
-- Hands out the passes and packages a counter sale contains. A German sale is stopped at its missing signature before
-- the trigger runs, so the check before a card asks here directly. A sale the card paid hands out the product that was
-- on sale when the card was asked for (counter_products_keep), withdrawn since or not.
create or replace function public.session_entitlements_sell(p_sale public.counter_receipts)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  l record;
  v_p public.session_entitlement_products;
  v_units int;
  v_today date;
  v_passes boolean;
  v_catalogue boolean;
  v_paid boolean;
begin
  v_passes := public.feature_effective(p_sale.workspace_id, 'sessionPasses');
  v_catalogue := public.use_catalogue_on(p_sale.workspace_id);
  if not (v_passes or v_catalogue) then
    return;
  end if;
  v_paid := public.counter_sale_paid(p_sale.id);
  for l in select x.id, x.item_id, x.quantity, x.frozen -> 'input' as asked from public.counter_receipt_lines x
            where x.workspace_id = p_sale.workspace_id and x.receipt_id = p_sale.id and x.item_id is not null order by x.line_no loop
    select * into v_p from public.session_entitlement_products p
     where p.workspace_id = p_sale.workspace_id and p.catalogue_item_id = l.item_id
       and case when v_paid and l.asked ? 'session_product' then p.id::text = l.asked ->> 'session_product' else p.active end;
    continue when v_p.id is null;
    continue when (v_p.legacy is null and not v_passes) or (v_p.legacy is not null and not v_catalogue);
    if p_sale.financial_subject_id is null then
      perform public.refuse('DKO07', '{"reason": "holder_required"}'::jsonb, 'a session product is sold to the person who will hold it');
    end if;
    if l.quantity <> trunc(l.quantity) or l.quantity < 1 then
      perform public.refuse('DKO07', '{"reason": "whole_units"}'::jsonb, 'a session product is sold whole');
    end if;
    v_units := l.quantity::int;
    if v_p.legacy is not null then
      perform public.use_catalogue_counter_sell(v_p, p_sale.financial_subject_id, l.id, v_units);
      continue;
    end if;
    v_today := coalesce(v_today, public.workspace_today(p_sale.workspace_id));
    insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                             state, source_kind, source_line_id, source_unit, unit)
    select p_sale.workspace_id, p_sale.financial_subject_id, v_p.id, public.session_entitlement_snapshot(v_p), v_p.sessions, v_today,
           public.use_catalogue_valid_until(v_p, v_today), 'active', 'counter', l.id, u, v_p.unit
      from generate_series(1, v_units) u
    on conflict (workspace_id, source_line_id, source_unit) where source_kind = 'counter' do nothing;
  end loop;
end;
$fn$;
revoke execute on function public.session_entitlements_sell(public.counter_receipts) from public, anon, authenticated;

-- Keeps on each line of a draft the pass or package it hands out now, when its first card is asked for. What a till sent
-- under this name is overwritten.
create or replace function public.counter_products_keep(p_receipt_id uuid)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  update public.counter_receipt_lines x
     set frozen = jsonb_set(x.frozen, '{input}', coalesce(x.frozen -> 'input', '{}'::jsonb) || jsonb_build_object('session_product',
           (select p.id from public.session_entitlement_products p where p.workspace_id = x.workspace_id and p.catalogue_item_id = x.item_id and p.active)))
   where x.receipt_id = p_receipt_id and x.item_id is not null;
end;
$fn$;
revoke execute on function public.counter_products_keep(uuid) from public, anon, authenticated;

-- A counter sale that becomes final hands out what it sold.
-- restates 1123
create or replace function public.session_entitlements_on_counter_sale()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if old.state = 'draft' and new.state = 'finalized' and new.kind = 'sale' then
    perform public.session_entitlements_sell(new);
  end if;
  return null;
end;
$fn$;
revoke execute on function public.session_entitlements_on_counter_sale() from public, anon, authenticated;

-- ── ask first ────────────────────────────────────────────────────────────────────────────────────────────────────
-- Whether this draft could be issued now, by issuing it and taking everything back: the number, the movements, the
-- tenders and the locks are gone when it answers. Null means yes; otherwise the refusal as the sale would give it.
-- p_card_minor is a card part about to be asked, taken as accepted here; the rest counts as paid another way.
create or replace function public.counter_sale_check(p_workspace_id uuid, p_me uuid, p_receipt public.counter_receipts, p_card_minor bigint, p_paid boolean)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_state text;
  v_message text;
  v_detail text;
  v_hint text;
  v_rest bigint;
  v_cash bigint;
  -- what the TSE signed, or failed to sign, for this draft: its answer about the amounts is then final
  v_final public.counter_tse_transactions;
begin
  select * into v_final from public.counter_tse_transactions t
   where t.workspace_id = p_workspace_id and t.receipt_id = p_receipt.id and t.draft_revision = p_receipt.revision and t.state in ('signed', 'failed');
  begin
    if p_card_minor > 0 then
      update public.counter_tenders set state = 'accepted', authorized_minor = amount_minor
       where receipt_id = p_receipt.id and kind = 'card' and state = 'requested';
      insert into public.counter_tenders (workspace_id, receipt_id, part, kind, amount_minor, state, request_id, offered_revision, resolved_at, recorded_by_member_id, authorized_minor)
      select p_workspace_id, p_receipt.id, coalesce(max(t.part), 0) + 1, 'card', p_card_minor, 'accepted', gen_random_uuid(), p_receipt.revision,
             public.business_now(p_workspace_id), p_me, p_card_minor
        from public.counter_tenders t where t.receipt_id = p_receipt.id;
    end if;
    select p_receipt.total_minor - coalesce(sum(t.amount_minor), 0) into v_rest
      from public.counter_tenders t where t.receipt_id = p_receipt.id and t.state = 'accepted';
    -- the rest is paid as it was signed, in cash up to what the signature says
    v_cash := least(greatest(v_rest, 0), coalesce((select round((a ->> 'amount')::numeric * 100) from jsonb_array_elements(v_final.signed_data -> 'amounts_per_payment_type') a
                                                    where a ->> 'payment_type' = 'CASH'), 0));
    perform public.counter_receipt_issue(p_workspace_id, p_me, gen_random_uuid(), p_receipt.id, p_receipt.revision,
      case when v_cash > 0 then jsonb_build_array(jsonb_build_object('kind', 'cash', 'amount_minor', v_cash)) else '[]'::jsonb end
      || case when v_rest > v_cash then jsonb_build_array(jsonb_build_object('kind', 'other', 'amount_minor', v_rest - v_cash)) else '[]'::jsonb end, p_paid);
    -- the way out of the block: everything above is taken back
    perform public.refuse('DKL01', '{"reason": "sale_checked"}'::jsonb, 'this sale can be issued');
  exception when sqlstate 'DK000' then
    get stacked diagnostics v_state = returned_sqlstate, v_message = message_text, v_detail = pg_exception_detail, v_hint = pg_exception_hint;
  end;
  if v_state = 'DKL01' and position('"sale_checked"' in v_detail) > 0 then
    return null;
  end if;
  -- a German sale is signed last, after the card: without its signature everything else was right, except the passes it
  -- hands out, which come after the signature and are asked here
  if v_final.id is null and v_state = 'DKL01' and position('"tse_unsigned"' in v_detail) > 0 then
    begin
      perform public.session_entitlements_sell(p_receipt);
      perform public.refuse('DKL01', '{"reason": "sale_checked"}'::jsonb, 'this sale can be issued');
    exception when sqlstate 'DK000' then
      get stacked diagnostics v_state = returned_sqlstate, v_message = message_text, v_detail = pg_exception_detail, v_hint = pg_exception_hint;
    end;
    if v_state = 'DKL01' and position('"sale_checked"' in v_detail) > 0 then
      return null;
    end if;
  end if;
  return jsonb_build_object('code', v_state, 'message', v_message, 'detail', v_detail, 'hint', v_hint);
end;
$fn$;
revoke execute on function public.counter_sale_check(uuid, uuid, public.counter_receipts, bigint, boolean) from public, anon, authenticated;

-- Asks for a card part of a sale. The sale is checked first; only a sale that could be issued now reaches the terminal.
-- restates 0895
create or replace function public.counter_tender_request_v1(p_workspace_id uuid, p_request_id uuid, p_receipt_id uuid, p_kind text, p_amount_minor bigint)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_rec public.counter_receipts;
  v_part int;
  v_tender public.counter_tenders;
  v_held bigint;
  v_no jsonb;
  v_result jsonb;
begin
  v_me := public.counter_actor(p_workspace_id);
  if p_request_id is null or p_receipt_id is null or p_kind is distinct from 'card' or p_amount_minor is null or p_amount_minor <= 0 then
    raise exception 'an authorization is asked with a request id, a card and an amount' using errcode = 'DKL06', detail = 'tender_amount';
  end if;
  v_digest := md5(p_receipt_id::text || '|' || p_kind || '|' || p_amount_minor::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_tender_request', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_rec from public.counter_receipts x where x.id = p_receipt_id and x.workspace_id = p_workspace_id for update;
  if v_rec.id is null or v_rec.state <> 'draft' or v_rec.kind <> 'sale' then
    raise exception 'this receipt is not an open draft' using errcode = 'DKL04';
  end if;
  perform public.counter_require_operation(p_workspace_id, 'reconcile_tender');
  perform public.counter_commissioning_require(p_workspace_id, s.till_id, s.app_release, 'reconcile_tender')
     from public.counter_till_sessions s where s.workspace_id = p_workspace_id and s.id = v_rec.till_session_id;
  if exists (select 1 from public.counter_tenders t where t.receipt_id = v_rec.id and t.state = 'unknown') then
    raise exception 'an authorization of this sale is unknown: ask the provider about it, do not ask again' using errcode = 'DKL11';
  end if;
  select coalesce(sum(t.amount_minor), 0) into v_held from public.counter_tenders t where t.receipt_id = v_rec.id and t.state in ('requested', 'accepted');
  if v_held + p_amount_minor > coalesce(v_rec.total_minor, 0) then
    raise exception 'the tenders would exceed the total' using errcode = 'DKL06', detail = 'tender_sum';
  end if;
  -- the sale is asked before the card is: what the finalize would refuse is said now, in the same words
  if not exists (select 1 from public.counter_tenders t where t.receipt_id = v_rec.id and t.kind = 'card' and t.state in ('requested', 'accepted')
                    and t.offered_revision = v_rec.revision) then
    perform public.counter_products_keep(v_rec.id);
  end if;
  v_no := public.counter_sale_check(p_workspace_id, v_me, v_rec, p_amount_minor, public.counter_sale_paid(v_rec.id));
  if v_no is not null then
    raise exception '%', v_no ->> 'message' using errcode = v_no ->> 'code', detail = coalesce(v_no ->> 'detail', ''), hint = coalesce(v_no ->> 'hint', '');
  end if;
  select coalesce(max(t.part), 0) + 1 into v_part from public.counter_tenders t where t.receipt_id = v_rec.id;
  insert into public.counter_tenders (workspace_id, receipt_id, part, kind, amount_minor, state, provider_key, request_id, offered_revision, recorded_by_member_id)
  values (p_workspace_id, v_rec.id, v_part, 'card', p_amount_minor, 'requested', public.counter_tender_key(p_workspace_id), p_request_id, v_rec.revision, v_me)
  returning * into v_tender;
  v_result := jsonb_build_object('tender_id', v_tender.id, 'part', v_part, 'state', 'requested', 'provider_key', v_tender.provider_key,
                                 'amount_minor', p_amount_minor, 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_tender_request', v_digest, v_result);
end;
$fn$;
revoke execute on function public.counter_tender_request_v1(uuid, uuid, uuid, text, bigint) from public, anon;

-- ── the two ways out of a paid sale ──────────────────────────────────────────────────────────────────────────────
-- What the card paid on this receipt and nobody has given back yet, while the receipt is no sale: a draft or an ended one.
create or replace function public.counter_card_to_give_back(p_receipt_id uuid)
returns bigint language plpgsql stable security definer set search_path = public as $fn$
begin
  return (select coalesce(sum(t.amount_minor), 0)::bigint
            from public.counter_tenders t join public.counter_receipts r on r.id = t.receipt_id
           where t.receipt_id = p_receipt_id and t.kind = 'card' and t.state = 'accepted' and t.given_back_at is null
             and r.kind = 'sale' and r.state in ('draft', 'ended'));
end;
$fn$;
revoke execute on function public.counter_card_to_give_back(uuid) from public, anon, authenticated;

-- Why this paid receipt cannot be finished now; null when it can.
create or replace function public.counter_paid_sale_refusal(p_me uuid, p_receipt public.counter_receipts)
returns jsonb language plpgsql security definer set search_path = public as $fn$
begin
  if p_receipt.state <> 'draft' then
    return jsonb_build_object('code', 'DKL04', 'message', 'this receipt was ended', 'detail', '{"reason": "ended"}');
  end if;
  -- closing the till cancelled the German transaction of this basket: it cannot be signed any more as it is
  if public.counter_tse_required(p_receipt.workspace_id)
     and exists (select 1 from public.counter_tse_transactions t where t.workspace_id = p_receipt.workspace_id and t.receipt_id = p_receipt.id
                    and t.draft_revision = p_receipt.revision)
     and not exists (select 1 from public.counter_tse_transactions t where t.workspace_id = p_receipt.workspace_id and t.receipt_id = p_receipt.id
                        and t.draft_revision = p_receipt.revision and (t.state in ('signed', 'failed') or (t.state in ('requested', 'unknown') and t.close_reason is null))) then
    return jsonb_build_object('code', 'DKL03', 'message', 'this sale''s transaction was closed', 'detail', '{"reason": "tse_closing"}');
  end if;
  return public.counter_sale_check(p_receipt.workspace_id, p_me, p_receipt, 0, public.counter_sale_paid(p_receipt.id));
end;
$fn$;
revoke execute on function public.counter_paid_sale_refusal(uuid, public.counter_receipts) from public, anon, authenticated;

-- Why the card payment of this receipt cannot be given back; null when it can. What the TSE signed, or failed to sign, is
-- a sale: it gets its receipt and is corrected afterwards. It ends without one only where the refusal of the finish
-- (p_finish) lasts: its source has a receipt already, its amounts are not the signed ones, or a pass on it has no
-- holder. Anything else (the till closed, a card still open, the commissioning, the outage) is put right, then finished.
create or replace function public.counter_give_back_refusal(p_receipt public.counter_receipts, p_finish jsonb)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if p_receipt.state <> 'draft'
     or not exists (select 1 from public.counter_tse_transactions t where t.workspace_id = p_receipt.workspace_id and t.receipt_id = p_receipt.id
                       and t.draft_revision = p_receipt.revision and t.state in ('signed', 'failed'))
     or (p_finish ->> 'code' = 'DKL04' and position('"receipt_id"' in coalesce(p_finish ->> 'detail', '')) > 0)
     or (p_finish ->> 'code' = 'DKL01' and position('"tse_unsigned"' in coalesce(p_finish ->> 'detail', '')) > 0)
     or (p_finish ->> 'code' = 'DKL02' and p_finish ->> 'detail' in ('total_not_positive', 'tax_beyond_total'))
     or p_finish ->> 'code' = 'DKO07' then
    return null;
  end if;
  return jsonb_build_object('code', 'DKL03',
    'message', case when p_finish is null then 'this sale is signed: finish it, then give the money back by a correction'
                    else 'this sale is signed: put right what stops it (' || (p_finish ->> 'message') || '), then finish it' end,
    'detail', jsonb_strip_nulls(jsonb_build_object('reason', 'tse_final', 'waits_for', p_finish ->> 'code'))::text);
end;
$fn$;
revoke execute on function public.counter_give_back_refusal(public.counter_receipts, jsonb) from public, anon, authenticated;

-- What was given back so far of the card payments of this receipt.
create or replace function public.counter_card_given_back(p_receipt_id uuid)
returns bigint language plpgsql stable security definer set search_path = public as $fn$
begin
  return (select coalesce(sum(t.amount_minor), 0)::bigint from public.counter_tenders t where t.receipt_id = p_receipt_id and t.given_back_at is not null);
end;
$fn$;
revoke execute on function public.counter_card_given_back(uuid) from public, anon, authenticated;

-- Records that the card payment of a sale without a receipt was given back at the terminal, and ends the draft. It moves
-- no money: a person did that at the terminal, and names the reference on its slip. Whoever may give money back at the
-- till may record it, with the second person where the business asks for one.
create or replace function public.counter_receipt_end_v1(p_workspace_id uuid, p_request_id uuid, p_receipt_id uuid, p_reference text, p_approval_id uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_ref text := btrim(coalesce(p_reference, ''));
  v_digest text;
  v_done jsonb;
  v_rec public.counter_receipts;
  v_sum bigint;
  v_no jsonb;
  v_second jsonb := '{}'::jsonb;
  v_at timestamptz := public.business_now(p_workspace_id);
  v_tx uuid;
begin
  v_me := public.counter_actor(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
    raise exception 'not allowed to give money back' using errcode = 'DKN01';
  end if;
  if p_request_id is null or p_receipt_id is null or char_length(v_ref) not between 1 and 200 then
    perform public.refuse('DKL02', '{"reason": "give_back_reference"}'::jsonb,
      'a card payment given back is recorded with the reference on the slip of the terminal');
  end if;
  v_digest := md5(p_receipt_id::text || '|' || v_ref);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_receipt_end', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_rec from public.counter_receipts x where x.id = p_receipt_id and x.workspace_id = p_workspace_id for update;
  if v_rec.id is null or v_rec.kind <> 'sale' or v_rec.state not in ('draft', 'ended') then
    perform public.refuse('DKL04', '{"reason": "not_hanging"}'::jsonb, 'this receipt is issued or unknown: money of an issued receipt is given back by a correction');
  end if;
  v_sum := public.counter_card_to_give_back(v_rec.id);
  if v_sum = 0 then
    perform public.refuse('DKL11', '{"reason": "nothing_to_give_back"}'::jsonb, 'no card payment of this sale waits to be given back');
  end if;
  v_no := public.counter_give_back_refusal(v_rec, public.counter_paid_sale_refusal(v_me, v_rec));
  if v_no is not null then
    raise exception '%', v_no ->> 'message' using errcode = v_no ->> 'code', detail = v_no ->> 'detail';
  end if;
  if coalesce(public.setting_value(p_workspace_id, 'counter.refund_second_person') #>> '{}', 'off') <> 'off' then
    perform pg_advisory_xact_lock(hashtextextended('counter-refund-sale:' || v_rec.id::text, 0));
    v_second := public.counter_second_person(p_workspace_id, v_me, 'refund', v_rec.id, p_request_id, v_sum,
      public.counter_card_given_back(v_rec.id) + v_sum, p_approval_id);
  end if;
  update public.counter_tenders set given_back_at = v_at, given_back_by_member_id = v_me, given_back_ref = v_ref,
         reconciliation = case when reconciliation = 'needed' then 'done' else reconciliation end
   where receipt_id = v_rec.id and kind = 'card' and state = 'accepted' and given_back_at is null;
  if v_rec.state = 'draft' then
    -- the German transaction ends as that of a sale cancelled before its payment
    update public.counter_tse_transactions set close_reason = 'cancelled'
     where workspace_id = p_workspace_id and receipt_id = v_rec.id and state in ('requested', 'unknown') and close_reason is null
    returning tx_id into v_tx;
    update public.counter_receipts set state = 'ended' where id = v_rec.id;
  end if;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_receipt_end', v_digest,
    jsonb_build_object('receipt_id', v_rec.id, 'state', 'ended', 'currency', v_rec.currency, 'given_back_minor', v_sum, 'given_back_at', v_at,
      'given_back_by_member_id', v_me, 'reference', v_ref, 'recorded_only', true, 'replayed', false)
    || case when v_tx is null then '{}'::jsonb else jsonb_build_object('tse', jsonb_build_object('receipt_id', v_rec.id, 'tx_id', v_tx, 'action', 'cancel')) end
    || public.counter_second_person_told(v_second));
end;
$fn$;
revoke execute on function public.counter_receipt_end_v1(uuid, uuid, uuid, text, uuid) from public, anon;
grant execute on function public.counter_receipt_end_v1(uuid, uuid, uuid, text, uuid) to authenticated;

-- The second person approves money given back for a paid sale that never got its receipt, too.
do $patch$
declare
  v_def text := pg_get_functiondef('public.counter_second_person_approve_v1(uuid, uuid, text, uuid, bigint, uuid, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$    if v_receipt.id is null or v_receipt.kind not in ('correction', 'payment')$a$,
$b$    if v_receipt.kind = 'sale' and v_receipt.state in ('draft', 'ended') and public.counter_card_to_give_back(v_receipt.id) > 0 then
      null;
    elsif v_receipt.id is null or v_receipt.kind not in ('correction', 'payment')$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$    v_measured := case v_receipt.kind when 'payment'$a$,
$b$    v_measured := case v_receipt.kind when 'sale' then public.counter_card_given_back(v_receipt.id) + p_amount_minor when 'payment'$b$);
  if v_def is null then
    raise exception 'counter_second_person_approve_v1 is not the expected text' using errcode = 'P0001';
  end if;
  execute v_def;
end;
$patch$;

-- The sales the card paid that have no receipt, with both ways out: finish it, or give the card payment back. Each way
-- says whether it is open for the person who asks and, when not, why, in the code and reason the act itself would answer.
create or replace function public.counter_hanging_receipts_v1(p_workspace_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_rec public.counter_receipts;
  v_till public.counter_tills;
  v_sess public.counter_till_sessions;
  v_no jsonb;
  v_back jsonb;
  v_paid bigint;
  v_may boolean;
  v_out jsonb := '[]'::jsonb;
begin
  v_me := public.counter_actor(p_workspace_id);
  v_may := public.has_permission(p_workspace_id, 'recordOutgoingPayments');
  for v_rec in select r.* from public.counter_receipts r
                where r.workspace_id = p_workspace_id and r.kind = 'sale' and r.state in ('draft', 'ended')
                  and exists (select 1 from public.counter_tenders t where t.receipt_id = r.id and t.kind = 'card' and t.state = 'accepted' and t.given_back_at is null)
                order by r.created_datetime, r.id limit 100 loop -- real time: the order the drafts were made in
    select * into v_sess from public.counter_till_sessions s where s.id = v_rec.till_session_id;
    select * into v_till from public.counter_tills t where t.id = v_sess.till_id;
    v_paid := public.counter_card_to_give_back(v_rec.id);
    v_no := public.counter_paid_sale_refusal(v_me, v_rec);
    v_back := case when not v_may then '{"code": "DKN01", "message": "not allowed to give money back", "detail": null}'::jsonb
                   else public.counter_give_back_refusal(v_rec, v_no) end;
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'receipt_id', v_rec.id, 'revision', v_rec.revision, 'state', v_rec.state, 'currency', v_rec.currency, 'total_minor', v_rec.total_minor,
      'paid_minor', v_paid, 'left_minor', greatest(v_rec.total_minor - v_paid, 0),
      'paid_at', (select max(t.resolved_at) from public.counter_tenders t where t.receipt_id = v_rec.id and t.kind = 'card' and t.state = 'accepted' and t.given_back_at is null),
      'till_id', v_till.id, 'till_name', v_till.name, 'session_open', coalesce(v_sess.state = 'open', false),
      'financial_subject_id', v_rec.financial_subject_id,
      'lines', (select jsonb_agg(jsonb_build_object('line_no', x.line_no, 'description', x.frozen ->> 'description', 'quantity', trim_scale(x.quantity)::text,
                                                    'gross_minor', x.gross_minor) order by x.line_no)
                  from public.counter_receipt_lines x where x.receipt_id = v_rec.id),
      'cards', (select jsonb_agg(jsonb_build_object('tender_id', t.id, 'amount_minor', t.amount_minor, 'state', t.state, 'provider_ref', t.provider_ref,
                                                    'paid_at', t.resolved_at, 'reconciliation', t.reconciliation) order by t.part)
                  from public.counter_tenders t where t.receipt_id = v_rec.id and t.kind = 'card' and t.state in ('requested', 'unknown', 'accepted')
                   and t.given_back_at is null),
      'finish', jsonb_build_object('open', v_no is null, 'refusal', v_no),
      'give_back', jsonb_build_object('open', v_back is null, 'refusal', v_back)));
  end loop;
  return jsonb_build_object('receipts', v_out);
end;
$fn$;
revoke execute on function public.counter_hanging_receipts_v1(uuid) from public, anon;
grant execute on function public.counter_hanging_receipts_v1(uuid) to authenticated;

-- The goods a paid sale could not take and nobody has counted since, for whoever looks after the stock or sells.
create or replace function public.counter_goods_short_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if public.mcp_is_delegated()
     or not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active')
     or not (public.has_permission(p_workspace_id, 'viewStock') or public.has_permission(p_workspace_id, 'manageStock')
             or public.has_permission(p_workspace_id, 'approveStockAdjustments') or public.has_permission(p_workspace_id, 'issueInvoices')) then
    raise exception 'not allowed to read the goods to be counted' using errcode = 'DKN01';
  end if;
  return jsonb_build_object('goods', coalesce((
    select jsonb_agg(jsonb_build_object('id', g.id, 'receipt_id', g.receipt_id, 'number', r.number, 'sold_at', r.finalized_at,
             'item_id', g.item_id, 'item_name', i.name, 'variant_id', g.variant_id, 'lot_id', g.lot_id, 'lot_code', l.lot_code, 'piece', g.piece,
             'location_id', g.location_id, 'location_name', p.name, 'direction', g.direction, 'quantity', trim_scale(g.quantity)::text,
             'unit', g.unit, 'reason', g.reason) order by r.finalized_at, g.id)
      from public.counter_goods_short g
      join public.counter_receipts r on r.id = g.receipt_id
      join public.services i on i.id = g.item_id
      left join public.stock_lots l on l.id = g.lot_id
      left join public.stock_locations p on p.id = g.location_id
     where g.workspace_id = p_workspace_id
       and not exists (select 1 from public.stock_counts c
                        where c.workspace_id = g.workspace_id and c.item_id = g.item_id and c.location_id = g.location_id
                          and c.variant_id is not distinct from g.variant_id and (g.lot_id is null or c.lot_id is null or c.lot_id = g.lot_id)
                          and c.state in ('recorded', 'applied') and c.created_datetime > g.created_datetime -- real time: counted after the sale, whatever day the business plays
                       )), '[]'::jsonb));
end;
$fn$;
revoke execute on function public.counter_goods_short_v1(uuid) from public, anon;
grant execute on function public.counter_goods_short_v1(uuid) to authenticated;

-- ── a pass at 0.00 ──────────────────────────────────────────────────────────────────────────────────────────────
-- Whoever issues invoices hands out a carnet or a class pass at 0.00 like any other: the account carries no charge of zero,
-- and no invoice of 0.00 is issued. A person takes a day package for themself, so one without a price, in the catalogue or
-- agreed, is refused.
create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text)
returns text language plpgsql as $f$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$f$;

do $do$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.sell_credit(uuid, uuid, uuid)'::regprocedure),
    'insert into public\.ledger_entries[^;]*returning id into v_ledger;', E'if v_product.price_cents > 0 then\n  \\&\n  end if;');
  if v_def is null then raise exception '1552: the place of sell_credit is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  v_def := pg_temp.place_replace(pg_get_functiondef('public.buy_package(uuid, uuid)'::regprocedure),
    'insert into public\.quota_extensions',
    E'if v_unit <= 0 then\n    perform public.refuse(''DKG11'', ''{"field": "price", "reason": "package_no_price"}''::jsonb,'
      '\n                          ''a package without a price is not bought'');\n  end if;\n  \\&');
  if v_def is null then raise exception '1552: the place of buy_package is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  v_def := pg_get_functiondef('public.session_entitlement_sell_core(uuid, uuid, uuid, uuid, text, public.members)'::regprocedure);
  -- the right first, before a repeat is answered and before anything is written: a sale without an actor of its own is
  -- made by whoever issues invoices, whatever it costs
  v_def := pg_temp.anchor_replace(v_def, $o$begin
  select * into v_e from public.session_entitlements e$o$, $n$begin
  if p_actor.id is null then
    select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
    if v_me is null or not public.has_permission(p_workspace_id, 'issueInvoices') then
      perform public.refuse('DKN01', null, 'a pass is sold and handed out by whoever issues the invoices');
    end if;
  end if;
  select * into v_e from public.session_entitlements e$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
$o$, '');
  -- the repeat of a pass handed out at 0.00 finds it by the same request
  v_def := pg_temp.anchor_replace(v_def, $o$                             or v_e.source_kind is distinct from 'sale') then$o$,
    $n$                             or (v_e.source_kind is distinct from 'sale' and not (v_e.source_kind = 'grant' and v_e.grant_reason is null))) then$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  v_digits := public.currency_minor_digits(v_p.currency);$o$, $n$  if v_p.price_minor = 0 and p_actor.id is null then
    -- to the same people an invoice could name
    perform public.standalone_invoice_subject(p_workspace_id, p_holder);
    insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                             state, source_kind, granted_by_member_id, request_id)
    values (p_workspace_id, p_holder, v_p.id, public.session_entitlement_snapshot(v_p), v_p.sessions, v_today,
            v_today + v_p.validity_days - 1, 'active', 'grant', v_me, p_request_id)
    returning * into v_e;
    return jsonb_build_object('entitlement_id', v_e.id, 'invoice_id', null, 'state', v_e.state, 'replayed', false);
  end if;
  v_digits := public.currency_minor_digits(v_p.currency);$n$);
  if v_def is null then raise exception '1552: an anchor of session_entitlement_sell_core is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end $do$;

insert into public.member_column_decisions (table_name, column_name, decision, new_row_when, reason) values
('counter_tenders', 'given_back_by_member_id', 'stays', null, 'says who recorded it, not whose it is');
select public.member_column_guards_set();

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1552);
