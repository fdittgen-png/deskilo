-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_invoice_writeoff(p_invoice_id uuid, p_reason text DEFAULT ''::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_invoice public.invoices;
  v_match public.invoice_matches;
  v_actor public.members;
  v_id uuid;
begin
  select * into v_invoice from public.invoices where id = p_invoice_id;
  if v_invoice.id is null then perform public.refuse('DKN04', null, 'unknown invoice'); end if;
  -- #816 — the same permission as every other invoicing act; the
  -- message the client already maps.
  begin
    v_actor := public.issuing_member(v_invoice.workspace_id);
  exception when raise_exception then
    raise exception 'only admins may cancel outstanding amounts' using errcode = 'DKN01';
  end;
  -- before the match is read: the first payment that waits is a match that is not confirmed
  perform public.invoice_writeoff_waiting_refused(p_invoice_id);
  select * into v_match from public.invoice_matches
    where invoice_id = p_invoice_id;
  if v_match.invoice_id is null or v_match.status <> 'confirmed'
     or v_match.resolution <> 'under_accepted' then
    perform public.refuse('DKI06', '{"reason": "not_part_paid"}'::jsonb, 'no partially paid match to write off');
  end if;
  if v_match.writeoff_at is not null then
    perform public.refuse('DKI06', '{"reason": "given_up"}'::jsonb, 'remainder already cancelled');
  end if;
  if public.invoice_still_due_cents(p_invoice_id) <= 0 then
    raise exception 'nothing is due on this invoice' using errcode = 'DKI06';
  end if;
  if exists (select 1 from public.events
              where type = 'invoice_writeoff' and status = 'pending'
                and (payload->>'invoice_id')::uuid = p_invoice_id) then
    perform public.refuse('DKI06', '{"reason": "asked"}'::jsonb, 'write-off already requested');
  end if;
  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id,
     payload, status)
  values (
    v_invoice.workspace_id, 'invoice_writeoff', 'submitted',
    v_actor.id, v_invoice.member_id,
    jsonb_build_object(
      'invoice_id', v_invoice.id,
      'number', v_invoice.number,
      'amount_cents', public.invoice_still_due_cents(p_invoice_id),
      'reason', left(coalesce(p_reason, ''), 300)
    ),
    'pending'
  )
  returning id into v_id;
  return v_id;
end;
$function$
