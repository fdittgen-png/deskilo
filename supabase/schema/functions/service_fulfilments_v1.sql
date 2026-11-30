-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.service_fulfilments_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.service_fulfilments_readable(p_workspace_id) then
    raise exception 'service fulfilment is not available' using errcode = '42501';
  end if;
  return coalesce((select jsonb_agg(public.service_fulfilment_json(f) order by f.created_datetime, f.id)
                     from public.service_fulfilments f where f.workspace_id = p_workspace_id), '[]'::jsonb);
end
$function$
