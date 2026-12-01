-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.federation_inbox_accept(p_method text, p_path text, p_headers jsonb, p_body_b64 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_raw bytea;
  v_verified jsonb;
  v_body jsonb;
  v_receipt public.federation_inbox_receipts;
  v_outcome text;
begin
  if p_method is distinct from 'POST' or p_path is distinct from '/federation-inbox' then
    return jsonb_build_object('outcome', 'malformed');
  end if;
  begin
    v_raw := decode(p_body_b64, 'base64');
  exception when others then
    return jsonb_build_object('outcome', 'malformed');
  end;
  if coalesce(octet_length(v_raw), 0) not between 1 and 16384 then
    return jsonb_build_object('outcome', 'malformed');
  end if;
  v_verified := public.federation_verify(p_method, p_path, p_headers, v_raw);
  if v_verified->>'outcome' <> 'verified' then
    return jsonb_build_object('outcome', v_verified->>'outcome');
  end if;
  perform pg_advisory_xact_lock(hashtextextended(
    'federation_inbox:' || (v_verified->>'source') || ':' || (v_verified->>'event'), 2562));
  select * into v_receipt from public.federation_inbox_receipts
   where source_installation_id = (v_verified->>'source')::uuid
     and event_id = (v_verified->>'event')::uuid;
  if v_receipt.event_id is not null then
    if v_receipt.body_digest = v_verified->>'digest' then
      return jsonb_build_object('outcome', 'duplicate', 'first_outcome', v_receipt.outcome);
    end if;
    return jsonb_build_object('outcome', 'event_conflict');
  end if;
  begin
    v_body := convert_from(v_raw, 'UTF8')::jsonb;
  exception when others then
    v_outcome := 'malformed';
  end;
  if v_outcome is null and jsonb_typeof(v_body) = 'object' then
    if v_verified->>'purpose' = 'identity_status' then
      v_outcome := public.identity_status_apply(v_body, (v_verified->>'source')::uuid,
        (v_verified->>'event')::uuid, (v_verified->>'timestamp')::bigint);
    elsif v_verified->>'purpose' = 'membership_fact' then
      if v_body->>'kind' = 'membership_snapshot' then
        v_outcome := public.membership_snapshot_apply(v_body, (v_verified->>'source')::uuid,
          (v_verified->>'event')::uuid, (v_verified->>'timestamp')::bigint);
      else
        v_outcome := public.membership_fact_apply(v_body, (v_verified->>'source')::uuid,
          (v_verified->>'event')::uuid, (v_verified->>'timestamp')::bigint);
      end if;
    end if;
  end if;
  v_outcome := coalesce(v_outcome, 'malformed');
  insert into public.federation_inbox_receipts
    (source_installation_id, event_id, purpose, body_digest, outcome)
  values ((v_verified->>'source')::uuid, (v_verified->>'event')::uuid,
          v_verified->>'purpose', v_verified->>'digest', v_outcome);
  return jsonb_build_object('outcome', v_outcome);
end;
$function$
