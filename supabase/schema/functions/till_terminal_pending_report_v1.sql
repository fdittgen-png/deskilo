-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_pending_report_v1(p_device_id uuid, p_secret text, p_pending jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_hash text;
  v_row public.till_terminals;
  v_pending jsonb;
begin
  if p_device_id is null or coalesce(p_secret, '') !~ '^[0-9a-fA-F]{64}$' then
    return jsonb_build_object('ok', false, 'reason', 'pair_proof_invalid');
  end if;
  v_hash := encode(extensions.digest(decode(lower(p_secret), 'hex'), 'sha256'), 'hex');
  select * into v_row from public.till_terminals
   where device_id = p_device_id and secret_hash = v_hash and status <> 'revoked'
   order by (status = 'paired') desc, claimed_at desc
   limit 1 for update;
  if v_row.id is null then
    return jsonb_build_object('ok', false, 'reason', 'pair_proof_invalid');
  end if;
  if p_pending is not null and jsonb_typeof(p_pending) <> 'null' then
    if jsonb_typeof(p_pending) <> 'object'
       or coalesce(p_pending ->> 'request_id', '') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
       or coalesce(p_pending ->> 'receipt_id', '') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
       or coalesce(p_pending ->> 'amount_minor', '') !~ '^(0|-?[1-9][0-9]{0,17})$'
       or coalesce(p_pending ->> 'currency', '') !~ '^[A-Z]{3}$' then
      return jsonb_build_object('ok', false, 'reason', 'protocol_unsupported');
    end if;
    v_pending := jsonb_build_object('request_id', p_pending ->> 'request_id', 'receipt_id', p_pending ->> 'receipt_id',
                                    'amount_minor', p_pending ->> 'amount_minor', 'currency', p_pending ->> 'currency');
  end if;
  update public.till_terminals
     set pending_payment = v_pending,
         pending_since = case when v_pending is null then null
                              when pending_payment ->> 'request_id' = v_pending ->> 'request_id' then pending_since
                              else now() end,
         last_seen_at = now()
   where id = v_row.id;
  return jsonb_build_object('ok', true);
end;
$function$
