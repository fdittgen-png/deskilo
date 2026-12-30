-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_vies_check(p_member_id uuid, p_vat_id text, p_status text, p_consultation text, p_detail text, p_number_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.members;
  v_number public.customer_vat_numbers;
begin
  -- The service role carries no user: a signed-in caller never records.
  if auth.uid() is not null then
    raise exception 'only the vies-check function records a VIES answer' using errcode = 'DKN01';
  end if;
  if p_status not in ('valid', 'invalid', 'unavailable') then
    raise exception 'unknown VIES status' using errcode = 'DKU25';
  end if;
  perform set_config('deskilo.vies', 'record', true);
  if p_number_id is not null then
    update public.customer_vat_numbers n
       set vies_vat_id = left(btrim(coalesce(p_vat_id, '')), 40), vies_status = p_status,
           vies_consultation = left(btrim(coalesce(p_consultation, '')), 80), vies_checked_at = public.business_now(n.workspace_id),
           vies_detail = left(btrim(coalesce(p_detail, '')), 200)
     where n.id = p_number_id and n.member_id = p_member_id and n.vat_id = p_vat_id
    returning * into v_number;
    perform set_config('deskilo.vies', '', true);
    if v_number.id is null then raise exception 'this is no number of the customer any more' using errcode = 'DKU04'; end if;
    return jsonb_build_object('vat_id', v_number.vies_vat_id, 'status', v_number.vies_status, 'consultation', v_number.vies_consultation,
                              'checked_at', v_number.vies_checked_at, 'detail', v_number.vies_detail);
  end if;
  update public.members
     set vies_vat_id = left(btrim(coalesce(p_vat_id, '')), 40),
         vies_status = p_status,
         vies_consultation = left(btrim(coalesce(p_consultation, '')), 80),
         vies_checked_at = public.business_now(workspace_id),
         vies_detail = left(btrim(coalesce(p_detail, '')), 200)
   where id = p_member_id
  returning * into v_row;
  perform set_config('deskilo.vies', '', true);
  if v_row.id is null then raise exception 'unknown member' using errcode = 'DKU04'; end if;
  return jsonb_build_object(
    'vat_id', v_row.vies_vat_id, 'status', v_row.vies_status,
    'consultation', v_row.vies_consultation, 'checked_at', v_row.vies_checked_at,
    'detail', v_row.vies_detail);
end;
$function$
