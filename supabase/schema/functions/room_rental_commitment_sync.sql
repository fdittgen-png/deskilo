-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.room_rental_commitment_sync()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_due boolean := new.status = 'active' and new.cost_kind = 'fixed_per_period' and new.cost_cents > 0;
  v_unit text := case new.period when 'year' then 'year' else 'month' end;
  v_every int := case new.period when 'quarter' then 3 else 1 end;
  s public.expense_schedules;
  v_from date;
  v_member uuid;
  v_title text;
  v_today date := public.workspace_today(new.workspace_id);
begin
  select * into s from public.expense_schedules
   where origin = 'workspace_contract' and contract_id = new.id and status in ('pending', 'active')
   order by starts_on desc limit 1;
  if s.id is not null and v_due and s.amount_cents = new.cost_cents and s.unit = v_unit
     and s.every = v_every then
    -- Same terms: only the end may move.
    update public.expense_schedules
       set ends_on = case when new.available_until is null or new.available_until >= starts_on
                          then new.available_until else starts_on end
     where id = s.id;
    return new;
  end if;
  if s.id is not null then
    -- Changed or no longer due: what was generated stays, nothing more is.
    update public.expense_schedules
       set status = 'ended', next_due = null,
           ends_on = greatest(starts_on, least(coalesce(ends_on, v_today - 1), v_today - 1))
     where id = s.id;
  end if;
  if not v_due then return new; end if;
  v_from := case when s.id is null then new.available_from
                 else greatest(new.available_from, v_today) end;
  if new.available_until is not null and new.available_until < v_from then return new; end if;
  select m.id into v_member from public.members m
   where m.workspace_id = new.workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_member is null then
    select m.id into v_member from public.members m
     where m.workspace_id = new.workspace_id and m.is_owner order by m.id limit 1;
  end if;
  if v_member is null then return new; end if;
  select left('Room rent — ' || btrim(o.name) || ' — ' || sp.name, 80) into v_title
    from public.offices o, public.suppliers sp
   where o.id = new.office_id and sp.id = new.supplier_id;
  insert into public.expense_schedules
    (workspace_id, member_id, supplier_id, title, description, amount_cents, starts_on, ends_on,
     unit, every, status, next_due, origin, contract_id)
  values (new.workspace_id, v_member, new.supplier_id, coalesce(v_title, 'Room rent'), '',
          new.cost_cents::int, v_from, new.available_until, v_unit, v_every, 'active', v_from,
          'workspace_contract', new.id);
  if public.feature_effective(new.workspace_id, 'scheduledExpenses') then
    perform public.expense_schedule_run(es.id, public.workspace_today(new.workspace_id))
       from public.expense_schedules es
      where es.contract_id = new.id and es.origin = 'workspace_contract' and es.status = 'active';
  end if;
  return new;
end;
$function$
