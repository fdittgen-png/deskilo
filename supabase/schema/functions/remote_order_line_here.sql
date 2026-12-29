-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_line_here(p_workspace_id uuid, p_customer uuid, p_line jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_strip_nulls((p_line - 'article_code' - 'unit') || jsonb_build_object('article_code', public.remote_order_line_code(p_workspace_id, p_customer, p_line),
    'unit', case when p_line #>> '{unit,code}' is not null then jsonb_build_object('code', p_line #>> '{unit,code}', 'label', left(coalesce(
      (select nullif(btrim(w.label), '') from public.workspace_units w where w.workspace_id = p_workspace_id and w.code = btrim(p_line #>> '{unit,code}')),
      nullif(btrim(p_line #>> '{unit,label}'), ''), p_line #>> '{unit,code}'), 20)) end))
$function$
