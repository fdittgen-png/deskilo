-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_settle_difference(p_workspace_id uuid, p_id uuid, p_take boolean, p_digest text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_own record;
  o public.interworkspace_orders;
  v_side text;
  v_change public.interworkspace_changes;
  f record;
begin
  perform public.interworkspace_request(p_request_id);
  perform public.interworkspace_writer(p_workspace_id);
  select * into v_own from public.interworkspace_own(p_workspace_id, p_id);
  o := v_own.found_order;
  v_side := case when p_take then case v_own.side when 'seller' then 'buyer' else 'seller' end else v_own.side end;
  select * into v_change from public.interworkspace_changes c where c.order_id = o.id and c.side = v_side
     and p_request_id = case when p_take then c.answered_request_id else c.request_id end;
  if v_change.id is not null then return public.interworkspace_told(p_workspace_id, o.id, v_change.id); end if;
  perform public.interworkspace_open(p_workspace_id, o);
  if (select s.state from public.interworkspace_sync(o) s) <> 'diverged' then
    raise exception 'the two documents do not differ, or a change waits' using errcode = 'DKQ20', detail = 'stale';
  end if;
  select * into f from public.interworkspace_firm(o, v_side);
  if p_take and public.interworkspace_seen(f.state, f.terms) is distinct from p_digest then
    raise exception 'the other document changed since it was read' using errcode = 'DKQ20', detail = 'stale';
  end if;
  if f.state = 'unstated' then
    raise exception 'the lines of the document cannot be handed over' using errcode = 'DKQ19', detail = 'document';
  elsif f.state not in ('stands', 'cancelled') then
    raise exception 'only a document that was sent or confirmed is handed over' using errcode = 'DKQ20', detail = 'not_open';
  end if;
  v_change := public.interworkspace_say(o, v_side, case f.state when 'cancelled' then 'cancel' else 'revise' end,
    case f.state when 'cancelled' then null else f.terms end, '', case when not p_take then v_own.me end, case when not p_take then p_request_id end);
  if p_take then return public.interworkspace_carry_out(p_workspace_id, o, v_change, v_own.me, p_request_id, false); end if;
  perform public.interworkspace_settle(o.id);
  perform public.interworkspace_take_over(o.id, v_change.id);
  return public.interworkspace_told(p_workspace_id, o.id, v_change.id);
end;
$function$
