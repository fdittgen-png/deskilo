-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_rate_in_business()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_new jsonb := to_jsonb(new);
  v_old jsonb := case when tg_op = 'UPDATE' then to_jsonb(old) end;
  v_rate uuid := (v_new ->> tg_argv[0])::uuid;
  v_ws uuid := (v_new ->> tg_argv[1])::uuid;
begin
  if v_rate is null then
    return new;
  end if;
  if tg_op = 'UPDATE' and v_rate is not distinct from (v_old ->> tg_argv[0])::uuid
     and v_ws is not distinct from (v_old ->> tg_argv[1])::uuid then
    return new;
  end if;
  if not exists (select 1 from public.vat_rates r where r.id = v_rate and r.workspace_id = v_ws and r.active) then
    perform public.stock_config_refuse(tg_argv[0], 'vat_rate_unknown');
  end if;
  return new;
end;
$function$
