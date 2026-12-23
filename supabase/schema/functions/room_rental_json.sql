-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.room_rental_json(r room_rentals)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'id', r.id, 'revision', r.revision, 'office_id', r.office_id,
    'office_name', (select o.name from public.offices o where o.id = r.office_id),
    'supplier_id', r.supplier_id,
    'supplier_name', (select s.name from public.suppliers s where s.id = r.supplier_id),
    'available_from', r.available_from, 'available_until', r.available_until,
    'cost_kind', r.cost_kind, 'cost_cents', r.cost_cents, 'period', r.period,
    'currency', r.currency, 'status', r.status, 'audience_all', r.audience_all,
    'open_to_customers', r.open_to_customers, 'document_id', r.document_id,
    'audience', coalesce((select jsonb_agg(jsonb_build_object('role_id', a.role_id, 'plan_id', a.plan_id, 'member_id', a.member_id))
                            from public.room_rental_audience a where a.rental_id = r.id), '[]'::jsonb),
    'fees', coalesce((select jsonb_agg(jsonb_build_object('unit', f.unit, 'fee_cents', f.fee_cents,
                            'role_id', f.role_id, 'plan_id', f.plan_id, 'member_id', f.member_id) order by f.unit)
                        from public.room_rental_fees f where f.rental_id = r.id), '[]'::jsonb));
$function$
