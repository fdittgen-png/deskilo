-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_move_pass_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_pass text := public.business_move_secret();
  v_until timestamptz := now() + make_interval(mins => 15);
begin
  perform public.instance_operator_require(true);
  delete from public.business_move_passes where until <= now();
  insert into public.business_move_passes (operator, pass_print, until) values (auth.uid(), public.business_move_print(v_pass), v_until)
  on conflict (operator) do update set pass_print = excluded.pass_print, until = excluded.until;
  perform public.business_move_note('move_pass', jsonb_build_object('until', v_until));
  return jsonb_build_object('pass', v_pass, 'until', v_until);
end
$function$
