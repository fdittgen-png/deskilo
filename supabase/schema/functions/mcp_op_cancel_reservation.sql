-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_cancel_reservation(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v uuid;
  v_refusal jsonb;
  v_args jsonb := p_args;
  v_invoice text;
  v_told text;
begin
  -- a place rented out: told before the person is asked about its invoice, which they could not act on
  perform public.rental_kept_refuse() from public.reservations r
    where r.id = public.mcp_uuid_arg(p_args, 'reservation_id') and r.workspace_id = c.workspace_id
      and r.member_id = c.member_id and r.status in ('reserved', 'checked_in') and public.rental_kept_from_caller(r);
  -- the invoice this booking's rent stands on, read for the person's own booking alone
  select i.number into v_invoice
    from public.reservations r
    join public.reservation_charges ch on ch.reservation_id = r.id
    join public.invoices i on i.id = ch.invoice_id
   where r.id = public.mcp_uuid_arg(p_args, 'reservation_id') and r.workspace_id = c.workspace_id
     and r.member_id = c.member_id and r.status in ('reserved', 'checked_in')
   order by ch.id limit 1;
  if v_invoice is not null then
    -- the state this answer names holds the invoice too, so only an assistant that read the answer can send it back
    v_told := md5(public.mcp_reservation_digest(public.mcp_uuid_arg(p_args, 'reservation_id')) || '|' || v_invoice);
    if p_args->>'expected_state' is distinct from v_told then
      return public.mcp_outcome('conflict',
        public.mcp_reservation_view(public.mcp_uuid_arg(p_args, 'reservation_id')) || jsonb_build_object(
          'state_digest', v_told,
          'reason', 'Nothing is cancelled yet: the rent of this booking stands on invoice ' || v_invoice
            || ', and cancelling leaves that invoice as it is. Tell the person. If they still want it, send the same '
            || 'with a new request_id and expected_state set to the state_digest of this answer.'),
        'refused');
    end if;
    v_args := p_args - 'expected_state';
  end if;
  select o.reservation_id, o.refusal into v, v_refusal from public.mcp_own_reservation(c, v_args) o;
  if v_refusal is not null then return v_refusal; end if;
  perform public.cancel_reservation(v);
  return public.mcp_reservation_outcome('completed', v);
end;
$function$
