-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_credential_change(p_workspace_id uuid, p_area text, p_provider text, p_keys text[], p_change text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor uuid;
  v_owner uuid;
begin
  if p_area not in ('payment', 'einvoice') or p_change not in ('set', 'replace', 'clear') then
    raise exception 'unknown credential change % %', p_area, p_change using errcode = '22023';
  end if;
  select m.id into v_actor from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  select m.id into v_owner from public.members m
   where m.workspace_id = p_workspace_id and m.is_owner and m.status = 'active'
   order by m.joined_at, m.id limit 1;
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (p_workspace_id, 'credential_change', 'modified',
    coalesce(v_actor, v_owner), coalesce(v_owner, v_actor),
    jsonb_build_object(
      'area', p_area,
      'provider', coalesce(p_provider, ''),
      'change', p_change,
      'keys', to_jsonb(coalesce((select array_agg(k order by k) from unnest(p_keys) k), '{}'::text[]))),
    'applied');
end;
$function$
