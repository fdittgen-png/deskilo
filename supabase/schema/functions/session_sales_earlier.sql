-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sales_earlier()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r record;
begin
  -- the invoices for places, each with the places it was written for
  perform public.session_sale_places(p.workspace_id, p.source, i.id, p.places, 'earlier', i.issued_at)
     from (select b.workspace_id, case when s.origin = 'appointment' then 'appointment' else 'place' end as source, b.paid_ref as invoice_id, array[b.id] as places
             from public.session_bookings b join public.sessions s on s.id = b.session_id where b.paid_kind = 'invoice'
           union all
           select e.workspace_id, 'course', e.paid_ref, public.session_enrolment_places(e.id) from public.session_enrolments e where e.paid_kind = 'invoice'
           union all
           select d.workspace_id, 'appointment', x.id, array[d.booking_id]
             from public.session_deposits d cross join unnest(array[d.invoice_id, d.remainder_invoice_id]) x(id)) p
     join public.invoices i on i.workspace_id = p.workspace_id and i.id = p.invoice_id
    where not exists (select 1 from public.session_sale_allocations a where a.workspace_id = p.workspace_id and a.invoice_id = i.id and a.entitlement_id is null);
  perform public.session_sale_called_off(s.id, s.starts_at)
     from public.sessions s where s.state = 'cancelled' and s.course_series_id is not null;
  for r in
    select * from (
      select coalesce(u.happened_at, u.created_datetime) as at, 1 as step, u.id, u.workspace_id, null::uuid as invoice_id,
             (e.sessions_left + sum(u.units) over (partition by u.entitlement_id order by coalesce(u.happened_at, u.created_datetime) desc, u.id desc))::int as before
        from public.session_entitlement_uses u join public.session_entitlements e on e.id = u.entitlement_id
       where u.booking_id is not null and u.state = 'used'
      union all
      select case when i.credit_of_invoice_id is null then i.voided_at else i.issued_at end, 2, i.id, i.workspace_id, coalesce(i.credit_of_invoice_id, i.id), null
        from public.invoices i
       where case when i.credit_of_invoice_id is null then i.voided_at is not null else i.voided_at is null end
         and (exists (select 1 from public.session_entitlements e where e.workspace_id = i.workspace_id and e.source_invoice_id = coalesce(i.credit_of_invoice_id, i.id))
              or exists (select 1 from public.session_sale_allocations a where a.workspace_id = i.workspace_id and a.invoice_id = coalesce(i.credit_of_invoice_id, i.id)))) x
     order by x.at, x.step, x.id
  loop
    if r.step = 2 then
      perform public.session_sale_credited(r.workspace_id, r.invoice_id, false, r.at);
    elsif not exists (select 1 from public.session_sale_allocations a where a.workspace_id = r.workspace_id and a.use_id = r.id) then
      perform public.session_sale_use(r.id, r.before, 'earlier', r.at);
    end if;
  end loop;
  -- the passes taken back at the counter: no document says when
  perform public.session_sale_take_back(e.workspace_id, e.id, null) from public.session_entitlements e where e.source_kind = 'counter' and e.state = 'revoked';
end
$function$
