-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_refused_statuses_again_v1(p_installation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_again int;
  v_late int;
begin
  perform public.instance_operator_require(true);
  update public.identity_status_outbox o set state = 'pending'
   where o.state = 'refused' and o.target_installation_id = p_installation_id
     and o.event_id in (select r.event_id from public.identity_status_refused_now() r)
     and public.identity_status_in_time(o.valid_until);
  get diagnostics v_again = row_count;
  select count(*) into v_late from public.identity_status_refused_now() r
   where r.target_installation_id = p_installation_id and not public.identity_status_in_time(r.valid_until);
  return jsonb_build_object('again', v_again, 'late', v_late);
end;
$function$
