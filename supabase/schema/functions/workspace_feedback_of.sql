-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_feedback_of(p_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  return coalesce((
    select jsonb_object_agg(w.id::text, public.workspace_feedback_summary(w.id))
      from public.workspaces w
     where w.id = any (coalesce(p_ids, '{}'::uuid[]))
       and (w.visibility_set_at is not null or public.is_member_of(w.id))), '{}'::jsonb);
end;
$function$
