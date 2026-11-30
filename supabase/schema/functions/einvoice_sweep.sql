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
  v_expired integer;
  v_told integer := 0;
  r record;
begin
  update public.invoice_transmissions set phase = 'uncertain'
   where phase = 'sent' and deadline is not null and deadline < now();
  get diagnostics v_expired = row_count;
  for r in
    select t.id from public.invoice_transmissions t
     where t.phase = 'uncertain'
        or (t.phase = 'prepared' and t.modified_datetime < now() - v_window)
     order by t.workspace_id, t.id
  loop
    if public.einvoice_unknown_notice(r.id) then v_told := v_told + 1; end if;
  end loop;
  return jsonb_build_object('expired', v_expired, 'told', v_told);
end;
$function$
