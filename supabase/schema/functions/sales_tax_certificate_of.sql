-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sales_tax_certificate_of(p_workspace_id uuid, p_member_id uuid, p_state text, p_on date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', c.id, 'kind', c.kind, 'state', c.state, 'number', c.number,
                            'valid_to', c.valid_to)
    from public.tax_exemption_certificates c
   where c.workspace_id = p_workspace_id and c.member_id = p_member_id
     and (c.state = p_state or c.state = '*')
     and c.valid_from <= coalesce(p_on, public.workspace_today(p_workspace_id))
     and (c.valid_to is null or c.valid_to >= coalesce(p_on, public.workspace_today(p_workspace_id)))
   order by (c.state = '*'), c.valid_from desc
   limit 1;
$function$
