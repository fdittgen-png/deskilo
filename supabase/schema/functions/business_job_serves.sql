-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_job_serves(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_for text := coalesce(current_setting('deskilo.job_business', true), '');
begin
  if v_for <> '' then return p_workspace_id = v_for::uuid; end if;
  if coalesce(current_setting('deskilo.clock', true), '') = '-' then return true; end if; -- nobody has a chosen date
  return not exists (select 1 from public.workspace_clocks c where c.workspace_id = p_workspace_id and c.chosen_at is not null);
end
$function$
