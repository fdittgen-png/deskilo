-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.number_sequence_format(p_workspace_id uuid, p_seq number_sequences, p_value bigint, p_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS text
 LANGUAGE sql
 STABLE
AS $function$
  select p_seq.prefix
      || case p_seq.date_part
           when 'year'       then to_char(coalesce(p_at, public.business_now(p_workspace_id)) at time zone coalesce(w.timezone,'UTC'), 'YYYY') || '-'
           when 'year_month' then to_char(coalesce(p_at, public.business_now(p_workspace_id)) at time zone coalesce(w.timezone,'UTC'), 'YYYY-MM') || '-'
           else '' end
      -- lpad cuts a text that is longer than asked for: the length is never less than that of the number
      || lpad(p_value::text, greatest(p_seq.digits, length(p_value::text)), '0')
      || p_seq.suffix
  from public.workspaces w where w.id = p_workspace_id;
$function$
