-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_clock_days_v1(p_workspace_id uuid, p_limit integer DEFAULT 200)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.workspace_clock_may(p_workspace_id) then
    perform public.refuse('DKN01', null, 'only the owner of this business and the platform owner read its days');
  end if;
  return jsonb_build_object(
    'days', coalesce((select jsonb_agg(to_jsonb(x) order by x.day desc, x.counts desc, x.started_at desc, x.place) from (
      select d.day, d.job, d.place, d.business_at, d.started_at, d.finished_at, d.outcome, d.made, d.code, d.message, d.tries, d.counts
        from public.workspace_clock_days d where d.workspace_id = p_workspace_id order by d.day desc, d.counts desc, d.started_at desc, d.place limit greatest(p_limit, 1)) x), '[]'),
    'changes', coalesce((select jsonb_agg(to_jsonb(x) order by x.revision desc) from (
      select h.revision, h.changed_at, h.changed_by,
             -- empty: the person is not in this business now; '': they are, and gave no name
             (select coalesce(nullif(public.profile_full_name(p), ''), p.display_name, '')
                from public.members m left join public.profiles p on p.id = m.user_id
               where m.workspace_id = h.workspace_id and m.user_id = h.changed_by and m.status in ('active', 'paused') limit 1) as changed_by_name,
             h.chosen_before, h.chosen_after, h.runs
        from public.workspace_clock_changes h where h.workspace_id = p_workspace_id order by h.revision desc limit greatest(p_limit, 1)) x), '[]'));
end
$function$
