-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_place_invoice_back(p_workspace_id uuid, p_booking_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_invoice public.invoices;
  v_actor public.members;
begin
  select i.* into v_invoice from public.session_bookings b join public.invoices i on i.id = b.paid_ref
    join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
    left join public.session_rule_versions r
      on r.workspace_id = b.workspace_id and r.service_id = s.service_id and r.version = b.rule_version
   where b.workspace_id = p_workspace_id and b.id = p_booking_id and b.paid_kind = 'invoice' and i.voided_at is null
     and case b.state
           when 'cancelled' then b.cancelled_side is distinct from 'person'
             or (b.cancelled_at < s.starts_at
                 and (not coalesce(b.cancelled_late, false) or coalesce(r.rules ->> 'late_cost', 'credit') = 'nothing'))
           when 'no_show' then coalesce(r.rules ->> 'no_show_cost', 'credit') = 'nothing'
           else false end;
  if v_invoice.id is null or (public.session_place_paid_by(p_booking_id) ->> 'credited')::boolean then
    return jsonb_build_object('given_back', false);
  end if;
  select * into v_actor from public.members m where m.id = v_invoice.issuer_member_id;
  begin
    return jsonb_build_object('given_back', true, 'credit_note_id',
      public.invoice_credit_note_whole_core(p_workspace_id, v_invoice.id, v_actor,
                                            md5('place_invoice_back:' || v_invoice.id::text)::uuid));
  exception when raise_exception or integrity_constraint_violation or data_exception or sqlstate 'DKI01' or sqlstate 'DKI03'
              or sqlstate 'DKI04' then
    return jsonb_build_object('given_back', false, 'credit_open', true);
  end;
end;
$function$
