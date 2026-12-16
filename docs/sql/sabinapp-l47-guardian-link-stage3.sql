BEGIN;
ALTER TABLE public.guardian_link_invites ADD COLUMN invalidated_at timestamptz;
ALTER TABLE public.guardian_link_requests ADD COLUMN declared_at timestamptz;
ALTER TABLE public.guardian_link_requests ADD COLUMN declaration_version text;
ALTER TABLE public.guardian_link_requests ADD CONSTRAINT guardian_declaration_pair CHECK ((declared_at IS NULL)=(declaration_version IS NULL));
CREATE OR REPLACE FUNCTION public.create_my_guardian_invite()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE u uuid:=auth.uid(); c text;
BEGIN
 IF u IS NULL OR NOT public.is_profile_complete(u) OR public.get_my_age_group()<>'minor' THEN
  RAISE EXCEPTION 'Cuenta no elegible' USING ERRCODE='42501';
 END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('guardian-minor:'||u::text,0));
 IF EXISTS(SELECT 1 FROM public.guardian_link_requests WHERE minor_id=u AND status IN ('pending_review','approved')) THEN
  RAISE EXCEPTION 'Ya existe una vinculacion abierta' USING ERRCODE='22023';
 END IF;
 IF EXISTS(SELECT 1 FROM public.guardian_link_invites WHERE minor_id=u AND created_at>now()-interval '60 seconds') THEN
  RAISE EXCEPTION 'Espera un minuto para generar otro codigo' USING ERRCODE='22023';
 END IF;
 c:=replace(gen_random_uuid()::text,'-','');
 INSERT INTO public.guardian_link_invites(minor_id,code_hash,expires_at)
 VALUES(u,encode(sha256(convert_to(c,'UTF8')),'hex'),now()+interval '24 hours')
 ON CONFLICT(minor_id) DO UPDATE SET code_hash=EXCLUDED.code_hash,created_at=now(),expires_at=EXCLUDED.expires_at,invalidated_at=NULL;
 RETURN c;
END $function$;
CREATE OR REPLACE FUNCTION public.cancel_my_guardian_invite()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Sesion requerida' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('guardian-minor:'||auth.uid()::text,0));
 UPDATE public.guardian_link_invites SET invalidated_at=now() WHERE minor_id=auth.uid() AND invalidated_at IS NULL;
END $function$;
CREATE OR REPLACE FUNCTION public.request_my_guardian_link(p_code text, p_relationship text, p_acknowledged boolean)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE u uuid:=auth.uid(); m uuid; result uuid; h text;
BEGIN
 IF u IS NULL OR NOT public.is_profile_complete(u) OR NOT public.is_current_user_adult() THEN
  RAISE EXCEPTION 'Cuenta adulta completa requerida' USING ERRCODE='42501';
 END IF;
 IF p_acknowledged IS DISTINCT FROM true OR p_code IS NULL OR p_code !~ '^[0-9a-f]{32}$' OR p_relationship IS NULL OR p_relationship NOT IN ('mother','father','legal_representative') THEN
  RAISE EXCEPTION 'Solicitud no valida' USING ERRCODE='22023';
 END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('guardian-adult:'||u::text,0));
 IF (SELECT count(*) FROM public.guardian_link_requests WHERE guardian_id=u AND requested_at>now()-interval '24 hours')>=5 THEN
  RAISE EXCEPTION 'Limite diario de solicitudes' USING ERRCODE='22023';
 END IF;
 h:=encode(sha256(convert_to(p_code,'UTF8')),'hex');
 SELECT i.minor_id INTO m FROM public.guardian_link_invites i WHERE i.code_hash=h AND i.expires_at>now() AND i.invalidated_at IS NULL;
 IF m IS NULL OR m=u THEN RAISE EXCEPTION 'Codigo no disponible' USING ERRCODE='22023'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('guardian-minor:'||m::text,0));
 IF NOT EXISTS(SELECT 1 FROM public.guardian_link_invites i WHERE i.minor_id=m AND i.code_hash=h AND i.expires_at>now() AND i.invalidated_at IS NULL)
 OR NOT EXISTS(SELECT 1 FROM public.profiles p WHERE p.id=m AND p.status='active' AND p.profile_completed_at IS NOT NULL AND p.birthdate<= (public.sabinapp_local_date()-interval '13 years')::date AND p.birthdate>(public.sabinapp_local_date()-interval '18 years')::date) THEN
  RAISE EXCEPTION 'Codigo no disponible' USING ERRCODE='22023';
 END IF;
 INSERT INTO public.guardian_link_requests(minor_id,guardian_id,relationship,declared_at,declaration_version) VALUES(m,u,p_relationship,now(),'beta-declaration-v1') RETURNING id INTO result;
 UPDATE public.guardian_link_invites SET invalidated_at=now() WHERE minor_id=m;
 RETURN result;
END $function$;
REVOKE ALL ON FUNCTION public.request_my_guardian_link(text,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.request_my_guardian_link(text,text,boolean) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.request_my_guardian_link(text,text,boolean) TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
