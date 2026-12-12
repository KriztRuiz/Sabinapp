-- L4.6.7I.2M - Escrituras propias sin lectura directa de owner_id.
BEGIN;
CREATE OR REPLACE FUNCTION public.update_owned_business_content(
    p_business_id uuid, p_name text, p_short_description text, p_long_description text
)
RETURNS TABLE(id uuid, name text, short_description text, long_description text, slug text)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO pg_catalog, public, pg_temp
AS $function$
BEGIN
    IF public.is_business_owner(p_business_id) IS DISTINCT FROM true
       OR public.is_profile_complete(auth.uid()) IS DISTINCT FROM true THEN
        RAISE EXCEPTION 'No tienes permiso para editar este negocio.' USING ERRCODE = '42501';
    END IF;
    IF NULLIF(trim(p_name),'') IS NULL
       OR COALESCE(length(trim(p_short_description)),0) < 10 THEN
        RAISE EXCEPTION 'Nombre o descripcion invalida.' USING ERRCODE = '22023';
    END IF;
    RETURN QUERY
    UPDATE public.businesses b
    SET name = trim(p_name),
        short_description = trim(p_short_description),
        long_description = NULLIF(trim(p_long_description),'')
    WHERE b.id = p_business_id AND b.owner_id = auth.uid()
      AND b.status IN ('draft','pending_review','published','hidden','rejected')
    RETURNING b.id, b.name::text, b.short_description::text, b.long_description::text, b.slug::text;
END;
$function$;

CREATE OR REPLACE FUNCTION public.update_owned_business_classification(
    p_business_id uuid, p_expected_status text, p_type_id uuid,
    p_category_id uuid, p_starts_at timestamptz, p_ends_at timestamptz
)
RETURNS TABLE(id uuid)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO pg_catalog, public, pg_temp
AS $function$
DECLARE
    v_requires_dates boolean;
    v_adult boolean;
BEGIN
    IF public.is_business_owner(p_business_id) IS DISTINCT FROM true
       OR public.is_profile_complete(auth.uid()) IS DISTINCT FROM true THEN
        RAISE EXCEPTION 'No tienes permiso para editar este negocio.' USING ERRCODE = '42501';
    END IF;
    IF p_expected_status IS NULL OR p_expected_status NOT IN ('draft','rejected','hidden') THEN
        RAISE EXCEPTION 'Estado no permitido.' USING ERRCODE = '22023';
    END IF;
    SELECT bt.requires_start_end_dates, bt.is_adult_related
    INTO v_requires_dates, v_adult
    FROM public.business_types bt
    JOIN public.categories c ON c.business_type_id = bt.id
    WHERE bt.id = p_type_id AND bt.is_active IS TRUE
      AND c.id = p_category_id AND c.is_active IS TRUE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Clasificacion invalida.' USING ERRCODE = '22023';
    END IF;
    IF v_requires_dates THEN
        IF p_starts_at IS NULL OR p_ends_at IS NULL OR p_ends_at < p_starts_at THEN
            RAISE EXCEPTION 'Vigencia invalida.' USING ERRCODE = '22023';
        END IF;
    ELSE
        p_starts_at := NULL;
        p_ends_at := NULL;
    END IF;
    RETURN QUERY
    UPDATE public.businesses b
    SET business_type_id = p_type_id, category_id = p_category_id,
        status = CASE WHEN b.status = 'hidden' THEN 'draft'::public.business_status ELSE b.status END,
        is_adult_content = v_adult, requires_age_verification = v_adult,
        show_in_search = false, show_in_home = false, is_published = false,
        starts_at = p_starts_at, ends_at = p_ends_at, expires_at = p_ends_at,
        approved_at = NULL, approved_by = NULL, owner_confirmed_authorization = false
    WHERE b.id = p_business_id AND b.owner_id = auth.uid()
      AND b.status::text = p_expected_status
      AND b.status IN ('draft','rejected','hidden')
    RETURNING b.id;
END;
$function$;

REVOKE ALL ON FUNCTION public.update_owned_business_content(uuid,text,text,text)
FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.update_owned_business_content(uuid,text,text,text) TO authenticated;
REVOKE ALL ON FUNCTION public.update_owned_business_classification(uuid,text,uuid,uuid,timestamptz,timestamptz)
FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.update_owned_business_classification(uuid,text,uuid,uuid,timestamptz,timestamptz) TO authenticated;

DO $check$
DECLARE f regprocedure;
BEGIN
    FOREACH f IN ARRAY ARRAY[
      'public.update_owned_business_content(uuid,text,text,text)'::regprocedure,
      'public.update_owned_business_classification(uuid,text,uuid,uuid,timestamptz,timestamptz)'::regprocedure
    ] LOOP
      IF has_function_privilege('anon',f,'EXECUTE')
         OR NOT has_function_privilege('authenticated',f,'EXECUTE')
         OR NOT (SELECT prosecdef FROM pg_proc WHERE oid=f) THEN
        RAISE EXCEPTION 'Permisos inesperados: %',f;
      END IF;
    END LOOP;
END;
$check$;
COMMIT;

SELECT p.proname AS funcion, p.prosecdef AS security_definer,
       has_function_privilege('anon',p.oid,'EXECUTE') AS anon_execute,
       has_function_privilege('authenticated',p.oid,'EXECUTE') AS auth_execute
FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
WHERE n.nspname='public' AND p.proname IN ('update_owned_business_content','update_owned_business_classification')
ORDER BY p.proname;
