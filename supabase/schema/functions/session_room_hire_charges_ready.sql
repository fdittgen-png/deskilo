-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_charges_ready(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- a practitioner linked to another customer since is invoiced there; one no longer linked, where they were
  update public.session_room_hire_charges c set customer_member_id = b.member_id
    from public.session_room_hires h, public.session_practitioner_billing_customers b
   where c.workspace_id = p_workspace_id and c.invoice_id is null and h.reservation_id = c.reservation_id
     and h.superseded_at is null and b.practitioner_id = h.practitioner_id and c.customer_member_id is distinct from b.member_id;
  update public.session_room_hire_charges c set held_reason = n.reason
    from (select x.id, case when x.customer_member_id is null then 'unknown_subject'
                            when x.currency <> w.currency_code then 'currency'
                            when coalesce(x.service_id, public.session_room_hire_service(x.workspace_id)) is null then 'no_hire_service'
                            -- put right since; what the invoice itself lacked stays until it is tried again
                            when x.held_reason not in ('unknown_subject', 'currency', 'no_hire_service') then x.held_reason
                       end as reason
            from public.session_room_hire_charges x join public.workspaces w on w.id = x.workspace_id
           where x.workspace_id = p_workspace_id and x.invoice_id is null) n
   where c.id = n.id and c.held_reason is distinct from n.reason;
end;
$function$
