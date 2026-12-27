-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_charge_code_v1(p_workspace_id uuid, p_request_id uuid, p_code jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_uuid constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  v_whole constant text := '^[1-9][0-9]{0,9}$';
  v_key text;
  v_wrong text;
  v_id text := p_code ->> 'id';
  v_code text := btrim(coalesce(p_code ->> 'code', ''));
  v_label text := btrim(coalesce(p_code ->> 'label', ''));
  v_mode text := coalesce(p_code ->> 'vat_mode', 'follow');
  v_rate text := nullif(p_code ->> 'vat_rate_id', '');
  v_auto text := coalesce(p_code ->> 'auto', 'none');
  v_with text := p_code ->> 'vat_with';
  v_amount text := p_code ->> 'amount_minor';
  v_free text := p_code ->> 'free_from_minor';
  v_digest text;
  v_done jsonb;
  v_row public.charge_codes;
begin
  perform public.command_actor(p_workspace_id, 'workspaceSettings', 'deliveryCharges',
                               'not allowed to maintain the charge codes', 'the delivery charges are off');
  if p_code is null or jsonb_typeof(p_code) <> 'object' then
    raise exception 'a charge code is an object of named fields' using errcode = 'DKQ06', detail = 'charge_code';
  end if;
  for v_key in select jsonb_object_keys(p_code) loop
    if v_key not in ('id', 'revision', 'code', 'label', 'vat_mode', 'vat_rate_id', 'auto', 'amount_minor',
                     'free_from_minor', 'active', 'vat_with') then
      raise exception 'a charge code has no such field' using errcode = 'DKQ06', detail = v_key;
    end if;
  end loop;
  v_digest := md5(p_workspace_id::text || '|' || p_code::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'charge_code_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if v_id is not null then
    -- a text that is no id names no code of the business
    if v_id ~ v_uuid then
      select * into v_row from public.charge_codes c where c.id = v_id::uuid and c.workspace_id = p_workspace_id for update;
    end if;
    if v_row.id is null then raise exception 'unknown charge code' using errcode = 'DKQ01'; end if;
    if v_row.revision::text is distinct from (p_code ->> 'revision') then
      raise exception 'the charge code changed since it was read' using errcode = 'DKQ02', detail = v_row.revision::text;
    end if;
  end if;
  -- an app that does not know the choice leaves it as it stands; a code that follows the goods has none
  v_with := coalesce(v_with, case when v_mode = 'own_rate' then v_row.vat_with end, 'goods');
  v_wrong := case
    when char_length(v_code) not between 1 and 20 then 'code'
    when v_row.id is not null and v_code <> v_row.code then 'code_fixed'
    when char_length(v_label) not between 1 and 80 then 'label'
    when v_mode not in ('follow', 'own_rate') then 'vat_mode'
    when (v_mode = 'own_rate') <> (v_rate is not null) then 'vat_rate_id'
    when v_rate !~ v_uuid then 'vat_rate_id'
    when v_with not in ('goods', 'service') or (v_with = 'service' and v_mode <> 'own_rate') then 'vat_with'
    when v_auto not in ('none', 'per_order') then 'auto'
    when v_amount !~ v_whole or (v_amount is null and v_auto = 'per_order') then 'amount_minor'
    when v_free !~ v_whole then 'free_from_minor'
    when coalesce(jsonb_typeof(p_code -> 'active'), 'boolean') <> 'boolean' then 'active' end;
  -- the two amounts are read as numbers only once they are known to be whole ones
  if v_wrong is null then
    v_wrong := case when v_amount::bigint > 2000000000 then 'amount_minor'
                    when v_free::bigint > 2000000000 then 'free_from_minor' end;
  end if;
  -- the rate a code has may stay after it was switched off; another one is an active rate of the business
  if v_wrong is null and v_rate is not null and v_rate::uuid is distinct from v_row.vat_rate_id
     and not exists (select 1 from public.vat_rates r where r.id = v_rate::uuid and r.workspace_id = p_workspace_id and r.active) then
    v_wrong := 'vat_rate_id';
  end if;
  if v_wrong is not null then
    raise exception 'the charge code is not complete' using errcode = 'DKQ06', detail = v_wrong;
  end if;
  -- the unique index decides, so two codes made at the same moment cannot both have the word
  begin
    if v_row.id is null then
      insert into public.charge_codes (workspace_id, code, label, vat_mode, vat_rate_id, vat_with, auto, amount_minor, free_from_minor, active)
      values (p_workspace_id, v_code, v_label, v_mode, v_rate::uuid, v_with, v_auto, v_amount::bigint, v_free::bigint,
              coalesce((p_code ->> 'active')::boolean, true))
      returning * into v_row;
    else
      update public.charge_codes
         set label = v_label, vat_mode = v_mode, vat_rate_id = v_rate::uuid, vat_with = v_with, auto = v_auto, amount_minor = v_amount::bigint,
             free_from_minor = v_free::bigint, active = coalesce((p_code ->> 'active')::boolean, true), revision = revision + 1
       where id = v_row.id
      returning * into v_row;
    end if;
  exception when unique_violation then
    raise exception 'another charge has this code' using errcode = 'DKQ06', detail = 'code_taken';
  end;
  return public.request_finish(p_workspace_id, p_request_id, 'charge_code_save', v_digest, public.charge_code_json(v_row));
end;
$function$
