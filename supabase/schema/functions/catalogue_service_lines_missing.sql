-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.catalogue_service_lines_missing(p_workspace_id uuid, p_new jsonb, p_old jsonb)
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_out text[] := '{}';
  v_idx integer := 0;
  e jsonb;
  v_id uuid;
  v_svc public.services;
begin
  for e in select x from jsonb_array_elements(coalesce(p_new, '[]'::jsonb)) x loop
    v_idx := v_idx + 1;
    -- #4544: a goods line of an item of this business that has active variants names one of them
    if jsonb_typeof(e) = 'object' and coalesce(e ->> 'supply', '') = 'goods'
       and coalesce(e ->> 'item_id', '') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
       and exists (select 1 from public.services s where s.id = (e ->> 'item_id')::uuid and s.workspace_id = p_workspace_id)
       and not ('line_' || v_idx || '_variant' = any (v_out)) then
      if nullif(e ->> 'variant_id', '') is null then
        if exists (select 1 from public.item_variants x
                    where x.item_id = (e ->> 'item_id')::uuid and x.workspace_id = p_workspace_id and x.active) then
          v_out := v_out || ('line_' || v_idx || '_variant');
        end if;
      elsif (e ->> 'variant_id') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
            and not exists (select 1 from public.item_variants x
                             where x.id = (e ->> 'variant_id')::uuid and x.item_id = (e ->> 'item_id')::uuid
                               and x.workspace_id = p_workspace_id and x.active) then
        v_out := v_out || ('line_' || v_idx || '_variant');
      end if;
    end if;
    if jsonb_typeof(e) <> 'object' or nullif(e ->> 'service_id', '') is null then continue; end if;
    if (e ->> 'service_id') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
      v_out := v_out || ('line_' || v_idx || '_service');
      continue;
    end if;
    v_id := (e ->> 'service_id')::uuid;
    select * into v_svc from public.services s where s.id = v_id and s.workspace_id = p_workspace_id;
    if v_svc.id is null or coalesce(v_svc.stockable, false) or coalesce(e ->> 'supply', '') = 'goods' then
      v_out := v_out || ('line_' || v_idx || '_service');
    elsif not v_svc.active and not exists (
        select 1 from jsonb_array_elements(coalesce(p_old, '[]'::jsonb)) o
         where jsonb_typeof(o) = 'object' and o ->> 'line_id' = e ->> 'line_id' and o ->> 'service_id' = e ->> 'service_id') then
      v_out := v_out || ('line_' || v_idx || '_service');
    end if;
  end loop;
  return v_out;
end
$function$
