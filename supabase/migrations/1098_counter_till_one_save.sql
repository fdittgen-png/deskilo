-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one command is added; the earlier save and the three setters stay for the apps that still call them)

-- #4631: a till is saved in one command. counter_till_save_v3 takes what counter_till_save_v2 takes (1084: the name,
-- the site, in use, the place it sells from) and, in p_settings, the notes and coins its drawer carries, what it offers
-- of the receipt and what opens its drawer -- the three that counter_till_denominations_set_v1 (0997),
-- counter_till_receipt_offer_set_v1 (1054) and counter_till_drawer_transport_set_v1 (1063) set one call each. A key of
-- p_settings that is absent leaves that setting as it is; a key set to null gives it back to the device (the drawer's
-- notes: an empty list is every current one of the currency). Every part is checked before anything is written, and
-- the whole is written in the command's one transaction: a refusal names the part and leaves the till as it was. A new
-- till takes its settings in the same command. The request id replays the first answer.

create or replace function public.counter_till_save_v3(p_workspace_id uuid, p_request_id uuid, p_till_id uuid, p_name text,
  p_site_id uuid, p_active boolean, p_selling_place_id uuid, p_settings jsonb default '{}'::jsonb)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_till public.counter_tills;
  v_result jsonb;
  v_settings jsonb := coalesce(p_settings, '{}'::jsonb);
  v_currency text;
  v_values bigint[];
  v_bad text;
  v_offer text;
  v_transport text;
begin
  v_me := public.counter_till_actor(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'manageSites') then
    raise exception 'not allowed to manage the tills' using errcode = 'DKN01';
  end if;
  if p_request_id is null or char_length(btrim(coalesce(p_name, ''))) not between 1 and 60 then
    perform public.refuse('DKL12', jsonb_build_object('reason', 'name'), 'a till has a name');
  end if;
  if p_site_id is not null and not exists (select 1 from public.sites s where s.id = p_site_id and s.workspace_id = p_workspace_id) then
    perform public.refuse('DKL12', jsonb_build_object('reason', 'site_unknown'), 'not a site of this business');
  end if;
  -- the place a till already has is saved as it was read, whatever became of the place since; a new one is a place that
  -- holds stock and is in use
  if p_selling_place_id is not null
     and not exists (select 1 from public.counter_tills t
                      where t.id = p_till_id and t.workspace_id = p_workspace_id and t.selling_place_id = p_selling_place_id)
     and not public.counter_selling_place_ok(p_workspace_id, p_selling_place_id) then
    perform public.refuse('DKL12', jsonb_build_object('reason', 'selling_place_unknown'), 'not a place this business can sell from');
  end if;
  -- the settings: each checked as its own setter checks it, before anything is written
  if jsonb_typeof(v_settings) <> 'object'
     or exists (select 1 from jsonb_object_keys(v_settings) k where k not in ('denominations', 'receipt_offer', 'drawer_transport')) then
    perform public.refuse('DKL02', jsonb_build_object('reason', 'settings'), 'a till''s settings are its notes and coins, its receipt and its drawer');
  end if;
  if v_settings <> '{}'::jsonb then
    perform public.command_actor(p_workspace_id, 'manageSites', 'counterTillSessions',
      'only who manages the sites sets up a till', 'till sessions are off in this business');
  end if;
  if v_settings ? 'denominations' then
    if jsonb_typeof(v_settings -> 'denominations') not in ('array', 'null')
       or exists (select 1 from jsonb_array_elements(coalesce(nullif(v_settings -> 'denominations', 'null'::jsonb), '[]'::jsonb)) e
                   where jsonb_typeof(e) <> 'number' or (e #>> '{}') !~ '^[0-9]{1,15}$') then
      perform public.refuse('DKL02', jsonb_build_object('reason', 'denomination'), 'a note or coin is a value in minor units');
    end if;
    select currency_code into v_currency from public.workspaces where id = p_workspace_id;
    select array_agg((e #>> '{}')::bigint) into v_values
      from jsonb_array_elements(coalesce(nullif(v_settings -> 'denominations', 'null'::jsonb), '[]'::jsonb)) e;
    select v::text into v_bad from unnest(coalesce(v_values, '{}')) v
     where not exists (select 1 from public.cash_denominations d where d.currency = v_currency and d.value_minor = v and d.withdrawn_on is null)
     limit 1;
    if v_bad is not null then
      perform public.refuse('DKL02', jsonb_build_object('reason', 'denomination', 'value', v_bad::bigint), 'a value the currency has no note or coin of');
    end if;
  end if;
  if v_settings ? 'receipt_offer' then
    v_offer := v_settings ->> 'receipt_offer';
    if v_offer is not null and v_offer not in ('print', 'share', 'none') then
      perform public.refuse('DKL02', jsonb_build_object('reason', 'receipt_offer', 'value', v_offer), 'a till offers the receipt printed, shared or not at all');
    end if;
  end if;
  if v_settings ? 'drawer_transport' then
    v_transport := v_settings ->> 'drawer_transport';
    if v_transport is not null and v_transport not in ('none', 'printer', 'terminal') then
      perform public.refuse('DKL02', jsonb_build_object('reason', 'drawer_transport', 'value', v_transport),
        'a till''s drawer opens from nothing, its printer or its board');
    end if;
    -- a transport the till already names stays, though its feature went off since
    if ((v_transport = 'printer' and not public.feature_effective(p_workspace_id, 'counterReceiptPrinter'))
        or (v_transport = 'terminal' and not public.feature_effective(p_workspace_id, 'counterEmbeddedTerminal')))
       and not exists (select 1 from public.counter_tills t
                        where t.id = p_till_id and t.workspace_id = p_workspace_id and t.drawer_transport = v_transport) then
      perform public.refuse('DKL02', jsonb_build_object('reason', 'drawer_transport_off', 'value', v_transport),
        'this business does not use that way of opening a drawer');
    end if;
  end if;
  v_digest := md5(coalesce(p_till_id::text, '') || '|' || btrim(p_name) || '|' || coalesce(p_site_id::text, '') || '|' || coalesce(p_active, true)::text
                  || '|' || coalesce(p_selling_place_id::text, '') || '|' || v_settings::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_till_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  begin
    if p_till_id is null then
      insert into public.counter_tills (workspace_id, site_id, name, active, selling_place_id)
      values (p_workspace_id, p_site_id, btrim(p_name), coalesce(p_active, true), p_selling_place_id) returning * into v_till;
    else
      update public.counter_tills set name = btrim(p_name), site_id = p_site_id, active = coalesce(p_active, true), selling_place_id = p_selling_place_id
       where id = p_till_id and workspace_id = p_workspace_id returning * into v_till;
      if v_till.id is null then
        perform public.refuse('DKL12', jsonb_build_object('reason', 'till_unknown'), 'not a till of this business');
      end if;
      if not v_till.active and exists (select 1 from public.counter_till_sessions s where s.till_id = v_till.id and s.state = 'open') then
        perform public.refuse('DKL12', jsonb_build_object('reason', 'already_open', 'till_id', v_till.id),
          'a till with an open session is closed before it is switched off');
      end if;
    end if;
  exception when unique_violation then
    perform public.refuse('DKL12', jsonb_build_object('reason', 'name_taken'), 'a till of this business already has this name');
  end;
  update public.counter_tills
     set denominations = case when not (v_settings ? 'denominations') then denominations
                              when cardinality(coalesce(v_values, '{}')) = 0 then null
                              else (select array_agg(distinct v order by v desc) from unnest(v_values) v) end,
         receipt_offer = case when v_settings ? 'receipt_offer' then v_offer else receipt_offer end,
         drawer_transport = case when v_settings ? 'drawer_transport' then v_transport else drawer_transport end
   where id = v_till.id
  returning * into v_till;
  v_result := jsonb_build_object('till_id', v_till.id, 'name', v_till.name, 'active', v_till.active, 'site_id', v_till.site_id,
    'selling_place_id', v_till.selling_place_id, 'denominations', to_jsonb(v_till.denominations),
    'receipt_offer', v_till.receipt_offer, 'drawer_transport', v_till.drawer_transport, 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_till_save', v_digest, v_result);
end;
$fn$;
revoke execute on function public.counter_till_save_v3(uuid, uuid, uuid, text, uuid, boolean, uuid, jsonb) from public, anon;
grant execute on function public.counter_till_save_v3(uuid, uuid, uuid, text, uuid, boolean, uuid, jsonb) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1098);
