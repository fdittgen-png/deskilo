-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.refuse_counterpart_change_v1(p_workspace_id uuid, p_change_id uuid, p_number integer, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_got record;
  c public.interworkspace_changes;
  v_reason text := btrim(coalesce(p_reason, ''));
begin
  perform public.interworkspace_person(p_request_id);
  select * into v_got from public.interworkspace_asked(p_workspace_id, p_change_id, p_number);
  c := v_got.found_change;
  if char_length(v_reason) not between 1 and 500 then
    raise exception 'refusing a change needs a reason' using errcode = 'DKQ06', detail = 'reason';
  end if;
  if c.state = 'refused' and c.answered_request_id = p_request_id then
    return public.interworkspace_told(p_workspace_id, (v_got.found_order).id, c.id);
  end if;
  if c.state <> 'pending' then raise exception 'the change was answered' using errcode = 'DKQ20', detail = 'answered'; end if;
  if not public.interworkspace_stands(v_got.found_order) then
    raise exception 'the link of the order has ended' using errcode = 'DKQ22', detail = 'no_link';
  end if;
  update public.interworkspace_changes x set state = 'refused', answer_reason = v_reason, answered_by = v_got.me, answered_at = now(),
    answered_request_id = p_request_id where x.id = c.id;
  perform public.interworkspace_settle(c.order_id);
  return public.interworkspace_told(p_workspace_id, c.order_id, c.id);
end;
$function$
