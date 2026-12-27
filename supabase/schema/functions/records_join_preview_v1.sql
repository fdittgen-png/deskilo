-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.records_join_preview_v1(p_workspace uuid, p_one uuid, p_other uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_one jsonb;
  v_other jsonb;
  v_shown_one jsonb := public.record_join_details(p_one, true);
  v_shown_other jsonb := public.record_join_details(p_other, true);
begin
  perform public.records_join_guard(p_workspace);
  v_one := public.records_join_plan(p_workspace, p_one, p_other) - 'moved';
  v_other := public.records_join_plan(p_workspace, p_other, p_one) - 'moved';
  -- opening a kept profile is recorded, here as where it is opened by itself
  insert into public.data_access_log (workspace_id, actor_member_id, subject_member_id, category)
  select p_workspace, me.id, m.id, 'profile'
    from public.members m
    join public.managed_identities i on i.member_id = m.id
    join public.members me on me.workspace_id = p_workspace and me.user_id = auth.uid()
   where m.workspace_id = p_workspace and m.id in (p_one, p_other) and m.user_id is null and public.can_manage_managed_profile(m.id);
  return jsonb_build_object(
    'one', p_one, 'other', p_other,
    'numbers', (select jsonb_object_agg(m.id, m.member_number) from public.members m where m.id in (p_one, p_other)),
    'differs', (select coalesce(jsonb_object_agg(a.key, jsonb_build_object('one', a.value, 'other', b.value)), '{}'::jsonb)
                  from jsonb_each_text(v_shown_one) a join jsonb_each_text(v_shown_other) b on b.key = a.key and b.value <> a.value),
    -- the fields the caller does not read in one of the two. Whether those differ is not said: next to a value that is
    -- read, "they are the same" would be the value
    'not_shown', (select coalesce(jsonb_agg(a.key order by a.key), '[]'::jsonb)
                    from jsonb_each_text(v_shown_one) a join jsonb_each_text(v_shown_other) b on b.key = a.key
                   where a.value is null or b.value is null),
    'one_stays', v_one, 'other_stays', v_other);
end;
$function$
