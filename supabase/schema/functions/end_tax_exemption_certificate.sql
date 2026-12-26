-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.end_tax_exemption_certificate(p_id uuid, p_on date)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.tax_exemption_certificates;
begin
  select * into c from public.tax_exemption_certificates where id = p_id;
  if c.id is null then raise exception 'unknown certificate'; end if;
  if auth.uid() is null or not public.has_permission(c.workspace_id, 'manageBilling') then
    raise exception 'not allowed';
  end if;
  update public.tax_exemption_certificates
     set valid_to = greatest(c.valid_from, coalesce(p_on, public.workspace_today(c.workspace_id)))
   where id = p_id;
end;
$function$
