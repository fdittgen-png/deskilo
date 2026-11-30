-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.label_format_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.label_template is not null then
    if not exists (select 1 from public.label_formats f where f.key = new.label_template) then
      perform public.refuse('DKL02', jsonb_build_object('reason', 'label_format', 'format', left(new.label_template, 60)),
        'no such label format');
    end if;
    new.label_template_lost := null;
  end if;
  return new;
end;
$function$
