-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_national_channels_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.instance_operator_require(false);
  return coalesce((
    select jsonb_agg(s.e || jsonb_build_object('workspace_id', w.id)
                     order by array_position(array['kept_open', 'changed', 'waiting', 'authorised'], s.e ->> 'state'),
                              s.e ->> 'name', w.id)
      from public.workspaces w
      cross join lateral jsonb_array_elements(public.national_channel_states(w.id)) s(e)
     where s.e ->> 'connection' is not null or s.e ->> 'state' <> 'waiting'), '[]'::jsonb);
end;
$function$
