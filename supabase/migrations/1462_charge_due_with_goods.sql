-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release saves a charge code without the new key and leaves the choice as it stands; it sends a charge
-- with three keys and the server writes the fourth; it shows an invoice as before and reads its return from the server)
--
-- The VAT of a delivery charge falls due with the goods it goes with.
--
--   * A charge code with a rate of its own says whether it belongs to the goods (the default) or is a service of its own. A
--     code that follows the rates of the goods always belongs to them.
--   * An invoice keeps on each line that is a charge which code it came from and whether it goes with the goods of the same
--     invoice. A line that does falls due on the last day of the goods beside it. An invoice issued before has no such key and
--     keeps its day.
--   * The part of a deposit for such a charge counts as goods. A deposit split before this file keeps the older reading, and so
--     does the invoice that takes it off.
--   * Closing the rest of an order shares the amount agreed of a charge again over the goods that were delivered, and a reading
--     function gives the total before and after with the same working.
-- The sources and what they leave open: docs/domain/contracts/sales-order.md, "Delivery charges".

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
-- Restates the function [p_function] with each pair [old, new] of [p_pairs] put in; an anchor that is not there exactly once stops the file.
create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. array_length(p_pairs, 1) loop
    v := pg_temp.anchor_replace(v, p_pairs[i][1], p_pairs[i][2]);
    if v is null then raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DK409'; end if;
  end loop;
  execute v;
end
$fn$;

-- ── the choice of a code ────────────────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (what a charge is taxed like is as readable as its rate)
alter table public.charge_codes add column if not exists vat_with text not null default 'goods'
  constraint charge_codes_vat_with_known check (vat_with = 'goods' or (vat_with = 'service' and vat_mode = 'own_rate'));
comment on column public.charge_codes.vat_with is
  'Whether a charge with a rate of its own belongs to the goods it goes with (goods) or is a service of its own (service), whose VAT waits for the payment where services do.';

select pg_temp.patch('public.charge_code_json(public.charge_codes)', array[array[
  $o$'vat_rate_id', c.vat_rate_id,$o$, $n$'vat_rate_id', c.vat_rate_id, 'vat_with', c.vat_with,$n$]]);

select pg_temp.patch('public.save_charge_code_v1(uuid,uuid,jsonb)', array[
  array[$o$  v_amount text := p_code ->> 'amount_minor';$o$,
        $n$  v_with text := p_code ->> 'vat_with';
  v_amount text := p_code ->> 'amount_minor';$n$],
  array[$o$'free_from_minor', 'active') then$o$, $n$'free_from_minor', 'active', 'vat_with') then$n$],
  array[$o$  v_wrong := case
    when char_length(v_code)$o$,
        $n$  -- an app that does not know the choice leaves it as it stands; a code that follows the goods has none
  v_with := coalesce(v_with, case when v_mode = 'own_rate' then v_row.vat_with end, 'goods');
  v_wrong := case
    when char_length(v_code)$n$],
  array[$o$    when v_auto not in ('none', 'per_order') then 'auto'$o$,
        $n$    when v_with not in ('goods', 'service') or (v_with = 'service' and v_mode <> 'own_rate') then 'vat_with'
    when v_auto not in ('none', 'per_order') then 'auto'$n$],
  array[$o$(workspace_id, code, label, vat_mode, vat_rate_id, auto,$o$, $n$(workspace_id, code, label, vat_mode, vat_rate_id, vat_with, auto,$n$],
  array[$o$v_mode, v_rate::uuid, v_auto, v_amount::bigint, v_free::bigint,$o$, $n$v_mode, v_rate::uuid, v_with, v_auto, v_amount::bigint, v_free::bigint,$n$],
  array[$o$vat_rate_id = v_rate::uuid, auto = v_auto,$o$, $n$vat_rate_id = v_rate::uuid, vat_with = v_with, auto = v_auto,$n$]]);

-- ── the choice in the line of a quote or an order ───────────────────────────────────────────────────────────────────
-- The choice the line of a charge carries: only a code with a rate of its own has one. A line without it belongs to the goods.
create or replace function public.document_charge_choice(p_code public.charge_codes)
returns jsonb language sql immutable set search_path = public as $$
  select case when p_code.vat_mode = 'own_rate' then jsonb_build_object('with', p_code.vat_with) else '{}'::jsonb end
$$;
revoke execute on function public.document_charge_choice(public.charge_codes) from public, anon, authenticated;

select pg_temp.patch('public.document_charge_valid(jsonb)', array[
  array[$o$p_charge - 'code' - 'auto' - 'group' = '{}'::jsonb$o$, $n$p_charge - 'code' - 'auto' - 'group' - 'with' = '{}'::jsonb
     and coalesce(p_charge ->> 'with', 'goods') in ('goods', 'service')$n$]]);

select pg_temp.patch('public.customer_quote_line_clean(jsonb,integer)', array[
  array[$o$      'group', lower(coalesce(v_charge ->> 'group', gen_random_uuid()::text))) end,$o$,
        $n$      'group', lower(coalesce(v_charge ->> 'group', gen_random_uuid()::text)), 'with', v_charge ->> 'with') end,$n$]]);

select pg_temp.patch('public.document_charges_set(uuid,uuid,jsonb,jsonb,jsonb,jsonb,date,text,text)', array[
  array[$o$jsonb_build_object('code', v_code.code, 'auto', false, 'group', v_group), v_total,$o$,
        $n$jsonb_build_object('code', v_code.code, 'auto', false, 'group', v_group) || public.document_charge_choice(v_code), v_total,$n$],
  array[$o$'group', coalesce(v_parts #>> '{0,charge,group}', gen_random_uuid()::text)),$o$,
        $n$'group', coalesce(v_parts #>> '{0,charge,group}', gen_random_uuid()::text)) || public.document_charge_choice(v_code),$n$]]);

-- ── the fact on the invoice ─────────────────────────────────────────────────────────────────────────────────────────
-- What the commercial facts of an invoice line say about a charge: {"charge": {"code", "with"}} for the line [p_line] of a
-- draft whose lines, typed or frozen, are [p_lines]; {} for a line that is no charge. It goes with the goods only where the
-- same document has some: beside services alone it is one more service.
create or replace function public.invoice_charge_fact(p_line jsonb, p_lines jsonb)
returns jsonb language sql immutable set search_path = public as $$
  select case when p_line ->> 'supply' = 'general' and jsonb_typeof(p_line -> 'charge') = 'object'
              then jsonb_build_object('charge', jsonb_build_object('code', coalesce(p_line #>> '{charge,code}', ''),
                     'with', case when p_line #>> '{charge,with}' is distinct from 'service'
                                   and exists (select 1 from jsonb_array_elements(p_lines) l where l ->> 'supply' = 'goods')
                                  then 'goods' else 'service' end))
              else '{}'::jsonb end
$$;
revoke execute on function public.invoice_charge_fact(jsonb, jsonb) from public, anon, authenticated;

-- The frozen lines [p_lines] of an invoice that takes off the deposit lines [p_deposit], with what only the whole invoice knows about its
-- charges. They are services after all in two cases. All its goods are materials of work on a building abroad: those are part of
-- that work and no goods a charge could go with. Or the deposit was split while a charge was a service, so it does not say that
-- its charges count as goods: it would be taken off another kind than it was asked for.
create or replace function public.invoice_charges_settled(p_lines jsonb, p_deposit jsonb)
returns jsonb language sql immutable set search_path = public as $$
  select case when p_lines @> '[{"commercial": {"charge": {"with": "goods"}}}]'::jsonb
               and (not exists (select 1 from jsonb_array_elements(p_lines) g
                                 where g #>> '{commercial,supply}' = 'goods' and not public.invoice_line_abroad(g))
                    or exists (select 1 from jsonb_array_elements(p_deposit) d
                                where d #>> '{commercial,deposit,charges}' is distinct from 'goods'))
              then (select jsonb_agg(case when l #>> '{commercial,charge,with}' = 'goods'
                                          then jsonb_set(l, '{commercial,charge,with}', '"service"') else l end order by o)
                      from jsonb_array_elements(p_lines) with ordinality t(l, o))
              else p_lines end
$$;
revoke execute on function public.invoice_charges_settled(jsonb, jsonb) from public, anon, authenticated;

select pg_temp.patch('public.standalone_invoice_issue_core(uuid,public.members,public.standalone_invoice_drafts)', array[
  array[$o$      if p_draft.deposit_quote_id is not null then
        v_out := jsonb_set(v_out, '{line,commercial,deposit}', jsonb_build_object('role', 'asked', 'for', v_in #>> '{deposit,for}'));$o$,
        $n$      v_out := jsonb_set(v_out, '{line,commercial}', (v_out #> '{line,commercial}') || public.invoice_charge_fact(v_in, p_draft.lines));
      if p_draft.deposit_quote_id is not null then
        v_out := jsonb_set(v_out, '{line,commercial,deposit}', jsonb_strip_nulls(jsonb_build_object('role', 'asked',
                             'for', v_in #>> '{deposit,for}', 'charges', v_in #>> '{deposit,charges}')));$n$],
  array[$o$  v_lines := v_lines || (v_out -> 'lines');$o$,
        $n$  v_lines := public.invoice_charges_settled(v_lines, v_out -> 'lines') || (v_out -> 'lines');$n$]]);

-- a line that belongs to goods falls due with them
select pg_temp.patch('public.invoice_line_due_at_delivery(jsonb)', array[
  array[$o$else p_line #>> '{commercial,supply}' = 'goods' end, false)$o$,
        $n$else p_line #>> '{commercial,supply}' = 'goods'
                      -- a delivery charge that is part of the price of the goods beside it
                      or coalesce(p_line #>> '{commercial,charge,with}' = 'goods', false) end, false)$n$]]);

-- the day a charge froze is that of its invoice and says nothing about the goods: it takes the last day of those beside it
select pg_temp.patch('public.vat_goods_due(jsonb,date,boolean)', array[
  array[$o$case when l #>> '{commercial,deposit,role}' is null$o$,
        $n$case when l #>> '{commercial,deposit,role}' is null and l #> '{commercial,charge}' is null$n$]]);

-- ── the deposit ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- The typed line decides what a charge goes with: the frozen lines of a quote accepted earlier do not say it.
select pg_temp.patch('public.quote_deposit_split(jsonb,jsonb,bigint)', array[
  array[$o$case when x.l #>> '{commercial,supply}' = 'goods' then 'goods' else 'service' end as kind,$o$,
        $n$case when x.l #>> '{commercial,supply}' = 'goods' or f.with_goods then 'goods' else 'service' end as kind,$n$],
  array[$o$x.l #> '{commercial,sells}' is not null as answered,$o$,
        $n$x.l #> '{commercial,sells}' is not null or f.with_goods as answered,$n$],
  array[$o$case x.l #>> '{commercial,supply}' when 'goods' then 'goods' when 'property' then 'service'
                else x.l #>> '{commercial,sells}' end as sells,$o$,
        $n$case when f.with_goods then 'goods' else case x.l #>> '{commercial,supply}' when 'goods' then 'goods' when 'property' then 'service'
                else x.l #>> '{commercial,sells}' end end as sells,$n$],
  array[$o$      from jsonb_array_elements(p_frozen_lines) with ordinality x (l, o)),$o$,
        $n$      from jsonb_array_elements(p_frozen_lines) with ordinality x (l, o)
     cross join lateral (
       select coalesce((select public.invoice_charge_fact(d, p_draft_lines) #>> '{charge,with}' = 'goods' from jsonb_array_elements(p_draft_lines) d
                         where d ->> 'line_id' = x.l #>> '{commercial,line_id}' limit 1), false) as with_goods) f),$n$]]);

-- a deposit with goods says that its charges were counted among them, so the invoice that takes it off reads them alike
select pg_temp.patch('public.quote_deposit_draft_lines(public.customer_quotes,uuid,numeric,bigint)', array[
  array[$o$'percent', trim_scale(p_percent)))) order by s.o)$o$,
        $n$'percent', trim_scale(p_percent),
               'charges', case when v_split @> '[{"for": "goods"}]'::jsonb then 'goods' end))) order by s.o)$n$]]);
select pg_temp.patch('public.standalone_invoice_deposit_lines(public.standalone_invoice_drafts,jsonb,text)', array[
  array[$o$'deposit', jsonb_build_object('role', 'deducted', 'for', x.l #>> '{commercial,deposit,for}',
                                           'invoice_id', v_inv.id))) order by x.o), '[]'::jsonb)$o$,
        $n$'deposit', jsonb_strip_nulls(jsonb_build_object('role', 'deducted', 'for', x.l #>> '{commercial,deposit,for}',
                                           'charges', x.l #>> '{commercial,deposit,charges}', 'invoice_id', v_inv.id)))) order by x.o), '[]'::jsonb)$n$]]);

-- ── the rest of an order ────────────────────────────────────────────────────────────────────────────────────────────
-- The lines [p_lines] of an order whose goods lines hold what was delivered, with each charge shared again over those goods:
-- the amount agreed of its parts together, by the net per rate, as a draft shares it. A charge with a rate of its own stays as
-- it is, and so does everything else about a charge; no charge comes or goes.
create or replace function public.order_charges_reshared(p_workspace_id uuid, p_member_id uuid, p_lines jsonb, p_currency text, p_on date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_digits constant integer := public.currency_minor_digits(p_currency);
  v_shares jsonb;
  v_line jsonb;
  v_group text;
  v_groups text[] := '{}';
  v_parts jsonb;
  v_out jsonb := '[]'::jsonb;
begin
  if not exists (select 1 from jsonb_array_elements(p_lines) e where e ? 'charge') then return p_lines; end if;
  with base as (
    select b.* from public.document_charge_base(p_workspace_id, p_member_id,
             (select jsonb_agg(e || jsonb_build_object('line_no', coalesce(e ->> 'line_no', i::text)) order by i)
                from jsonb_array_elements(p_lines) with ordinality t(e, i)), p_currency, p_on) b where b.goods),
  -- where every line that was delivered stops the charges for itself, the charge agreed still goes with those goods
  counted as (select * from base b where not b.stopped or not exists (select 1 from base o where not o.stopped)),
  share as (
    select (array_agg(c.vat_rate_id order by c.line_no))[1] as rate, min(c.line_no) as line_no, sum(c.net) as net
      from counted c group by c.percent)
  select jsonb_agg(jsonb_build_object('vat_rate_id', s.rate, 'line_no', s.line_no, 'net', s.net)) into v_shares from share s;
  if v_shares is null then return p_lines; end if;
  for v_line in select e from jsonb_array_elements(p_lines) with ordinality t(e, i) order by i loop
    v_group := v_line #>> '{charge,group}';
    if v_group is null then
      v_out := v_out || jsonb_build_array(v_line);
      continue;
    end if;
    continue when v_group = any (v_groups);
    v_groups := v_groups || v_group;
    select jsonb_agg(e order by i) into v_parts from jsonb_array_elements(p_lines) with ordinality t(e, i) where e #>> '{charge,group}' = v_group;
    -- the line of a code with a rate of its own says so; one saved before that was written is known by its code
    if v_line -> 'charge' ? 'with' or (jsonb_array_length(v_parts) = 1 and exists (
         select 1 from public.charge_codes c where c.workspace_id = p_workspace_id and c.vat_mode = 'own_rate'
            and lower(c.code) = lower(v_line #>> '{charge,code}'))) then
      v_out := v_out || v_parts;
      continue;
    end if;
    v_out := v_out || public.document_charge_lines(v_line - 'line_id' - 'line_no' - 'origin' - 'vat_rate_id' - 'charge' - 'unit_price',
      v_line -> 'charge', (select round(sum((p ->> 'unit_price')::numeric) * 10::numeric ^ v_digits)::bigint from jsonb_array_elements(v_parts) p),
      v_shares, v_digits, v_parts, '[]'::jsonb);
  end loop;
  -- a rate whose share was too small for a unit before can have one now: its line gets a number of its own
  if exists (select 1 from jsonb_array_elements(v_out) e where not e ? 'line_no') and exists (select 1 from jsonb_array_elements(v_out) e where e ? 'line_no') then
    v_out := public.document_lines_numbered(p_workspace_id, v_out);
  end if;
  return v_out;
end;
$$;
revoke execute on function public.order_charges_reshared(uuid, uuid, jsonb, text, date) from public, anon, authenticated;

-- What the order [p_order] holds once its rest is closed: its lines and, under result, their totals as a confirmation works
-- them out. The command that closes the rest and the reading function that shows it first both ask here, so they cannot differ.
create or replace function public.customer_order_rest_worked(p_actor public.members, p_order public.customer_orders, p_rev public.customer_order_revisions)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_lines jsonb;
  v_dry jsonb;
begin
  select jsonb_agg(case when g.line_id is null then x.e
                        else x.e || jsonb_build_object('quantity',
                               trim_scale((x.e ->> 'quantity')::numeric - g.quantity_left)::text) end order by x.pos)
    into v_lines
    from jsonb_array_elements(p_rev.lines) with ordinality x (e, pos)
    left join public.order_goods_left(p_order.id) g on g.line_id = x.e ->> 'line_id'
   where g.line_id is null or (x.e ->> 'quantity')::numeric > g.quantity_left;
  v_lines := public.order_charges_reshared(p_order.workspace_id, p_order.subject_member_id, v_lines,
                                           public.customer_order_revision_currency(p_rev), p_rev.ordered_on);
  -- the total of what was delivered, worked out as a confirmation does; the prices are the order's own
  v_dry := public.customer_quote_dry_run(p_order.workspace_id, p_actor, p_order.subject_member_id, v_lines, p_rev.ordered_on);
  if jsonb_array_length(v_dry -> 'missing') > 0 then
    raise exception 'the order is not complete' using errcode = 'DKQ06',
      detail = array_to_string(array(select jsonb_array_elements_text(v_dry -> 'missing')), ',');
  end if;
  if public.customer_order_revision_currency(p_rev) is distinct from (v_dry #>> '{result,currency}') then
    raise exception 'the order is in another currency than the business prices in' using errcode = 'DKQ06', detail = 'currency';
  end if;
  return v_dry || jsonb_build_object('lines', v_lines);
end;
$$;
revoke execute on function public.customer_order_rest_worked(public.members, public.customer_orders, public.customer_order_revisions) from public, anon, authenticated;

-- Closes the rest of an order at what was delivered. [p_total_minor] is the total the page showed before the person confirmed: when the
-- worked one is another, nothing is kept. An app that does not send it closes as before. The former signature goes, so that no
-- call is ambiguous.
drop function if exists public.close_customer_order_rest_v1(uuid, uuid, integer, text, uuid);
-- restates 1338: 6 of 99 lines change
create or replace function public.close_customer_order_rest_v1(p_workspace_id uuid, p_order_id uuid, p_revision integer, p_reason text, p_request_id uuid,
                                                    p_total_minor bigint default null)
returns jsonb language plpgsql security definer set search_path = public as $function$
declare
  v_actor public.members;
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
  v_reason text := btrim(coalesce(p_reason, ''));
  v_left numeric;
  v_ordered numeric;
  v_delivered numeric;
  v_units int;
  v_lines jsonb;
  v_dry jsonb;
  v_over bigint;
  v_frozen jsonb;
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  perform public.interworkspace_hold(p_workspace_id, p_order_id, null);
  if p_request_id is null then
    raise exception 'a request identity is needed' using errcode = 'DKQ06', detail = 'request_id';
  end if;
  if v_reason = '' or char_length(v_reason) > 500 then
    raise exception 'a closed rest says why, in at most 500 characters' using errcode = 'DKQ06', detail = 'reason';
  end if;
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  if v_o.order_type = 'return' then
    raise exception 'a return order delivers no goods' using errcode = 'DKQ11';
  end if;
  if v_o.closed_at is not null then
    -- the same request again answers what the first one did
    if v_o.close_request_id = p_request_id and v_o.close_reason = v_reason and v_o.closed_by_member_id = v_actor.id then
      return jsonb_build_object('order_id', v_o.id, 'revision', v_o.closed_revision,
        'ordered', trim_scale(v_o.closed_ordered)::text, 'delivered', trim_scale(v_o.closed_delivered)::text);
    end if;
    raise exception 'the rest of this order is closed' using errcode = 'DKQ16', detail = 'closed';
  end if;
  if exists (select 1 from public.customer_order_invoicings i where i.order_id = v_o.id) then
    raise exception 'the whole order is invoiced: it keeps its rest' using errcode = 'DKQ16', detail = 'invoiced';
  end if;
  if v_o.status <> 'confirmed' then
    raise exception 'only a confirmed order has a rest to close' using errcode = 'DKQ03';
  end if;
  v_rev := public.customer_order_in_force(v_o.id);
  if v_rev.revision is distinct from p_revision then
    raise exception 'the order changed since it was read' using errcode = 'DKQ02';
  end if;

  -- each goods line with what left of it; a quantity over several units adds up to nothing readable
  select sum(g.quantity_left), sum((e ->> 'quantity')::numeric), sum((e ->> 'quantity')::numeric - g.quantity_left),
         count(distinct coalesce(e #>> '{unit,code}', ''))
    into v_left, v_ordered, v_delivered, v_units
    from jsonb_array_elements(v_rev.lines) e
    join public.order_goods_left(v_o.id) g on g.line_id = e ->> 'line_id';
  if coalesce(v_left, 0) = 0 then
    raise exception 'everything was delivered: there is no rest to close' using errcode = 'DKQ16', detail = 'nothing_left';
  end if;
  if v_delivered = 0 then
    raise exception 'nothing was delivered yet: cancel the order' using errcode = 'DKQ16', detail = 'nothing_delivered';
  end if;
  -- the lines and the total of what was delivered, as the page showed them before the person confirmed
  v_dry := public.customer_order_rest_worked(v_actor, v_o, v_rev);
  v_lines := v_dry -> 'lines';
  -- goods can have been delivered since the page was read, without a new revision: nobody closes at a total nobody saw
  if p_total_minor <> (v_dry #>> '{result,total_cents}')::bigint then
    raise exception 'the order changed since it was read' using errcode = 'DKQ02', detail = 'total';
  end if;
  v_over := (select coalesce(sum(a.counted_minor), 0) from public.customer_order_advances(v_o) a)
            - (v_dry #>> '{result,total_cents}')::bigint;
  if v_over > 0 then
    raise exception 'more was paid in advance than the delivered goods cost: pay the difference back first'
      using errcode = 'DKQ16', detail = 'advance,' || v_over::text;
  end if;

  v_frozen := v_rev.frozen || jsonb_build_object(
    'revision', v_rev.revision + 1, 'lines_input', v_lines, 'lines', v_dry #> '{result,lines}',
    'totals', jsonb_build_object('total_cents', v_dry #> '{result,total_cents}',
                                 'currency', v_dry #> '{result,currency}',
                                 'vat_totals', v_dry #> '{result,vat_totals}'));
  update public.customer_order_revisions set superseded_at = now() where id = v_rev.id;
  insert into public.customer_order_revisions
    (order_id, workspace_id, revision, ordered_on, requested_on, buyer_reference, notes, lines, payment_term_profile_id,
     header, status, frozen, confirmed_at, confirmed_by_member_id, content_digest)
  values (v_o.id, v_o.workspace_id, v_rev.revision + 1, v_rev.ordered_on, v_rev.requested_on, v_rev.buyer_reference,
          v_rev.notes, v_lines, v_rev.payment_term_profile_id, v_rev.header, 'confirmed', v_frozen, now(), v_actor.id,
          encode(sha256(convert_to(v_frozen::text, 'UTF8')), 'hex'));
  update public.customer_orders
     set closed_at = now(), close_reason = v_reason, closed_by_member_id = v_actor.id,
         closed_revision = v_rev.revision + 1, close_request_id = p_request_id,
         closed_ordered = case when v_units = 1 then v_ordered end,
         closed_delivered = case when v_units = 1 then v_delivered end
   where id = v_o.id;
  return jsonb_build_object('order_id', v_o.id, 'revision', v_rev.revision + 1,
    'ordered', case when v_units = 1 then trim_scale(v_ordered)::text end,
    'delivered', case when v_units = 1 then trim_scale(v_delivered)::text end);
end;
$function$;
revoke execute on function public.close_customer_order_rest_v1(uuid, uuid, integer, text, uuid, bigint) from public, anon;
grant execute on function public.close_customer_order_rest_v1(uuid, uuid, integer, text, uuid, bigint) to authenticated;

-- What closing the rest of an order would make of its total: before and after, for the revision [p_revision] the page shows.
-- Nothing is kept. It refuses what the command refuses about the order itself.
create or replace function public.customer_order_rest_preview_v1(p_workspace_id uuid, p_order_id uuid, p_revision integer)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_actor public.members;
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
  v_left numeric;
  v_delivered numeric;
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  select * into v_o from public.customer_orders where id = p_order_id and workspace_id = p_workspace_id;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  if v_o.order_type = 'return' then raise exception 'a return order delivers no goods' using errcode = 'DKQ11'; end if;
  if v_o.closed_at is not null then
    raise exception 'the rest of this order is closed' using errcode = 'DKQ16', detail = 'closed';
  end if;
  if exists (select 1 from public.customer_order_invoicings i where i.order_id = v_o.id) then
    raise exception 'the whole order is invoiced: it keeps its rest' using errcode = 'DKQ16', detail = 'invoiced';
  end if;
  if v_o.status <> 'confirmed' then raise exception 'only a confirmed order has a rest to close' using errcode = 'DKQ03'; end if;
  v_rev := public.customer_order_in_force(v_o.id);
  if v_rev.revision is distinct from p_revision then
    raise exception 'the order changed since it was read' using errcode = 'DKQ02';
  end if;
  select sum(g.quantity_left), sum((e ->> 'quantity')::numeric - g.quantity_left) into v_left, v_delivered
    from jsonb_array_elements(v_rev.lines) e join public.order_goods_left(v_o.id) g on g.line_id = e ->> 'line_id';
  if coalesce(v_left, 0) = 0 then
    raise exception 'everything was delivered: there is no rest to close' using errcode = 'DKQ16', detail = 'nothing_left';
  end if;
  if v_delivered = 0 then
    raise exception 'nothing was delivered yet: cancel the order' using errcode = 'DKQ16', detail = 'nothing_delivered';
  end if;
  return jsonb_build_object('order_id', v_o.id, 'revision', v_rev.revision,
    'currency', public.customer_order_revision_currency(v_rev),
    'total_before', (v_rev.frozen #>> '{totals,total_cents}')::bigint,
    'total_after', (public.customer_order_rest_worked(v_actor, v_o, v_rev) #>> '{result,total_cents}')::bigint);
end;
$$;
revoke execute on function public.customer_order_rest_preview_v1(uuid, uuid, integer) from public, anon;
grant execute on function public.customer_order_rest_preview_v1(uuid, uuid, integer) to authenticated;

select public.set_deskilo_schema_version(1462);
