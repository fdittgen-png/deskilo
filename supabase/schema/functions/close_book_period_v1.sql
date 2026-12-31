-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.close_book_period_v1(p_workspace_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  p public.book_periods;
begin
  v_me := public.book_actor(p_workspace_id, true);
  perform pg_advisory_xact_lock(hashtext('book-periods:' || p_workspace_id));
  if p_from is null or p_to is null or p_to < p_from then
    perform public.refuse('DKB09', '{"reason": "backwards"}'::jsonb, 'the period ends before it starts');
  end if;
  if p_to >= public.workspace_today(p_workspace_id) then
    perform public.refuse('DKB09', jsonb_build_object('reason', 'not_over', 'from', p_to + 1), 'a period that has not ended cannot be closed');
  end if;
  if exists (select 1 from public.book_periods x
              where x.workspace_id = p_workspace_id and x.reopened_at is null
                and daterange(x.period_from, x.period_to, '[]') && daterange(p_from, p_to, '[]')) then
    perform public.refuse('DKB09', '{"reason": "overlap"}'::jsonb, 'part of this period is already closed');
  end if;
  insert into public.book_periods (workspace_id, period_from, period_to, reason, closed_by_member_id)
  values (p_workspace_id, p_from, p_to, 'owner', v_me) returning * into p;
  return public.book_period_json(p);
end;
$function$
