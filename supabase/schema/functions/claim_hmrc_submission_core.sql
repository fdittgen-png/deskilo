-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.claim_hmrc_submission_core(p_declaration_id uuid, p_holder text, p_seconds integer, p_boxes_sha256 text, p_recovery_marker text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  s public.hmrc_submissions;
  v_ws uuid;
  v_inserted uuid;
  v_until timestamptz;
begin
  if char_length(btrim(coalesce(p_holder, ''))) not between 8 and 100 then
    raise exception 'a claim holder is 8 to 100 characters' using errcode = '22023';
  end if;
  if coalesce(p_boxes_sha256, '') !~ '^[0-9a-f]{64}$' then
    raise exception 'the digest of the submitted figures is required' using errcode = '22023';
  end if;
  select workspace_id into v_ws from public.vat_declarations where id = p_declaration_id;
  if v_ws is null then raise exception 'unknown declaration' using errcode = 'P0002'; end if;
  insert into public.hmrc_submissions (declaration_id, workspace_id, boxes_sha256, state, holder, claim_until)
    values (p_declaration_id, v_ws, p_boxes_sha256, 'in_flight', p_holder, clock_timestamp())
    on conflict (declaration_id) do nothing returning declaration_id into v_inserted;
  if v_inserted is not null then
    update public.hmrc_submissions
       set claim_until = clock_timestamp() + make_interval(secs => least(greatest(coalesce(p_seconds, 30), 5), 120))
     where declaration_id = p_declaration_id;
    return jsonb_build_object('claimed', true);
  end if;
  select * into s from public.hmrc_submissions where declaration_id = p_declaration_id for update;
  if not found then return jsonb_build_object('claimed', false, 'state', 'in_flight'); end if;
  if s.state = 'accepted' and s.boxes_sha256 <> p_boxes_sha256 then
    return jsonb_build_object('claimed', false, 'state', 'accepted_for_other_figures');
  end if;
  if s.state = 'accepted' then
    return jsonb_build_object('claimed', false, 'state', 'accepted',
      'form_bundle_number', s.form_bundle_number, 'processing_date', s.processing_date,
      'charge_ref_number', s.charge_ref_number);
  end if;
  if s.state = 'in_flight' and s.claim_until > clock_timestamp() then
    return jsonb_build_object('claimed', false, 'state', 'in_flight');
  end if;
  if p_recovery_marker is distinct from encode(sha256(convert_to('hmrc-recovery-v1|' || s.declaration_id::text || '|' || s.holder || '|' || s.recovery_marker::text, 'UTF8')), 'hex') or s.holder = p_holder then
    return jsonb_build_object('claimed', false, 'state', 'unconfirmed');
  end if;
  v_until := clock_timestamp() + make_interval(secs => least(greatest(coalesce(p_seconds, 30), 5), 120));
  update public.hmrc_submissions set state = 'in_flight', holder = p_holder, claim_until = v_until,
         boxes_sha256 = p_boxes_sha256, recovery_marker = gen_random_uuid()
   where declaration_id = p_declaration_id;
  return jsonb_build_object('claimed', true);
end;
$function$
