-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_space_rental_fees_v1(p_workspace_id uuid, p_office_id uuid, p_level_id uuid, p_fees jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_fee jsonb;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'only someone who manages billing prices a rental' using errcode = 'DKN01';
  end if;
  if num_nonnulls(p_office_id, p_level_id) <> 1 then
    raise exception 'one office or one level' using errcode = 'DKK41';
  end if;
  if not exists (select 1 from public.offices o where o.id = p_office_id and o.workspace_id = p_workspace_id)
     and not exists (select 1 from public.levels l where l.id = p_level_id and l.workspace_id = p_workspace_id) then
    raise exception 'the place is not of this business' using errcode = 'DKK41';
  end if;
  delete from public.space_rental_fees f
   where f.workspace_id = p_workspace_id
     and (f.office_id = p_office_id or f.level_id = p_level_id);
  -- #4720 the place's lines of these units are replaced too: the charge prices by lines
  delete from public.price_rule_lines l
   where l.workspace_id = p_workspace_id and coalesce(l.office_id, l.level_id) = coalesce(p_office_id, p_level_id)
     and l.unit in ('half_day', 'hour', 'day');
  for v_fee in select * from jsonb_array_elements(coalesce(p_fees, '[]'::jsonb)) loop
    insert into public.space_rental_fees (workspace_id, office_id, level_id, unit, fee_cents)
    values (p_workspace_id, p_office_id, p_level_id, v_fee->>'unit', (v_fee->>'fee_cents')::bigint);
    insert into public.price_rule_lines (workspace_id, office_id, level_id, unit, price_minor, currency)
    values (p_workspace_id, p_office_id, p_level_id, v_fee->>'unit', (v_fee->>'fee_cents')::bigint,
            (select w.currency_code from public.workspaces w where w.id = p_workspace_id));
  end loop;
end;
$function$
