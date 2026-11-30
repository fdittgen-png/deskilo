-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.claim_einvoice_dispatch_v1(p_id uuid, p_owner uuid, p_window_seconds integer, p_binding text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.invoice_transmissions;
begin
  if p_window_seconds is null or p_window_seconds <= 0 then
    raise exception 'a dispatch window is required' using errcode = '22023';
  end if;
  update public.invoice_transmissions set phase = 'uncertain'
    where id = p_id and phase = 'sent' and deadline < now();
  -- only a record that provably never dispatched (prepared) or whose
  -- failure proved no acceptance (failed) may be claimed
  update public.invoice_transmissions
    set phase = 'sent', owner_id = p_owner, generation = generation + 1,
        deadline = now() + make_interval(secs => p_window_seconds)
    where id = p_id and phase in ('prepared', 'failed')
      -- the claim is of the document and receiver the caller verified (0862)
      and (p_binding is null or binding_hash = p_binding)
    returning * into v_row;
  if found then
    return jsonb_build_object('claimed', true, 'phase', 'sent',
      'generation', v_row.generation);
  end if;
  select * into v_row from public.invoice_transmissions where id = p_id;
  if v_row.phase in ('prepared', 'failed') and p_binding is not null
     and v_row.binding_hash is distinct from p_binding then
    return jsonb_build_object('claimed', false, 'phase', v_row.phase, 'detail', 'binding_changed');
  end if;
  return jsonb_build_object('claimed', false, 'phase', v_row.phase,
    'external_id', v_row.external_id, 'detail', v_row.detail);
end;
$function$
