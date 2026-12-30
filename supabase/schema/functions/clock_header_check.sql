-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.clock_header_check(p_header text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_workspace uuid;
  v_revision bigint := 0;
begin
  if auth.uid() is null then return; end if;
  if p_header ~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}:[0-9]{1,18}$' then
    v_workspace := split_part(p_header, ':', 1)::uuid;
    -- shared until the end of the call: the date cannot change between this look and the writing
    perform pg_advisory_xact_lock_shared(public.business_clock_key(v_workspace));
    select c.revision into v_revision from public.workspace_clocks c where c.workspace_id = v_workspace;
    if split_part(p_header, ':', 2)::bigint = coalesce(v_revision, 0) then return; end if;
  end if;
  raise sqlstate 'PGRST' using
    message = json_build_object('code', 'DKT03', 'message', 'the date of this business was changed meanwhile: look at it again',
                                'details', json_build_object('revision', coalesce(v_revision, 0))::text)::text,
    detail = json_build_object('status', 409, 'headers', json_build_object())::text;
end
$function$
