-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sale_row(p_workspace_id uuid, p_source text, p_entitlement_id uuid, p_invoice_id uuid, p_use_id uuid, p_booking_id uuid, p_kind text, p_amount bigint, p_currency text, p_basis text, p_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  insert into public.session_sale_allocations (workspace_id, source, entitlement_id, invoice_id, use_id, booking_id, session_id, service_id,
                                               kind, amount_minor, currency, day, basis, written_at)
  select p_workspace_id, p_source, p_entitlement_id, p_invoice_id, p_use_id, b.id, s.id, s.service_id, p_kind, p_amount,
         coalesce(p_currency, upper(w.currency_code)),
         case when p_kind = 'use' then d.held else greatest(d.held, d.today) end, p_basis, coalesce(p_at, public.business_now(p_workspace_id))
    from public.session_bookings b
    join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
    join public.workspaces w on w.id = b.workspace_id
    cross join lateral (select (s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date as held,
                               (coalesce(p_at, public.business_now(p_workspace_id)) at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date as today) d
   where b.workspace_id = p_workspace_id and b.id = p_booking_id
  on conflict do nothing
$function$
