-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_on_confirm(p_workspace_id uuid, p_supplier_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select s.fee_on_confirm from public.suppliers s where s.workspace_id = p_workspace_id and s.id = p_supplier_id),
                  public.setting_value(p_workspace_id, 'sessions.fee_on_confirm') #>> '{}', '');
$function$
