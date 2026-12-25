-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_einvoice_lookup_v1(p_id uuid, p_phase text, p_external_id text, p_receipt jsonb, p_verdict jsonb, p_query_error text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_row public.invoice_transmissions;
begin
  if p_phase is not null and p_phase not in ('accepted', 'rejected') then
    raise exception 'invalid lookup phase' using errcode = '22023';
  end if;
  update public.invoice_transmissions set
      phase = coalesce(p_phase, phase),
      external_id = case when p_phase is null then external_id
        else coalesce(nullif(p_external_id, ''), external_id) end,
      receipt = case when p_receipt is null then receipt
        when phase = 'accepted' and receipt <> '{}'::jsonb
          then receipt || jsonb_strip_nulls(jsonb_build_object('acknowledgement', p_receipt -> 'acknowledgement'))
        else p_receipt end,
      receipt_at = case when p_receipt is null
          or (phase = 'accepted' and receipt <> '{}'::jsonb) then receipt_at
        else now() end,
      verdict = coalesce(p_verdict, verdict),
      query_error = coalesce(p_query_error, '')
    where id = p_id
      and ((p_phase is null and phase in ('accepted', 'uncertain'))
        or (p_phase is not null and phase = 'uncertain'))
    returning * into v_row;
  if not found then return jsonb_build_object('recorded', false); end if;
  return jsonb_build_object('recorded', true, 'phase', v_row.phase);
end;
$function$
