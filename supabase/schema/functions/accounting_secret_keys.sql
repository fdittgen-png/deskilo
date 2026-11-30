-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_secret_keys(p_connection_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'vault'
AS $function$
  select coalesce(jsonb_agg(substr(s.name, char_length(public.accounting_secret_name(p_connection_id, '')) + 1)
                            order by s.name), '[]'::jsonb)
    from vault.secrets s
   where s.name like public.accounting_secret_name(p_connection_id, '') || '%';
$function$
