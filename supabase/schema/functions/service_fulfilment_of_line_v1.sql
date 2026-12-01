-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.service_fulfilment_of_line_v1(p_workspace_id uuid, p_kind text, p_id uuid, p_line_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_src jsonb;
  v_f public.service_fulfilments;
begin
  if not public.service_fulfilments_readable(p_workspace_id) then
    raise exception 'service fulfilment is not available' using errcode = '42501';
  end if;
  if p_kind not in ('quote', 'invoice') then
    raise exception 'unknown kind of source' using errcode = 'DKF06', detail = 'kind';
  end if;
  v_src := public.service_fulfilment_source(p_workspace_id, p_kind, p_id, p_line_id);
  select * into v_f from public.service_fulfilments f
   where f.workspace_id = p_workspace_id and f.source_kind = v_src ->> 'kind'
     and f.source_id = (v_src ->> 'id')::uuid and f.source_line_id = (v_src ->> 'line_id')::uuid;
  return case when v_f.id is null then null else public.service_fulfilment_json(v_f) end;
end
$function$
