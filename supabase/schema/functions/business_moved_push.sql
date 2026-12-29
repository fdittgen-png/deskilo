-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_moved_push(p_departure uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_cfg public.push_config;
begin
  select * into v_cfg from public.push_config where id;
  if v_cfg.functions_url is null then return; end if;
  perform net.http_post(url := v_cfg.functions_url || '/send-push', headers := public.push_delivery_headers(v_cfg.anon_key),
                        body := jsonb_build_object('departure_id', p_departure), timeout_milliseconds := 5000);
-- the request could not be queued: pg_net is missing or refuses it
exception when undefined_function or invalid_schema_name or raise_exception or invalid_parameter_value or insufficient_privilege then
  raise warning 'the members could not be told that their business has moved: %', sqlstate;
end
$function$
