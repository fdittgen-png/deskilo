-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reverse_commitment_match_v1(p_workspace_id uuid, p_match_id uuid, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  x public.purchase_commitment_matches;
  v_id uuid;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select mem.id into v_me from public.members mem
   where mem.workspace_id = p_workspace_id and mem.user_id = auth.uid() and mem.status = 'active';
  if v_me is null then raise exception 'not an active member'; end if;
  if not public.has_permission(p_workspace_id, 'managePurchases') then
    raise exception 'you may not link supplier bills';
  end if;
  if btrim(coalesce(p_reason, '')) = '' then raise exception 'state why the match is reversed'; end if;
  v_digest := md5(v_me::text || p_match_id::text || btrim(p_reason));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'commitment_reverse', v_digest);
  if v_done is not null then return v_done; end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));

  select * into x from public.purchase_commitment_matches
   where id = p_match_id and workspace_id = p_workspace_id;
  if x.id is null then raise exception 'unknown match'; end if;
  if x.kind not in ('match', 'variance') then raise exception 'only a match is reversed'; end if;
  if exists (select 1 from public.purchase_commitment_matches r where r.original_match_id = x.id) then
    raise exception 'this match is already reversed';
  end if;
  insert into public.purchase_commitment_matches
    (workspace_id, occurrence_id, purchase_id, purchase_line_id, kind, allocated_cents, currency,
     original_match_id, reason, request_id, actor_member_id)
  values (x.workspace_id, x.occurrence_id, x.purchase_id, x.purchase_line_id, 'reversal', -x.allocated_cents,
          x.currency, x.id, left(btrim(p_reason), 300), p_request_id, v_me)
  returning id into v_id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'commitment_reverse', v_digest,
    jsonb_build_object('reversal_id', v_id, 'match_id', x.id));
end;
$function$
