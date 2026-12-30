-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_answer(p_id uuid, p_state text, p_fingerprint text, p_content jsonb)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r public.remote_orders;
begin
  select * into r from public.remote_orders o where o.id = p_id for update;
  if r.id is null then
    return 'unknown_order';
  elsif r.fingerprint = p_fingerprint and r.state = p_state then
    return 'applied';
  elsif r.fingerprint is distinct from p_fingerprint or r.state not in ('sending', 'received', 'withdrawing') then
    perform public.remote_order_check(r.id, case when r.fingerprint is distinct from p_fingerprint then 'terms_differ' else 'answer_does_not_fit' end);
    return 'order_differs';
  end if;
  update public.remote_orders o set state = p_state, acted_by = null, acted_at = public.business_now(o.workspace_id), answer = coalesce(o.answer, '{}') || case p_state
      when 'declined' then jsonb_build_object('reason', left(coalesce(p_content ->> 'reason', ''), 300))
      -- only what this server knows how to show is kept of another server's words
      else jsonb_build_object('lines', coalesce((select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', left(e ->> 'id', 40), 'choice', left(e ->> 'choice', 20),
             'name', left(e ->> 'name', 300), 'variant', left(e ->> 'variant', 300), 'code', left(e ->> 'code', 200)))) from jsonb_path_query(p_content, 'lax $.lines[0 to 99]') e), '[]')) end
   where o.id = r.id;
  if p_state = 'declined' then
    perform public.remote_order_reopen(r.id);
  end if;
  return 'applied';
end;
$function$
