-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (two internal functions; member_price_negotiation answers one key more, next. An app of the last release shows the deal
-- that holds this month where it showed the one confirmed last, and the statement and the invoice preview it already has)
--
-- The statement and the invoice lines charge the same.
--
--   * member_deal_in, internal: the deal that holds for a month, the one decided last among those that had begun by its first
--     day. Every reader of a deal asks it. The status of a deal keeps its meaning: active is the one confirmed last,
--     superseded one that a later one followed. A followed deal still holds for the months before the later one begins.
--   * member_units_charged, internal: what is charged of the units beyond the plan. Units that were paid for (a package of
--     the app or the till, a guest pass) are not charged again; units that a standing invoice has charged stay charged.
--   * The discount of a deal is taken from each part of the accessory supplement by its rate of tax, and the supplement is
--     the sum of the parts: the invoice lines read those parts.
--   * The share of a deal begins with the deal, as a dated change of the member's terms.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- The deal of a member that holds for the month of a day: the one decided last among those that had begun by the first day
-- of that month; nothing when none had. Whether Price negotiations is switched on is the reader's question.
create function public.member_deal_in(p_member_id uuid, p_day date)
returns public.price_negotiations language sql stable security definer set search_path = public as $fn$
  select n.*
    from public.price_negotiations n
   where n.member_id = p_member_id and n.status in ('active', 'superseded')
     and n.valid_from <= date_trunc('month', p_day)::date
   -- a member has one open proposal at a time, so deals are decided in the order they were made; decided_at of a deal
   -- followed before this function existed is the day it was followed, which leaves the order as it was
   order by coalesce(n.decided_at, n.created_at) desc, n.created_at desc, (n.status = 'active') desc, n.valid_from desc
   limit 1
$fn$;
revoke execute on function public.member_deal_in(uuid, date) from public, anon, authenticated;

-- How many of the units a member used beyond the plan and the credits of a month ([p_over]) are charged as overage. An
-- extension without a request behind it was paid for: a package bought in the app or at the till, a guest pass. One that
-- names its request was only approved and is charged as use. Units on a standing invoice of the month stay charged.
create function public.member_units_charged(p_member_id uuid, p_period text, p_over integer)
returns integer language sql stable security definer set search_path = public as $fn$
  select case when p_over <= 0 then 0 else least(p_over, greatest(
    p_over - (select coalesce(sum(q.half_days), 0) from public.quota_extensions q
               where q.member_id = p_member_id and q.period = p_period and q.event_id is null),
    (select coalesce(sum((l.value ->> 'quantity')::numeric), 0)
       from public.invoices i
       cross join lateral jsonb_array_elements(i.lines) l
      where i.member_id = p_member_id and i.period = p_period and i.kind in ('usage', 'full')
        and i.voided_at is null and i.credit_of_invoice_id is null and l.value ->> 'kind' = 'overage'
        -- the invoice being replaced does not count while its replacement is worked out
        and position(i.id::text in coalesce(current_setting('deskilo.invoice_unseen', true), '')) = 0)))::int end
$fn$;
revoke execute on function public.member_units_charged(uuid, text, integer) from public, anon, authenticated;

do $patch$
declare
  k record;
  v text;
begin
  for k in
    select * from (values
      ('public.member_statement', $a$    select * into v_neg from public.price_negotiations n
     where n.member_id = p_member_id and n.status = 'active'
       and n.valid_from <= v_month_first;$a$, $b$    v_neg := public.member_deal_in(p_member_id, v_month_first);$b$),
      ('public.member_statement', $a$  v_extra_half_days := greatest(0, v_used - v_included - public.member_credit_uses_in_period(p_member_id, v_period_start, v_period_end));$a$,
       $b$  v_extra_half_days := public.member_units_charged(p_member_id, p_period,
    v_used - v_included - public.member_credit_uses_in_period(p_member_id, v_period_start, v_period_end));$b$),
      ('public.member_statement', $a$    v_supplement := round(v_supplement * (100 - v_discount) / 100)::int;$a$,
       $b$    -- by rate first: the invoice lines read the parts, and their sum is the supplement of the statement
    select coalesce(jsonb_agg(jsonb_build_object('percent', x.percent, 'cents', x.cents) order by x.o), '[]'::jsonb),
           coalesce(sum(x.cents), 0)
      into v_supp_by_rate, v_supplement
      from (select e.o, e.value -> 'percent' as percent,
                   round((e.value ->> 'cents')::int * (100 - v_discount) / 100)::int as cents
              from jsonb_array_elements(v_supp_by_rate) with ordinality e(value, o)) x;$b$),
      ('public.member_months_extra_half_days', $a$              else greatest(0,
                     coalesce($a$, $b$              else public.member_units_charged(i.m, i.p,
                     coalesce($b$),
      ('public.preview_invoices_v1', $a$(exists (select 1 from public.price_negotiations n
                           where n.member_id = m.id and n.status = 'active' and n.fee_cents is not null)$a$,
       $b$((public.member_deal_in(m.id, v_first)).fee_cents is not null$b$),
      ('public.setup_goal_fee_missing', $a$left join public.price_negotiations n on v_deals and n.member_id = m.id and n.status = 'active' and n.valid_from <= v_first$a$,
       $b$left join lateral public.member_deal_in(m.id, v_first) n on v_deals$b$),
      ('public.document_line_price', $a$from public.price_negotiations n
     where n.workspace_id = p_workspace_id and n.member_id = p_member_id and n.status = 'active' and n.valid_from <= p_on;$a$,
       $b$from public.member_deal_in(p_member_id, p_on) n where n.workspace_id = p_workspace_id;$b$),
      -- What a decision does to a deal. The deal before it is marked as followed and keeps its own months and the day it
      -- was decided. The share of the new deal begins in the first month the deal holds for.
      ('public.apply_negotiation_on_decision', $a$  v_deal public.price_negotiations;$a$, $b$  v_deal public.price_negotiations;
  v_month date;
  v_first date;
  v_on date;
  v_before int;$b$),
      ('public.apply_negotiation_on_decision', $a$set status = 'superseded', decided_at = now()$a$, $b$set status = 'superseded'$b$),
      ('public.apply_negotiation_on_decision', $a$    if v_deal.id is not null and v_deal.subscription_pct is not null then
      update public.price_negotiations
         set previous_subscription_pct = (select subscription_pct from public.members where id = v_deal.member_id)
       where id = v_deal.id;
      perform public.member_share_at_once(v_deal.member_id, v_deal.subscription_pct, new.actor_member_id, new.id);
    end if;$a$, $b$    if v_deal.id is null then return new; end if;
    v_month := date_trunc('month', public.workspace_today(v_deal.workspace_id))::date;
    -- the first day of a month on or after the day the deal begins
    v_first := date_trunc('month', v_deal.valid_from + make_interval(months => 1, days => -1))::date;
    -- the shares of deals that this one replaces before they begin
    update public.member_term_changes c set state = 'cancelled', reason = 'a later deal took its place'
     where c.member_id = v_deal.member_id and c.kind = 'share' and c.state = 'scheduled' and c.due_on >= v_first
       and c.event_id in (select n.event_id from public.price_negotiations n
                           where n.member_id = v_deal.member_id and n.id <> v_deal.id);
    if v_deal.subscription_pct is not null then
      select m.subscription_pct into v_before from public.members m where m.id = v_deal.member_id;
      update public.price_negotiations set previous_subscription_pct = v_before where id = v_deal.id;
      v_on := public.member_first_open_period(v_deal.member_id, v_first);
      if v_first > v_month then
        insert into public.member_term_changes (workspace_id, member_id, kind, to_pct, due_on, state,
          source, requested_by, event_id)
        values (v_deal.workspace_id, v_deal.member_id, 'share', v_deal.subscription_pct, v_on, 'scheduled', 'immediate',
          new.actor_member_id, new.id);
      else
        -- months that have passed and are not invoiced read the share from the day it began
        if v_on < v_month then
          insert into public.member_term_changes (workspace_id, member_id, kind, to_pct, from_pct, due_on, applied_on, state,
            source, requested_by, event_id)
          values (v_deal.workspace_id, v_deal.member_id, 'share', v_deal.subscription_pct,
            public.member_share_as_of(v_deal.member_id, v_on - 1, coalesce(v_before, 100)), v_on,
            public.workspace_today(v_deal.workspace_id), 'applied', 'immediate', new.actor_member_id, new.id);
        end if;
        perform public.member_share_at_once(v_deal.member_id, v_deal.subscription_pct, new.actor_member_id, new.id);
      end if;
    end if;$b$)) x(fn, old_text, new_text)
  loop
    v := pg_temp.anchor_replace(pg_get_functiondef(k.fn::regproc), k.old_text, k.new_text);
    if v is null then raise exception '% is not as expected: %', k.fn, left(k.old_text, 60) using errcode = 'P0001'; end if;
    execute v;
  end loop;
end
$patch$;

-- The terms of a member as a card shows them: active is the deal that holds this month, next the one that begins after it.
-- A confirmed deal with none before it is given as active, with the day it begins, as before. Stated in full: installations
-- hold this early function with other line breaks than these files, so no place in it can be named.
-- restates 0137
create or replace function public.member_price_negotiation(p_member_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_member public.members;
  v_me public.members;
  v_now public.price_negotiations;
  v_next public.price_negotiations;
begin
  select * into v_member from public.members where id = p_member_id;
  if v_member.id is null then raise exception 'unknown member' using errcode = 'DKN01'; end if;
  if not public.may_view_member_negotiations(p_member_id) then
    raise exception 'not allowed to see this member''s deal' using errcode = 'DKN01';
  end if;
  select * into v_me from public.members
    where workspace_id = v_member.workspace_id and user_id = auth.uid() and status = 'active';
  if v_me.id is not null and v_me.id <> v_member.id then
    insert into public.data_access_log
      (workspace_id, actor_member_id, subject_member_id, category)
    values (v_member.workspace_id, v_me.id, v_member.id, 'negotiations');
  end if;
  v_now := public.member_deal_in(p_member_id, public.workspace_today(v_member.workspace_id));
  -- the first deal to begin that holds in its own first month: one that a later decision replaced never begins
  select n.* into v_next from public.price_negotiations n
   where n.member_id = p_member_id and n.status in ('active', 'superseded')
     and n.valid_from > date_trunc('month', public.workspace_today(v_member.workspace_id))::date
     and (public.member_deal_in(p_member_id, (n.valid_from + make_interval(months => 1, days => -1))::date)).id = n.id
   order by n.valid_from limit 1;
  if v_now.id is null then
    v_now := v_next;
    v_next := null;
  end if;
  return jsonb_build_object(
    'default', public.default_tariff_of(p_member_id),
    'active', (select to_jsonb(n) || jsonb_build_object('status', 'active') from public.price_negotiations n
                where n.id = v_now.id),
    'next', case when v_next.id is not null then to_jsonb(v_next) end,
    'pending', (select to_jsonb(n) from public.price_negotiations n
                 where n.member_id = p_member_id and n.status = 'pending'));
end;
$fn$;
revoke execute on function public.member_price_negotiation(uuid) from public, anon;
grant execute on function public.member_price_negotiation(uuid) to authenticated;

-- The agreed price of a service or a package for a member, in the deal that holds this month; null without one.
-- restates 1213
create or replace function public.negotiated_item_price(p_member_id uuid, p_kind text, p_item_id uuid)
returns integer language sql stable security definer set search_path = public as $fn$
  select (n.items -> p_kind ->> p_item_id::text)::int
    from public.members m
    cross join lateral public.member_deal_in(m.id, public.workspace_today(m.workspace_id)) n
   where m.id = p_member_id
     and public.is_member_of(m.workspace_id)
     -- a deal applies only while Price negotiations is on; off, it stays stored
     and public.feature_effective(m.workspace_id, 'priceNegotiations')
$fn$;
revoke execute on function public.negotiated_item_price(uuid, text, uuid) from public, anon;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1454);
