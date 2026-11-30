-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_einvoice_outcome_v1(p_id uuid, p_generation integer, p_owner uuid, p_phase text, p_external_id text, p_detail text, p_receipt jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_row public.invoice_transmissions;
begin
  if p_phase not in ('accepted', 'rejected', 'failed', 'uncertain') then
    raise exception 'invalid outcome phase' using errcode = '22023';
  end if;
  update public.invoice_transmissions
    set phase = p_phase, external_id = coalesce(p_external_id, ''),
        detail = coalesce(p_detail, ''),
        receipt = coalesce(p_receipt, '{}'::jsonb),
        receipt_at = case when coalesce(p_receipt, '{}'::jsonb)
          = '{}'::jsonb then receipt_at else now() end
    where id = p_id and generation = p_generation and owner_id = p_owner
      and phase in ('sent', 'uncertain')
    returning * into v_row;
  if not found then
    -- a stale or late writer: nothing changes
    return jsonb_build_object('recorded', false);
  end if;
  return jsonb_build_object('recorded', true, 'phase', v_row.phase);
end;
$function$
