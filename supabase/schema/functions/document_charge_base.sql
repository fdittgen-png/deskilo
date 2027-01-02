-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_charge_base(p_workspace_id uuid, p_member_id uuid, p_lines jsonb, p_currency text, p_on date)
 RETURNS TABLE(line_no integer, goods boolean, stopped boolean, vat_rate_id uuid, percent numeric, net bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  -- the lines of one document, all of them on the day [p_on], whatever they say themselves
  select b.* from public.document_lines_base(p_workspace_id, p_member_id,
    (select jsonb_agg(e.line || jsonb_build_object('on', p_on) order by e.at) from jsonb_array_elements(p_lines) with ordinality e (line, at)), p_currency) b;
$function$
