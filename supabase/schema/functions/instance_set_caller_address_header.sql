-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_set_caller_address_header(p_header text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.instance_operator_require(true);
  if p_header is null or p_header not in ('cf-connecting-ip', 'x-forwarded-for', 'none') then
    perform public.refuse('DKS02', jsonb_build_object('reason', 'header_unknown', 'header', p_header),
      'unknown caller address header');
  end if;
  update public.installation_identity set caller_address_header = p_header;
  return p_header;
end;
$function$
