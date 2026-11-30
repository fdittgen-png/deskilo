-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_assets_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if not exists (select 1 from public.members m
                  where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active') then
    raise exception 'not an active member';
  end if;
  if not public.feature_effective(p_workspace_id, 'assetRegister') then
    raise exception 'the equipment register is switched off in this space';
  end if;
  if not (public.has_permission(p_workspace_id, 'viewFinances')
          or public.has_permission(p_workspace_id, 'manageBilling')
          or public.has_permission(p_workspace_id, 'managePurchases')) then
    raise exception 'you may not read the equipment register';
  end if;
  return jsonb_build_object('assets', coalesce((
    select jsonb_agg(public.workspace_asset_json(a) order by a.asset_number)
      from public.workspace_assets a where a.workspace_id = p_workspace_id), '[]'::jsonb));
end;
$function$
