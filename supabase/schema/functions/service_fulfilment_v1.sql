-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.service_fulfilment_v1(p_workspace_id uuid, p_fulfilment_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_f public.service_fulfilments;
begin
  if not public.service_fulfilments_readable(p_workspace_id) then
    raise exception 'service fulfilment is not available' using errcode = '42501';
  end if;
  select * into v_f from public.service_fulfilments f
   where f.id = p_fulfilment_id and f.workspace_id = p_workspace_id;
  if v_f.id is null then raise exception 'unknown engagement' using errcode = 'DKF01', detail = 'fulfilment'; end if;
  return public.service_fulfilment_json(v_f);
end
$function$
