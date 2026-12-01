-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.app_floor_raise_earliest(p_number integer)
 RETURNS date
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with promised as (
    select unnest(public.app_promised_channels()) as channel
  ), per_receipt as (
    -- a (number, channel) is available since the latest of its receipts: a correction never makes it earlier
    select r.compatibility_number, r.channel, max(r.available_since) as since
      from public.app_availability_receipts r
     group by r.compatibility_number, r.channel
  ), per_channel as (
    -- a channel carries the raise from the first day an app of p_number or newer was available on it
    select p.channel,
           (select min(x.since) from per_receipt x where x.channel = p.channel and x.compatibility_number >= p_number) as since
      from promised p
  )
  select case
           when p_number is null or not exists (select 1 from promised)
             or exists (select 1 from per_channel where since is null) then null
           else (select max(since) from per_channel)
                + (public.setting_value(null, 'apps.support_window_days'))::text::int
         end
$function$
