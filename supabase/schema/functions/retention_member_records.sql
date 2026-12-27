-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.retention_member_records(p_workspace_id uuid, p_member_id uuid, p_store text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tz text;
begin
  select coalesce(w.timezone, 'UTC') into v_tz from public.workspaces w where w.id = p_workspace_id;
  if p_store = 'invoices' then
    return public.retention_assess_records(p_workspace_id, array['invoice'],
      (select coalesce(jsonb_agg(jsonb_build_object('issuer_site_id', x.site_id, 'document_date', x.day)), '[]'::jsonb)
         from (select i.site_id, max((i.issued_at at time zone v_tz)::date) as day
                 from public.invoices i
                where i.workspace_id = p_workspace_id and i.member_id = any (public.member_records(p_member_id))
                group by i.site_id) x));
  elsif p_store = 'ledger_entries' then
    return public.retention_assess_records(p_workspace_id, array['books'],
      (select coalesce(jsonb_agg(jsonb_build_object('issuer_site_id', x.site_id, 'document_date', x.day)), '[]'::jsonb)
         from (select l.site_id, max((l.created_at at time zone v_tz)::date) as day
                 from public.ledger_entries l
                where l.workspace_id = p_workspace_id and l.member_id = any (public.member_records(p_member_id))
                group by l.site_id) x));
  end if;
  raise exception 'unknown store %', p_store using errcode = '22023';
end;
$function$
