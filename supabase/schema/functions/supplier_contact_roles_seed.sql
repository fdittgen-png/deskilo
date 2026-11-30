-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_contact_roles_seed(p_workspace_id uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  insert into public.supplier_contact_roles (workspace_id, code, built_in, sort_order)
  select p_workspace_id, b.code, true, b.ord
    from (values ('orders', 10), ('invoices', 20), ('delivery', 30), ('accounting', 40), ('other', 50)) as b (code, ord)
  on conflict (workspace_id, code) do nothing;
$function$
