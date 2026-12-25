-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_delivery_unreadable_v1(p_delivery_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_doc public.einvoice_deliveries := public.einvoice_delivery_open_to_file(p_delivery_id);
begin
  if p_reason is null
     or p_reason not in ('not_xml', 'unsupported_root', 'missing_field', 'unknown_currency', 'too_many_decimals') then
    raise exception 'unknown reason' using errcode = 'DK409';
  end if;
  if v_doc.state = 'waiting' then
    v_doc.state := 'unreadable'; v_doc.reason := p_reason;
    update public.einvoice_deliveries set state = v_doc.state, reason = v_doc.reason where id = v_doc.id;
  end if;
  return jsonb_build_object('state', v_doc.state, 'reason', v_doc.reason, 'inbox_id', v_doc.inbox_id);
end;
$function$
