-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.records_join_preview_v1(p_workspace uuid, p_one uuid, p_other uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_one jsonb;
  v_other jsonb;
begin
  perform public.records_join_guard(p_workspace);
  v_one := public.records_join_plan(p_workspace, p_one, p_other) - 'moved';
  v_other := public.records_join_plan(p_workspace, p_other, p_one) - 'moved';
  return jsonb_build_object(
    'one', p_one, 'other', p_other,
    'numbers', (select jsonb_object_agg(m.id, m.member_number) from public.members m where m.id in (p_one, p_other)),
    'differs', (select coalesce(jsonb_object_agg(a.key, jsonb_build_object('one', a.value, 'other', b.value)), '{}'::jsonb)
                  from jsonb_each_text(public.record_join_details(p_one)) a
                  join jsonb_each_text(public.record_join_details(p_other)) b on b.key = a.key and b.value <> a.value),
    'one_stays', v_one, 'other_stays', v_other);
end;
$function$
