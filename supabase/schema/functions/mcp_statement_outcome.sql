-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_statement_outcome(c mcp_call_context, p_member_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when coalesce(p_args->>'period', '') !~ '^\d{4}-(0[1-9]|1[0-2])$'
      then public.mcp_outcome('validation_error', null, 'invalid_arguments')
           || jsonb_build_object('fields', jsonb_build_object('period', 'invalid_month'))
    else public.mcp_outcome('completed', public.member_statement(p_member_id, p_args->>'period')
           || jsonb_build_object('currency', (select w.currency_code from public.workspaces w where w.id = c.workspace_id))
           || case when c.operation = 'get_member_statement' then jsonb_build_object('member_id', p_member_id)
                   else '{}'::jsonb end)
  end;
$function$
