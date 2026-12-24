-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_disposal_preview_v1(p_workspace_id uuid, p_day date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- a technical size of one answer, not a choice of the business
  c_most constant integer := 200;
  v_today date;
  v_day date;
  v_answer jsonb;
begin
  perform public.command_actor(p_workspace_id, 'administerClientRecords', 'clientRecords',
                               'this page is closed to you', 'this page is closed to you');
  v_today := public.workspace_today(p_workspace_id);
  v_day := coalesce(p_day, v_today);
  if v_day < v_today then
    raise exception 'a preview is asked for today or a later day' using errcode = 'DKO01', detail = 'day';
  end if;
  with judged as (
    select j.*, j.verdict = 'due' as is_due,
           row_number() over (partition by j.verdict = 'due'
                              order by case when j.verdict = 'due' then j.held end, case when j.verdict = 'due' then j.due_on end,
                                       j.created_at, j.record_id) as place
      from public.client_record_disposal_judge(p_workspace_id, v_day) j where j.verdict <> 'not_due'),
  told as (
    select j.is_due, j.place,
           jsonb_build_object('record_id', j.record_id, 'member_id', j.member_id,
             'member_name', coalesce(nullif(public.account_display_name(m.user_id), ''),
                                     nullif(public.billing_party_display_name(m.id), '')),
             'category', j.category, 'state', j.state, 'created_at', j.created_at, 'revision', j.revision,
             'note_revisions', j.note_revisions, 'policy_id', j.policy_id, 'policy_name', j.policy_name,
             'policy_version', j.policy_version, 'held', j.held)
           || case when j.is_due then jsonb_build_object('action', j.action, 'cause', j.cause, 'due_on', j.due_on)
                   else jsonb_build_object('reason', j.verdict, 'policy_version_now', j.policy_version_now) end as told
      from judged j join public.members m on m.workspace_id = p_workspace_id and m.id = j.member_id
     where j.place <= c_most)
  select jsonb_build_object('today', v_today, 'day', v_day,
           'due', coalesce((select jsonb_agg(t.told order by t.place) from told t where t.is_due), '[]'::jsonb),
           'due_total', (select count(*) from judged j where j.is_due),
           'to_review', coalesce((select jsonb_agg(t.told order by t.place) from told t where not t.is_due), '[]'::jsonb),
           'to_review_total', (select count(*) from judged j where not j.is_due))
    into v_answer;
  return v_answer;
end;
$function$
