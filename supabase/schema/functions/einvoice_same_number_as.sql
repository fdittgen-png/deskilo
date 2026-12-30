-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_same_number_as(p_workspace_id uuid, p_parsed jsonb, p_supplier_id uuid, p_due_date date, p_xml text, p_lines jsonb, p_pay_to jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object('issue_date', e.issue_date, 'due_date', e.due_date, 'differs', to_jsonb(d.differs))
    from public.einvoice_inbox_same_number(p_workspace_id, p_parsed, p_supplier_id) e
   cross join lateral (select public.einvoice_inbox_differs(e, p_due_date, p_xml, p_lines, p_pay_to, false) as differs) d
   where public.einvoice_inbox_same_content(e, p_parsed) and d.differs <> '{}'
   order by e.created_datetime, e.id limit 1;
$function$
