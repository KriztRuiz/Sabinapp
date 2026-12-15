-- Prueba E.5 / I.3F ejecutada 2026-12-14 en beta.
-- Datos sinteticos exclusivamente, transaccion reversible, sin roles privilegiados.
BEGIN;
WITH fixture AS (
  SELECT gen_random_uuid() AS id, 'minor'::text AS label, (public.sabinapp_local_date()-interval '13 years')::date AS birth
  UNION ALL
  SELECT gen_random_uuid(), 'adult', (public.sabinapp_local_date()-interval '18 years')::date
), inserted AS (
  INSERT INTO auth.users(id,email,raw_user_meta_data)
  SELECT id,'audit-'||id||'@example.invalid',jsonb_build_object('full_name','Perfil Sintetico','birthdate',birth::text,'privacy_accepted_at',now()::text)
  FROM fixture RETURNING id
)
SELECT set_config('sabinapp.audit_minor', (SELECT id::text FROM fixture WHERE label='minor'), true),
       set_config('sabinapp.audit_adult', (SELECT id::text FROM fixture WHERE label='adult'), true)
FROM (SELECT count(*) FROM inserted) q;
SET LOCAL ROLE authenticated;
DO $audit$
DECLARE
  v_minor uuid:=current_setting('sabinapp.audit_minor')::uuid;
  v_adult uuid:=current_setting('sabinapp.audit_adult')::uuid;
  v_business uuid; v_slug text; v_news uuid; v_review uuid; v_comment uuid; v_report1 uuid; v_report2 uuid;
  v_blocked boolean;
BEGIN
  PERFORM set_config('request.jwt.claim.sub',v_minor::text,true);
  IF auth.uid() IS DISTINCT FROM v_minor OR public.get_my_age_group() IS DISTINCT FROM 'minor'
     OR NOT public.is_profile_complete(v_minor) OR public.is_current_user_adult()
     OR public.has_permission('business.create') OR public.has_permission('admin.manage_reports')
     OR NOT public.has_permission('coupons.receive') OR NOT public.has_permission('reviews.create')
     OR NOT public.has_permission('public.create_reports') THEN
    RAISE EXCEPTION 'Minor authorization mismatch';
  END IF;
  SELECT id,slug INTO STRICT v_business,v_slug FROM public.businesses WHERE public.is_public_business_eligible(id) AND show_reviews_publicly ORDER BY id LIMIT 1;
  SELECT id INTO STRICT v_news FROM public.local_news WHERE public.is_public_news_eligible(id) ORDER BY id LIMIT 1;
  v_review:=public.save_my_business_review(v_business,v_slug,NULL,4,'Resena sintetica de auditoria.');
  v_comment:=public.create_my_news_comment(v_news,'Comentario sintetico de auditoria.');
  IF v_review IS NULL OR v_comment IS NULL THEN RAISE EXCEPTION 'Missing community content'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.get_public_business_reviews(v_business) WHERE id=v_review AND is_mine IS TRUE)
    OR NOT EXISTS (SELECT 1 FROM public.get_public_news_comments(ARRAY[v_news]) WHERE id=v_comment AND is_mine IS TRUE) THEN
    RAISE EXCEPTION 'Ownership projection mismatch';
  END IF;
  v_blocked:=false;
  BEGIN
    PERFORM public.save_my_business_review(v_business,v_slug,v_review,5,'Segundo intento de auditoria.');
  EXCEPTION WHEN raise_exception THEN v_blocked:=SQLERRM LIKE 'Debes esperar%';
  END;
  IF NOT v_blocked THEN RAISE EXCEPTION 'Review cooldown failed'; END IF;
  v_blocked:=false;
  BEGIN
    PERFORM public.create_my_news_comment(v_news,'Segundo intento de auditoria.');
  EXCEPTION WHEN raise_exception THEN v_blocked:=SQLERRM LIKE 'Espera 30 segundos%';
  END;
  IF NOT v_blocked THEN RAISE EXCEPTION 'Comment cooldown failed'; END IF;
  v_blocked:=false;
  BEGIN
    PERFORM public.create_my_community_report('review',v_review,v_business,'other','Reporte sintetico de auditoria.');
  EXCEPTION WHEN invalid_parameter_value THEN v_blocked:=true;
  END;
  IF NOT v_blocked THEN RAISE EXCEPTION 'Self report not rejected'; END IF;
  PERFORM set_config('request.jwt.claim.sub',v_adult::text,true);
  IF auth.uid() IS DISTINCT FROM v_adult OR public.get_my_age_group() IS DISTINCT FROM 'adult'
     OR NOT public.is_current_user_adult() OR NOT public.is_profile_complete(v_adult)
     OR NOT public.has_permission('business.create') OR public.has_permission('admin.manage_reports') THEN
    RAISE EXCEPTION 'Adult authorization mismatch';
  END IF;
  IF EXISTS(SELECT 1 FROM public.get_public_business_reviews(v_business) WHERE id=v_review AND is_mine IS TRUE)
     OR EXISTS(SELECT 1 FROM public.get_public_news_comments(ARRAY[v_news]) WHERE id=v_comment AND is_mine IS TRUE) THEN
    RAISE EXCEPTION 'Ownership isolation mismatch';
  END IF;
  v_report1:=public.create_my_community_report('review',v_review,v_business,'other','Reporte sintetico de auditoria.');
  v_report2:=public.create_my_community_report('news_comment',v_comment,v_news,'other','Reporte sintetico de auditoria.');
  IF (SELECT count(*) FROM public.get_my_community_reports() WHERE id IN(v_report1,v_report2))<>2 THEN
    RAISE EXCEPTION 'Own reports not returned';
  END IF;
  v_blocked:=false;
  BEGIN
    PERFORM public.create_my_community_report('review',v_review,v_business,'other','Reporte duplicado de auditoria.');
  EXCEPTION WHEN unique_violation THEN v_blocked:=true;
  END;
  IF NOT v_blocked THEN RAISE EXCEPTION 'Duplicate report not rejected'; END IF;
  PERFORM set_config('request.jwt.claim.sub',v_minor::text,true);
  IF EXISTS(SELECT 1 FROM public.get_my_community_reports() WHERE id IN(v_report1,v_report2)) THEN
    RAISE EXCEPTION 'Report ownership isolation failed';
  END IF;
END $audit$;
ROLLBACK;