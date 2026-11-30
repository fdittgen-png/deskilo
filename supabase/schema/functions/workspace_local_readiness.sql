-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_local_readiness(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  w public.workspaces;
  v_out jsonb := '[]'::jsonb;
  v_slot jsonb;
  v_filled boolean;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only someone who configures this workspace sees what it lacks';
  end if;
  select * into w from public.workspaces where id = p_workspace_id;
  for v_slot in select value from jsonb_array_elements(public.template_local_slot_catalogue()) loop
    if not public.feature_effective(p_workspace_id, v_slot->>'feature') then
      continue;
    end if;
    v_filled := case v_slot->>'slot'
      when 'legal_identity' then coalesce(trim(w.legal_id), '') <> ''
                             and (coalesce(trim(w.street), '') <> '' or coalesce(trim(w.address), '') <> '')
      when 'payment_details' then exists (
        select 1 from jsonb_each_text(coalesce(w.payment_instructions, '{}'::jsonb)) e where trim(e.value) <> '')
      when 'payment_provider' then exists (select 1 from public.payment_credentials c where c.workspace_id = p_workspace_id)
      when 'einvoice_platform' then exists (select 1 from public.einvoice_credentials c where c.workspace_id = p_workspace_id)
      when 'site' then exists (select 1 from public.sites s where s.workspace_id = p_workspace_id)
      else false end;
    v_out := v_out || (v_slot || jsonb_build_object('filled', v_filled));
  end loop;
  return v_out;
end;
$function$
