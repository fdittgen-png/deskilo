-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reopen_book_period_v1(p_workspace_id uuid, p_period_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  p public.book_periods;
  v_reason text := btrim(coalesce(p_reason, ''));
begin
  v_me := public.book_actor(p_workspace_id, true);
  if v_reason = '' then raise exception 'say why the period is reopened'; end if;
  select * into p from public.book_periods where id = p_period_id and workspace_id = p_workspace_id for update;
  if p.id is null then raise exception 'unknown period'; end if;
  if p.reopened_at is not null then raise exception 'this period is already reopened'; end if;
  update public.book_periods
     set reopened_at = public.business_now(p_workspace_id), reopened_by_member_id = v_me, reopen_reason = left(v_reason, 300)
   where id = p.id returning * into p;
  return public.book_period_json(p);
end;
$function$
