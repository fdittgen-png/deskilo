-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.distribute_expense(p_workspace_id uuid, p_title text, p_amount_cents integer, p_method text, p_period text, p_shares jsonb, p_source_event_id uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members;
  v_share jsonb;
  v_sum int := 0;
  v_count int := 0;
  v_member uuid;
  v_amount int;
  v_id uuid;
  v_event_id uuid;
  v_has_policy boolean;
  v_title text := btrim(coalesce(p_title, ''));
begin
  -- The person who issues invoices distributes what they carry.
  v_me := public.issuing_member(p_workspace_id);
  if not public.feature_effective(p_workspace_id, 'expenseRepartition') then
    raise exception 'expense repartition is switched off in this space' using errcode = '55000';
  end if;
  if length(v_title) < 1 or length(v_title) > 120 then
    raise exception 'title must be 1-120 characters';
  end if;
  if coalesce(p_amount_cents, 0) = 0 then raise exception 'amount must not be zero'; end if;
  if p_method not in ('equal','subscription','usage','custom') then
    raise exception 'unknown method';
  end if;
  if p_period !~ '^[0-9]{4}-[0-9]{2}$' then raise exception 'period must be YYYY-MM'; end if;
  if p_shares is null or jsonb_typeof(p_shares) <> 'array'
     or jsonb_array_length(p_shares) = 0 then
    raise exception 'no shares';
  end if;
  for v_share in select * from jsonb_array_elements(p_shares) loop
    v_member := (v_share->>'member_id')::uuid;
    v_amount := (v_share->>'amount_cents')::int;
    if v_amount = 0 or sign(v_amount) <> sign(p_amount_cents) then
      raise exception 'a share must carry the sign of the amount';
    end if;
    if not exists (select 1 from public.members m
                    where m.id = v_member and m.workspace_id = p_workspace_id
                      and m.status = 'active' and not m.is_kiosk) then
      raise exception 'share for a member who is not active here';
    end if;
    v_sum := v_sum + v_amount;
    v_count := v_count + 1;
  end loop;
  if v_sum <> p_amount_cents then
    raise exception 'shares must add up to the amount';
  end if;
  if (select count(distinct s->>'member_id') from jsonb_array_elements(p_shares) s) <> v_count then
    raise exception 'a member appears twice';
  end if;
  if p_source_event_id is not null and not exists (
      select 1 from public.events e
       where e.id = p_source_event_id and e.workspace_id = p_workspace_id
         and e.type = 'expense') then
    raise exception 'unknown source expense';
  end if;

  insert into public.expense_repartitions
    (workspace_id, title, amount_cents, method, period, shares,
     source_event_id, created_by)
  values (p_workspace_id, v_title, p_amount_cents, p_method, p_period,
          p_shares, p_source_event_id, v_me.id)
  returning id into v_id;

  -- Pending iff a rule exists for the type; else decided by the issuer.
  v_has_policy := exists (
    select 1 from public.validation_policies vp
     where vp.workspace_id = p_workspace_id
       and (vp.event_type = 'expense_repartition' or vp.event_type is null));
  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id,
     payload, status, decided_at)
  values
    (p_workspace_id, 'expense_repartition', 'submitted', v_me.id, v_me.id,
     jsonb_build_object(
       'repartition_id', v_id,
       'title', v_title,
       'amount_cents', p_amount_cents,
       'method', p_method,
       'period', p_period,
       'member_count', v_count),
     case when v_has_policy then 'pending' else 'confirmed' end,
     case when v_has_policy then null else public.business_now(p_workspace_id) end)
  returning id into v_event_id;
  update public.expense_repartitions set event_id = v_event_id where id = v_id;
  if not v_has_policy then
    perform public.apply_expense_repartition(v_id);
  end if;
  return v_id;
end;
$function$
