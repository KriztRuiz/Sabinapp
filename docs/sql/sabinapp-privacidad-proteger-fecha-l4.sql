BEGIN;
CREATE OR REPLACE FUNCTION public.guard_profile_birthdate()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path TO pg_catalog, public, pg_temp
AS $function$
BEGIN
  IF OLD.birthdate IS NOT NULL
     AND NEW.birthdate IS DISTINCT FROM OLD.birthdate
     AND NOT (current_user = 'postgres' AND auth.uid() IS NULL AND auth.role() IS DISTINCT FROM 'authenticated')
  THEN
    RAISE EXCEPTION 'La fecha de nacimiento registrada requiere una correccion administrativa.'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION public.guard_profile_birthdate() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS ab_guard_profile_birthdate ON public.profiles;
CREATE TRIGGER ab_guard_profile_birthdate
BEFORE UPDATE ON public.profiles
FOR EACH ROW EXECUTE FUNCTION public.guard_profile_birthdate();
COMMIT;
SELECT tgname AS trigger_name, tgenabled AS enabled
FROM pg_trigger
WHERE tgrelid = 'public.profiles'::regclass
AND tgname = 'ab_guard_profile_birthdate'
AND NOT tgisinternal;
