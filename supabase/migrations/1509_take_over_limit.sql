-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- Taking over by itself has a limit.
--
--   * At its own link a business says up to how many percent, and up to which amount in the currency of the order, a change of a
--     linked order is taken over by itself. Without either, every change of a line or of a price waits for a person.
--   * Measured against the order as it was first sent, so many small changes do not add up unseen: the net total by the
--     percent and by the amount, and every line by both too: its quantity and its price by the percent, and by the amount what its new
--     price costs or saves for the quantity first sent and what its new quantity does at the price first sent. So a higher price with a
--     smaller quantity that gives the same total asks, with an amount alone as well.
--   * The total is what the lines give here. A total that is said and that its lines do not give is not compared: it asks.
--   * Another currency, item, variant or unit, a line that comes or goes, and whatever cannot be compared wait, whatever the limit.
--   * A change of the day alone, a cancellation and an order that comes for the first time go on as before.
--   * A link that has the switch on keeps it, with 0 percent, and a notice that stays until somebody who may set it confirms it.
--   * What needs you names that link to whoever may set its limit, in the read of the figures: supplierLinkLimits and
--     customerLinkLimits. An app of before asks for its own sources by name and does not meet them.
--   * A wish that waits is weighed again when the order changes on the other side; that never takes it over.
--   * An app of before that sends the switch alone leaves the limits as they are stored.
--
-- Refusals: DKQ01 not a link of this business; DKN01 without the right to these orders, or an assistant; DKQ06 a percent or an
-- amount that is none (percent, cents); DKQ22 no_link the link is not confirmed.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- audience: all row readers of the side that owns the link (the other side has no access to the row)
alter table public.billing_party_links
  add column auto_limit_percent numeric(4, 1) check (auto_limit_percent between 0 and 100),
  add column auto_limit_cents bigint check (auto_limit_cents between 0 and 100000000000),
  add column auto_limit_notice boolean not null default false;
comment on column public.billing_party_links.auto_limit_percent is
  'Up to how many percent of the order as it was first sent a change is taken over by itself; null gives no such limit. With auto_limit_cents null too, every change waits.';
comment on column public.billing_party_links.auto_limit_cents is
  'Up to which amount, in the smallest unit of the order''s currency, its net total, and what the new price or the new quantity of one line comes to, may differ from the order as it was first sent; null gives no such limit.';
comment on column public.billing_party_links.auto_limit_notice is
  'Whether it still has to be said that changes ask since the limit came, on a link that was switched on before. Ends when somebody confirms it or sets a limit.';
-- audience: all row readers of the side that owns the link (the other side has no access to the row)
alter table public.party_links
  add column auto_limit_percent numeric(4, 1) check (auto_limit_percent between 0 and 100),
  add column auto_limit_cents bigint check (auto_limit_cents between 0 and 100000000000),
  add column auto_limit_notice boolean not null default false;
comment on column public.party_links.auto_limit_percent is
  'Up to how many percent of the order as it was first sent a change is taken over by itself; null gives no such limit. With auto_limit_cents null too, every change waits.';
comment on column public.party_links.auto_limit_cents is
  'Up to which amount, in the smallest unit of the order''s currency, its net total, and what the new price or the new quantity of one line comes to, may differ from the order as it was first sent; null gives no such limit.';
comment on column public.party_links.auto_limit_notice is
  'Whether it still has to be said that changes ask since the limit came, on a link that was switched on before. Ends when somebody confirms it or sets a limit.';
-- read through counterparts_v1 alone, by the side that answers
alter table public.interworkspace_changes add column limits jsonb check (jsonb_typeof(limits) = 'object');
comment on column public.interworkspace_changes.limits is
  'The limit a change was weighed by (percent, cents) and, where a person is asked, why: asks with was, now and line. Null where no limit was looked at. Read by the side that answers alone.';

-- BEGIN UPGRADE 1509
update public.billing_party_links set auto_limit_percent = 0, auto_limit_notice = true where auto_accept;
update public.party_links set auto_limit_percent = 0, auto_limit_notice = true where auto_accept;
-- END UPGRADE

-- ── what a link says ────────────────────────────────────────────────────────────────────────────────────

-- The limit of a link as its own side reads it, beside the switch: percent, cents and whether the notice still stands.
create or replace function public.interworkspace_limit_said(p_percent numeric, p_cents bigint, p_notice boolean)
returns jsonb language sql immutable set search_path = '' as $fn$
  select jsonb_strip_nulls(jsonb_build_object('auto_limit_percent', trim_scale(p_percent), 'auto_limit_cents', p_cents,
    'auto_limit_notice', case when p_notice then true end));
$fn$;
revoke execute on function public.interworkspace_limit_said(numeric, bigint, boolean) from public, anon, authenticated;

-- The limit of one link, of the seller's or of the buyer's kind, as interworkspace_limit_said tells it.
create or replace function public.interworkspace_limit_at(p_link_id uuid)
returns jsonb language sql stable security definer set search_path = '' as $fn$
  select public.interworkspace_limit_said(l.auto_limit_percent, l.auto_limit_cents, l.auto_limit_notice)
    from (select b.id, b.auto_limit_percent, b.auto_limit_cents, b.auto_limit_notice from public.billing_party_links b
          union all select p.id, p.auto_limit_percent, p.auto_limit_cents, p.auto_limit_notice from public.party_links p) l
   where l.id = p_link_id;
$fn$;
revoke execute on function public.interworkspace_limit_at(uuid) from public, anon, authenticated;

-- The limit of a link as a change is weighed by it: percent and cents, each only where it is given.
create or replace function public.interworkspace_limit_of(p_link_id uuid)
returns jsonb language sql stable security definer set search_path = '' as $fn$
  select jsonb_strip_nulls(jsonb_build_object('percent', s.said -> 'auto_limit_percent', 'cents', s.said -> 'auto_limit_cents'))
    from (select public.interworkspace_limit_at(p_link_id) as said) s;
$fn$;
revoke execute on function public.interworkspace_limit_of(uuid) from public, anon, authenticated;

-- ── a change is weighed ─────────────────────────────────────────────────────────────────────────────────

-- The lines of two terms of one order side by side, whichever side wrote each, and whether a pair is the same thing: the same
-- words, item, variant and unit. Of one side's own two terms each has to be equal; between the two sides a code or a variant that
-- only one of them names is the same where the text says it.
create or replace function public.interworkspace_compared(p_order public.interworkspace_orders, p_was_side text, p_was jsonb, p_now_side text, p_now jsonb)
returns table (was jsonb, now jsonb, same boolean) language sql stable security definer set search_path = '' as $fn$
  select q.was, q.now, coalesce(q.was is not null and q.now is not null and public.interworkspace_same_thing(p_order, q.sale, q.purchase)
      and case when p_was_side = p_now_side then (q.was ->> 'article_code', q.was ->> 'variant', q.was #>> '{unit,code}')
                 is not distinct from (q.now ->> 'article_code', q.now ->> 'variant', q.now #>> '{unit,code}')
               when coalesce(q.was ->> 'variant', '') = coalesce(q.now ->> 'variant', '') then true
               when coalesce(q.was ->> 'variant', '') = '' then position(q.now ->> 'variant' in q.was ->> 'description') > 0
               when coalesce(q.now ->> 'variant', '') = '' then position(q.was ->> 'variant' in q.now ->> 'description') > 0
               else false end, false)
    from (select x.sale, x.purchase, case when p_was_side = p_now_side or p_was_side = 'seller' then x.sale else x.purchase end as was,
                 case when p_was_side = p_now_side or p_was_side = 'seller' then x.purchase else x.sale end as now
            from public.interworkspace_paired(case when p_was_side = p_now_side then '{}' else p_order.line_matches end,
              case when p_was_side = p_now_side or p_was_side = 'seller' then p_was else p_now end,
              case when p_was_side = p_now_side or p_was_side = 'seller' then p_now else p_was end) x) q;
$fn$;
revoke execute on function public.interworkspace_compared(public.interworkspace_orders, text, jsonb, text, jsonb) from public, anon, authenticated;

-- Weighs the terms p_side wants the order to have by the limit of the side that answers. {} when the day alone changes, the limit
-- when they are within it, and the limit with 'asks', the reason, when a person decides: no_limit, currency, unknown, line_new,
-- line_gone, thing, total, price or quantity, with was, now and the line it is about.
-- The measure is the order as it was first sent, however often it changed since. That a line is still the same thing is asked of the
-- order as it stands too, so that nothing a person took out or exchanged comes back by itself.
create or replace function public.interworkspace_weigh(p_order public.interworkspace_orders, p_side text, p_terms jsonb, p_limit jsonb)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_first jsonb := p_order.payload;
  v_first_side text := case p_order.origin when 'purchase_order' then 'buyer' else 'seller' end;
  v_other_side text := case p_side when 'seller' then 'buyer' else 'seller' end;
  v_limit jsonb := coalesce(p_limit, '{}');
  v_percent numeric := (p_limit ->> 'percent')::numeric;
  v_cents bigint := (p_limit ->> 'cents')::bigint;
  v_was numeric;
  v_now numeric;
  -- what the terms of an order are made of; anything else that differs is something no limit measures
  c_terms constant text[] := '{reference,issued_on,valid_until,wanted_on,currency,net_cents,lines}';
  c_line constant text[] := '{id,description,quantity,unit,unit_price_cents,article_code,variant,service,several_codes,code_of_item}';
  f record;
  x record;
begin
  select * into f from public.interworkspace_firm(p_order, v_other_side);
  if f.terms is not null and p_terms - c_terms = '{}' and public.interworkspace_agree(p_order,
       case p_side when 'seller' then p_terms else f.terms end - 'wanted_on', case p_side when 'seller' then f.terms else p_terms end - 'wanted_on') then
    return '{}';
  end if;
  if v_percent is null and v_cents is null then return jsonb_build_object('asks', 'no_limit'); end if;
  if p_terms ->> 'currency' is distinct from v_first ->> 'currency' then return v_limit || jsonb_build_object('asks', 'currency'); end if;
  -- what the lines cost, worked out here; what the terms say of it has to be the same
  select sum(round((e ->> 'quantity')::numeric * (e ->> 'unit_price_cents')::numeric)) into v_was from jsonb_array_elements(v_first -> 'lines') e;
  select sum(round((e ->> 'quantity')::numeric * (e ->> 'unit_price_cents')::numeric)) into v_now from jsonb_array_elements(p_terms -> 'lines') e;
  if p_terms - c_terms <> v_first - c_terms or f.terms is null and f.state not in ('none', 'draft') then
    return v_limit || jsonb_build_object('asks', 'unknown');
  end if;
  for x in select c.was, c.now, c.same from public.interworkspace_compared(p_order, v_first_side, v_first, p_side, p_terms) c
           union all
           select c.was, c.now, c.same from public.interworkspace_compared(p_order, v_other_side, f.terms, p_side, p_terms) c where f.terms is not null loop
    if not x.same then
      return v_limit || jsonb_build_object('asks', case when x.was is null then 'line_new' when x.now is null then 'line_gone' else 'thing' end,
        'line', coalesce(x.now, x.was) ->> 'description');
    end if;
    if x.was - c_line <> x.now - c_line or x.now ->> 'quantity' is null or x.was ->> 'quantity' is null or x.now ->> 'unit_price_cents' is null
       or x.was ->> 'unit_price_cents' is null then
      return v_limit || jsonb_build_object('asks', 'unknown', 'line', x.now ->> 'description');
    end if;
  end loop;
  if v_was is null or v_now is null or v_was is distinct from (v_first ->> 'net_cents')::numeric or v_now is distinct from (p_terms ->> 'net_cents')::numeric then
    return v_limit || jsonb_build_object('asks', 'unknown');
  end if;
  if abs(v_now - v_was) * 100 > v_was * v_percent or abs(v_now - v_was) > v_cents then
    return v_limit || jsonb_build_object('asks', 'total', 'was', v_was, 'now', v_now,
      'over', case when abs(v_now - v_was) * 100 > v_was * v_percent then 'percent' else 'cents' end);
  end if;
  -- each of the two of a line by itself, in money with the other as it was first sent: a dearer price is not made up for by fewer pieces
  for x in select c.was, c.now, k.key, (c.was ->> k.times)::numeric as times from public.interworkspace_compared(p_order, v_first_side, v_first, p_side, p_terms) c
           cross join (values (1, 'unit_price_cents', 'quantity'), (2, 'quantity', 'unit_price_cents')) k(n, key, times) order by k.n loop
    v_was := (x.was ->> x.key)::numeric;
    v_now := (x.now ->> x.key)::numeric;
    if abs(v_now - v_was) * 100 > v_was * v_percent or abs(v_now - v_was) * x.times > v_cents then
      return v_limit || jsonb_build_object('asks', case x.key when 'quantity' then 'quantity' else 'price' end, 'line', x.now ->> 'description',
        'was', trim_scale(v_was), 'now', trim_scale(v_now),
        'over', case when abs(v_now - v_was) * 100 > v_was * v_percent then 'percent' else 'cents' end);
    end if;
  end loop;
  return v_limit;
-- terms that are not written as terms are nothing to measure by
exception when data_exception then
  return v_limit || jsonb_build_object('asks', 'unknown');
end;
$fn$;
revoke execute on function public.interworkspace_weigh(public.interworkspace_orders, text, jsonb, jsonb) from public, anon, authenticated;

-- Takes over by itself what came in for an order: the proposal (p_change_id null) or a change of the other side, when the side it is
-- for has that switched on and, for a change of the terms, within its limit. What it does not take waits for a person, a change
-- beyond the limit with the reason beside it.
-- restates 1437
create or replace function public.interworkspace_take_over(p_id uuid, p_change_id uuid)
 RETURNS interworkspace_orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_row public.interworkspace_orders;
  v_change public.interworkspace_changes;
  v_side text;
  v_me uuid;
  v_told jsonb;
  v_weighed jsonb;
begin
  select * into v_row from public.interworkspace_orders o where o.id = p_id;
  if v_row.state = 'proposed' and p_change_id is null and v_row.origin <> 'quote' then
    v_side := case v_row.origin when 'purchase_order' then 'seller' else 'buyer' end;
  elsif v_row.state = 'linked' and p_change_id is not null then
    select * into v_change from public.interworkspace_changes c where c.id = p_change_id and c.state = 'pending' and c.agreed_at is null;
    v_side := case v_change.side when 'seller' then 'buyer' when 'buyer' then 'seller' end;
  end if;
  v_me := public.interworkspace_auto(v_row, v_side);
  if v_me is null then return v_row; end if;
  if v_change.kind = 'revise' then
    v_weighed := public.interworkspace_weigh(v_row, v_change.side, v_change.payload, public.interworkspace_limit_of(case v_side when 'seller' then v_row.billing_link_id else v_row.party_link_id end));
    update public.interworkspace_changes c set limits = nullif(v_weighed, '{}') where c.id = v_change.id;
    if v_weighed ? 'asks' then return v_row; end if;
  end if;
  begin
    if v_change.id is null then
      perform public.interworkspace_accept(v_row, v_me, v_row.version, md5(v_row.id::text || ':' || v_row.version || ':auto')::uuid, true);
    else
      if v_change.side = 'seller' and v_change.kind = 'cancel' then
        -- held first, so that a receipt or a bill that is being written is seen
        perform 1 from public.purchase_orders o where o.id = v_row.purchase_order_id for update;
        if exists (select 1 from public.purchase_order_lines l where l.order_id = v_row.purchase_order_id and l.received_quantity + l.rejected_quantity > 0)
           or exists (select 1 from public.purchase_documents d where d.purchase_order_id = v_row.purchase_order_id and d.kind = 'bill' and d.state in ('pending', 'approved')) then
          return v_row;
        end if;
      end if;
      perform public.interworkspace_open(case v_side when 'seller' then v_row.workspace_id else v_row.buyer_workspace_id end, v_row);
      v_told := public.interworkspace_carry_out(case v_side when 'seller' then v_row.workspace_id else v_row.buyer_workspace_id end, v_row, v_change, v_me,
        md5(v_change.id::text || ':auto')::uuid, true);
      if v_told ->> 'state' = 'refused' then
        raise exception 'the change is not taken over: %', v_told ->> 'refusal' using errcode = 'DKQ19';
      end if;
    end if;
  -- each code that ends in 000 stands for its whole class: a refusal of the business rules, a value or a state that does not fit,
  -- a missing right. Two transactions that meet (class 40) are not among them: the server settles those with the whole command.
  exception when sqlstate 'DK000' or plpgsql_error or data_exception or integrity_constraint_violation or object_not_in_prerequisite_state
      or insufficient_privilege then
    raise log 'linked order % waits for a person: % %', p_id, sqlstate, sqlerrm;
  end;
  select * into v_row from public.interworkspace_orders o where o.id = p_id;
  return v_row;
end;
$function$;
revoke execute on function public.interworkspace_take_over(uuid, uuid) from public, anon, authenticated;

-- A wish that waits follows the terms its purchase order has by now; why it waits is weighed again with them.
-- restates 1437
create or replace function public.interworkspace_wish_follows(p_order_id uuid, p_terms jsonb)
 returns void
 language sql
 security definer
 set search_path to ''
as $function$
  with w as (
    select c.id, c.order_id, (c.payload - 'net_cents') || jsonb_build_object('lines', (select jsonb_agg(l.e || case when t.e ? 'unit_price_cents' then jsonb_build_object('unit_price_cents', t.e -> 'unit_price_cents') else '{}' end order by l.i)
             from jsonb_array_elements(c.payload -> 'lines') with ordinality l(e, i) left join jsonb_array_elements(p_terms -> 'lines') t(e) on t.e ->> 'id' = l.e ->> 'id')) as terms
      from public.interworkspace_changes c where c.order_id = p_order_id and c.side = 'buyer' and c.kind = 'revise' and c.state = 'pending'
  ), n as (
    select w.id, w.order_id, w.terms || coalesce((select jsonb_build_object('net_cents', sum(round((e ->> 'quantity')::numeric * (e ->> 'unit_price_cents')::bigint))::bigint)
             from jsonb_array_elements(w.terms -> 'lines') e having bool_and(e ? 'unit_price_cents')), '{}') as terms, w.terms = p_terms - 'net_cents' as done from w
  )
  update public.interworkspace_changes c set payload = n.terms, digest = encode(sha256(convert_to(n.terms::text, 'UTF8')), 'hex'),
    limits = case when c.limits is not null and n.terms <> c.payload
      -- the limit stays beside a wish that no longer asks, so that it is weighed the next time too
      then (c.limits - '{asks,over,was,now,line}'::text[]) || public.interworkspace_weigh(o, 'buyer', n.terms, c.limits - '{asks,over,was,now,line}'::text[]) else c.limits end,
    state = case when n.done then 'applied' else c.state end, agreed_at = case when n.done then coalesce(c.agreed_at, now()) else c.agreed_at end,
    answered_at = case when n.done then now() end from n join public.interworkspace_orders o on o.id = n.order_id where n.id = c.id;
$function$;
revoke execute on function public.interworkspace_wish_follows(uuid, jsonb) from public, anon, authenticated;

-- ── the setting ─────────────────────────────────────────────────────────────────────────────────────────

-- The own link p_link_id of a business, held for its limit to be written: which side it is. For a person who writes these orders,
-- never an assistant; p_confirmed refuses a link that is not.
create or replace function public.interworkspace_limit_link(p_workspace_id uuid, p_link_id uuid, p_request_id uuid, p_confirmed boolean)
returns text language plpgsql security definer set search_path = '' as $fn$
declare
  v_side text;
  v_other uuid;
  v_state text;
begin
  perform public.interworkspace_request(p_request_id);
  perform public.interworkspace_writer(p_workspace_id);
  select x.side, x.other into v_side, v_other
    from (select 'seller' as side, l.target_workspace_id as other from public.billing_party_links l where l.id = p_link_id and l.workspace_id = p_workspace_id
          union all
          select 'buyer', l.target_workspace_id from public.party_links l where l.id = p_link_id and l.workspace_id = p_workspace_id and l.subject_kind = 'supplier') x;
  if v_side is null then raise exception 'unknown link' using errcode = 'DKQ01'; end if;
  if public.interworkspace_me(p_workspace_id) is null
     or public.has_permission(p_workspace_id, case v_side when 'seller' then 'issueInvoices' else 'managePurchases' end) is not true then
    raise exception 'what comes in by itself is settled by whoever writes these orders' using errcode = 'DKN01';
  end if;
  -- the pair first, as everything that takes over reads the setting with the pair held
  perform public.business_link_pair_lock(case v_side when 'seller' then p_workspace_id else v_other end, case v_side when 'seller' then v_other else p_workspace_id end);
  if v_side = 'seller' then select l.state into v_state from public.billing_party_links l where l.id = p_link_id for update;
  else select l.state into v_state from public.party_links l where l.id = p_link_id for update; end if;
  if p_confirmed and v_state <> 'confirmed' then raise exception 'the link is not confirmed' using errcode = 'DKQ22', detail = 'no_link'; end if;
  return v_side;
end;
$fn$;
revoke execute on function public.interworkspace_limit_link(uuid, uuid, uuid, boolean) from public, anon, authenticated;

-- Sets up to how many percent and up to which amount a change is taken over by itself at the own link p_link_id; null takes a
-- limit away. Changes that wait already wait on. Answers the limit as the list of links tells it.
create or replace function public.set_counterpart_limit_v1(p_workspace_id uuid, p_link_id uuid, p_percent numeric, p_cents bigint, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
begin
  if p_percent <> round(p_percent, 1) or p_percent not between 0 and 100 then
    raise exception 'a percent is between 0 and 100 with one decimal' using errcode = 'DKQ06', detail = 'percent';
  end if;
  if p_cents not between 0 and 100000000000 then raise exception 'an amount is not below zero' using errcode = 'DKQ06', detail = 'cents'; end if;
  if public.interworkspace_limit_link(p_workspace_id, p_link_id, p_request_id, true) = 'seller' then
    update public.billing_party_links l set auto_limit_percent = p_percent, auto_limit_cents = p_cents, auto_limit_notice = false where l.id = p_link_id;
  else
    update public.party_links l set auto_limit_percent = p_percent, auto_limit_cents = p_cents, auto_limit_notice = false where l.id = p_link_id;
  end if;
  return public.interworkspace_limit_at(p_link_id);
end;
$fn$;
revoke execute on function public.set_counterpart_limit_v1(uuid, uuid, numeric, bigint, uuid) from public, anon;
grant execute on function public.set_counterpart_limit_v1(uuid, uuid, numeric, bigint, uuid) to authenticated;

-- Confirms the notice that changes ask since the limit came; the limit stays as it is stored. Again it changes nothing.
create or replace function public.confirm_counterpart_limit_v1(p_workspace_id uuid, p_link_id uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
begin
  if public.interworkspace_limit_link(p_workspace_id, p_link_id, p_request_id, false) = 'seller' then
    update public.billing_party_links l set auto_limit_notice = false where l.id = p_link_id and l.auto_limit_notice;
  else
    update public.party_links l set auto_limit_notice = false where l.id = p_link_id and l.auto_limit_notice;
  end if;
  return public.interworkspace_limit_at(p_link_id);
end;
$fn$;
revoke execute on function public.confirm_counterpart_limit_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.confirm_counterpart_limit_v1(uuid, uuid, uuid) to authenticated;

-- ── who reads it ────────────────────────────────────────────────────────────────────────────────────────

-- The lists of links and the answer of the switch say the limit beside it; the side that answers a change reads its limits;
-- What needs you says the links whose notice nobody confirmed.
do $do$
declare
  r record;
  v_def text;
begin
  for r in select * from (values
    ('public.set_counterpart_auto_v1(uuid, uuid, boolean, uuid)', 1, $a$public.interworkspace_auto_said(p_on, v_since, v_by)$a$,
      $n$public.interworkspace_auto_said(p_on, v_since, v_by) || public.interworkspace_limit_at(p_link_id)$n$),
    ('public.billing_party_links_v1(uuid)', 2, $a$public.interworkspace_auto_said(l.auto_accept, l.auto_accept_since, l.auto_accept_by)$a$,
      $n$public.interworkspace_auto_said(l.auto_accept, l.auto_accept_since, l.auto_accept_by)
               || public.interworkspace_limit_said(l.auto_limit_percent, l.auto_limit_cents, l.auto_limit_notice)$n$),
    ('public.party_links_v1(uuid, text)', 3, $a$public.interworkspace_auto_said(l.auto_accept, l.auto_accept_since, l.auto_accept_by)$a$,
      $n$public.interworkspace_auto_said(l.auto_accept, l.auto_accept_since, l.auto_accept_by)
                               || public.interworkspace_limit_said(l.auto_limit_percent, l.auto_limit_cents, l.auto_limit_notice)$n$),
    ('public.interworkspace_side(public.interworkspace_orders, text)', 4, $a$'can_answer', v_runs and c.side <> p_side,$a$,
      $n$'can_answer', v_runs and c.side <> p_side, 'limits', case when c.side <> p_side then c.limits end,$n$),
    ('public.workspace_waiting_v1(uuid, text[])', 6, $a$'{invoicing}', '{issueInvoices}')) s($a$, $n$'{invoicing}', '{issueInvoices}'),
        (18, 'supplierLinkLimits', '{interWorkspaceOrders}', '{managePurchases}'),
        (19, 'customerLinkLimits', '{interWorkspaceOrders}', '{issueInvoices}')) s($n$),
    ('public.workspace_waiting_v1(uuid, text[])', 7, $a$        when 'placeOffers' then$a$, $n$        when 'supplierLinkLimits', 'customerLinkLimits' then
          -- the links whose changes ask since the limit came, each with its business, until somebody confirms it or sets a limit
          select jsonb_build_object('count', count(*), 'links', coalesce(jsonb_agg(jsonb_build_object('id', coalesce(l ->> 'link_id', l ->> 'id'),
                     'subject', coalesce(l ->> 'subject_id', l ->> 'member_id'), 'business', l ->> 'business') order by l ->> 'business', l ->> 'requested_at'), '[]'::jsonb))
            into v_said from jsonb_array_elements(case v_source when 'supplierLinkLimits' then public.party_links_v1(p_workspace_id, 'supplier')
                                                  else public.billing_party_links_v1(p_workspace_id) end) l
           where l ->> 'state' = 'confirmed' and (l ->> 'auto_accept')::boolean and (l ->> 'auto_limit_notice')::boolean;
        when 'placeOffers' then$n$),
    ('public.interworkspace_side(public.interworkspace_orders, text)', 5, $a$'automatic', case when c.automatic and c.state = 'applied' and c.side <> p_side then true end))$a$,
      $n$'automatic', case when c.automatic and c.state = 'applied' and c.side <> p_side then true end,
          'limits', case when c.automatic and c.state = 'applied' and c.side <> p_side then c.limits end))$n$)) x(fn, n, old, new) order by n loop
    v_def := pg_temp.anchor_replace(pg_get_functiondef(r.fn::regprocedure), r.old, r.new);
    if v_def is null then raise exception '% has no such place (%)', r.fn, r.n using errcode = 'DKX01'; end if;
    execute v_def;
  end loop;
end
$do$;

select public.set_deskilo_schema_version(1509);
