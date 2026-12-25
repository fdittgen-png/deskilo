-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.change_business_contract_v1(p_workspace_id uuid, p_schedule_id uuid, p_amount_cents bigint, p_effective_from date, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  s public.expense_schedules;
  v_id uuid := gen_random_uuid();
  v_anchor date;
  v_first int;   -- k of this price's first period
  v_before int;  -- how many periods stay at the old price
  v_k int;       -- k of the first period at the new price
  v_from date;
  v_today date := public.workspace_today(p_workspace_id);
begin
  v_me := public.business_contract_actor(p_workspace_id);
  if not public.feature_effective(p_workspace_id, 'purchases')
     or not public.feature_effective(p_workspace_id, 'scheduledExpenses') then
    raise exception 'purchases and scheduled expenses are switched on together for a contract' using errcode = '0A000';
  end if;
  if p_request_id is null then
    raise exception 'a change is sent with its request id' using errcode = 'DKX13', detail = 'request';
  end if;
  if coalesce(p_amount_cents, 0) not between 1 and 999999999 then
    raise exception 'the amount is a whole number of cents above zero' using errcode = 'DKX13', detail = 'amount';
  end if;
  if p_effective_from is null then
    raise exception 'a new price counts from a day' using errcode = 'DKX13', detail = 'effective_from';
  end if;
  v_digest := md5(v_me::text || coalesce(p_schedule_id::text, '') || p_amount_cents::text || p_effective_from::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'business_contract_change', v_digest);
  if v_done is not null then return v_done; end if;

  s := public.business_contract_for_update(p_workspace_id, p_schedule_id);
  if s.status <> 'active' then
    raise exception 'an ended price has no period left to change' using errcode = 'DKX13', detail = 'effective_from';
  end if;
  if s.amount_cents = p_amount_cents then
    raise exception 'this is the price the contract has' using errcode = 'DKX13', detail = 'amount';
  end if;
  -- a bill already matched keeps the price it was matched at; an earlier price is not rewritten behind the later one
  if exists (select 1 from public.expense_occurrences o
               join public.expense_schedules es on es.id = o.schedule_id
              where es.contract_id = s.contract_id and es.workspace_id = p_workspace_id and o.due_on >= p_effective_from
                and (es.id <> s.id or public.expense_occurrence_matched_cents(o.id) <> 0)) then
    raise exception 'a period on or after that day is matched or has its own price' using errcode = 'DKX13', detail = 'effective_from';
  end if;

  v_anchor := coalesce(s.anchor_on, s.starts_on);
  v_first := public.expense_schedule_index(v_anchor, s.unit, s.every, s.starts_on);
  select count(*)::int into v_before from public.expense_occurrences o
   where o.schedule_id = s.id and o.due_on < p_effective_from;
  -- by the periods written, never by the day alone: a period once written a few days early still is that period
  v_k := greatest(v_first + v_before,
                  public.expense_schedule_index(v_anchor, s.unit, s.every, greatest(p_effective_from, s.starts_on)));
  v_from := public.expense_schedule_due(v_anchor, s.unit, s.every, v_k);
  if (s.ends_on is not null and v_from > s.ends_on)
     or (s.repeat_count is not null and v_k - v_first >= s.repeat_count) then
    raise exception 'no period is left from that day on' using errcode = 'DKX13', detail = 'effective_from';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('business_contract:' || p_workspace_id::text || s.supplier_id::text, 0));
  if exists (select 1 from public.expense_schedules es
              where es.workspace_id = p_workspace_id and es.supplier_id = s.supplier_id and es.contract_id is not null
                and es.contract_id <> s.contract_id
                and es.amount_cents = p_amount_cents and es.unit = s.unit and es.every = s.every
                and es.status in ('pending', 'active')) then
    raise exception 'this supplier already has a live contract of this amount and rhythm' using errcode = 'DKX14';
  end if;

  insert into public.expense_schedules
    (id, workspace_id, member_id, supplier_id, title, description, amount_cents, starts_on, ends_on, unit, every,
     repeat_count, status, next_due, origin, contract_id, anchor_on, vat, text_facts)
  values (v_id, s.workspace_id, s.member_id, s.supplier_id, s.title, s.description, p_amount_cents::int, v_from, s.ends_on,
          s.unit, s.every, s.repeat_count - (v_k - v_first), 'active', v_from, 'workspace_contract', s.contract_id,
          v_anchor, s.vat, s.text_facts);
  -- a period whose match was reversed keeps that history: it moves to the new price instead of being written again
  with numbered as (
    select o.id, v_first - 1 + (row_number() over (order by o.due_on))::int as k
      from public.expense_occurrences o where o.schedule_id = s.id
  )
  update public.expense_occurrences o
     set schedule_id = v_id, amount_cents = p_amount_cents::int,
         due_on = public.expense_schedule_due(v_anchor, s.unit, s.every, n.k)
    from numbered n
   where n.id = o.id and o.due_on >= p_effective_from
     and exists (select 1 from public.purchase_commitment_matches x where x.occurrence_id = o.id);
  delete from public.expense_occurrences o where o.schedule_id = s.id and o.due_on >= p_effective_from;

  if v_from <= s.starts_on then
    -- every period of the old price moved: it keeps its row, and never writes again
    update public.expense_schedules
       set status = 'ended', next_due = null, ends_on = starts_on, occurrences_done = 0
     where id = s.id;
  else
    update public.expense_schedules
       set ends_on = v_from - 1, occurrences_done = v_before,
           next_due = public.expense_schedule_due(v_anchor, s.unit, s.every, v_first + v_before)
     where id = s.id;
    perform public.expense_schedule_run(s.id, v_today);
  end if;
  perform public.expense_schedule_run(v_id, v_today);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'business_contract_change', v_digest,
    jsonb_build_object('id', v_id, 'contract_id', s.contract_id, 'previous_id', s.id, 'effective_from', v_from));
end;
$function$
