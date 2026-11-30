-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_transit_place(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  n int;
begin
  select id into v_id from public.stock_locations where workspace_id = p_workspace_id and kind = 'in_transit';
  if v_id is null then
    -- the code is free to take: a place the business already called TRANSIT stays as it is
    for n in 0..20 loop
      insert into public.stock_locations (workspace_id, kind, code, name)
      values (p_workspace_id, 'in_transit', case when n = 0 then 'TRANSIT' else 'TRANSIT-' || n end, 'In transit')
      on conflict do nothing;
      select id into v_id from public.stock_locations where workspace_id = p_workspace_id and kind = 'in_transit';
      exit when v_id is not null;
    end loop;
    if v_id is null then
      raise exception 'the in-transit place of this business could not be made' using errcode = 'DKG05';
    end if;
  end if;
  return v_id;
end;
$function$
