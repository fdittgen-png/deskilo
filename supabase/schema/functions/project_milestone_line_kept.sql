-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_milestone_line_kept(e project_entries)
 RETURNS void
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
begin
 if e.id=public.project_milestone_line_id(e.milestone) then
  perform public.refuse('DKG11', jsonb_build_object('field','id','reason','milestone_line','way','reopen','milestone',e.milestone), 'the line belongs to its milestone');
 end if;
end $function$
