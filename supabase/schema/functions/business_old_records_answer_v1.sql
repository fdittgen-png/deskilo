-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_old_records_answer_v1(p_workspace_id uuid, p_yes boolean, p_name text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r public.business_old_records := public.business_old_records_take(p_workspace_id);
  v_now jsonb := public.business_old_records_v1(p_workspace_id);
begin
  if p_yes is null or (r.agreed_at is null and r.asks_at > now()) then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'not_asked'), 'the question has not come yet');
  end if;
  if p_yes and r.agreed_at is null then
    if btrim(coalesce(p_name, '')) <> btrim(v_now ->> 'name') then
      perform public.refuse('DKR27', jsonb_build_object('reason', 'name'), 'that is not the name of the business');
    end if;
    if not (v_now ->> 'file_ready')::boolean then
      perform public.refuse('DKR27', jsonb_build_object('reason', 'file_first'), 'save your file first, or say that you do not need it');
    end if;
    update public.business_old_records set agreed_at = now(), goes_at = now() + public.business_old_records_notice() where departure_id = r.departure_id;
    perform public.business_old_records_push(r.departure_id, 'goes');
  elsif not p_yes then
    update public.business_old_records set asks_at = public.business_old_records_after(now(), 1), told_at = null, agreed_at = null, goes_at = null,
           told_goes_at = null, file_lines = null, file_at = null, file_waived_at = null where departure_id = r.departure_id;
  end if;
  if p_yes is distinct from (r.agreed_at is not null) or not p_yes then
    perform public.business_move_note(case when p_yes then 'old_records_yes' else 'old_records_no' end, jsonb_build_object('business', v_now ->> 'name', 'owner', auth.uid()));
  end if;
  return public.business_old_records_v1(p_workspace_id);
end
$function$
