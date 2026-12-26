-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_number_sequence(p_workspace_id uuid, p_journal text, p_prefix text, p_suffix text, p_date_part text, p_digits integer, p_reset text, p_next_value bigint DEFAULT NULL::bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_seq public.number_sequences; v_date text; v_reset text;
begin
  if not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'only owners may configure number sequences' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace_id, 'numberSequences');
  insert into public.number_sequences (workspace_id, journal)
  values (p_workspace_id, p_journal) on conflict (workspace_id, journal) do nothing;
  select * into v_seq from public.number_sequences
   where workspace_id = p_workspace_id and journal = p_journal for update;
  if p_next_value is not null and p_next_value < v_seq.next_value then
    raise exception 'a sequence never goes backwards: % is below %', p_next_value, v_seq.next_value;
  end if;
  v_date := coalesce(p_date_part, v_seq.date_part);
  v_reset := coalesce(p_reset, v_seq.reset);
  if not public.number_sequence_pair_valid(v_date, v_reset) then
    raise exception 'a number series cannot restart more often than it prints its date (% with %)',
      v_date, v_reset
      using hint = 'no date: never; the year: never or yearly; year and month: any';
  end if;
  -- Printing less of the date on a series that already issued numbers
  -- can print one of them again (2026-0005 and 2027-0005 both become
  -- INV-0005). A new prefix or suffix keeps the new numbers apart.
  if public.number_sequence_date_rank(v_date) < public.number_sequence_date_rank(v_seq.date_part)
     and v_seq.next_value > 1
     and coalesce(p_prefix, v_seq.prefix) = v_seq.prefix
     and coalesce(p_suffix, v_seq.suffix) = v_seq.suffix then
    raise exception 'removing the date from a series that already issued numbers could repeat one: change the prefix or suffix in the same step';
  end if;
  update public.number_sequences
     set prefix = coalesce(p_prefix, prefix), suffix = coalesce(p_suffix, suffix),
         date_part = v_date, digits = coalesce(p_digits, digits),
         reset = v_reset, next_value = coalesce(p_next_value, next_value)
   where workspace_id = p_workspace_id and journal = p_journal;
end;
$function$
