-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_workspace_settings(p_workspace_id uuid, p_expected_modified timestamp with time zone, p_settings jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_row public.workspaces;
  v_templates jsonb;
  v_same boolean;
begin
  if auth.uid() is null then
    raise exception 'not authenticated' using errcode = 'P0001';
  end if;
  if jsonb_typeof(p_settings) is distinct from 'object' then
    raise exception 'workspace settings are an object' using errcode = 'P0001';
  end if;
  if p_settings ? 'invitation_templates' then
    select coalesce(jsonb_object_agg(e.key, btrim(e.value)), '{}'::jsonb)
      into v_templates
      from jsonb_each_text(coalesce(p_settings->'invitation_templates', '{}'::jsonb)) e
     where btrim(e.value) <> '';
  end if;

  select * into v_row from public.workspaces where id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'only the owner and co-owners change the workspace settings' using errcode = 'P0001';
  end if;

  if p_expected_modified is not null
     and v_row.modified_datetime is distinct from p_expected_modified then
    v_same :=
          v_row.country_code = coalesce(upper(p_settings->>'country_code'), v_row.country_code)
      and v_row.currency_code = coalesce(upper(p_settings->>'currency_code'), v_row.currency_code)
      and v_row.timezone = coalesce(p_settings->>'timezone', v_row.timezone)
      and coalesce(v_row.whatsapp_group, '') = coalesce(btrim(p_settings->>'whatsapp_group'), v_row.whatsapp_group, '')
      and coalesce(v_row.address, '') = coalesce(btrim(p_settings->>'address'), v_row.address, '')
      and coalesce(v_row.default_locale, '') = coalesce(btrim(p_settings->>'default_locale'), v_row.default_locale, '')
      and v_row.desk_opacity = coalesce((p_settings->>'desk_opacity')::int, v_row.desk_opacity)
      and (not p_settings ? 'paper'
           or coalesce(v_row.paper, '') = coalesce(btrim(p_settings->>'paper'), ''))
      and (v_templates is null or coalesce(v_row.invitation_templates, '{}'::jsonb) = v_templates)
      and (not p_settings ? 'invitation_templates' or coalesce(v_row.invitation_template, '') = '')
      and (not p_settings ? 'new_member_defaults'
           or coalesce(v_row.billing_rules, '{}'::jsonb)->'new_member_defaults' = p_settings->'new_member_defaults');
    if v_same then
      return jsonb_build_object('status', 'unchanged', 'workspace', to_jsonb(v_row));
    end if;
    raise exception using
      errcode = 'DK409',
      message = 'the workspace settings changed since they were opened';
  end if;

  -- the form is as fresh as the row: a link it sends is one its person chose, also when it stood here before (whatsapp_group_older_write)
  perform set_config('deskilo.whatsapp_page', case when p_expected_modified is null then '' else 'fresh' end, true);
  update public.workspaces set
    country_code = coalesce(upper(p_settings->>'country_code'), country_code),
    currency_code = coalesce(upper(p_settings->>'currency_code'), currency_code),
    timezone = coalesce(p_settings->>'timezone', timezone),
    whatsapp_group = coalesce(btrim(p_settings->>'whatsapp_group'), whatsapp_group),
    address = coalesce(btrim(p_settings->>'address'), address),
    default_locale = coalesce(btrim(p_settings->>'default_locale'), default_locale),
    desk_opacity = coalesce((p_settings->>'desk_opacity')::int, desk_opacity),
    -- #3852 -- absent keeps the paper; '' follows the country.
    paper = case when p_settings ? 'paper' then nullif(btrim(p_settings->>'paper'), '') else paper end,
    invitation_templates = coalesce(v_templates, invitation_templates),
    -- #486 — the per-language templates replace the legacy single one.
    invitation_template = case when v_templates is null then invitation_template else '' end
   where id = p_workspace_id
  returning * into v_row;
  perform set_config('deskilo.whatsapp_page', '', true);
  if v_row.id is null then
    raise exception 'only the owner and co-owners change the workspace settings' using errcode = 'P0001';
  end if;

  if p_settings ? 'new_member_defaults' then
    perform public.set_billing_rule(p_workspace_id, 'new_member_defaults',
      p_settings->'new_member_defaults');
    select * into v_row from public.workspaces where id = p_workspace_id;
  end if;

  return jsonb_build_object('status', 'saved', 'workspace', to_jsonb(v_row));
end $function$
