CREATE OR REPLACE FUNCTION public.payment_terms_clean(p jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select coalesce((
    select jsonb_object_agg(key, left(btrim(value), 2000))
      from jsonb_each_text(coalesce(p, '{}'::jsonb))
     where key in ('payment_terms', 'escompte', 'late_penalty', 'recovery_indemnity')
       and btrim(value) <> ''), '{}'::jsonb);
$function$
