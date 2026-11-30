-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.acknowledge_readiness_section(p_workspace_id uuid, p_section text)
 RETURNS readiness_acknowledgements
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sec jsonb;
  v public.readiness_acknowledgements;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only someone who configures this workspace sets a section aside'
      using errcode = '42501';
  end if;
  select e into v_sec from jsonb_array_elements(public.workspace_readiness(p_workspace_id)) e
   where e->>'section' = p_section limit 1;
  if v_sec is null then
    raise exception 'this workspace has no readiness section %', coalesce(p_section, '(none)')
      using errcode = '22023';
  end if;
  if coalesce((v_sec->>'required')::boolean, false) then
    raise exception 'a required section cannot be set aside for later: it has to be set up'
      using errcode = '22023';
  end if;
  if v_sec->>'state' in ('ready', 'not_applicable') then
    raise exception 'this section has nothing left to set aside' using errcode = '22023';
  end if;
  insert into public.readiness_acknowledgements (workspace_id, user_id, section, material_revision)
  values (p_workspace_id, auth.uid(), p_section, public.readiness_section_revision(v_sec))
  on conflict on constraint readiness_acknowledgements_key do update
    set material_revision = excluded.material_revision, acknowledged_at = now()
  returning * into v;
  return v;
end;
$function$
