-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mark_settlement_review_handled_v1(p_review_id uuid, p_note text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_review public.provider_settlement_reviews;
  v_note text := btrim(coalesce(p_note, ''));
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  select * into v_review from public.provider_settlement_reviews where id = p_review_id for update;
  if v_review.id is null or not public.has_permission(v_review.workspace_id, 'manageBilling') then
    raise exception 'unknown review' using errcode = '42501';
  end if;
  if length(v_note) not between 1 and 1000 then
    raise exception 'a note of 1 to 1000 characters is required' using errcode = '22023';
  end if;
  if v_review.handled_at is not null then
    return jsonb_build_object('handled', false, 'handled_at', v_review.handled_at);
  end if;
  update public.provider_settlement_reviews
     set handled_at = public.business_now(v_review.workspace_id), handled_by = auth.uid(), handled_note = v_note
   where id = p_review_id;
  return jsonb_build_object('handled', true);
end;
$function$
