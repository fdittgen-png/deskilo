-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_units_charged(p_member_id uuid, p_period text, p_over integer)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when p_over <= 0 then 0 else least(p_over, greatest(
    p_over - (select coalesce(sum(q.half_days), 0) from public.quota_extensions q
               where q.member_id = p_member_id and q.period = p_period and q.event_id is null),
    (select coalesce(sum((l.value ->> 'quantity')::numeric), 0)
       from public.invoices i
       cross join lateral jsonb_array_elements(i.lines) l
      where i.member_id = p_member_id and i.period = p_period and i.kind in ('usage', 'full')
        and i.voided_at is null and i.credit_of_invoice_id is null and l.value ->> 'kind' = 'overage'
        -- the invoice being replaced does not count while its replacement is worked out
        and position(i.id::text in coalesce(current_setting('deskilo.invoice_unseen', true), '')) = 0)))::int end
$function$
