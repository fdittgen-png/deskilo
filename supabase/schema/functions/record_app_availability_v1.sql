-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_app_availability_v1(p_number integer, p_channel text, p_since date, p_evidence text, p_corrects uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_old public.app_availability_receipts;
begin
  if public.mcp_is_delegated() or not public.is_platform_owner() then
    perform public.refuse('DKN01', null, 'only the platform owner records app availability');
  end if;
  if p_number is null or p_number < 1 then
    perform public.refuse('DKY03', jsonb_build_object('field', 'number'), 'a compatibility number is needed');
  end if;
  if p_channel is null or p_channel not in (
    -- BEGIN APP CHANNELS
    'web', 'android_play', 'android_fdroid', 'ios', 'macos', 'windows'
    -- END APP CHANNELS
  ) then
    perform public.refuse('DKY03', jsonb_build_object('field', 'channel'), 'an unknown channel');
  end if;
  if p_since is null or p_since > public.platform_today() then
    perform public.refuse('DKY03', jsonb_build_object('field', 'since'), 'an availability date that has not come yet');
  end if;
  if char_length(btrim(coalesce(p_evidence, ''))) not between 1 and 500 then
    perform public.refuse('DKY03', jsonb_build_object('field', 'evidence'), 'the evidence is needed, at most 500 characters');
  end if;
  if p_corrects is not null then
    select * into v_old from public.app_availability_receipts where id = p_corrects;
    if v_old.id is null or v_old.compatibility_number <> p_number or v_old.channel <> p_channel then
      perform public.refuse('DKY03', jsonb_build_object('field', 'corrects'),
        'a correction names a receipt of the same number and channel');
    end if;
  end if;
  insert into public.app_availability_receipts (compatibility_number, channel, available_since, evidence, corrects_id)
  values (p_number, p_channel, p_since, btrim(p_evidence), p_corrects)
  returning id into v_id;
  return jsonb_build_object('receipt_id', v_id, 'earliest', public.app_floor_raise_earliest(p_number));
end;
$function$
