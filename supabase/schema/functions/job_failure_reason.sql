-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.job_failure_reason(p_message text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_message ~* 'server restarted' then 'server_restarted'
    when p_message ~* '(job startup timeout|connection failed|connection lost|could not (fork|start|connect))' then 'not_started'
    when p_message ~* '(canceling|cancelled|canceled|terminating connection)' then 'cut_off'
    when p_message ~* '(deadlock detected|could not serialize access|could not obtain lock)' then 'met_another_run'
    when p_message ~* 'permission denied' then 'not_allowed'
    when p_message ~* 'violates .* constraint' then 'broken_rule'
    else 'other' end
$function$
