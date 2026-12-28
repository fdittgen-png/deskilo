-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_home_vat_told(p_record goods_home_vat_records)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'id', p_record.id, 'from', p_record.country_from, 'to', p_record.country_to, 'sender', p_record.sender,
    'reason', p_record.reason, 'on', p_record.recorded_on,
    'by', coalesce((select nullif(coalesce(nullif(public.profile_full_name(p), ''), p.display_name), '')
                      from public.members m join public.profiles p on p.id = m.user_id
                     where m.id = p_record.recorded_by_member_id), ''));
$function$
