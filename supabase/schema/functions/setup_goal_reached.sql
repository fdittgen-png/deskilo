-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_goal_reached(p_workspace_id uuid, p_goal text, p_steps jsonb)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case p_goal
    -- a draft is kept elsewhere, so every row is an issued document; a credit note is no first invoice
    when 'invoice' then exists (
      select 1 from public.invoices i
       where i.workspace_id = p_workspace_id and i.credit_of_invoice_id is null
         and not coalesce(public.is_sample_record('members', i.member_id), false))
    when 'membership_fee' then exists (
      select 1 from public.invoices i cross join lateral jsonb_array_elements(i.lines) l
       where i.workspace_id = p_workspace_id and i.credit_of_invoice_id is null and i.member_id is not null
         and l ->> 'kind' = 'subscription' and (l ->> 'amount_cents')::bigint > 0
         and not coalesce(public.is_sample_record('members', i.member_id), false))
    when 'place_booking' then exists (
      select 1 from jsonb_array_elements(p_steps) s where s ->> 'step' = 'first_booking' and s ->> 'state' = 'ready')
    when 'class_booking' then public.setup_session_booked(p_workspace_id, false)
    when 'appointment' then public.setup_session_booked(p_workspace_id, true)
    else false end
$function$
