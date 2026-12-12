-- L4.6.7I.2N: ciclo de publicacion autorizado y serializado.
BEGIN;

CREATE OR REPLACE FUNCTION public.submit_business_for_review(
  p_business_id uuid, p_notes text DEFAULT NULL::text
)
RETURNS public.businesses
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_business public.businesses%ROWTYPE;
  v_admin boolean;
BEGIN
  IF public.is_current_user_adult() IS DISTINCT FROM true
     OR public.is_profile_complete(auth.uid()) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Debes ser mayor de edad y completar tu perfil.' USING ERRCODE='42501';
  END IF;
  v_admin := COALESCE(public.has_permission('admin.review_businesses'), false);
  SELECT b.* INTO v_business FROM public.businesses b
  WHERE b.id=p_business_id AND (b.owner_id=auth.uid() OR v_admin)
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Negocio no disponible.' USING ERRCODE='42501';
  END IF;
  IF v_business.status NOT IN ('draft','rejected','hidden','approved')
     AND NOT (v_admin AND v_business.status IN ('published','pending_review')) THEN
    RAISE EXCEPTION 'Estado no permitido para revision.' USING ERRCODE='22023';
  END IF;
  IF public.business_has_minimum_review_data(p_business_id) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'El negocio no tiene los datos minimos para revision.' USING ERRCODE='22023';
  END IF;
  UPDATE public.businesses b SET status='pending_review', is_published=false,
    submitted_at=now(), rejected_at=NULL, rejected_by=NULL, rejection_reason=NULL,
    hidden_at=NULL, published_at=NULL
  WHERE b.id=p_business_id RETURNING b.* INTO v_business;
  INSERT INTO public.business_review_logs(business_id,actor_id,action,notes)
  VALUES(p_business_id,auth.uid(),'submitted',p_notes);
  RETURN v_business;
END;
$function$;

CREATE OR REPLACE FUNCTION public.publish_business(
  p_business_id uuid, p_notes text DEFAULT NULL::text
)
RETURNS public.businesses
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_business public.businesses%ROWTYPE;
  v_admin boolean;
BEGIN
  IF public.is_current_user_adult() IS DISTINCT FROM true
     OR public.is_profile_complete(auth.uid()) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Debes ser mayor de edad y completar tu perfil.' USING ERRCODE='42501';
  END IF;
  v_admin := COALESCE(public.has_permission('admin.review_businesses'), false);
  SELECT b.* INTO v_business FROM public.businesses b
  WHERE b.id=p_business_id AND (b.owner_id=auth.uid() OR v_admin)
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Negocio no disponible.' USING ERRCODE='42501';
  END IF;
  IF v_business.status <> 'approved'
     AND NOT (v_admin AND v_business.status='hidden') THEN
    RAISE EXCEPTION 'Estado no permitido para publicacion.' USING ERRCODE='22023';
  END IF;
  IF v_business.approved_at IS NULL OR v_business.approved_by IS NULL
     OR v_business.owner_confirmed_authorization IS DISTINCT FROM true
     OR v_business.is_adult_content IS DISTINCT FROM false
     OR (v_business.expires_at IS NOT NULL AND v_business.expires_at < now()) THEN
    RAISE EXCEPTION 'El negocio no cumple los requisitos de publicacion.' USING ERRCODE='22023';
  END IF;
  UPDATE public.businesses b SET status='published', is_published=true,
    show_in_search=true, show_in_home=true, published_at=now(),
    rejected_at=NULL, rejected_by=NULL, rejection_reason=NULL,
    suspended_at=NULL, suspended_by=NULL, suspension_reason=NULL, hidden_at=NULL
  WHERE b.id=p_business_id RETURNING b.* INTO v_business;
  INSERT INTO public.business_review_logs(business_id,actor_id,action,notes)
  VALUES(p_business_id,auth.uid(),'published',p_notes);
  RETURN v_business;
END;
$function$;

CREATE OR REPLACE FUNCTION public.hide_business(
  p_business_id uuid, p_notes text DEFAULT NULL::text
)
RETURNS public.businesses
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_business public.businesses%ROWTYPE;
  v_admin boolean;
BEGIN
  IF public.is_current_user_adult() IS DISTINCT FROM true
     OR public.is_profile_complete(auth.uid()) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Debes ser mayor de edad y completar tu perfil.' USING ERRCODE='42501';
  END IF;
  v_admin := COALESCE(public.has_permission('admin.review_businesses'), false);
  SELECT b.* INTO v_business FROM public.businesses b
  WHERE b.id=p_business_id AND (b.owner_id=auth.uid() OR v_admin)
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Negocio no disponible.' USING ERRCODE='42501';
  END IF;
  IF v_business.status <> 'published'
     AND NOT (v_admin AND v_business.status IN ('approved','hidden')) THEN
    RAISE EXCEPTION 'Estado no permitido para ocultar.' USING ERRCODE='22023';
  END IF;
  UPDATE public.businesses b SET status='hidden', is_published=false,
    show_in_search=false, show_in_home=false, hidden_at=now()
  WHERE b.id=p_business_id RETURNING b.* INTO v_business;
  INSERT INTO public.business_review_logs(business_id,actor_id,action,notes)
  VALUES(p_business_id,auth.uid(),'hidden',p_notes);
  RETURN v_business;
END;
$function$;

REVOKE ALL ON FUNCTION public.submit_business_for_review(uuid,text),
  public.publish_business(uuid,text), public.hide_business(uuid,text)
FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.submit_business_for_review(uuid,text),
  public.publish_business(uuid,text), public.hide_business(uuid,text)
TO authenticated;

DO $check$
DECLARE f regprocedure;
BEGIN
  FOREACH f IN ARRAY ARRAY[
    'public.submit_business_for_review(uuid,text)'::regprocedure,
    'public.publish_business(uuid,text)'::regprocedure,
    'public.hide_business(uuid,text)'::regprocedure
  ] LOOP
    IF has_function_privilege('anon',f,'EXECUTE')
       OR NOT has_function_privilege('authenticated',f,'EXECUTE')
       OR NOT (SELECT prosecdef FROM pg_proc WHERE oid=f)
       OR pg_get_functiondef(f) NOT ILIKE '%FOR UPDATE%'
       OR pg_get_functiondef(f) NOT ILIKE '%is_profile_complete%'
    THEN RAISE EXCEPTION 'Validacion fallida: %',f; END IF;
  END LOOP;
END;
$check$;
COMMIT;

SELECT p.proname AS funcion, p.prosecdef AS security_definer,
  pg_get_functiondef(p.oid) ILIKE '%FOR UPDATE%' AS bloqueo_concurrente,
  pg_get_functiondef(p.oid) ILIKE '%is_profile_complete%' AS perfil_completo,
  has_function_privilege('anon',p.oid,'EXECUTE') AS anon_execute,
  has_function_privilege('authenticated',p.oid,'EXECUTE') AS auth_execute
FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
WHERE n.nspname='public' AND p.proname IN ('submit_business_for_review','publish_business','hide_business')
ORDER BY p.proname;
