-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_business_contract_v1(p_workspace_id uuid, p_contract jsonb, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_id uuid := gen_random_uuid();
  v_supplier uuid;
  v_title text := btrim(coalesce(p_contract ->> 'title', ''));
  v_amount bigint;
  v_unit text := coalesce(p_contract ->> 'unit', 'month');
  v_every int;
  v_count int;
  v_starts date;
  v_ends date;
begin
  select mem.id into v_me from public.members mem
   where mem.workspace_id = p_workspace_id and mem.user_id = auth.uid() and mem.status = 'active';
  if v_me is null or not public.has_permission(p_workspace_id, 'managePurchases') then
    raise exception 'only whoever manages the purchases saves a contract of the business' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'purchases')
     or not public.feature_effective(p_workspace_id, 'scheduledExpenses') then
    raise exception 'purchases and scheduled expenses are switched on together for a contract' using errcode = '0A000';
  end if;
  if p_request_id is null or p_contract is null or jsonb_typeof(p_contract) <> 'object' then
    raise exception 'a contract is sent whole with its request id' using errcode = 'DKX13', detail = 'request';
  end if;
  -- every value is read as text first, so a malformed one is refused with its field, never cast blindly
  if coalesce(p_contract ->> 'supplier_id', '') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    raise exception 'a contract of the business names its supplier' using errcode = 'DKX13', detail = 'supplier';
  end if;
  v_supplier := (p_contract ->> 'supplier_id')::uuid;
  if not exists (select 1 from public.suppliers s
                  where s.id = v_supplier and s.workspace_id = p_workspace_id and s.status = 'active') then
    raise exception 'the supplier must be an active supplier of this space' using errcode = 'DKX13', detail = 'supplier';
  end if;
  if char_length(v_title) not between 1 and 80 then
    raise exception 'the title is 1 to 80 characters' using errcode = 'DKX13', detail = 'title';
  end if;
  if coalesce(p_contract ->> 'amount_cents', '') !~ '^[0-9]{1,9}$' then
    raise exception 'the amount is a whole number of cents above zero' using errcode = 'DKX13', detail = 'amount';
  end if;
  v_amount := (p_contract ->> 'amount_cents')::bigint;
  if v_amount <= 0 then
    raise exception 'the amount is a whole number of cents above zero' using errcode = 'DKX13', detail = 'amount';
  end if;
  if v_unit not in ('day', 'week', 'month', 'year')
     or coalesce(p_contract ->> 'every', '1') !~ '^[0-9]{1,3}$'
     or coalesce(p_contract ->> 'repeat_count', '1') !~ '^[0-9]{1,3}$' then
    raise exception 'the rhythm is a unit and an interval from 1 to 365' using errcode = 'DKX13', detail = 'rhythm';
  end if;
  v_every := coalesce((p_contract ->> 'every')::int, 1);
  v_count := (p_contract ->> 'repeat_count')::int;
  if v_every not between 1 and 365 or (v_count is not null and v_count not between 1 and 500) then
    raise exception 'the rhythm is a unit and an interval from 1 to 365' using errcode = 'DKX13', detail = 'rhythm';
  end if;
  if coalesce(p_contract ->> 'starts_on', '') !~ '^\d{4}-\d{2}-\d{2}$'
     or coalesce(p_contract ->> 'ends_on', '2000-01-01') !~ '^\d{4}-\d{2}-\d{2}$' then
    raise exception 'the start is a day and the end, when there is one, too' using errcode = 'DKX13', detail = 'dates';
  end if;
  v_starts := (p_contract ->> 'starts_on')::date;
  v_ends := (p_contract ->> 'ends_on')::date;
  if v_ends is not null and v_ends < v_starts then
    raise exception 'the end lies before the start' using errcode = 'DKX13', detail = 'dates';
  end if;

  v_digest := md5(v_me::text || p_contract::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'business_contract_save', v_digest);
  if v_done is not null then return v_done; end if;
  perform pg_advisory_xact_lock(hashtextextended('business_contract:' || p_workspace_id::text || v_supplier::text, 0));
  if exists (select 1 from public.expense_schedules es
              where es.workspace_id = p_workspace_id and es.supplier_id = v_supplier and es.contract_id is not null
                and es.amount_cents = v_amount and es.unit = v_unit and es.every = v_every
                and es.status in ('pending', 'active')) then
    raise exception 'this supplier already has a live contract of this amount and rhythm' using errcode = 'DKX14';
  end if;

  insert into public.expense_schedules
    (id, workspace_id, member_id, supplier_id, title, description, amount_cents, starts_on, ends_on,
     unit, every, repeat_count, status, next_due, origin, contract_id)
  values (v_id, p_workspace_id, v_me, v_supplier, v_title, left(btrim(coalesce(p_contract ->> 'description', '')), 500),
          v_amount::int, v_starts, v_ends, v_unit, v_every, v_count, 'active', v_starts,
          'workspace_contract', v_id);
  perform public.expense_schedule_run(v_id, public.workspace_today(p_workspace_id));
  return public.purchase_request_end(p_workspace_id, p_request_id, 'business_contract_save', v_digest,
    jsonb_build_object('id', v_id, 'contract_id', v_id));
end;
$function$
