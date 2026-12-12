BEGIN;
CREATE OR REPLACE FUNCTION public.get_my_age_group()
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER
SET search_path TO pg_catalog, public, pg_temp
AS $function$
SELECT COALESCE((SELECT CASE
 WHEN p.birthdate IS NULL OR p.birthdate > CURRENT_DATE
 OR p.birthdate < (CURRENT_DATE - INTERVAL '120 years')::date THEN 'unknown'
 WHEN p.birthdate > (CURRENT_DATE - INTERVAL '13 years')::date THEN 'underage'
 WHEN p.birthdate > (CURRENT_DATE - INTERVAL '18 years')::date THEN 'minor'
 ELSE 'adult' END
 FROM public.profiles p WHERE p.id = auth.uid()
 AND p.status = 'active'::public.profile_status), 'unknown');
$function$;
CREATE OR REPLACE FUNCTION public.is_current_user_adult()
RETURNS boolean LANGUAGE sql STABLE SECURITY INVOKER
SET search_path TO pg_catalog, public, pg_temp
AS $function$ SELECT public.get_my_age_group() = 'adult'; $function$;
REVOKE ALL ON FUNCTION public.get_my_age_group() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.is_current_user_adult() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_age_group() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_current_user_adult() TO authenticated;
COMMIT;
