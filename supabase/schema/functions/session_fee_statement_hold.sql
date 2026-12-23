-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_statement_hold(p_workspace_id uuid, p_statement_id uuid)
 RETURNS session_fee_statements
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  t public.session_fee_statements;
begin
  select * into t from public.session_fee_statements x where x.workspace_id = p_workspace_id and x.id = p_statement_id for update;
  if t.id is null then
    perform public.refuse('DKO18', '{"reason": "statement_unknown"}'::jsonb, 'no such statement of this business');
  end if;
  return t;
end;
$function$
