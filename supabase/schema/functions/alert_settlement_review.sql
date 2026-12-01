-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.alert_settlement_review(p_review_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_review public.provider_settlement_reviews;
  v_owner uuid;
  v_told integer;
begin
  select * into v_review from public.provider_settlement_reviews where id = p_review_id;
  if v_review.id is null then return 0; end if;
  select m.id into v_owner from public.members m
   where m.workspace_id = v_review.workspace_id and m.is_owner and m.status = 'active'
   order by m.id limit 1;
  if v_owner is null then return 0; end if;
  with told as (
    insert into public.events
      (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    select v_review.workspace_id, 'settlement_review', 'created', v_owner, h.id,
           jsonb_build_object('review_id', v_review.id, 'provider', v_review.provider,
                              'settlement_id', v_review.settlement_id, 'reason', v_review.reason),
           'applied'
      from public.members h
     where h.workspace_id = v_review.workspace_id and h.status = 'active'
       and public.member_has_permission(h.id, 'viewFinances')
    returning 1)
  select count(*) into v_told from told;
  return v_told;
end;
$function$
