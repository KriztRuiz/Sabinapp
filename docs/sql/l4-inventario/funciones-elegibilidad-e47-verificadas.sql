-- Instantanea de referencia de funciones y ACL instaladas, 2026-12-14.
-- Requiere tablas, tipos, columnas y dependencias del entorno L4 ya instalados.
-- No es una migracion inicial ni sustituye un respaldo restaurable.
BEGIN;

CREATE OR REPLACE FUNCTION public.is_public_business_eligible(p_business_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

    SELECT EXISTS (

        SELECT 1

        FROM public.businesses b

        INNER JOIN public.business_types bt
            ON bt.id = b.business_type_id

        WHERE b.id = p_business_id

          AND b.status = 'published'

          AND b.is_published IS TRUE

          AND b.is_adult_content IS FALSE

          AND b.requires_age_verification IS FALSE

          AND bt.is_adult_related IS FALSE

          AND b.show_in_search IS TRUE

          AND (
              b.expires_at IS NULL
              OR b.expires_at >= now()
          )

    );

$function$;
ALTER FUNCTION public.is_public_business_eligible(p_business_id uuid) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.is_public_business_eligible(p_business_id uuid) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.is_public_business_eligible(p_business_id uuid) TO "postgres";
GRANT EXECUTE ON FUNCTION public.is_public_business_eligible(p_business_id uuid) TO "anon";
GRANT EXECUTE ON FUNCTION public.is_public_business_eligible(p_business_id uuid) TO "authenticated";
GRANT EXECUTE ON FUNCTION public.is_public_business_eligible(p_business_id uuid) TO "service_role";

CREATE OR REPLACE FUNCTION public.is_public_advertiser_eligible(p_business_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

    SELECT public.is_public_business_eligible(
        p_business_id
    );

$function$;
ALTER FUNCTION public.is_public_advertiser_eligible(p_business_id uuid) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.is_public_advertiser_eligible(p_business_id uuid) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.is_public_advertiser_eligible(p_business_id uuid) TO "postgres";
GRANT EXECUTE ON FUNCTION public.is_public_advertiser_eligible(p_business_id uuid) TO "service_role";

CREATE OR REPLACE FUNCTION public.is_public_home_item_target_eligible(p_business_id uuid, p_category_id uuid, p_tag_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

    SELECT

        (
            p_business_id IS NULL

            OR EXISTS (
                SELECT 1
                FROM public.businesses b
                WHERE b.id = p_business_id
                  AND b.show_in_home IS TRUE
                  AND public.is_public_business_eligible(b.id)
            )
        )

        AND

        (
            p_category_id IS NULL

            OR EXISTS (
                SELECT 1
                FROM public.categories c

                JOIN public.business_types bt
                    ON bt.id = c.business_type_id

                WHERE c.id = p_category_id
                  AND c.is_active IS TRUE
                  AND bt.is_active IS TRUE
                  AND bt.is_adult_related IS FALSE
            )
        )

        AND

        (
            p_tag_id IS NULL

            OR EXISTS (
                SELECT 1
                FROM public.tags t
                WHERE t.id = p_tag_id
                  AND t.is_active IS TRUE
                  AND t.is_blocked IS FALSE
            )
        );

$function$;
ALTER FUNCTION public.is_public_home_item_target_eligible(p_business_id uuid, p_category_id uuid, p_tag_id uuid) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.is_public_home_item_target_eligible(p_business_id uuid, p_category_id uuid, p_tag_id uuid) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.is_public_home_item_target_eligible(p_business_id uuid, p_category_id uuid, p_tag_id uuid) TO "postgres";
GRANT EXECUTE ON FUNCTION public.is_public_home_item_target_eligible(p_business_id uuid, p_category_id uuid, p_tag_id uuid) TO "anon";
GRANT EXECUTE ON FUNCTION public.is_public_home_item_target_eligible(p_business_id uuid, p_category_id uuid, p_tag_id uuid) TO "authenticated";
GRANT EXECUTE ON FUNCTION public.is_public_home_item_target_eligible(p_business_id uuid, p_category_id uuid, p_tag_id uuid) TO "service_role";

CREATE OR REPLACE FUNCTION public.is_public_ad_placement_eligible(p_placement text, p_business_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

    SELECT CASE

        WHEN p_placement = 'business_profile' THEN

            p_business_id IS NOT NULL
            AND public.is_public_business_eligible(
                p_business_id
            )

        WHEN p_placement IN (
            'home',
            'negocios',
            'productos',
            'noticias',
            'clima'
        ) THEN

            p_business_id IS NULL

        ELSE false

    END;

$function$;
ALTER FUNCTION public.is_public_ad_placement_eligible(p_placement text, p_business_id uuid) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.is_public_ad_placement_eligible(p_placement text, p_business_id uuid) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.is_public_ad_placement_eligible(p_placement text, p_business_id uuid) TO "postgres";
GRANT EXECUTE ON FUNCTION public.is_public_ad_placement_eligible(p_placement text, p_business_id uuid) TO "anon";
GRANT EXECUTE ON FUNCTION public.is_public_ad_placement_eligible(p_placement text, p_business_id uuid) TO "authenticated";
GRANT EXECUTE ON FUNCTION public.is_public_ad_placement_eligible(p_placement text, p_business_id uuid) TO "service_role";

CREATE OR REPLACE FUNCTION public.enforce_requested_ad_single_asset()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
  campaign_row record;

  active_image_count integer;
begin

  -- =======================================================
  -- 1. OBTENER TIPO DE CAMPAÑA
  -- =======================================================

  select
    c.campaign_type,
    c.requested_days
  into campaign_row
  from public.ad_campaigns c
  where c.id = new.campaign_id;

  if not found then
    return new;
  end if;


  -- =======================================================
  -- 2. CAMPAÑA A / FIXED BANNER
  -- =======================================================

  if campaign_row.campaign_type =
     'fixed_banner'::public.ad_campaign_type then


    -- -------------------------------------------------------
    -- Sólo imágenes.
    -- -------------------------------------------------------

    if new.asset_type <>
       'image'::public.ad_asset_type then

      raise exception
        'Los anuncios fijos sólo admiten imágenes.';

    end if;


    -- -------------------------------------------------------
    -- Los assets inactivos pueden conservarse como historial.
    -- Sólo puede existir un asset activo.
    -- -------------------------------------------------------

    if new.is_active = true
       and exists (
         select 1
         from public.ad_assets a
         where a.campaign_id = new.campaign_id
           and a.id is distinct from new.id
           and a.is_active = true
       ) then

      raise exception
        'Los anuncios fijos sólo pueden tener una imagen activa.';

    end if;


    return new;

  end if;


  -- =======================================================
  -- 3. CAMPAÑA B / INTERSTITIAL
  -- =======================================================

  if campaign_row.campaign_type =
     'interstitial'::public.ad_campaign_type then


    -- -------------------------------------------------------
    -- Los assets inactivos no participan en la composición
    -- pública y pueden conservarse como historial.
    -- -------------------------------------------------------

    if new.is_active is not true then
      return new;
    end if;


    -- =====================================================
    -- 3A. MODO IMÁGENES
    -- =====================================================

    if new.asset_type =
       'image'::public.ad_asset_type then


      -- -----------------------------------------------------
      -- No puede coexistir con un video activo.
      -- -----------------------------------------------------

      if exists (
        select 1
        from public.ad_assets a
        where a.campaign_id = new.campaign_id
          and a.id is distinct from new.id
          and a.is_active = true
          and a.asset_type =
            'video'::public.ad_asset_type
      ) then

        raise exception
          'Una campaña emergente no puede mezclar imágenes y video.';

      end if;


      -- -----------------------------------------------------
      -- Máximo 6 imágenes activas.
      --
      -- Contamos las otras imágenes porque NEW todavía no
      -- existe en la tabla durante INSERT.
      -- -----------------------------------------------------

      select count(*)
      into active_image_count
      from public.ad_assets a
      where a.campaign_id = new.campaign_id
        and a.id is distinct from new.id
        and a.is_active = true
        and a.asset_type =
          'image'::public.ad_asset_type;


      if active_image_count >= 6 then

        raise exception
          'Una campaña emergente admite como máximo 6 imágenes activas.';

      end if;


      return new;

    end if;


    -- =====================================================
    -- 3B. MODO VIDEO
    -- =====================================================

    if new.asset_type =
       'video'::public.ad_asset_type then


      -- -----------------------------------------------------
      -- Un video debe ser el único asset activo.
      --
      -- Esto evita:
      -- - video + imágenes;
      -- - video + video.
      -- -----------------------------------------------------

      if exists (
        select 1
        from public.ad_assets a
        where a.campaign_id = new.campaign_id
          and a.id is distinct from new.id
          and a.is_active = true
      ) then

        raise exception
          'Una campaña emergente con video sólo puede tener un video activo.';

      end if;


      return new;

    end if;


  end if;


  return new;

end;
$function$;
ALTER FUNCTION public.enforce_requested_ad_single_asset() OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.enforce_requested_ad_single_asset() FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.enforce_requested_ad_single_asset() TO "postgres";

CREATE OR REPLACE FUNCTION public.can_delete_owned_ad_asset(p_storage_path text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN

    IF auth.uid() IS NULL
       OR public.is_current_user_adult()
           IS DISTINCT FROM true
       OR public.is_profile_complete(auth.uid())
           IS DISTINCT FROM true
    THEN
        RETURN false;
    END IF;

    IF p_storage_path IS NULL
       OR trim(p_storage_path) = ''
    THEN
        RETURN false;
    END IF;

    IF public.is_owned_business_folder(
        (storage.foldername(p_storage_path))[1]
    ) IS DISTINCT FROM true
    THEN
        RETURN false;
    END IF;

    RETURN NOT EXISTS (
        SELECT 1
        FROM public.ad_assets a
        WHERE a.storage_bucket = 'ad-assets'
          AND a.storage_path = p_storage_path
    );

END;
$function$;
ALTER FUNCTION public.can_delete_owned_ad_asset(p_storage_path text) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.can_delete_owned_ad_asset(p_storage_path text) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.can_delete_owned_ad_asset(p_storage_path text) TO "postgres";
GRANT EXECUTE ON FUNCTION public.can_delete_owned_ad_asset(p_storage_path text) TO "authenticated";
GRANT EXECUTE ON FUNCTION public.can_delete_owned_ad_asset(p_storage_path text) TO "service_role";

CREATE OR REPLACE FUNCTION public.get_ad_contact_target_url(target_business_id uuid, target_contact_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
  contact_row record;
  normalized_value text;
  normalized_digits text;
begin
  select
    cm.id,
    cm.business_id,
    cm.type,
    cm.label,
    cm.value,
    cm.url,
    cm.is_active,
    cm.is_approved
  into contact_row
  from public.contact_methods cm
  where cm.id = target_contact_id
    and cm.business_id = target_business_id
    and cm.is_active = true
    and cm.is_approved = true
  limit 1;

  if not found then
    raise exception
      'El contacto seleccionado no pertenece al negocio o no está disponible públicamente.';
  end if;

  normalized_value := trim(coalesce(contact_row.value, ''));

  -- Un enlace explícito aprobado tiene prioridad.
  if nullif(trim(coalesce(contact_row.url, '')), '') is not null then
    if trim(contact_row.url) ~* '^https?://' then
      return trim(contact_row.url);
    end if;

    if trim(contact_row.url) ~* '^tel:[+0-9(). -]+$' then
      return trim(contact_row.url);
    end if;

    if trim(contact_row.url) ~* '^mailto:[^[:space:]]+@[^[:space:]]+$' then
      return trim(contact_row.url);
    end if;
  end if;

  -- Teléfono.
  if lower(contact_row.type::text) = 'phone' then
    if normalized_value = '' then
      raise exception
        'El teléfono seleccionado no tiene un valor válido.';
    end if;

    return 'tel:' || regexp_replace(
      normalized_value,
      '[[:space:]]+',
      '',
      'g'
    );
  end if;

  -- Correo.
  if lower(contact_row.type::text) = 'email' then
    if normalized_value = ''
       or normalized_value !~ '^[^[:space:]@]+@[^[:space:]@]+$' then
      raise exception
        'El correo seleccionado no tiene un valor válido.';
    end if;

    return 'mailto:' || normalized_value;
  end if;

  -- WhatsApp.
  if lower(contact_row.type::text) = 'whatsapp' then
    normalized_digits := regexp_replace(
      normalized_value,
      '[^0-9]',
      '',
      'g'
    );

    if normalized_digits = '' then
      raise exception
        'El WhatsApp seleccionado no tiene un número válido.';
    end if;

    -- Si ya incluye código de México, se conserva.
    -- Si se guardó como número local de 10 dígitos, se agrega 52.
    if normalized_digits ~ '^52[0-9]{10}$' then
      return 'https://wa.me/' || normalized_digits;
    end if;

    if normalized_digits ~ '^[0-9]{10}$' then
      return 'https://wa.me/52' || normalized_digits;
    end if;

    raise exception
      'El WhatsApp seleccionado no tiene un formato compatible.';
  end if;

  -- Redes sociales, sitio web y contactos personalizados.
  if normalized_value ~* '^https?://' then
    return normalized_value;
  end if;

  raise exception
    'El contacto seleccionado no tiene un destino compatible con anuncios.';
end;
$function$;
ALTER FUNCTION public.get_ad_contact_target_url(target_business_id uuid, target_contact_id uuid) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.get_ad_contact_target_url(target_business_id uuid, target_contact_id uuid) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.get_ad_contact_target_url(target_business_id uuid, target_contact_id uuid) TO "postgres";
GRANT EXECUTE ON FUNCTION public.get_ad_contact_target_url(target_business_id uuid, target_contact_id uuid) TO "service_role";

CREATE OR REPLACE FUNCTION public.is_safe_ad_target_url(p_url text)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'pg_temp'
AS $function$
DECLARE
    v_url text := trim(coalesce(p_url, ''));
BEGIN

    IF v_url = ''
       OR char_length(v_url) > 2048
    THEN
        RETURN false;
    END IF;

    IF v_url ~ '[[:space:][:cntrl:]]'
       OR strpos(v_url, chr(92)) > 0
       OR v_url ~* '%(00|09|0a|0d|5c)'
    THEN
        RETURN false;
    END IF;

    -- Landings internas.
    IF v_url ~
        '^/negocio/[a-z0-9]+(-[a-z0-9]+)*$'
    THEN
        RETURN true;
    END IF;

    -- Telefonos.
    IF v_url ~*
        '^tel:[+]?[0-9]{7,15}$'
    THEN
        RETURN true;
    END IF;

    -- Correos sin parametros adicionales.
    IF v_url ~*
        '^mailto:[a-z0-9._%+-]+@[a-z0-9.-]+[.][a-z]{2,}$'
    THEN
        RETURN true;
    END IF;

    -- HTTPS con autoridad sin credenciales.
    IF v_url ~*
        '^https://[a-z0-9]+([.-][a-z0-9]+)*(:[0-9]{1,5})?([/?#].*)?$'
    THEN
        RETURN true;
    END IF;

    RETURN false;

END;
$function$;
ALTER FUNCTION public.is_safe_ad_target_url(p_url text) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.is_safe_ad_target_url(p_url text) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.is_safe_ad_target_url(p_url text) TO "postgres";
GRANT EXECUTE ON FUNCTION public.is_safe_ad_target_url(p_url text) TO "service_role";

CREATE OR REPLACE FUNCTION public.is_public_ad_target_eligible(p_campaign_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE

    v_campaign record;

    v_current_url text;

BEGIN

    SELECT
        c.advertiser_business_id,
        c.target_kind,
        c.target_contact_method_id,
        c.target_url,
        b.slug AS business_slug

    INTO v_campaign

    FROM public.ad_campaigns c

    JOIN public.businesses b
        ON b.id = c.advertiser_business_id

    WHERE c.id = p_campaign_id;

    IF NOT FOUND THEN
        RETURN false;
    END IF;


    IF public.is_public_business_eligible(
        v_campaign.advertiser_business_id
    ) IS DISTINCT FROM true
    THEN
        RETURN false;
    END IF;


    IF public.is_safe_ad_target_url(
        v_campaign.target_url
    ) IS DISTINCT FROM true
    THEN
        RETURN false;
    END IF;


    IF v_campaign.target_kind = 'business_page' THEN

        RETURN (

            v_campaign.target_contact_method_id IS NULL

            AND v_campaign.target_url =
                '/negocio/' || v_campaign.business_slug

        ) IS TRUE;

    ELSIF v_campaign.target_kind = 'contact' THEN

        IF v_campaign.target_contact_method_id IS NULL THEN
            RETURN false;
        END IF;


        IF NOT EXISTS (
            SELECT 1
            FROM public.contact_methods cm

            WHERE cm.id =
                v_campaign.target_contact_method_id

              AND cm.business_id =
                v_campaign.advertiser_business_id

              AND cm.is_active IS TRUE

              AND cm.is_approved IS TRUE
        ) THEN
            RETURN false;
        END IF;


        BEGIN

            v_current_url :=
                public.get_ad_contact_target_url(
                    v_campaign.advertiser_business_id,
                    v_campaign.target_contact_method_id
                );

        EXCEPTION

            WHEN raise_exception THEN
                RETURN false;

        END;


        RETURN (

            public.is_safe_ad_target_url(v_current_url)

            AND v_current_url =
                v_campaign.target_url

        ) IS TRUE;

    END IF;


    RETURN false;

END;
$function$;
ALTER FUNCTION public.is_public_ad_target_eligible(p_campaign_id uuid) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.is_public_ad_target_eligible(p_campaign_id uuid) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.is_public_ad_target_eligible(p_campaign_id uuid) TO "postgres";
GRANT EXECUTE ON FUNCTION public.is_public_ad_target_eligible(p_campaign_id uuid) TO "service_role";

CREATE OR REPLACE FUNCTION public.get_public_ads_storage(requested_placement text, current_business_id uuid DEFAULT NULL::uuid, include_interstitial boolean DEFAULT false)
 RETURNS TABLE(campaign_id uuid, campaign_type ad_campaign_type, title text, description text, target_label text, target_url text, advertiser_business_id uuid, priority integer, probability_weight numeric, asset_id uuid, asset_type ad_asset_type, asset_url text, asset_storage_bucket text, asset_storage_path text, asset_alt_text text, asset_sort_order integer, asset_duration_seconds integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

  select
    c.id as campaign_id,

    c.campaign_type,

    c.title,
    c.description,

    c.target_label,
    c.target_url,

    c.advertiser_business_id,

    c.priority,
    c.probability_weight,

    a.id as asset_id,
    a.asset_type,

    NULL::text AS asset_url,
    a.storage_bucket as asset_storage_bucket,
    a.storage_path as asset_storage_path,

    a.alt_text as asset_alt_text,
    a.sort_order as asset_sort_order,
    a.duration_seconds as asset_duration_seconds

  from public.ad_campaigns c

  join public.ad_assets a
    on a.campaign_id = c.id

  cross join public.ad_settings s

  where c.status = 'active'
 AND public.is_public_advertiser_eligible(c.advertiser_business_id)
AND public.is_public_ad_target_eligible(c.id)


        AND a.is_active = true

        -- L4.6.7I.3E.4.7H.8A
        AND a.storage_bucket = 'ad-assets'

        AND NULLIF(trim(a.storage_path), '') IS NOT NULL

        AND EXISTS (
            SELECT 1
            FROM storage.objects o
            WHERE o.bucket_id = 'ad-assets'
              AND o.name = a.storage_path
        )


    AND requested_placement = ANY(c.placement_scope)
    AND public.is_public_ad_placement_eligible(
        requested_placement,
        current_business_id
    )

    and (
      c.starts_at is null
      or c.starts_at <= now()
    )

    and (
      c.ends_at is null
      or c.ends_at >= now()
    )

    and (
      (
        c.campaign_type = 'fixed_banner'
        and s.fixed_banner_enabled = true
      )

      or

      (
        c.campaign_type = 'interstitial'
        and s.interstitial_enabled = true
        and include_interstitial = true
      )
    )

  order by
    c.priority desc,
    c.created_at desc,
    a.sort_order asc,
    a.created_at asc;

$function$;
ALTER FUNCTION public.get_public_ads_storage(requested_placement text, current_business_id uuid, include_interstitial boolean) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.get_public_ads_storage(requested_placement text, current_business_id uuid, include_interstitial boolean) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.get_public_ads_storage(requested_placement text, current_business_id uuid, include_interstitial boolean) TO "postgres";
GRANT EXECUTE ON FUNCTION public.get_public_ads_storage(requested_placement text, current_business_id uuid, include_interstitial boolean) TO "anon";
GRANT EXECUTE ON FUNCTION public.get_public_ads_storage(requested_placement text, current_business_id uuid, include_interstitial boolean) TO "authenticated";
GRANT EXECUTE ON FUNCTION public.get_public_ads_storage(requested_placement text, current_business_id uuid, include_interstitial boolean) TO "service_role";

CREATE OR REPLACE FUNCTION public.is_active_public_ad_asset(target_campaign_id uuid, target_asset_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
  select exists (
    select 1
    from public.ad_campaigns c
    left join public.ad_assets a
      on a.campaign_id = c.id
    cross join public.ad_settings s
    where c.id = target_campaign_id
      and (
        target_asset_id is null
        or a.id = target_asset_id
      )
      and c.status = 'active'
 AND public.is_public_advertiser_eligible(c.advertiser_business_id)
AND public.is_public_ad_target_eligible(c.id)
      and (
        target_asset_id is null
        or a.is_active = true
      )
      and (
        c.starts_at is null
        or c.starts_at <= now()
      )
      and (
        c.ends_at is null
        or c.ends_at >= now()
      )
      and (
        (
          c.campaign_type = 'fixed_banner'
          and s.fixed_banner_enabled = true
        )
        or (
          c.campaign_type = 'interstitial'
          and s.interstitial_enabled = true
        )
      )
  );
$function$;
ALTER FUNCTION public.is_active_public_ad_asset(target_campaign_id uuid, target_asset_id uuid) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.is_active_public_ad_asset(target_campaign_id uuid, target_asset_id uuid) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.is_active_public_ad_asset(target_campaign_id uuid, target_asset_id uuid) TO "postgres";
GRANT EXECUTE ON FUNCTION public.is_active_public_ad_asset(target_campaign_id uuid, target_asset_id uuid) TO "anon";
GRANT EXECUTE ON FUNCTION public.is_active_public_ad_asset(target_campaign_id uuid, target_asset_id uuid) TO "authenticated";
GRANT EXECUTE ON FUNCTION public.is_active_public_ad_asset(target_campaign_id uuid, target_asset_id uuid) TO "service_role";

CREATE OR REPLACE FUNCTION public.is_valid_public_ad_event(target_campaign_id uuid, target_asset_id uuid, target_page_path text, target_business_id uuid, target_event_kind text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
    SELECT EXISTS (
        SELECT 1
        FROM public.ad_campaigns AS c
        CROSS JOIN public.ad_settings AS s

        WHERE c.id = target_campaign_id

          AND c.status =
              'active'::public.ad_campaign_status
 AND public.is_public_advertiser_eligible(c.advertiser_business_id)
AND public.is_public_ad_target_eligible(c.id)

          AND (
              c.starts_at IS NULL
              OR c.starts_at <= now()
          )

          AND (
              c.ends_at IS NULL
              OR c.ends_at >= now()
          )

          AND (
              (
                  c.campaign_type =
                      'fixed_banner'::public.ad_campaign_type
                  AND s.fixed_banner_enabled = true
              )
              OR
              (
                  c.campaign_type =
                      'interstitial'::public.ad_campaign_type
                  AND s.interstitial_enabled = true
              )
          )

          AND (
              (
                  target_event_kind = 'appearance'
                  AND target_asset_id IS NULL
                  AND EXISTS (
                      SELECT 1
                      FROM public.ad_assets AS a
                      WHERE a.campaign_id = c.id
                        AND a.is_active = true
                  )
              )

              OR

              (
                  target_event_kind IN ('asset', 'click')
                  AND target_asset_id IS NOT NULL
                  AND EXISTS (
                      SELECT 1
                      FROM public.ad_assets AS a
                      WHERE a.id = target_asset_id
                        AND a.campaign_id = c.id
                        AND a.is_active = true
                  )
              )
          )

          AND (
              (
                  target_page_path = '/'
                  AND target_business_id IS NULL
                  AND 'home' = ANY(c.placement_scope)
              )

              OR

              (
                  target_page_path = '/negocios'
                  AND target_business_id IS NULL
                  AND 'negocios' = ANY(c.placement_scope)
              )

              OR

              (
                  target_page_path = '/productos'
                  AND target_business_id IS NULL
                  AND 'productos' = ANY(c.placement_scope)
              )

              OR

              (
                  target_page_path = '/noticias'
                  AND target_business_id IS NULL
                  AND 'noticias' = ANY(c.placement_scope)
              )

              OR

              (
                  target_page_path = '/clima'
                  AND target_business_id IS NULL
                  AND 'clima' = ANY(c.placement_scope)
              )

              OR

              (
                  'business_profile' = ANY(c.placement_scope)
                  AND target_business_id IS NOT NULL

                  AND EXISTS (
                      SELECT 1
                      FROM public.businesses AS b
                      WHERE b.id = target_business_id

                        AND target_page_path =
                            '/negocio/' || b.slug

                        AND public.is_public_business_eligible(b.id)
                  )
              )
          )
    );
$function$;
ALTER FUNCTION public.is_valid_public_ad_event(target_campaign_id uuid, target_asset_id uuid, target_page_path text, target_business_id uuid, target_event_kind text) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.is_valid_public_ad_event(target_campaign_id uuid, target_asset_id uuid, target_page_path text, target_business_id uuid, target_event_kind text) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.is_valid_public_ad_event(target_campaign_id uuid, target_asset_id uuid, target_page_path text, target_business_id uuid, target_event_kind text) TO "postgres";
GRANT EXECUTE ON FUNCTION public.is_valid_public_ad_event(target_campaign_id uuid, target_asset_id uuid, target_page_path text, target_business_id uuid, target_event_kind text) TO "anon";
GRANT EXECUTE ON FUNCTION public.is_valid_public_ad_event(target_campaign_id uuid, target_asset_id uuid, target_page_path text, target_business_id uuid, target_event_kind text) TO "authenticated";
GRANT EXECUTE ON FUNCTION public.is_valid_public_ad_event(target_campaign_id uuid, target_asset_id uuid, target_page_path text, target_business_id uuid, target_event_kind text) TO "service_role";

COMMIT;
