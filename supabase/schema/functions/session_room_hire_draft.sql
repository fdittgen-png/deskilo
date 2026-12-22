-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_draft(p_workspace_id uuid, p_customer_id uuid, p_charges uuid[])
 RETURNS standalone_invoice_drafts
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_draft public.standalone_invoice_drafts;
begin
  insert into public.standalone_invoice_drafts (workspace_id, subject_member_id, service_date, due_on, lines)
  select p_workspace_id, p_customer_id, max(c.service_date), public.workspace_today(p_workspace_id),
         jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           'line_id', c.id, 'description', c.description, 'quantity', c.units::text,
           'unit_price', trim_scale(c.unit_price_minor::numeric / power(10::numeric, public.currency_minor_digits(c.currency)))::text,
           'basis', 'gross', 'supply', s.supply_class, 'base_quantity', '1',
           'unit', public.session_room_hire_line_unit(c.unit), 'service_id', s.id, 'vat_rate_id', s.vat_rate_id))
           order by c.service_date, c.description, c.id)
    from public.session_room_hire_charges c
    -- the service it was priced as, or the one chosen now when that one is gone
    join public.services s on s.workspace_id = c.workspace_id
         and s.id = coalesce(c.service_id, public.session_room_hire_service(c.workspace_id))
   where c.workspace_id = p_workspace_id and c.id = any (p_charges)
  returning * into v_draft;
  return v_draft;
end;
$function$
