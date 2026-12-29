-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_sweep()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_window interval := make_interval(mins => (public.setting_value(null, 'einvoice.stuck_attempt_minutes') #>> '{}')::int);
  v_expired integer := 0;
  v_n integer;
  v_told integer := 0;
  r record;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  -- one transmission at a time: one that cannot be written keeps no other from being looked at
  for r in
    select t.id from public.invoice_transmissions t
     where t.phase = 'sent' and t.deadline is not null and t.deadline < now()
     order by t.workspace_id, t.id
  loop
    begin
      update public.invoice_transmissions set phase = 'uncertain'
       where id = r.id and phase = 'sent' and deadline is not null and deadline < now();
      get diagnostics v_n = row_count;
      v_expired := v_expired + v_n;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('transmission', r.id::text, sqlstate);
    end;
  end loop;
  for r in
    select t.id from public.invoice_transmissions t
     where t.phase = 'uncertain'
        or (t.phase = 'prepared' and t.modified_datetime < now() - v_window)
     order by t.workspace_id, t.id
  loop
    begin
      if public.einvoice_unknown_notice(r.id) then v_told := v_told + 1; end if;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('transmission', r.id::text, sqlstate);
    end;
  end loop;
  perform public.maintenance_run_keep('einvoice-sweep', v_started, v_expired + v_told, v_failures);
  return jsonb_build_object('expired', v_expired, 'told', v_told);
end;
$function$
