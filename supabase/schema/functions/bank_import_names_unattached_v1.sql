-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_import_names_unattached_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.bank_import_actor(p_workspace_id, 'read');
  return coalesce((
    select jsonb_agg(jsonb_build_object('name', account, 'currency', currency, 'statements', n,
                                        'from', period_from, 'to', period_to) order by account, currency)
      from (select account, currency, count(*) as n, min(period_from) as period_from, max(period_to) as period_to
              from public.bank_statements
             where workspace_id = p_workspace_id and bank_account_id is null
             group by account, currency) x), '[]'::jsonb);
end;
$function$
