BEGIN;
CREATE TABLE IF NOT EXISTS public.business_notice_acceptances (
  request_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  notice_version text NOT NULL,
  accepted_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.business_notice_acceptances ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.business_notice_acceptances FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.accept_business_restricted_notice(p_accepted boolean, p_version text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO pg_catalog, public, pg_temp
AS $function$
DECLARE v_id uuid;
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_profile_complete(auth.uid())
     OR NOT public.has_permission('business.create') THEN
    RAISE EXCEPTION 'No tienes permiso para registrar negocios.' USING ERRCODE = '42501';
  END IF;
  IF p_accepted IS DISTINCT FROM true OR p_version IS DISTINCT FROM '1.0-2026-12-06' THEN
    RAISE EXCEPTION 'Debes aceptar la version vigente del aviso.' USING ERRCODE = '42501';
  END IF;
  INSERT INTO public.business_notice_acceptances(user_id, notice_version)
  VALUES (auth.uid(), p_version) RETURNING request_id INTO v_id;
  RETURN v_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.accept_business_restricted_notice(boolean,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.accept_business_restricted_notice(boolean,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.guard_business_notice_acceptance()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO pg_catalog, public, pg_temp
AS $function$
BEGIN
  IF NEW.owner_id IS DISTINCT FROM auth.uid()
     OR NOT public.has_permission('business.create')
     OR NOT public.is_profile_complete(auth.uid())
     OR NOT EXISTS (
       SELECT 1 FROM public.business_notice_acceptances a
       WHERE a.request_id = NEW.creation_request_id
         AND a.user_id = NEW.owner_id
         AND a.notice_version = '1.0-2026-12-06'
         AND a.accepted_at >= now() - interval '24 hours'
     ) THEN
    RAISE EXCEPTION 'Debes aceptar el aviso de contenido restringido antes de registrar un negocio.' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION public.guard_business_notice_acceptance() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS aa_guard_business_notice_acceptance ON public.businesses;
CREATE TRIGGER aa_guard_business_notice_acceptance BEFORE INSERT ON public.businesses
FOR EACH ROW EXECUTE FUNCTION public.guard_business_notice_acceptance();
COMMIT;
SELECT tgname, tgenabled FROM pg_trigger
WHERE tgrelid = 'public.businesses'::regclass AND tgname = 'aa_guard_business_notice_acceptance';
