-- Inventario reproducible sobre esquema base compatible; NO ejecutar sin ensayo.

BEGIN;

SET LOCAL search_path = pg_catalog, public, pg_temp;

-- Cambio de retorno de tres RPC: DROP RESTRICT dentro de la transaccion.

DO $$ DECLARE n text; BEGIN FOREACH n IN ARRAY ARRAY['hide_business','publish_business','submit_business_for_review'] LOOP IF EXISTS (SELECT 1 FROM pg_proc WHERE oid=to_regprocedure(format('public.%I(uuid,text)',n)) AND prorettype <> 'uuid'::regtype) THEN EXECUTE format('DROP FUNCTION public.%I(uuid,text) RESTRICT',n); END IF; END LOOP; END $$;

CREATE OR REPLACE FUNCTION public.audit_subadmin_role_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    v_old_is_subadmin boolean := false;
    v_new_is_subadmin boolean := false;
    v_action text;
    v_target_user_id uuid;
BEGIN
    IF TG_OP = 'DELETE' THEN
        SELECT EXISTS (
            SELECT 1
            FROM public.roles AS r
            WHERE r.id = OLD.role_id
              AND r.key = 'subadmin'
        )
        INTO v_old_is_subadmin;

        v_target_user_id := OLD.user_id;

        IF v_old_is_subadmin AND OLD.is_active THEN
            v_action := 'revoked';
        END IF;

    ELSE
        SELECT EXISTS (
            SELECT 1
            FROM public.roles AS r
            WHERE r.id = NEW.role_id
              AND r.key = 'subadmin'
        )
        INTO v_new_is_subadmin;

        v_target_user_id := NEW.user_id;

        IF TG_OP = 'INSERT' THEN
            IF v_new_is_subadmin AND NEW.is_active THEN
                v_action := 'assigned';
            END IF;
        ELSE
            SELECT EXISTS (
                SELECT 1
                FROM public.roles AS r
                WHERE r.id = OLD.role_id
                  AND r.key = 'subadmin'
            )
            INTO v_old_is_subadmin;

            IF v_old_is_subadmin
               AND OLD.is_active
               AND (NOT v_new_is_subadmin OR NOT NEW.is_active)
            THEN
                v_action := 'revoked';

            ELSIF v_new_is_subadmin
               AND NEW.is_active
               AND (NOT v_old_is_subadmin OR NOT OLD.is_active)
            THEN
                v_action := 'assigned';
            END IF;
        END IF;
    END IF;

    IF v_action IS NOT NULL THEN
        INSERT INTO public.admin_role_change_events (
            actor_user_id,
            target_user_id,
            role_key,
            action
        )
        VALUES (
            auth.uid(),
            v_target_user_id,
            'subadmin',
            v_action
        );
    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    RETURN NEW;
END;
$function$;

ALTER FUNCTION public.audit_subadmin_role_change() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.audit_subadmin_role_change() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.audit_subadmin_role_change() TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.business_has_minimum_review_data(p_business_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

DECLARE

    v_business public.businesses%ROWTYPE;
    v_contact_count integer;
    v_location_count integer;
    v_business_type_requires_dates boolean;

BEGIN

    SELECT *
    INTO v_business
    FROM public.businesses
    WHERE id = p_business_id;

    IF NOT FOUND THEN
        RETURN false;
    END IF;

    -- Datos minimos para solicitar revision.
    -- La autorizacion administrativa se exige
    -- al publicar, no al solicitar revision.

    IF v_business.name IS NULL

       OR trim(v_business.name) = ''

       OR v_business.business_type_id IS NULL

       OR v_business.category_id IS NULL

       OR v_business.short_description IS NULL

       OR char_length(
           trim(v_business.short_description)
       ) < 10

    THEN
        RETURN false;
    END IF;

    -- Telefono o WhatsApp activo.

    SELECT count(*)
    INTO v_contact_count

    FROM public.contact_methods cm

    WHERE cm.business_id = p_business_id
      AND cm.is_active = true
      AND cm.type IN ('phone', 'whatsapp');

    IF v_contact_count = 0 THEN
        RETURN false;
    END IF;

    -- Ubicacion o informacion de servicio.

    SELECT count(*)
    INTO v_location_count

    FROM public.business_locations bl

    WHERE bl.business_id = p_business_id

      AND (
          bl.address_text IS NOT NULL

          OR bl.service_area_text IS NOT NULL

          OR bl.map_url IS NOT NULL

          OR bl.reference_notes IS NOT NULL
      );

    IF v_location_count = 0 THEN
        RETURN false;
    END IF;

    -- Validar tipo y vigencia.

    SELECT bt.requires_start_end_dates

    INTO v_business_type_requires_dates

    FROM public.business_types bt

    WHERE bt.id = v_business.business_type_id;

    IF NOT FOUND THEN
        RETURN false;
    END IF;

    IF v_business_type_requires_dates IS TRUE THEN

        IF v_business.starts_at IS NULL

           OR v_business.ends_at IS NULL

           OR v_business.ends_at <
              v_business.starts_at

        THEN
            RETURN false;
        END IF;

    END IF;

    RETURN true;

END;

$function$;

ALTER FUNCTION public.business_has_minimum_review_data(p_business_id uuid) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.business_has_minimum_review_data(p_business_id uuid) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.business_has_minimum_review_data(p_business_id uuid) TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.consume_business_notice_acceptance()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

BEGIN

    UPDATE public.business_notice_acceptances a

    SET

        consumed_at = now(),

        consumed_business_id = NEW.id

    WHERE a.request_id = NEW.creation_request_id

      AND a.user_id = NEW.owner_id

      AND a.notice_version = '1.0-2026-12-06'

      AND a.accepted_at >=
          now() - INTERVAL '24 hours'

      AND a.consumed_at IS NULL;


    IF NOT FOUND THEN

        RAISE EXCEPTION
            'No se pudo confirmar la aceptacion del aviso.'

        USING ERRCODE = '42501';

    END IF;


    RETURN NEW;

END;

$function$;

ALTER FUNCTION public.consume_business_notice_acceptance() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.consume_business_notice_acceptance() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.consume_business_notice_acceptance() TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.enforce_business_created_at()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
    IF TG_OP = 'INSERT' THEN
        NEW.created_at := now();
    ELSE
        NEW.created_at := OLD.created_at;
    END IF;

    RETURN NEW;
END;
$function$;

ALTER FUNCTION public.enforce_business_created_at() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.enforce_business_created_at() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.enforce_business_created_at() TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.get_ad_contact_target_url(target_business_id uuid, target_contact_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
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

ALTER FUNCTION public.get_ad_contact_target_url(target_business_id uuid, target_contact_id uuid) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.get_ad_contact_target_url(target_business_id uuid, target_contact_id uuid) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.get_ad_contact_target_url(target_business_id uuid, target_contact_id uuid) TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.get_public_profile_labels(profile_ids uuid[])
 RETURNS TABLE(id uuid, display_name text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

    SELECT

        p.id,

        COALESCE(

            NULLIF(TRIM(p.username), ''),

            'Usuario local'

        ) AS display_name

    FROM public.profiles p

    WHERE p.id = ANY(profile_ids)

      AND p.status =
          'active'::public.profile_status;

$function$;

ALTER FUNCTION public.get_public_profile_labels(profile_ids uuid[]) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.get_public_profile_labels(profile_ids uuid[]) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.get_public_profile_labels(profile_ids uuid[]) TO postgres, service_role, anon, authenticated;

CREATE OR REPLACE FUNCTION public.guard_profile_birthdate()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

BEGIN

    IF OLD.birthdate IS NOT NULL

       AND NEW.birthdate IS DISTINCT FROM OLD.birthdate

       AND NOT (
           current_user = 'postgres'
           AND auth.uid() IS NULL
           AND auth.role() IS DISTINCT FROM 'authenticated'
       )

    THEN

        RAISE EXCEPTION
            'La fecha de nacimiento registrada requiere una correccion administrativa.'

        USING ERRCODE = '42501';

    END IF;

    RETURN NEW;

END;

$function$;

ALTER FUNCTION public.guard_profile_birthdate() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.guard_profile_birthdate() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.guard_profile_birthdate() TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.handle_new_auth_user()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

DECLARE

    registered_role_id uuid;

    incoming_full_name text;

    incoming_birthdate date;

    incoming_sex text;

    incoming_privacy_accepted_at timestamptz;

    incoming_profile_completed_at timestamptz;

BEGIN

    incoming_full_name := NULLIF(

        TRIM(

            COALESCE(

                NEW.raw_user_meta_data ->> 'full_name',

                NEW.raw_user_meta_data ->> 'name',

                ''

            )

        ),

        ''

    );


    incoming_birthdate :=

        CASE

            WHEN COALESCE(
                NEW.raw_user_meta_data ->> 'birthdate',
                ''
            ) ~ '^\d{4}-\d{2}-\d{2}$'

            THEN (
                NEW.raw_user_meta_data ->> 'birthdate'
            )::date

            ELSE NULL

        END;


    incoming_sex :=

        CASE

            WHEN NEW.raw_user_meta_data ->> 'sex'

            IN ('male', 'female')

            THEN NEW.raw_user_meta_data ->> 'sex'

            ELSE NULL

        END;


    incoming_privacy_accepted_at :=

        CASE

            WHEN COALESCE(
                NEW.raw_user_meta_data
                    ->> 'privacy_accepted_at',
                ''
            ) <> ''

            THEN now()

            ELSE NULL

        END;


    incoming_profile_completed_at :=

        CASE

            WHEN incoming_full_name IS NOT NULL

             AND incoming_birthdate IS NOT NULL

             AND incoming_privacy_accepted_at IS NOT NULL

            THEN now()

            ELSE NULL

        END;


    INSERT INTO public.profiles (

        id,

        email,

        full_name,

        birthdate,

        sex,

        privacy_accepted_at,

        profile_completed_at

    )

    VALUES (

        NEW.id,

        NEW.email,

        incoming_full_name,

        incoming_birthdate,

        incoming_sex,

        incoming_privacy_accepted_at,

        incoming_profile_completed_at

    )

    ON CONFLICT (id) DO UPDATE

    SET

        email = EXCLUDED.email,

        full_name = COALESCE(
            public.profiles.full_name,
            EXCLUDED.full_name
        ),

        birthdate = COALESCE(
            public.profiles.birthdate,
            EXCLUDED.birthdate
        ),

        sex = COALESCE(
            public.profiles.sex,
            EXCLUDED.sex
        ),

        privacy_accepted_at = COALESCE(
            public.profiles.privacy_accepted_at,
            EXCLUDED.privacy_accepted_at
        ),

        profile_completed_at = COALESCE(
            public.profiles.profile_completed_at,
            EXCLUDED.profile_completed_at
        ),

        updated_at = now();


    -- Conservar la asignacion del rol comunitario.

    SELECT id

    INTO registered_role_id

    FROM public.roles

    WHERE key = 'registered_user';


    IF registered_role_id IS NOT NULL THEN

        INSERT INTO public.user_roles (

            user_id,

            role_id,

            assigned_by,

            is_active

        )

        VALUES (

            NEW.id,

            registered_role_id,

            NULL,

            true

        )

        ON CONFLICT (user_id, role_id)

        DO NOTHING;

    END IF;


    RETURN NEW;

END;

$function$;

ALTER FUNCTION public.handle_new_auth_user() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.handle_new_auth_user() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.handle_new_auth_user() TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.handle_new_business_defaults()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  insert into public.business_settings (
    business_id,
    visual_mode
  )
  values (
    new.id,
    'classic'
  )
  on conflict (business_id) do nothing;

  return new;
end;
$function$;

ALTER FUNCTION public.handle_new_business_defaults() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.handle_new_business_defaults() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.handle_new_business_defaults() TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.is_public_advertiser_eligible(p_business_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

    SELECT EXISTS (

        SELECT 1

        FROM public.businesses b

        WHERE b.id = p_business_id

          AND b.status =
              'published'::public.business_status

          AND b.is_published IS TRUE

          AND b.is_adult_content IS FALSE

          AND b.show_in_search IS TRUE

          AND (
              b.expires_at IS NULL
              OR b.expires_at >= now()
          )

    );

$function$;

ALTER FUNCTION public.is_public_advertiser_eligible(p_business_id uuid) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.is_public_advertiser_eligible(p_business_id uuid) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.is_public_advertiser_eligible(p_business_id uuid) TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.prevent_business_creation_request_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN

    IF NEW.creation_request_id
       IS DISTINCT FROM OLD.creation_request_id
    THEN

        RAISE EXCEPTION
            'No se puede modificar el identificador original de creacion del negocio.';

    END IF;

    RETURN NEW;

END;
$function$;

ALTER FUNCTION public.prevent_business_creation_request_change() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.prevent_business_creation_request_change() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.prevent_business_creation_request_change() TO PUBLIC, postgres, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.sabinapp_local_date()
 RETURNS date
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'pg_temp'
AS $function$

    SELECT (
        CURRENT_TIMESTAMP
        AT TIME ZONE 'America/Monterrey'
    )::date;

$function$;

ALTER FUNCTION public.sabinapp_local_date() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.sabinapp_local_date() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.sabinapp_local_date() TO postgres, service_role, authenticated, supabase_auth_admin;

CREATE OR REPLACE FUNCTION public.set_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  new.updated_at = now();
  return new;
end;
$function$;

ALTER FUNCTION public.set_updated_at() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.set_updated_at() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.set_updated_at() TO PUBLIC, postgres, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.slugify(input_text text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select trim(
    both '-' from regexp_replace(
      lower(
        translate(
          trim(coalesce(input_text, '')),
          'áéíóúÁÉÍÓÚñÑüÜ',
          'aeiouAEIOUnNuU'
        )
      ),
      '[^a-z0-9]+',
      '-',
      'g'
    )
  );
$function$;

ALTER FUNCTION public.slugify(input_text text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.slugify(input_text text) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.slugify(input_text text) TO PUBLIC, postgres, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.validate_business_temporal_lifecycle()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    tipo_requiere_fechas boolean;
BEGIN
    IF NEW.status IN (
        'pending_review',
        'approved',
        'published'
    ) THEN

        SELECT bt.requires_start_end_dates
        INTO tipo_requiere_fechas
        FROM public.business_types bt
        WHERE bt.id = NEW.business_type_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION
                'El tipo de negocio no existe.';
        END IF;

        IF tipo_requiere_fechas
           AND (
               NEW.starts_at IS NULL
               OR NEW.ends_at IS NULL
               OR NEW.expires_at IS NULL
           )
        THEN
            RAISE EXCEPTION
                'El negocio temporal necesita fechas completas antes de pasar a revision, aprobacion o publicacion.';
        END IF;

    END IF;

    RETURN NEW;
END;
$function$;

ALTER FUNCTION public.validate_business_temporal_lifecycle() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.validate_business_temporal_lifecycle() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.validate_business_temporal_lifecycle() TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.get_my_age_group()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

    SELECT COALESCE(

        (

            SELECT

                CASE

                    WHEN p.birthdate IS NULL
                        THEN 'unknown'

                    WHEN p.birthdate >
                         public.sabinapp_local_date()
                        THEN 'unknown'

                    WHEN p.birthdate < (
                        public.sabinapp_local_date()
                        - INTERVAL '120 years'
                    )::date
                        THEN 'unknown'

                    WHEN p.birthdate > (
                        public.sabinapp_local_date()
                        - INTERVAL '13 years'
                    )::date
                        THEN 'underage'

                    WHEN p.birthdate > (
                        public.sabinapp_local_date()
                        - INTERVAL '18 years'
                    )::date
                        THEN 'minor'

                    ELSE 'adult'

                END

            FROM public.profiles p

            WHERE p.id = auth.uid()

              AND p.status =
                  'active'::public.profile_status

        ),

        'unknown'

    );

$function$;

ALTER FUNCTION public.get_my_age_group() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.get_my_age_group() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.get_my_age_group() TO postgres, service_role, authenticated;

CREATE OR REPLACE FUNCTION public.get_public_ads_storage(requested_placement text, current_business_id uuid DEFAULT NULL::uuid, include_interstitial boolean DEFAULT false)
 RETURNS TABLE(campaign_id uuid, campaign_type ad_campaign_type, title text, description text, target_label text, target_url text, advertiser_business_id uuid, priority integer, probability_weight numeric, asset_id uuid, asset_type ad_asset_type, asset_url text, asset_storage_bucket text, asset_storage_path text, asset_alt_text text, asset_sort_order integer, asset_duration_seconds integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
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

    a.url as asset_url,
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

    and a.is_active = true

    and requested_placement =
        any(c.placement_scope)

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

ALTER FUNCTION public.get_public_ads_storage(requested_placement text, current_business_id uuid, include_interstitial boolean) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.get_public_ads_storage(requested_placement text, current_business_id uuid, include_interstitial boolean) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.get_public_ads_storage(requested_placement text, current_business_id uuid, include_interstitial boolean) TO postgres, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.guard_business_member_age()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

BEGIN

    IF NOT EXISTS (

        SELECT 1

        FROM public.profiles p

        WHERE p.id = NEW.user_id

          AND p.status =
              'active'::public.profile_status

          AND p.birthdate IS NOT NULL

          AND p.birthdate <= (
              public.sabinapp_local_date()
              - INTERVAL '18 years'
          )::date

          AND p.birthdate >= (
              public.sabinapp_local_date()
              - INTERVAL '120 years'
          )::date

    ) THEN

        RAISE EXCEPTION
            'Los colaboradores de negocios deben ser adultos con perfil activo.'

        USING ERRCODE = '42501';

    END IF;


    RETURN NEW;

END;

$function$;

ALTER FUNCTION public.guard_business_member_age() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.guard_business_member_age() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.guard_business_member_age() TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.guard_privileged_role_age()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

DECLARE

    v_role_key text;
    v_target_is_adult boolean;

BEGIN

    -- Permitir revocar o desactivar roles.

    IF NEW.is_active IS DISTINCT FROM true THEN

        RETURN NEW;

    END IF;


    -- Identificar el rol solicitado.

    SELECT r.key
    INTO v_role_key

    FROM public.roles r

    WHERE r.id = NEW.role_id;


    IF v_role_key IS NULL THEN

        RAISE EXCEPTION
            'El rol solicitado no existe.'

        USING ERRCODE = '23503';

    END IF;


    -- El rol comunitario no requiere mayoria de edad.

    IF v_role_key = 'registered_user' THEN

        RETURN NEW;

    END IF;


    -- Los demas roles requieren un perfil adulto activo.

    SELECT EXISTS (

        SELECT 1

        FROM public.profiles p

        WHERE p.id = NEW.user_id

          AND p.status =
              'active'::public.profile_status

          AND p.birthdate IS NOT NULL

          AND p.birthdate <=
              (public.sabinapp_local_date() - INTERVAL '18 years')::date

          AND p.birthdate >=
              (public.sabinapp_local_date() - INTERVAL '120 years')::date

    )

    INTO v_target_is_adult;


    IF v_target_is_adult IS DISTINCT FROM true THEN

        RAISE EXCEPTION
            'Los roles comerciales y administrativos requieren un usuario adulto con perfil activo.'

        USING ERRCODE = '42501';

    END IF;


    RETURN NEW;

END;

$function$;

ALTER FUNCTION public.guard_privileged_role_age() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.guard_privileged_role_age() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.guard_privileged_role_age() TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.is_active_public_ad_asset(target_campaign_id uuid, target_asset_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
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

ALTER FUNCTION public.is_active_public_ad_asset(target_campaign_id uuid, target_asset_id uuid) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.is_active_public_ad_asset(target_campaign_id uuid, target_asset_id uuid) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.is_active_public_ad_asset(target_campaign_id uuid, target_asset_id uuid) TO postgres, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.is_valid_public_ad_event(target_campaign_id uuid, target_asset_id uuid, target_page_path text, target_business_id uuid, target_event_kind text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
    SELECT EXISTS (
        SELECT 1
        FROM public.ad_campaigns AS c
        CROSS JOIN public.ad_settings AS s

        WHERE c.id = target_campaign_id

          AND c.status =
              'active'::public.ad_campaign_status
 AND public.is_public_advertiser_eligible(c.advertiser_business_id)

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

                        AND b.status =
                            'published'::public.business_status

                        AND b.is_published = true
                        AND b.is_adult_content = false
                        AND b.show_in_search = true

                        AND (
                            b.expires_at IS NULL
                            OR b.expires_at >= now()
                        )
                  )
              )
          )
    );
$function$;

ALTER FUNCTION public.is_valid_public_ad_event(target_campaign_id uuid, target_asset_id uuid, target_page_path text, target_business_id uuid, target_event_kind text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.is_valid_public_ad_event(target_campaign_id uuid, target_asset_id uuid, target_page_path text, target_business_id uuid, target_event_kind text) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.is_valid_public_ad_event(target_campaign_id uuid, target_asset_id uuid, target_page_path text, target_business_id uuid, target_event_kind text) TO postgres, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.has_permission(permission_key text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

    SELECT EXISTS (
        SELECT 1

        FROM public.user_roles ur

        JOIN public.profiles pr
            ON pr.id = ur.user_id

        JOIN public.roles r
            ON r.id = ur.role_id

        JOIN public.role_permissions rp
            ON rp.role_id = r.id

        JOIN public.permissions perm
            ON perm.id = rp.permission_id

        WHERE ur.user_id = auth.uid()

          AND ur.is_active = true

          AND pr.status = 'active'::public.profile_status

          AND perm.key = $1

          AND (
              -- Los adultos conservan sus permisos.
              public.get_my_age_group() = 'adult'

              OR (

                  -- Permisos comunitarios para adolescentes.
                  public.get_my_age_group() = 'minor'

                  AND r.key = 'registered_user'

                  AND perm.key IN (
                      'coupons.receive',
                      'public.create_reports',
                      'reviews.create'
                  )

              )
          )
    );

$function$;

ALTER FUNCTION public.has_permission(permission_key text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.has_permission(permission_key text) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.has_permission(permission_key text) TO postgres, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.has_role(role_key text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

    SELECT EXISTS (
        SELECT 1

        FROM public.user_roles ur

        JOIN public.profiles pr
            ON pr.id = ur.user_id

        JOIN public.roles r
            ON r.id = ur.role_id

        WHERE ur.user_id = auth.uid()

          AND ur.is_active = true

          AND pr.status = 'active'::public.profile_status

          AND r.key = $1

          AND (
              public.get_my_age_group() = 'adult'

              OR (
                  public.get_my_age_group() = 'minor'
                  AND r.key = 'registered_user'
              )
          )
    );

$function$;

ALTER FUNCTION public.has_role(role_key text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.has_role(role_key text) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.has_role(role_key text) TO postgres, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.is_current_user_adult()
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

    SELECT public.get_my_age_group() = 'adult';

$function$;

ALTER FUNCTION public.is_current_user_adult() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.is_current_user_adult() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.is_current_user_adult() TO postgres, service_role, authenticated;

CREATE OR REPLACE FUNCTION public.is_profile_complete(target_user_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

    SELECT COALESCE(

        target_user_id = auth.uid()

        AND public.get_my_age_group() IN (
            'minor',
            'adult'
        )

        AND EXISTS (

            SELECT 1

            FROM public.profiles AS p

            WHERE p.id = target_user_id

              AND p.status =
                  'active'::public.profile_status

              AND NULLIF(
                  TRIM(p.full_name), ''
              ) IS NOT NULL

              AND p.birthdate IS NOT NULL

              AND p.privacy_accepted_at IS NOT NULL

              AND p.profile_completed_at IS NOT NULL

        ),

        false

    );

$function$;

ALTER FUNCTION public.is_profile_complete(target_user_id uuid) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.is_profile_complete(target_user_id uuid) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.is_profile_complete(target_user_id uuid) TO postgres, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.accept_business_restricted_notice(p_accepted boolean, p_version text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

DECLARE
    v_id uuid;

BEGIN

    IF auth.uid() IS NULL

       OR NOT public.is_profile_complete(auth.uid())

       OR NOT public.has_permission('business.create')

    THEN

        RAISE EXCEPTION
            'No tienes permiso para registrar negocios.'

        USING ERRCODE = '42501';

    END IF;


    IF p_accepted IS DISTINCT FROM true

       OR p_version IS DISTINCT FROM
           '1.0-2026-12-06'

    THEN

        RAISE EXCEPTION
            'Debes aceptar la version vigente del aviso.'

        USING ERRCODE = '42501';

    END IF;


    INSERT INTO public.business_notice_acceptances (
        user_id,
        notice_version
    )

    VALUES (
        auth.uid(),
        p_version
    )

    RETURNING request_id INTO v_id;

    RETURN v_id;

END;

$function$;

ALTER FUNCTION public.accept_business_restricted_notice(p_accepted boolean, p_version text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.accept_business_restricted_notice(p_accepted boolean, p_version text) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.accept_business_restricted_notice(p_accepted boolean, p_version text) TO postgres, service_role, authenticated;

CREATE OR REPLACE FUNCTION public.admin_manage_business(p_business_id uuid, p_action text, p_reason text DEFAULT NULL::text, p_days integer DEFAULT NULL::integer)
 RETURNS TABLE(id uuid, slug text, status business_status)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

DECLARE

    v_business public.businesses%ROWTYPE;

    v_now timestamptz := now();

    v_expires_at timestamptz;

    v_reason text := NULLIF(trim(p_reason), '');

BEGIN

    -- =================================================
    -- 1. VALIDAR IDENTIDAD Y PERMISOS
    -- =================================================

    IF auth.uid() IS NULL

       OR public.is_current_user_adult()
            IS DISTINCT FROM true

       OR public.is_profile_complete(auth.uid())
            IS DISTINCT FROM true

       OR public.has_permission(
           'admin.review_businesses'
       ) IS DISTINCT FROM true

    THEN

        RAISE EXCEPTION
            'No tienes permiso para administrar negocios.'

        USING ERRCODE = '42501';

    END IF;


    -- =================================================
    -- 2. VALIDAR OPERACION
    -- =================================================

    IF p_action IS NULL

       OR p_action NOT IN (

           'approve',

           'reject',

           'hide',

           'publish',

           'extend',

           'restore',

           'archive',

           'send_to_review', 'suspend', 'unsuspend')

    THEN

        RAISE EXCEPTION
            'Operacion administrativa no permitida.'

        USING ERRCODE = '22023';

    END IF;


    -- =================================================
    -- 3. BLOQUEAR NEGOCIO
    -- =================================================

    SELECT b.*

    INTO v_business

    FROM public.businesses b

    WHERE b.id = p_business_id

    FOR UPDATE;


    IF NOT FOUND THEN

        RAISE EXCEPTION
            'Negocio no disponible.'

        USING ERRCODE = 'P0002';

    END IF;


    -- =================================================
    -- 4. EJECUTAR OPERACION AUTORIZADA
    -- =================================================



    -- L4.6.7I.2AG: LIMITE DE MOTIVOS ADMINISTRATIVOS

    IF p_action IN (

        'reject',

        'suspend',

        'unsuspend'

    ) THEN

        IF COALESCE(length(v_reason), 0)
            NOT BETWEEN 10 AND 1000

        THEN

            RAISE EXCEPTION
                'El motivo debe tener entre 10 y 1000 caracteres.'

            USING ERRCODE = '22023';

        END IF;

    END IF;


    CASE p_action




        -- =============================================
        -- APROBAR NEGOCIO
        -- =============================================

        WHEN 'approve' THEN

            IF v_business.status <> 'pending_review' THEN

                RAISE EXCEPTION
                    'Solo puedes aprobar negocios pendientes de revision.'

                USING ERRCODE = '22023';

            END IF;


            UPDATE public.businesses b

            SET

                status = 'approved',

                is_published = false,

                show_in_search =
                    NOT b.is_adult_content,

                show_in_home =
                    NOT b.is_adult_content,

                approved_at = v_now,

                approved_by = auth.uid(),

                owner_confirmed_authorization = true,

                rejected_at = NULL,

                rejected_by = NULL,

                rejection_reason = NULL,

                suspended_at = NULL,

                suspended_by = NULL,

                suspension_reason = NULL,

                hidden_at = NULL

            WHERE b.id = p_business_id;


        -- =============================================
        -- RECHAZAR NEGOCIO
        -- =============================================

        WHEN 'reject' THEN

            IF v_business.status NOT IN (
                'pending_review',
                'approved'
            ) THEN

                RAISE EXCEPTION
                    'Estado no permitido para rechazo.'

                USING ERRCODE = '22023';

            END IF;


            IF COALESCE(length(v_reason), 0) < 10 THEN

                RAISE EXCEPTION
                    'El motivo debe tener al menos 10 caracteres.'

                USING ERRCODE = '22023';

            END IF;


            UPDATE public.businesses b

            SET

                status = 'rejected',

                is_published = false,

                show_in_search = false,

                show_in_home = false,

                rejected_at = v_now,

                rejected_by = auth.uid(),

                rejection_reason = v_reason,

                approved_at = NULL,

                approved_by = NULL,

                owner_confirmed_authorization = false,

                published_at = NULL,

                hidden_at = NULL

            WHERE b.id = p_business_id;


        -- =============================================
        -- OCULTAR NEGOCIO
        -- =============================================

        WHEN 'hide' THEN

            IF v_business.status <> 'published' THEN

                RAISE EXCEPTION
                    'Solo puedes ocultar negocios publicados.'

                USING ERRCODE = '22023';

            END IF;


            UPDATE public.businesses b

            SET

                status = 'hidden',

                is_published = false,

                show_in_home = false,

                show_in_search = false,

                hidden_at = v_now

            WHERE b.id = p_business_id;


        -- =============================================
        -- PUBLICAR O RESTAURAR NEGOCIO
        -- =============================================

        WHEN 'publish', 'restore' THEN

            IF (

                p_action = 'publish'

                AND v_business.status <> 'approved'

            )

            OR (

                p_action = 'restore'

                AND v_business.status <> 'hidden'

            )

            THEN

                RAISE EXCEPTION
                    'Estado no permitido para publicacion.'

                USING ERRCODE = '22023';

            END IF;


            IF v_business.approved_at IS NULL

               OR v_business.approved_by IS NULL

               OR v_business.owner_confirmed_authorization
                    IS DISTINCT FROM true

               OR v_business.is_adult_content
                    IS DISTINCT FROM false

               OR (

                   v_business.expires_at IS NOT NULL

                   AND v_business.expires_at < v_now

               )

            THEN

                RAISE EXCEPTION
                    'El negocio no cumple los requisitos de publicacion.'

                USING ERRCODE = '22023';

            END IF;


            UPDATE public.businesses b

            SET

                status = 'published',

                is_published = true,

                show_in_search = true,

                show_in_home = true,

                published_at = v_now,

                hidden_at = NULL,

                rejected_at = NULL,

                rejected_by = NULL,

                rejection_reason = NULL,

                suspended_at = NULL,

                suspended_by = NULL,

                suspension_reason = NULL

            WHERE b.id = p_business_id;


        -- =============================================
        -- EXTENDER VIGENCIA
        -- =============================================

        WHEN 'extend' THEN

            IF p_days IS NULL

               OR p_days NOT IN (
                   30,
                   90,
                   180,
                   365
               )

            THEN

                RAISE EXCEPTION
                    'Periodo de vigencia no permitido.'

                USING ERRCODE = '22023';

            END IF;


            -- Duracion exacta de 24 horas por dia.

            v_expires_at :=

                v_now

                + p_days * INTERVAL '24 hours';


            IF v_business.starts_at IS NOT NULL

               AND v_business.starts_at > v_expires_at

            THEN

                RAISE EXCEPTION
                    'La vigencia no puede terminar antes del inicio.'

                USING ERRCODE = '22023';

            END IF;


            UPDATE public.businesses b

            SET

                starts_at =
                    COALESCE(b.starts_at, v_now),

                ends_at = v_expires_at,

                expires_at = v_expires_at

            WHERE b.id = p_business_id;


        -- =============================================
        -- ARCHIVAR NEGOCIO
        -- =============================================

        WHEN 'archive' THEN

            IF v_business.status NOT IN (

                'hidden',

                'rejected',

                'expired'

            )

            AND NOT (

                v_business.status = 'published'

                AND v_business.expires_at IS NOT NULL

                AND v_business.expires_at < v_now

            )

            THEN

                RAISE EXCEPTION
                    'Estado no permitido para archivar.'

                USING ERRCODE = '22023';

            END IF;


            UPDATE public.businesses b

            SET

                status = 'archived',

                is_published = false,

                show_in_home = false,

                show_in_search = false,

                archived_at = v_now

            WHERE b.id = p_business_id;


        -- =============================================
        -- DEVOLVER NEGOCIO A REVISION
        -- =============================================

        WHEN 'send_to_review' THEN

            IF v_business.status <> 'published'

               OR v_business.is_published
                    IS DISTINCT FROM true

            THEN

                RAISE EXCEPTION
                    'Solo puedes devolver a revision negocios publicados.'

                USING ERRCODE = '22023';

            END IF;


            UPDATE public.businesses b

            SET

                status = 'pending_review',

                is_published = false,

                show_in_search = false,

                show_in_home = false,

                submitted_at = v_now,

                published_at = NULL,

                hidden_at = v_now,

                approved_at = NULL,

                approved_by = NULL,

                owner_confirmed_authorization = false,

                rejected_at = NULL,

                rejected_by = NULL,

                rejection_reason = NULL

            WHERE b.id = p_business_id;




        -- L4.6.7I.2Z: SUSPENSION CONTROLADA

        WHEN 'suspend' THEN

            IF v_business.status NOT IN (
                'approved',
                'published',
                'hidden'
            ) THEN

                RAISE EXCEPTION
                    'Estado no permitido para suspender.'

                USING ERRCODE = '22023';

            END IF;


            IF COALESCE(length(v_reason), 0) < 10 THEN

                RAISE EXCEPTION
                    'El motivo de suspension debe tener al menos 10 caracteres.'

                USING ERRCODE = '22023';

            END IF;


            UPDATE public.businesses b

            SET

                status = 'suspended',

                is_published = false,

                show_in_home = false,

                show_in_search = false,

                suspended_at = v_now,

                suspended_by = auth.uid(),

                suspension_reason = v_reason

            WHERE b.id = p_business_id;


            INSERT INTO public.business_review_logs (

                business_id,

                actor_id,

                action,

                notes

            )

            VALUES (

                p_business_id,

                auth.uid(),

                'suspended',

                v_reason

            );


        -- L4.6.7I.2Z: LEVANTAR SUSPENSION

        WHEN 'unsuspend' THEN

            IF v_business.status <> 'suspended' THEN

                RAISE EXCEPTION
                    'El negocio no esta suspendido.'

                USING ERRCODE = '22023';

            END IF;


            IF COALESCE(length(v_reason), 0) < 10 THEN

                RAISE EXCEPTION
                    'Indica el motivo para levantar la suspension.'

                USING ERRCODE = '22023';

            END IF;


            IF public.business_has_minimum_review_data(
                p_business_id
            ) IS DISTINCT FROM true THEN

                RAISE EXCEPTION
                    'El negocio no cumple los datos minimos para revision.'

                USING ERRCODE = '22023';

            END IF;


            UPDATE public.businesses b

            SET

                status = 'pending_review',

                is_published = false,

                show_in_home = false,

                show_in_search = false,

                suspended_at = NULL,

                suspended_by = NULL,

                suspension_reason = NULL,

                approved_at = NULL,

                approved_by = NULL,

                owner_confirmed_authorization = false,

                submitted_at = v_now,

                published_at = NULL,

                hidden_at = NULL,

                rejected_at = NULL,

                rejected_by = NULL,

                rejection_reason = NULL

            WHERE b.id = p_business_id;


            INSERT INTO public.business_review_logs (

                business_id,

                actor_id,

                action,

                notes

            )

            VALUES (

                p_business_id,

                auth.uid(),

                'unsuspended',

                v_reason

            );


        END CASE;




    -- =================================================
    -- 5. DEVOLVER SOLO RESULTADO NECESARIO
    -- =================================================



    -- L4.6.7I.2AE: RESOLUCION ATOMICA DE AVISOS

    IF p_action = 'send_to_review' THEN

        UPDATE public.business_change_events e

        SET

            review_status = 'sent_to_review',

            resolved_at = v_now,

            resolved_by = auth.uid(),

            admin_note =
                'El negocio fue retirado del publico y enviado nuevamente a revision.'

        WHERE e.business_id = p_business_id

          AND e.review_status = 'unseen';

    END IF;

    RETURN QUERY



    SELECT

        b.id,

        b.slug,

        b.status

    FROM public.businesses b

    WHERE b.id = p_business_id;

END;

$function$;

ALTER FUNCTION public.admin_manage_business(p_business_id uuid, p_action text, p_reason text, p_days integer) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.admin_manage_business(p_business_id uuid, p_action text, p_reason text, p_days integer) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.admin_manage_business(p_business_id uuid, p_action text, p_reason text, p_days integer) TO postgres, service_role, authenticated;

CREATE OR REPLACE FUNCTION public.approve_business(p_business_id uuid, p_notes text DEFAULT NULL::text)
 RETURNS businesses
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_business public.businesses%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Debes iniciar sesión.';
  end if;

  if not public.has_permission('admin.review_businesses') then
    raise exception 'No tienes permiso para aprobar negocios.';
  end if;

  select *
  into v_business
  from public.businesses
  where id = p_business_id;

  if not found then
    raise exception 'Negocio no encontrado.';
  end if;

  if v_business.status in ('suspended', 'archived', 'expired') then
    raise exception 'No puedes aprobar un negocio suspendido, archivado o expirado.';
  end if;

  update public.businesses
  set
    status = 'approved',
    approved_at = now(),
    approved_by = auth.uid(),
    rejected_at = null,
    rejected_by = null,
    rejection_reason = null
  where id = p_business_id
  returning * into v_business;

  insert into public.business_review_logs (
    business_id,
    actor_id,
    action,
    notes
  )
  values (
    p_business_id,
    auth.uid(),
    'approved',
    p_notes
  );

  return v_business;
end;
$function$;

ALTER FUNCTION public.approve_business(p_business_id uuid, p_notes text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.approve_business(p_business_id uuid, p_notes text) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.approve_business(p_business_id uuid, p_notes text) TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.archive_business(p_business_id uuid, p_notes text DEFAULT NULL::text)
 RETURNS businesses
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_business public.businesses%rowtype;
begin


    -- L4.6.4C: adult access guard

    IF public.is_current_user_adult()
       IS DISTINCT FROM true
    THEN

        RAISE EXCEPTION
            'Debes ser mayor de edad para realizar esta operacion comercial.'

        USING ERRCODE = '42501';

    END IF;


  if auth.uid() is null then
    raise exception 'Debes iniciar sesión.';
  end if;

  select *
  into v_business
  from public.businesses
  where id = p_business_id;

  if not found then
    raise exception 'Negocio no encontrado.';
  end if;

  if v_business.owner_id <> auth.uid()
    and not public.has_permission('admin.review_businesses')
  then
    raise exception 'No tienes permiso para archivar este negocio.';
  end if;

  update public.businesses
  set
    status = 'archived',
    is_published = false
  where id = p_business_id
  returning * into v_business;

  insert into public.business_review_logs (
    business_id,
    actor_id,
    action,
    notes
  )
  values (
    p_business_id,
    auth.uid(),
    'archived',
    p_notes
  );

  return v_business;
end;
$function$;

ALTER FUNCTION public.archive_business(p_business_id uuid, p_notes text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.archive_business(p_business_id uuid, p_notes text) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.archive_business(p_business_id uuid, p_notes text) TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.create_owned_business(p_creation_request_id uuid, p_business_type_id uuid, p_category_id uuid, p_name text, p_slug text, p_short_description text, p_long_description text DEFAULT NULL::text, p_starts_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_ends_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(id uuid)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

DECLARE

    v_user_id uuid := auth.uid();

    v_name text := trim(p_name);

    v_slug text := trim(p_slug);

    v_short_description text :=
        trim(p_short_description);

    v_long_description text :=
        NULLIF(trim(p_long_description), '');

    v_requires_dates boolean;

    v_is_adult boolean;

BEGIN

    -- =================================================
    -- 1. IDENTIDAD Y PERMISOS
    -- =================================================

    IF v_user_id IS NULL

       OR public.is_current_user_adult()
            IS DISTINCT FROM true

       OR public.is_profile_complete(v_user_id)
            IS DISTINCT FROM true

       OR public.has_permission('business.create')
            IS DISTINCT FROM true

    THEN

        RAISE EXCEPTION
            'No tienes permiso para registrar negocios.'

        USING ERRCODE = '42501';

    END IF;


    -- =================================================
    -- 2. VALIDAR SOLICITUD DE REGISTRO
    -- =================================================

    IF p_creation_request_id IS NULL

       OR p_creation_request_id::text !~

          '^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'

    THEN

        RAISE EXCEPTION
            'Identificador de solicitud invalido.'

        USING ERRCODE = '22023';

    END IF;


    -- =================================================
    -- 3. VALIDAR NOMBRE
    -- =================================================

    IF v_name IS NULL

       OR length(v_name) NOT BETWEEN 2 AND 120

    THEN

        RAISE EXCEPTION
            'El nombre debe tener entre 2 y 120 caracteres.'

        USING ERRCODE = '22023';

    END IF;


    -- =================================================
    -- 4. VALIDAR DESCRIPCION CORTA
    -- =================================================

    IF v_short_description IS NULL

       OR length(v_short_description)
            NOT BETWEEN 10 AND 240

    THEN

        RAISE EXCEPTION
            'La descripcion corta debe tener entre 10 y 240 caracteres.'

        USING ERRCODE = '22023';

    END IF;


    -- =================================================
    -- 5. VALIDAR SLUG
    -- =================================================

    IF v_slug IS NULL

       OR length(v_slug) < 3

       OR v_slug !~ '^[a-z0-9]+(-[a-z0-9]+)*$'

    THEN

        RAISE EXCEPTION
            'El identificador publico del negocio es invalido.'

        USING ERRCODE = '22023';

    END IF;


    -- =================================================
    -- 6. VALIDAR TIPO Y CATEGORIA
    -- =================================================

    SELECT

        bt.requires_start_end_dates,

        bt.is_adult_related

    INTO

        v_requires_dates,

        v_is_adult

    FROM public.business_types bt

    JOIN public.categories c

        ON c.business_type_id = bt.id

    WHERE bt.id = p_business_type_id

      AND bt.is_active IS TRUE

      AND c.id = p_category_id

      AND c.is_active IS TRUE;


    IF NOT FOUND THEN

        RAISE EXCEPTION
            'El tipo o categoria del negocio no es valido.'

        USING ERRCODE = '22023';

    END IF;


    IF v_is_adult IS NULL THEN

        RAISE EXCEPTION
            'No se pudo determinar la clasificacion del negocio.'

        USING ERRCODE = '22023';

    END IF;


    -- =================================================
    -- 7. VALIDAR VIGENCIA
    -- =================================================

    IF v_requires_dates IS TRUE THEN

        IF p_starts_at IS NULL

           OR p_ends_at IS NULL

           OR p_ends_at < p_starts_at

        THEN

            RAISE EXCEPTION
                'Las fechas de vigencia no son validas.'

            USING ERRCODE = '22023';

        END IF;

    ELSE

        p_starts_at := NULL;

        p_ends_at := NULL;

    END IF;


    -- =================================================
    -- 8. REGISTRAR EXCLUSIVAMENTE COMO BORRADOR
    -- =================================================

    RETURN QUERY

    INSERT INTO public.businesses AS b (

        owner_id,

        creation_request_id,

        business_type_id,

        category_id,

        name,

        slug,

        short_description,

        long_description,

        status,

        is_published,

        is_adult_content,

        requires_age_verification,

        show_in_home,

        show_in_search,

        owner_confirmed_authorization,

        starts_at,

        ends_at,

        expires_at

    )

    VALUES (

        v_user_id,

        p_creation_request_id,

        p_business_type_id,

        p_category_id,

        v_name,

        v_slug,

        v_short_description,

        v_long_description,

        'draft',

        false,

        v_is_adult,

        v_is_adult,

        false,

        false,

        false,

        p_starts_at,

        p_ends_at,

        p_ends_at

    )

    RETURNING b.id;

END;

$function$;

ALTER FUNCTION public.create_owned_business(p_creation_request_id uuid, p_business_type_id uuid, p_category_id uuid, p_name text, p_slug text, p_short_description text, p_long_description text, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.create_owned_business(p_creation_request_id uuid, p_business_type_id uuid, p_category_id uuid, p_name text, p_slug text, p_short_description text, p_long_description text, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.create_owned_business(p_creation_request_id uuid, p_business_type_id uuid, p_category_id uuid, p_name text, p_slug text, p_short_description text, p_long_description text, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone) TO postgres, service_role, authenticated;

CREATE OR REPLACE FUNCTION public.enforce_profile_integrity()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

DECLARE

    is_admin_user boolean;

BEGIN

    -- =================================================
    -- Identificar operaciones administrativas
    -- =================================================

    is_admin_user :=

        COALESCE(
            public.has_role('admin'),
            false
        )

        OR COALESCE(
            auth.role() = 'service_role',
            false
        )

        OR (

            session_user = 'postgres'

            AND auth.uid() IS NULL

        );


    -- =================================================
    -- Proteger el estado del perfil
    -- =================================================

    IF TG_OP = 'INSERT' THEN

        IF NOT is_admin_user THEN

            NEW.status :=
                'active'::public.profile_status;

        END IF;

    ELSIF TG_OP = 'UPDATE' THEN

        IF NEW.status IS DISTINCT FROM OLD.status

           AND NOT is_admin_user

        THEN

            RAISE EXCEPTION
                'Solo Administración puede cambiar el estado de un perfil.'

            USING ERRCODE = '42501';

        END IF;

    END IF;


    -- =================================================
    -- Validar fecha de nacimiento
    -- =================================================

    IF NEW.birthdate IS NOT NULL THEN

        IF NEW.birthdate > (

            public.sabinapp_local_date()

            - INTERVAL '13 years'

        )::date THEN

            RAISE EXCEPTION
                'Debes tener al menos 13 años para usar Sabinapp.';

        END IF;


        IF NEW.birthdate < (

            public.sabinapp_local_date()

            - INTERVAL '120 years'

        )::date THEN

            RAISE EXCEPTION
                'La fecha de nacimiento no puede indicar una edad mayor a 120 años.';

        END IF;

    END IF;


    -- =================================================
    -- Normalizar el sexo opcional
    -- =================================================

    IF NEW.sex = 'prefer_not_to_say' THEN

        NEW.sex := NULL;

    END IF;


    -- =================================================
    -- Registrar y conservar la aceptacion de privacidad
    -- =================================================

    IF TG_OP = 'INSERT' THEN

        IF NEW.privacy_accepted_at IS NOT NULL THEN

            NEW.privacy_accepted_at := now();

        ELSE

            NEW.privacy_accepted_at := NULL;

        END IF;


    ELSIF TG_OP = 'UPDATE' THEN

        IF OLD.privacy_accepted_at IS NOT NULL THEN

            NEW.privacy_accepted_at :=
                OLD.privacy_accepted_at;

        ELSIF NEW.privacy_accepted_at IS NOT NULL THEN

            NEW.privacy_accepted_at := now();

        ELSE

            NEW.privacy_accepted_at := NULL;

        END IF;

    END IF;


    -- =================================================
    -- Calcular la completitud del perfil
    -- =================================================

    IF NULLIF(TRIM(NEW.full_name), '') IS NOT NULL

       AND NEW.birthdate IS NOT NULL

       AND NEW.privacy_accepted_at IS NOT NULL

    THEN

        IF TG_OP = 'UPDATE' THEN

            NEW.profile_completed_at := COALESCE(

                OLD.profile_completed_at,

                now()

            );

        ELSE

            NEW.profile_completed_at := now();

        END IF;

    ELSE

        NEW.profile_completed_at := NULL;

    END IF;


    RETURN NEW;

END;

$function$;

ALTER FUNCTION public.enforce_profile_integrity() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.enforce_profile_integrity() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.enforce_profile_integrity() TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.get_admin_businesses()
 RETURNS SETOF businesses
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

    SELECT b.*

    FROM public.businesses b

    WHERE auth.uid() IS NOT NULL

      AND public.is_current_user_adult()

      AND public.is_profile_complete(auth.uid())

      AND public.has_permission(
          'admin.review_businesses'
      );

$function$;

ALTER FUNCTION public.get_admin_businesses() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.get_admin_businesses() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.get_admin_businesses() TO postgres, service_role, authenticated;

CREATE OR REPLACE FUNCTION public.get_my_businesses()
 RETURNS SETOF businesses
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

    SELECT

        b.id,

        b.owner_id,

        b.business_type_id,

        b.category_id,

        b.name,

        b.slug,

        b.short_description,

        b.long_description,

        b.status,

        b.is_published,

        b.is_adult_content,

        b.requires_age_verification,

        b.show_in_home,

        b.show_in_search,

        b.show_reviews_publicly,

        b.show_metrics_publicly,

        b.starts_at,

        b.ends_at,

        b.expires_at,

        b.submitted_at,

        b.approved_at,

        NULL::uuid AS approved_by,

        b.rejected_at,

        NULL::uuid AS rejected_by,

        b.rejection_reason,

        b.suspended_at,

        NULL::uuid AS suspended_by,

        b.suspension_reason,

        b.published_at,

        b.hidden_at,

        b.archived_at,

        b.owner_confirmed_authorization,

        b.created_at,

        b.updated_at,

        b.creation_request_id

    FROM public.businesses b

    WHERE auth.uid() IS NOT NULL

      AND public.is_current_user_adult()

      AND public.is_profile_complete(auth.uid())

      AND b.owner_id = auth.uid();

$function$;

ALTER FUNCTION public.get_my_businesses() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.get_my_businesses() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.get_my_businesses() TO postgres, service_role, authenticated;

CREATE OR REPLACE FUNCTION public.get_owner_ad_metrics()
 RETURNS TABLE(campaign_id uuid, total_impressions bigint, total_clicks bigint, assets jsonb)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$

    select

        c.id as campaign_id,

        coalesce(
            campaign_impressions.total,
            0
        )::bigint as total_impressions,

        coalesce(
            campaign_clicks.total,
            0
        )::bigint as total_clicks,

        coalesce(
            asset_metrics.items,
            '[]'::jsonb
        ) as assets

    from public.ad_campaigns c

    inner join public.businesses b
        on b.id = c.advertiser_business_id


    -- =====================================================
    -- IMPRESIONES TOTALES DE LA CAMPAÑA
    -- =====================================================

    left join lateral (

        select

            count(*)::bigint as total

        from public.ad_impressions i

        where i.campaign_id = c.id

    ) as campaign_impressions
        on true


    -- =====================================================
    -- CLICS TOTALES DE LA CAMPAÑA
    -- =====================================================

    left join lateral (

        select

            count(*)::bigint as total

        from public.ad_clicks cl

        where cl.campaign_id = c.id

    ) as campaign_clicks
        on true


    -- =====================================================
    -- DESGLOSE POR ARCHIVO PUBLICITARIO
    -- =====================================================

    left join lateral (

        select

            jsonb_agg(

                jsonb_build_object(

                    'assetId',
                    a.id,

                    'assetType',
                    a.asset_type::text,

                    'sortOrder',
                    a.sort_order,

                    'impressions',
                    coalesce(
                        asset_impressions.total,
                        0
                    ),

                    'clicks',
                    coalesce(
                        asset_clicks.total,
                        0
                    )

                )

                order by
                    a.sort_order,
                    a.id

            ) as items

        from public.ad_assets a


        -- Impresiones de este archivo.

        left join lateral (

            select

                count(*)::bigint as total

            from public.ad_impressions i

            where i.campaign_id = c.id

              and i.asset_id = a.id

        ) as asset_impressions
            on true


        -- Clics de este archivo.

        left join lateral (

            select

                count(*)::bigint as total

            from public.ad_clicks cl

            where cl.campaign_id = c.id

              and cl.asset_id = a.id

        ) as asset_clicks
            on true


        where a.campaign_id = c.id

    ) as asset_metrics
        on true


    -- =====================================================
    -- REGLA PRINCIPAL DE SEGURIDAD
    --
    -- El usuario autenticado solo obtiene las
    -- estadísticas de campañas vinculadas a negocios
    -- donde él es el propietario.
    --
    -- No recibe un owner_id ni campaign_id desde el
    -- navegador para decidir qué datos puede consultar.
    -- =====================================================

    WHERE public.is_current_user_adult() AND b.owner_id = (
        select auth.uid()
    )

    order by c.created_at desc;

$function$;

ALTER FUNCTION public.get_owner_ad_metrics() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.get_owner_ad_metrics() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.get_owner_ad_metrics() TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.get_owner_ad_metrics_v2()
 RETURNS TABLE(campaign_id uuid, total_appearances bigint, total_impressions bigint, total_clicks bigint, assets jsonb)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$

    select

        c.id as campaign_id,


        -- =============================================
        -- APARICIONES DEL ANUNCIO COMPLETO
        -- =============================================

        (

            select count(*)::bigint

            from public.ad_impressions i

            where i.campaign_id = c.id

              and i.impression_kind = 'appearance'

        ) as total_appearances,


        -- =============================================
        -- IMPRESIONES DE IMÁGENES Y VIDEOS
        -- =============================================

        (

            select count(*)::bigint

            from public.ad_impressions i

            where i.campaign_id = c.id

              and i.impression_kind = 'asset'

        ) as total_impressions,


        -- =============================================
        -- CLICS TOTALES
        -- =============================================

        (

            select count(*)::bigint

            from public.ad_clicks cl

            where cl.campaign_id = c.id

        ) as total_clicks,


        -- =============================================
        -- RENDIMIENTO POR ARCHIVO
        -- =============================================

        coalesce(

            (

                select jsonb_agg(

                    jsonb_build_object(

                        'assetId',
                        a.id,

                        'assetType',
                        a.asset_type::text,

                        'sortOrder',
                        a.sort_order,

                        'impressions',

                        (

                            select count(*)::bigint

                            from public.ad_impressions i

                            where i.campaign_id = c.id

                              and i.asset_id = a.id

                              and i.impression_kind = 'asset'

                        ),

                        'clicks',

                        (

                            select count(*)::bigint

                            from public.ad_clicks cl

                            where cl.campaign_id = c.id

                              and cl.asset_id = a.id

                        )

                    )

                    order by
                        a.sort_order,
                        a.id

                )

                from public.ad_assets a

                where a.campaign_id = c.id

            ),

            '[]'::jsonb

        ) as assets


    from public.ad_campaigns c


    -- ================================================
    -- SEGURIDAD: SOLO NEGOCIOS DEL PROPIETARIO
    -- ================================================

    inner join public.businesses b

        on b.id = c.advertiser_business_id


    WHERE public.is_current_user_adult() AND b.owner_id = (

        select auth.uid()

    )


    order by c.created_at desc;

$function$;

ALTER FUNCTION public.get_owner_ad_metrics_v2() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.get_owner_ad_metrics_v2() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.get_owner_ad_metrics_v2() TO postgres, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.guard_business_notice_acceptance()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

DECLARE

    v_acceptance
        public.business_notice_acceptances%ROWTYPE;

BEGIN

    -- Comprobar identidad y permisos.

    IF auth.uid() IS NULL

       OR NEW.owner_id IS DISTINCT FROM auth.uid()

       OR public.is_current_user_adult()
            IS DISTINCT FROM true

       OR public.has_permission('business.create')
            IS DISTINCT FROM true

       OR public.is_profile_complete(auth.uid())
            IS DISTINCT FROM true

    THEN

        RAISE EXCEPTION
            'No tienes permiso para registrar negocios.'

        USING ERRCODE = '42501';

    END IF;


    -- Bloquear la aceptacion durante la transaccion.

    SELECT a.*

    INTO v_acceptance

    FROM public.business_notice_acceptances a

    WHERE a.request_id = NEW.creation_request_id

      AND a.user_id = NEW.owner_id

      AND a.notice_version = '1.0-2026-12-06'

      AND a.accepted_at >=

          now() - INTERVAL '24 hours'

    FOR UPDATE;


    IF NOT FOUND THEN

        RAISE EXCEPTION
            'Debes aceptar el aviso vigente antes de registrar un negocio.'

        USING ERRCODE = '42501';

    END IF;


    -- Impedir reutilizacion y conservar idempotencia.

    IF v_acceptance.consumed_at IS NOT NULL THEN

        IF EXISTS (

            SELECT 1

            FROM public.businesses b

            WHERE b.id =
                  v_acceptance.consumed_business_id

              AND b.owner_id = NEW.owner_id

              AND b.creation_request_id =
                  NEW.creation_request_id

        ) THEN

            RAISE EXCEPTION
                'Esta solicitud de registro ya fue procesada.'

            USING ERRCODE = '23505';

        END IF;


        RAISE EXCEPTION
            'Esta aceptacion ya fue utilizada. Debes aceptar nuevamente el aviso.'

        USING ERRCODE = '42501';

    END IF;


    -- Todavia no consumir la aceptacion.

    RETURN NEW;

END;

$function$;

ALTER FUNCTION public.guard_business_notice_acceptance() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.guard_business_notice_acceptance() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.guard_business_notice_acceptance() TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.hide_business(p_business_id uuid, p_notes text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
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
  RETURN v_business.id;
END;
$function$;

ALTER FUNCTION public.hide_business(p_business_id uuid, p_notes text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.hide_business(p_business_id uuid, p_notes text) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.hide_business(p_business_id uuid, p_notes text) TO postgres, service_role, authenticated;

CREATE OR REPLACE FUNCTION public.is_business_owner(p_business_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

    SELECT COALESCE(

        auth.uid() IS NOT NULL

        AND public.is_current_user_adult()

        AND EXISTS (

            SELECT 1

            FROM public.businesses b

            WHERE b.id = p_business_id

              AND b.owner_id = auth.uid()

        ),

        false

    );

$function$;

ALTER FUNCTION public.is_business_owner(p_business_id uuid) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.is_business_owner(p_business_id uuid) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.is_business_owner(p_business_id uuid) TO postgres, service_role, anon, authenticated;

CREATE OR REPLACE FUNCTION public.normalize_business_before_save()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$

declare
    is_admin_user boolean;
    v_is_adult boolean;
    v_is_active boolean;
    v_type_requires_dates boolean;
    v_check_classification boolean := false;

begin

    -- =================================================
    -- 1. IDENTIFICAR ADMINISTRADOR
    -- =================================================

    is_admin_user :=

        coalesce(
            public.has_role('admin'),
            false
        )

        or coalesce(
            public.has_permission('admin.review_businesses'),
            false
        )

        or coalesce(
            auth.role() = 'service_role',
            false
        )

        or (
            session_user = 'postgres'
            and auth.uid() is null
        );


    -- =================================================
    -- 2. NORMALIZAR SLUG
    -- =================================================

    if new.slug is null
       or trim(new.slug) = '' then

        new.slug := public.slugify(new.name);

    else

        new.slug := public.slugify(new.slug);

    end if;


    if new.slug is null
       or new.slug = '' then

        raise exception
            'El negocio necesita un slug válido.';

    end if;


    -- =================================================
    -- 3. INSERT DE USUARIO NO ADMINISTRADOR
    -- =================================================

    if tg_op = 'INSERT'
       and not is_admin_user then

        -- Nunca aceptar una publicación o revisión directa en un alta del dueño.
        new.status := 'draft';


        new.owner_confirmed_authorization := false;

        new.is_published := false;

        -- M3-16D:
        -- submitted_at es un timestamp de ciclo de vida.
        -- El propietario no puede elegirlo manualmente.
        new.submitted_at := null;


        new.approved_at := null;
        new.approved_by := null;

        new.rejected_at := null;
        new.rejected_by := null;
        new.rejection_reason := null;

        new.suspended_at := null;
        new.suspended_by := null;
        new.suspension_reason := null;

        new.published_at := null;
        new.hidden_at := null;
        new.archived_at := null;


    end if;


    -- =================================================
    -- 4. UPDATE DE USUARIO NO ADMINISTRADOR
    -- =================================================

    if tg_op = 'UPDATE'
       and not is_admin_user then

        -- Propiedad y autorización.

        new.owner_id := old.owner_id;

        new.owner_confirmed_authorization :=
            old.owner_confirmed_authorization;


        -- M3-16D:
        -- Los timestamps del ciclo de vida son administrados
        -- por la base de datos y no por el propietario.
        new.submitted_at := old.submitted_at;
        new.published_at := old.published_at;
        new.hidden_at := old.hidden_at;


        -- Historial administrativo.

        new.approved_at := old.approved_at;
        new.approved_by := old.approved_by;

        new.rejected_at := old.rejected_at;
        new.rejected_by := old.rejected_by;
        new.rejection_reason := old.rejection_reason;

        new.suspended_at := old.suspended_at;
        new.suspended_by := old.suspended_by;
        new.suspension_reason := old.suspension_reason;

        new.archived_at := old.archived_at;


        -- Visibilidad: el dueño no puede encender estas banderas manualmente.
        new.show_in_home := old.show_in_home;
        new.show_in_search := old.show_in_search;

        -- Los cambios de tipo, categoría y vigencia requieren nueva revisión.
        if new.business_type_id is distinct from old.business_type_id
            or new.category_id is distinct from old.category_id
            or new.starts_at is distinct from old.starts_at
            or new.ends_at is distinct from old.ends_at
            or new.expires_at is distinct from old.expires_at then

            if old.status not in ('draft', 'rejected', 'hidden') then
                raise exception
                    'Clasificación o vigencia no editable en el estado actual.';
            end if;

            new.show_in_home := false;
            new.show_in_search := false;

            if old.status = 'hidden' then
                new.status := 'draft';
            end if;

            -- Invalidar cualquier autorización anterior de otra clasificación.
            new.approved_at := null;
            new.approved_by := null;
            new.owner_confirmed_authorization := false;
        end if;

        -- El dueño también puede retirar un oculto a borrador sin publicarlo.
        if old.status = 'hidden' and new.status = 'draft' then
            new.show_in_home := false;
            new.show_in_search := false;
            new.approved_at := null;
            new.approved_by := null;
            new.owner_confirmed_authorization := false;
        end if;

        -- Transiciones permitidas al propietario.

        if new.status is distinct from old.status then

            if not (

                (
                    old.status in (
                        'draft',
                        'rejected',
                        'hidden',
                        'approved'
                    )

                    and new.status = 'pending_review'
                )

                or

                (
                    old.status = 'hidden'
                    and new.status = 'draft'
                )

                or

                (
                    old.status = 'approved'
                    and new.status = 'published'
                )

                or

                (
                    old.status = 'published'
                    and new.status = 'hidden'
                )

            ) then

                raise exception
                    'Transición de estado no permitida para el propietario.';

            end if;

        end if;

    end if;


    -- =================================================
    -- 5. CLASIFICACIÓN VALIDADA POR POSTGRESQL
    -- =================================================

    select bt.is_adult_related, bt.is_active, bt.requires_start_end_dates
      into v_is_adult, v_is_active, v_type_requires_dates
    from public.business_types bt
    where bt.id = new.business_type_id;

    if not found then
        raise exception 'Tipo de negocio inválido.';
    end if;

    if tg_op = 'INSERT' then
        v_check_classification := true;
    elsif tg_op = 'UPDATE' then
        v_check_classification :=
            new.business_type_id is distinct from old.business_type_id
            or new.category_id is distinct from old.category_id;
    end if;

    -- No bloquear ediciones inocuas de negocios con catálogos desactivados.
    if v_check_classification then
        if not v_is_active then
            raise exception 'El tipo de negocio no está activo.';
        end if;

        if new.category_id is not null and not exists (
            select 1
            from public.categories c
            where c.id = new.category_id
              and c.business_type_id = new.business_type_id
              and c.is_active = true
        ) then
            raise exception 'Categoría inválida para el tipo de negocio.';
        end if;

        if v_type_requires_dates and
           (new.starts_at is null or new.ends_at is null) then
            raise exception 'Este tipo de negocio requiere fechas de inicio y fin.';
        end if;
    end if;

    -- El cliente no decide la clasificación adulta ni la verificación de edad.
    new.is_adult_content := v_is_adult;
    new.requires_age_verification := v_is_adult;

    if v_is_adult then
        new.show_in_home := false;
        new.show_in_search := false;
    end if;


    -- =================================================
    -- 6. SINCRONIZAR PUBLICACIÓN
    -- =================================================

    if new.status in (
        'draft',
        'pending_review',
        'approved',
        'rejected',
        'hidden',
        'suspended',
        'archived',
        'expired'
    ) then

        new.is_published := false;

    end if;


    -- =================================================
    -- 7. FECHA DE ENVÍO A REVISIÓN
    -- =================================================

    if new.status = 'pending_review' then

        new.submitted_at :=
            coalesce(
                new.submitted_at,
                now()
            );

    end if;


    -- =================================================
    -- 8. APROBACIÓN ADMINISTRATIVA
    -- =================================================

    if new.status in (
        'approved',
        'published'
    )

    and is_admin_user then

        new.approved_at :=
            coalesce(
                new.approved_at,
                now()
            );

        new.approved_by :=
            coalesce(
                new.approved_by,
                auth.uid()
            );

    end if;


    -- =================================================
    -- 9. RECHAZO ADMINISTRATIVO
    -- =================================================

    if new.status = 'rejected'
       and is_admin_user then

        new.rejected_at :=
            coalesce(
                new.rejected_at,
                now()
            );

        new.rejected_by :=
            coalesce(
                new.rejected_by,
                auth.uid()
            );

    end if;


    -- =================================================
    -- 10. SUSPENSIÓN ADMINISTRATIVA
    -- =================================================

    if new.status = 'suspended'
       and is_admin_user then

        new.suspended_at :=
            coalesce(
                new.suspended_at,
                now()
            );

        new.suspended_by :=
            coalesce(
                new.suspended_by,
                auth.uid()
            );

        new.is_published := false;

    end if;


    -- =================================================
    -- 11. REQUISITOS DE PUBLICACIÓN
    -- =================================================

    if new.status = 'published' then

        if new.approved_at is null
           or new.approved_by is null then

            raise exception
                'No se puede publicar un negocio sin aprobación administrativa completa.';

        end if;


        if new.owner_confirmed_authorization
           is distinct from true then

            raise exception
                'No se puede publicar sin autorización confirmada por Administración.';

        end if;


        if new.is_adult_content = true then

            raise exception
                'Los negocios adultos/restringidos no pueden publicarse en el MVP.';

        end if;


        if tg_op = 'INSERT'
           or (
               tg_op = 'UPDATE'
               and old.status is distinct from 'published'
           ) then

            if new.expires_at is not null
               and new.expires_at < now() then

                raise exception
                    'No se puede publicar un negocio vencido.';

            end if;

        end if;


        new.is_published := true;

        new.published_at :=
            coalesce(
                new.published_at,
                now()
            );

    end if;


    -- =================================================
    -- 12. OCULTAMIENTO
    -- =================================================

    if new.status = 'hidden' then

        new.hidden_at :=
            coalesce(
                new.hidden_at,
                now()
            );

        new.is_published := false;


        -- CORRECCIÓN M2D:
        -- Un negocio oculto tampoco debe quedar
        -- marcado para búsqueda o portada.
        --
        -- Se aplica DESPUÉS de restaurar los campos
        -- protegidos para usuarios no administradores.

        new.show_in_search := false;

        new.show_in_home := false;

    end if;


    -- =================================================
    -- 13. ARCHIVADO
    -- =================================================

    if new.status = 'archived' then

        new.archived_at :=
            coalesce(
                new.archived_at,
                now()
            );

        new.is_published := false;

    end if;


    -- =================================================
    -- 14. EXPIRACIÓN DE NEGOCIOS TEMPORALES
    -- =================================================

    if new.ends_at is not null
       and new.expires_at is null then

        new.expires_at := new.ends_at;

    end if;




    -- =================================================
    -- L4.6.7I.2R: NORMALIZACION DE TRANSICIONES
    -- =================================================

    IF TG_OP = 'UPDATE' THEN

        IF NOT is_admin_user

           AND NEW.status IS DISTINCT FROM OLD.status

        THEN

            -- =========================================
            -- 1. ENVIAR A REVISION
            -- =========================================

            IF OLD.status IN (
                'draft',
                'rejected',
                'hidden',
                'approved'
            )

            AND NEW.status = 'pending_review'

            THEN

                -- Exigir datos minimos tambien desde
                -- las operaciones directas sobre la tabla.

                IF public.business_has_minimum_review_data(
                    OLD.id
                ) IS DISTINCT FROM true

                THEN

                    RAISE EXCEPTION
                        'El negocio no tiene los datos minimos para solicitar revision.'

                    USING ERRCODE = '22023';

                END IF;


                NEW.submitted_at := now();

                NEW.is_published := false;

                NEW.show_in_home := false;

                NEW.show_in_search := false;


                -- Invalidar autorizacion anterior.

                NEW.approved_at := NULL;

                NEW.approved_by := NULL;

                NEW.owner_confirmed_authorization := false;


                -- Limpiar estado de rechazo anterior.

                NEW.rejected_at := NULL;

                NEW.rejected_by := NULL;

                NEW.rejection_reason := NULL;

                NEW.published_at := NULL;

                NEW.hidden_at := NULL;


            -- =========================================
            -- 2. PUBLICAR NEGOCIO APROBADO
            -- =========================================

            ELSIF OLD.status = 'approved'

              AND NEW.status = 'published'

            THEN

                -- Conservar comprobaciones de aprobacion.

                IF OLD.approved_at IS NULL

                   OR OLD.approved_by IS NULL

                   OR OLD.owner_confirmed_authorization
                        IS DISTINCT FROM true

                   OR NEW.is_adult_content
                        IS DISTINCT FROM false

                   OR (
                       NEW.expires_at IS NOT NULL

                       AND NEW.expires_at < now()
                   )

                THEN

                    RAISE EXCEPTION
                        'El negocio no cumple los requisitos de publicacion.'

                    USING ERRCODE = '42501';

                END IF;


                NEW.is_published := true;

                NEW.show_in_home := true;

                NEW.show_in_search := true;

                NEW.published_at := now();

                NEW.hidden_at := NULL;


            -- =========================================
            -- 3. OCULTAR NEGOCIO PUBLICADO
            -- =========================================

            ELSIF OLD.status = 'published'

              AND NEW.status = 'hidden'

            THEN

                NEW.is_published := false;

                NEW.show_in_home := false;

                NEW.show_in_search := false;

                NEW.hidden_at := now();


            END IF;

        END IF;

    END IF;


    -- =============================================
    -- PROTECCION FINAL DE CONTENIDO RESTRINGIDO
    -- =============================================

    IF NEW.is_adult_content IS TRUE THEN

        NEW.show_in_home := false;

        NEW.show_in_search := false;

    END IF;


    return new;



end;

$function$;

ALTER FUNCTION public.normalize_business_before_save() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.normalize_business_before_save() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.normalize_business_before_save() TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.normalize_business_review_log_before_insert()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN
    IF NOT public.has_permission('admin.review_businesses') THEN
        NEW.actor_id := auth.uid();
        NEW.created_at := now();
    END IF;

    RETURN NEW;
END;
$function$;

ALTER FUNCTION public.normalize_business_review_log_before_insert() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.normalize_business_review_log_before_insert() FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.normalize_business_review_log_before_insert() TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.publish_business(p_business_id uuid, p_notes text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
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
  RETURN v_business.id;
END;
$function$;

ALTER FUNCTION public.publish_business(p_business_id uuid, p_notes text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.publish_business(p_business_id uuid, p_notes text) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.publish_business(p_business_id uuid, p_notes text) TO postgres, service_role, authenticated;

CREATE OR REPLACE FUNCTION public.reject_business(p_business_id uuid, p_reason text, p_notes text DEFAULT NULL::text)
 RETURNS businesses
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_business public.businesses%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Debes iniciar sesión.';
  end if;

  if not public.has_permission('admin.review_businesses') then
    raise exception 'No tienes permiso para rechazar negocios.';
  end if;

  if p_reason is null or char_length(trim(p_reason)) < 5 then
    raise exception 'Debes indicar una razón de rechazo válida.';
  end if;

  select *
  into v_business
  from public.businesses
  where id = p_business_id;

  if not found then
    raise exception 'Negocio no encontrado.';
  end if;

  if v_business.status = 'published' then
    raise exception 'Un negocio publicado debe suspenderse, no rechazarse.';
  end if;

  update public.businesses
  set
    status = 'rejected',
    rejected_at = now(),
    rejected_by = auth.uid(),
    rejection_reason = trim(p_reason),
    is_published = false
  where id = p_business_id
  returning * into v_business;

  insert into public.business_review_logs (
    business_id,
    actor_id,
    action,
    notes
  )
  values (
    p_business_id,
    auth.uid(),
    'rejected',
    coalesce(p_notes, trim(p_reason))
  );

  return v_business;
end;
$function$;

ALTER FUNCTION public.reject_business(p_business_id uuid, p_reason text, p_notes text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.reject_business(p_business_id uuid, p_reason text, p_notes text) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.reject_business(p_business_id uuid, p_reason text, p_notes text) TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.report_ad_payment(p_campaign_id uuid, p_reported_reference text)
 RETURNS TABLE(payment_reference text, expected_amount_mxn numeric, payment_status text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  current_user_id uuid;
  campaign_row record;
  payment_row public.ad_payments%rowtype;
  clean_reference text;
begin


    -- L4.6.4C: adult access guard

    IF public.is_current_user_adult()
       IS DISTINCT FROM true
    THEN

        RAISE EXCEPTION
            'Debes ser mayor de edad para realizar esta operacion comercial.'

        USING ERRCODE = '42501';

    END IF;


  current_user_id := auth.uid();

  if current_user_id is null then
    raise exception
      'Debes iniciar sesión para reportar un pago.';
  end if;

  clean_reference :=
    trim(coalesce(p_reported_reference, ''));

  if char_length(clean_reference) < 3 then
    raise exception
      'Debes indicar la referencia o folio de la transferencia.';
  end if;

  if char_length(clean_reference) > 160 then
    raise exception
      'La referencia del pago no puede superar 160 caracteres.';
  end if;


  -- -------------------------------------------------------
  -- Campaña propia y aprobada.
  -- -------------------------------------------------------

  select
    c.id,
    c.advertiser_business_id,
    c.status,
    c.requested_days,
    c.price_mxn,
    b.owner_id
  into campaign_row
  from public.ad_campaigns c
  join public.businesses b
    on b.id = c.advertiser_business_id
  where c.id = p_campaign_id
    and b.owner_id = current_user_id
  limit 1;

  if not found then
    raise exception
      'No se encontró un anuncio asociado a tu cuenta.';
  end if;

  if campaign_row.requested_days is null then
    raise exception
      'Este anuncio pertenece al modelo anterior.';
  end if;

  if campaign_row.status <> 'approved'::public.ad_campaign_status then
    raise exception
      'Sólo puedes reportar pagos de anuncios aprobados.';
  end if;


  -- -------------------------------------------------------
  -- Bloquear pago.
  -- -------------------------------------------------------

  select *
  into payment_row
  from public.ad_payments p
  where p.campaign_id = p_campaign_id
  for update;

  if not found then
    raise exception
      'El anuncio todavía no tiene una orden de pago.';
  end if;

  if payment_row.expected_amount_mxn <> campaign_row.price_mxn then
    raise exception
      'El monto esperado del pago no coincide con el anuncio.';
  end if;

  if payment_row.status not in ('pending', 'rejected') then
    if payment_row.status = 'reported' then
      raise exception
        'Este pago ya fue reportado y está esperando revisión.';
    end if;

    if payment_row.status = 'verified' then
      raise exception
        'Este pago ya fue verificado.';
    end if;

    raise exception
      'Este pago no está disponible para ser reportado.';
  end if;


  -- -------------------------------------------------------
  -- Marcar como reportado.
  -- -------------------------------------------------------

  update public.ad_payments
  set
    status = 'reported',

    reported_reference = clean_reference,
    reported_at = now(),
    reported_by = current_user_id,

    verified_at = null,
    verified_by = null,

    admin_notes = null,

    updated_at = now()
  where id = payment_row.id
  returning *
  into payment_row;


  return query
  select
    payment_row.payment_reference,
    payment_row.expected_amount_mxn,
    payment_row.status;
end;
$function$;

ALTER FUNCTION public.report_ad_payment(p_campaign_id uuid, p_reported_reference text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.report_ad_payment(p_campaign_id uuid, p_reported_reference text) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.report_ad_payment(p_campaign_id uuid, p_reported_reference text) TO postgres, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.resubmit_ad_request_storage(p_campaign_id uuid, p_title text, p_description text, p_requested_days integer, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_storage_bucket text, p_storage_path text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  current_user_id uuid;

  campaign_row record;
  business_row record;
  contact_row record;

  clean_title text;
  clean_description text;

  clean_storage_bucket text;
  clean_storage_path text;

  storage_metadata jsonb;
  storage_mime_type text;
  storage_size_bytes bigint;

  final_requested_start_at timestamptz;

  resolved_target_url text;
  resolved_target_label text;

  existing_asset_id uuid;
  asset_count bigint;
begin


    -- L4.6.4C: adult access guard

    IF public.is_current_user_adult()
       IS DISTINCT FROM true
    THEN

        RAISE EXCEPTION
            'Debes ser mayor de edad para realizar esta operacion comercial.'

        USING ERRCODE = '42501';

    END IF;



  -- =======================================================
  -- 1. Usuario autenticado
  -- =======================================================

  current_user_id := auth.uid();

  if current_user_id is null then
    raise exception
      'Debes iniciar sesión para corregir un anuncio.';
  end if;


  -- =======================================================
  -- 2. Perfil activo y completo
  -- =======================================================

  if not exists (
    select 1
    from public.profiles p
    where p.id = current_user_id
      and p.status = 'active'
      and p.profile_completed_at is not null
  ) then
    raise exception
      'Debes tener un perfil activo y completo.';
  end if;


  -- =======================================================
  -- 3. Bloquear y validar campaña
  -- =======================================================

  select
    c.id,
    c.advertiser_business_id,
    c.campaign_type,
    c.status,
    c.requested_days,
    c.correction_requested_at
  into campaign_row
  from public.ad_campaigns c
  where c.id = p_campaign_id
  for update;

  if not found then
    raise exception
      'No se encontró el anuncio.';
  end if;


  if campaign_row.campaign_type <>
     'fixed_banner'::public.ad_campaign_type then
    raise exception
      'Este tipo de campaña no puede editarse desde este formulario.';
  end if;


  if campaign_row.requested_days is null then
    raise exception
      'Este anuncio pertenece al modelo anterior.';
  end if;


  if campaign_row.status <>
       'draft'::public.ad_campaign_status
     or campaign_row.correction_requested_at is null then
    raise exception
      'Este anuncio no está disponible para correcciones.';
  end if;


  -- =======================================================
  -- 4. No puede existir pago
  -- =======================================================

  if exists (
    select 1
    from public.ad_payments p
    where p.campaign_id = p_campaign_id
  ) then
    raise exception
      'No se puede modificar un anuncio que ya tiene un pago asociado.';
  end if;


  -- =======================================================
  -- 5. Negocio propio, publicado y vigente
  -- =======================================================

  select
    b.id,
    b.name,
    b.slug,
    b.owner_id,
    b.status,
    b.is_published,
    b.expires_at
  into business_row
  from public.businesses b
  where b.id = campaign_row.advertiser_business_id
    and b.owner_id = current_user_id
    and b.status = 'published'
    and b.is_published = true
    and (
      b.expires_at is null
      or b.expires_at >= now()
    )
  limit 1;

  if not found then
    raise exception
      'El negocio ya no está disponible para publicidad.';
  end if;


  -- =======================================================
  -- 6. Título
  -- =======================================================

  clean_title :=
    trim(coalesce(p_title, ''));

  if char_length(clean_title) < 3
     or char_length(clean_title) > 120 then
    raise exception
      'El título debe tener entre 3 y 120 caracteres.';
  end if;


  -- =======================================================
  -- 7. Descripción
  -- =======================================================

  clean_description :=
    nullif(trim(coalesce(p_description, '')), '');

  if clean_description is not null
     and char_length(clean_description) > 500 then
    raise exception
      'La descripción no puede superar 500 caracteres.';
  end if;


  -- =======================================================
  -- 8. Duración
  -- =======================================================

  if p_requested_days is null
     or p_requested_days < 1 then
    raise exception
      'Debes contratar al menos un día de publicidad.';
  end if;


  -- =======================================================
  -- 9. Inicio solicitado
  -- =======================================================

  if p_start_mode not in ('asap', 'scheduled') then
    raise exception
      'La opción de inicio seleccionada no es válida.';
  end if;


  if p_start_mode = 'asap' then

    final_requested_start_at := null;

  else

    if p_requested_start_at is null then
      raise exception
        'Debes indicar fecha y hora de inicio.';
    end if;

    if p_requested_start_at <= now() then
      raise exception
        'La nueva fecha solicitada debe estar en el futuro.';
    end if;

    final_requested_start_at :=
      p_requested_start_at;

  end if;


  -- =======================================================
  -- 10. Validar referencia Storage
  -- =======================================================

  clean_storage_bucket :=
    trim(coalesce(p_storage_bucket, ''));

  clean_storage_path :=
    trim(
      both '/'
      from trim(coalesce(p_storage_path, ''))
    );


  if clean_storage_bucket <> 'ad-assets' then
    raise exception
      'El archivo del anuncio debe almacenarse en ad-assets.';
  end if;


  if clean_storage_path = '' then
    raise exception
      'No se recibió la ruta del archivo del anuncio.';
  end if;


  if split_part(clean_storage_path, '/', 1)
     <> business_row.id::text then
    raise exception
      'La ruta Storage no pertenece al negocio anunciante.';
  end if;


  -- =======================================================
  -- 11. Objeto Storage físico
  -- =======================================================

  select o.metadata
  into storage_metadata
  from storage.objects o
  where o.bucket_id = clean_storage_bucket
    and o.name = clean_storage_path
  limit 1;

  if not found then
    raise exception
      'No se encontró el archivo del anuncio en Storage.';
  end if;


  storage_mime_type :=
    lower(
      coalesce(
        storage_metadata ->> 'mimetype',
        ''
      )
    );


  storage_size_bytes :=
    coalesce(
      nullif(
        storage_metadata ->> 'size',
        ''
      )::bigint,
      0
    );


  -- =======================================================
  -- 12. Campaña A sólo acepta imágenes
  -- =======================================================

  if storage_mime_type not in (
    'image/jpeg',
    'image/png',
    'image/webp'
  ) then
    raise exception
      'Campaña A sólo acepta imágenes JPEG, PNG o WebP.';
  end if;


  if storage_size_bytes <= 0 then
    raise exception
      'El archivo del anuncio está vacío o no tiene tamaño válido.';
  end if;


  if storage_size_bytes > (1000 * 1024) then
    raise exception
      'La imagen del anuncio no puede superar 1000 KB.';
  end if;


  -- =======================================================
  -- 13. Resolver destino
  -- =======================================================

  if p_target_kind = 'business_page' then

    if p_target_contact_method_id is not null then
      raise exception
        'La página del negocio no requiere contacto.';
    end if;

    resolved_target_url :=
      '/negocio/' || business_row.slug;

    resolved_target_label :=
      'Ver negocio';


  elsif p_target_kind = 'contact' then

    if p_target_contact_method_id is null then
      raise exception
        'Debes seleccionar un contacto.';
    end if;

    select
      cm.id,
      cm.type,
      cm.label
    into contact_row
    from public.contact_methods cm
    where cm.id = p_target_contact_method_id
      and cm.business_id = business_row.id
      and cm.is_active = true
      and cm.is_approved = true
    limit 1;

    if not found then
      raise exception
        'El contacto seleccionado ya no está disponible.';
    end if;


    resolved_target_url :=
      public.get_ad_contact_target_url(
        business_row.id,
        p_target_contact_method_id
      );


    resolved_target_label :=
      left(
        coalesce(
          nullif(trim(contact_row.label), ''),
          case lower(contact_row.type::text)
            when 'whatsapp' then 'WhatsApp'
            when 'phone' then 'Llamar'
            when 'email' then 'Enviar correo'
            when 'facebook' then 'Facebook'
            when 'instagram' then 'Instagram'
            when 'tiktok' then 'TikTok'
            when 'x' then 'X'
            when 'messenger' then 'Messenger'
            when 'website' then 'Sitio web'
            else 'Contactar'
          end
        ),
        80
      );


  else

    raise exception
      'El destino seleccionado no es válido.';

  end if;


  -- =======================================================
  -- 14. Debe existir exactamente un asset
  -- =======================================================

  select count(*)
  into asset_count
  from public.ad_assets a
  where a.campaign_id = p_campaign_id;


  if asset_count <> 1 then
    raise exception
      'El anuncio debe contener exactamente una imagen.';
  end if;


  select a.id
  into existing_asset_id
  from public.ad_assets a
  where a.campaign_id = p_campaign_id
  limit 1;


  if existing_asset_id is null then
    raise exception
      'No se encontró la imagen del anuncio.';
  end if;


  -- =======================================================
  -- 15. Actualizar campaña
  -- =======================================================

  update public.ad_campaigns
  set
    title = clean_title,
    description = clean_description,

    price_mxn = p_requested_days * 50,
    requested_days = p_requested_days,
    daily_price_mxn = 50,

    start_mode = p_start_mode,
    requested_start_at =
      final_requested_start_at,

    starts_at = null,
    ends_at = null,

    target_kind = p_target_kind,

    target_contact_method_id =
      case
        when p_target_kind = 'contact'
          then p_target_contact_method_id
        else null
      end,

    target_label = resolved_target_label,
    target_url = resolved_target_url,

    placement_scope = array[
      'home',
      'negocios',
      'productos',
      'noticias',
      'clima',
      'business_profile'
    ]::text[],

    priority = 0,
    probability_weight = 1,

    status =
      'pending_review'::public.ad_campaign_status,

    submitted_at = now(),

    reviewed_by = null,
    reviewed_at = null,

    rejection_reason = null,

    correction_requested_at = null,
    correction_notes = null,

    updated_at = now()

  where id = p_campaign_id;


  -- =======================================================
  -- 16. Reemplazar asset por referencia Storage
  -- =======================================================

  update public.ad_assets
  set
    asset_type =
      'image'::public.ad_asset_type,

    url = null,

    storage_bucket =
      clean_storage_bucket,

    storage_path =
      clean_storage_path,

    alt_text = left(
      clean_title ||
      ' - anuncio de ' ||
      business_row.name,
      160
    ),

    sort_order = 0,

    duration_seconds = null,

    is_active = true,

    updated_at = now()

  where id = existing_asset_id;


  return p_campaign_id;

end;
$function$;

ALTER FUNCTION public.resubmit_ad_request_storage(p_campaign_id uuid, p_title text, p_description text, p_requested_days integer, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_storage_bucket text, p_storage_path text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.resubmit_ad_request_storage(p_campaign_id uuid, p_title text, p_description text, p_requested_days integer, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_storage_bucket text, p_storage_path text) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.resubmit_ad_request_storage(p_campaign_id uuid, p_title text, p_description text, p_requested_days integer, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_storage_bucket text, p_storage_path text) TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.resubmit_fixed_banner_priced(p_campaign_id uuid, p_title text, p_description text, p_requested_days integer, p_billing_unit text, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_storage_bucket text, p_storage_path text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  current_user_id uuid;

  campaign_row record;
  business_row record;
  contact_row record;

  clean_title text;
  clean_description text;

  clean_storage_bucket text;
  clean_storage_path text;

  storage_metadata jsonb;
  storage_mime_type text;
  storage_size_bytes bigint;

  final_requested_start_at timestamptz;

  resolved_target_url text;
  resolved_target_label text;

  existing_asset_id uuid;
  asset_count bigint;
begin


    -- L4.6.4C: adult access guard

    IF public.is_current_user_adult()
       IS DISTINCT FROM true
    THEN

        RAISE EXCEPTION
            'Debes ser mayor de edad para realizar esta operacion comercial.'

        USING ERRCODE = '42501';

    END IF;



  current_user_id := auth.uid();

  if current_user_id is null then
    raise exception
      'Debes iniciar sesión para corregir un anuncio.';
  end if;


  if not exists (
    select 1
    from public.profiles p
    where p.id = current_user_id
      and p.status = 'active'
      and p.profile_completed_at is not null
  ) then
    raise exception
      'Debes tener un perfil activo y completo.';
  end if;


  select
    c.id,
    c.advertiser_business_id,
    c.campaign_type,
    c.status,
    c.requested_days,
    c.correction_requested_at
  into campaign_row
  from public.ad_campaigns c
  where c.id = p_campaign_id
  for update;

  if not found then
    raise exception
      'No se encontró el anuncio.';
  end if;


  if campaign_row.campaign_type <>
     'fixed_banner'::public.ad_campaign_type then
    raise exception
      'Este tipo de campaña no puede editarse desde este formulario.';
  end if;


  if campaign_row.requested_days is null then
    raise exception
      'Este anuncio pertenece al modelo anterior.';
  end if;


  if campaign_row.status <>
       'draft'::public.ad_campaign_status
     or campaign_row.correction_requested_at is null then
    raise exception
      'Este anuncio no está disponible para correcciones.';
  end if;


  if exists (
    select 1
    from public.ad_payments p
    where p.campaign_id = p_campaign_id
  ) then
    raise exception
      'No se puede modificar un anuncio que ya tiene un pago asociado.';
  end if;


  select
    b.id,
    b.name,
    b.slug,
    b.owner_id,
    b.status,
    b.is_published,
    b.expires_at
  into business_row
  from public.businesses b
  where b.id = campaign_row.advertiser_business_id
    and b.owner_id = current_user_id
    and b.status = 'published'
    and b.is_published = true
    and (
      b.expires_at is null
      or b.expires_at >= now()
    )
  limit 1;

  if not found then
    raise exception
      'El negocio ya no está disponible para publicidad.';
  end if;


  clean_title :=
    trim(coalesce(p_title, ''));

  if char_length(clean_title) < 3
     or char_length(clean_title) > 120 then
    raise exception
      'El título debe tener entre 3 y 120 caracteres.';
  end if;


  clean_description :=
    nullif(trim(coalesce(p_description, '')), '');

  if clean_description is not null
     and char_length(clean_description) > 500 then
    raise exception
      'La descripción no puede superar 500 caracteres.';
  end if;


  if p_billing_unit is null or p_billing_unit not in ('day', 'week')
     or (p_billing_unit = 'week' and p_requested_days % 7 <> 0) then
    raise exception 'Selecciona días completos o semanas de siete días.';
  end if;

  if p_requested_days is null
     or p_requested_days < 1 then
    raise exception
      'Debes contratar al menos un día de publicidad.';
  end if;


  if p_start_mode not in ('asap', 'scheduled') then
    raise exception
      'La opción de inicio seleccionada no es válida.';
  end if;


  if p_start_mode = 'asap' then

    final_requested_start_at := null;

  else

    if p_requested_start_at is null then
      raise exception
        'Debes indicar fecha y hora de inicio.';
    end if;

    if p_requested_start_at <= now() then
      raise exception
        'La nueva fecha solicitada debe estar en el futuro.';
    end if;

    final_requested_start_at :=
      p_requested_start_at;

  end if;


  clean_storage_bucket :=
    trim(coalesce(p_storage_bucket, ''));

  clean_storage_path :=
    trim(
      both '/'
      from trim(coalesce(p_storage_path, ''))
    );


  if clean_storage_bucket <> 'ad-assets' then
    raise exception
      'El archivo del anuncio debe almacenarse en ad-assets.';
  end if;


  if clean_storage_path = '' then
    raise exception
      'No se recibió la ruta del archivo del anuncio.';
  end if;


  if split_part(clean_storage_path, '/', 1)
     <> business_row.id::text then
    raise exception
      'La ruta Storage no pertenece al negocio anunciante.';
  end if;


  select o.metadata
  into storage_metadata
  from storage.objects o
  where o.bucket_id = clean_storage_bucket
    and o.name = clean_storage_path
  limit 1;

  if not found then
    raise exception
      'No se encontró el archivo del anuncio en Storage.';
  end if;


  storage_mime_type :=
    lower(
      coalesce(
        storage_metadata ->> 'mimetype',
        ''
      )
    );


  storage_size_bytes :=
    coalesce(
      nullif(
        storage_metadata ->> 'size',
        ''
      )::bigint,
      0
    );


  if storage_mime_type not in (
    'image/jpeg',
    'image/png',
    'image/webp'
  ) then
    raise exception
      'Campaña A sólo acepta imágenes JPEG, PNG o WebP.';
  end if;


  if storage_size_bytes <= 0 then
    raise exception
      'El archivo del anuncio está vacío o no tiene tamaño válido.';
  end if;


  if storage_size_bytes > (5 * 1024 * 1024) then
    raise exception
      'La imagen del anuncio no puede superar 5 MB.';
  end if;


  if p_target_kind = 'business_page' then

    if p_target_contact_method_id is not null then
      raise exception
        'La página del negocio no requiere contacto.';
    end if;

    resolved_target_url :=
      '/negocio/' || business_row.slug;

    resolved_target_label :=
      'Ver negocio';


  elsif p_target_kind = 'contact' then

    if p_target_contact_method_id is null then
      raise exception
        'Debes seleccionar un contacto.';
    end if;

    select
      cm.id,
      cm.type,
      cm.label
    into contact_row
    from public.contact_methods cm
    where cm.id = p_target_contact_method_id
      and cm.business_id = business_row.id
      and cm.is_active = true
      and cm.is_approved = true
    limit 1;

    if not found then
      raise exception
        'El contacto seleccionado ya no está disponible.';
    end if;


    resolved_target_url :=
      public.get_ad_contact_target_url(
        business_row.id,
        p_target_contact_method_id
      );


    resolved_target_label :=
      left(
        coalesce(
          nullif(trim(contact_row.label), ''),
          case lower(contact_row.type::text)
            when 'whatsapp' then 'WhatsApp'
            when 'phone' then 'Llamar'
            when 'email' then 'Enviar correo'
            when 'facebook' then 'Facebook'
            when 'instagram' then 'Instagram'
            when 'tiktok' then 'TikTok'
            when 'x' then 'X'
            when 'messenger' then 'Messenger'
            when 'website' then 'Sitio web'
            else 'Contactar'
          end
        ),
        80
      );


  else

    raise exception
      'El destino seleccionado no es válido.';

  end if;


  select count(*)
  into asset_count
  from public.ad_assets a
  where a.campaign_id = p_campaign_id;


  if asset_count <> 1 then
    raise exception
      'El anuncio debe contener exactamente una imagen.';
  end if;


  select a.id
  into existing_asset_id
  from public.ad_assets a
  where a.campaign_id = p_campaign_id
  limit 1;


  if existing_asset_id is null then
    raise exception
      'No se encontró la imagen del anuncio.';
  end if;


  update public.ad_campaigns
  set
    title = clean_title,
    description = clean_description,

    price_mxn = case when p_billing_unit = 'week' then p_requested_days / 7 * 150::numeric else p_requested_days * 50::numeric end,
    billing_unit = p_billing_unit,
    requested_days = p_requested_days,
    daily_price_mxn = 50,

    start_mode = p_start_mode,
    requested_start_at =
      final_requested_start_at,

    starts_at = null,
    ends_at = null,

    target_kind = p_target_kind,

    target_contact_method_id =
      case
        when p_target_kind = 'contact'
          then p_target_contact_method_id
        else null
      end,

    target_label = resolved_target_label,
    target_url = resolved_target_url,

    placement_scope = array[
      'home',
      'negocios',
      'productos',
      'noticias',
      'clima',
      'business_profile'
    ]::text[],

    priority = 0,
    probability_weight = 1,

    status =
      'pending_review'::public.ad_campaign_status,

    submitted_at = now(),

    reviewed_by = null,
    reviewed_at = null,

    rejection_reason = null,

    correction_requested_at = null,
    correction_notes = null,

    updated_at = now()

  where id = p_campaign_id;


  update public.ad_assets
  set
    asset_type =
      'image'::public.ad_asset_type,

    url = null,

    storage_bucket =
      clean_storage_bucket,

    storage_path =
      clean_storage_path,

    alt_text = left(
      clean_title ||
      ' - anuncio de ' ||
      business_row.name,
      160
    ),

    sort_order = 0,

    duration_seconds = null,

    is_active = true,

    updated_at = now()

  where id = existing_asset_id;


  return p_campaign_id;

end;
$function$;

ALTER FUNCTION public.resubmit_fixed_banner_priced(p_campaign_id uuid, p_title text, p_description text, p_requested_days integer, p_billing_unit text, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_storage_bucket text, p_storage_path text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.resubmit_fixed_banner_priced(p_campaign_id uuid, p_title text, p_description text, p_requested_days integer, p_billing_unit text, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_storage_bucket text, p_storage_path text) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.resubmit_fixed_banner_priced(p_campaign_id uuid, p_title text, p_description text, p_requested_days integer, p_billing_unit text, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_storage_bucket text, p_storage_path text) TO postgres, service_role, authenticated;

CREATE OR REPLACE FUNCTION public.resubmit_interstitial_ad_request_storage(p_campaign_id uuid, p_title text, p_description text, p_requested_days integer, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_asset_mode text, p_storage_paths text[])
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  current_user_id uuid;

  campaign_row record;
  business_row record;
  contact_row record;
  settings_row record;

  clean_title text;
  clean_description text;
  clean_asset_mode text;
  clean_storage_path text;

  storage_metadata jsonb;
  storage_mime_type text;
  storage_size_bytes bigint;

  final_requested_start_at timestamptz;

  resolved_target_url text;
  resolved_target_label text;

  asset_count integer;
  asset_index integer;

  duplicate_path_count integer;
begin


    -- L4.6.4C: adult access guard

    IF public.is_current_user_adult()
       IS DISTINCT FROM true
    THEN

        RAISE EXCEPTION
            'Debes ser mayor de edad para realizar esta operacion comercial.'

        USING ERRCODE = '42501';

    END IF;



  -- =======================================================
  -- 1. AUTENTICACION
  -- =======================================================

  current_user_id := auth.uid();

  if current_user_id is null then
    raise exception
      'Debes iniciar sesión para corregir un anuncio.';
  end if;


  -- =======================================================
  -- 2. PERFIL ACTIVO Y COMPLETO
  -- =======================================================

  if not exists (
    select 1
    from public.profiles p
    where p.id = current_user_id
      and p.status = 'active'
      and p.profile_completed_at is not null
  ) then
    raise exception
      'Debes tener un perfil activo y completo.';
  end if;


  -- =======================================================
  -- 3. BLOQUEAR Y VALIDAR CAMPANA
  -- =======================================================

  select
    c.id,
    c.advertiser_business_id,
    c.campaign_type,
    c.status,
    c.requested_days,
    c.correction_requested_at
  into campaign_row
  from public.ad_campaigns c
  where c.id = p_campaign_id
  for update;


  if not found then
    raise exception
      'No se encontró el anuncio.';
  end if;


  if campaign_row.campaign_type <>
     'interstitial'::public.ad_campaign_type then
    raise exception
      'Este anuncio no pertenece a Campaña B.';
  end if;


  if campaign_row.requested_days is null then
    raise exception
      'Este anuncio pertenece al modelo anterior.';
  end if;


  if campaign_row.status <>
       'draft'::public.ad_campaign_status
     or campaign_row.correction_requested_at is null then
    raise exception
      'Este anuncio no está disponible para correcciones.';
  end if;


  -- =======================================================
  -- 4. NO DEBE TENER PAGO
  -- =======================================================

  if exists (
    select 1
    from public.ad_payments p
    where p.campaign_id = p_campaign_id
  ) then
    raise exception
      'No se puede modificar un anuncio que ya tiene un pago asociado.';
  end if;


  -- =======================================================
  -- 5. NO DEBE TENER METRICAS
  --
  -- Vamos a reemplazar filas ad_assets.
  -- Si ya existieran métricas, debemos preservar sus IDs.
  -- =======================================================

  if exists (
    select 1
    from public.ad_impressions i
    where i.campaign_id = p_campaign_id
  )
  or exists (
    select 1
    from public.ad_clicks c
    where c.campaign_id = p_campaign_id
  ) then
    raise exception
      'No se pueden reemplazar los archivos de un anuncio que ya tiene métricas.';
  end if;


  -- =======================================================
  -- 6. NEGOCIO Y OWNERSHIP
  -- =======================================================

  select
    b.id,
    b.name,
    b.slug,
    b.owner_id,
    b.status,
    b.is_published,
    b.expires_at
  into business_row
  from public.businesses b
  where b.id = campaign_row.advertiser_business_id
    and b.owner_id = current_user_id
    and b.status = 'published'
    and b.is_published = true
    and (
      b.expires_at is null
      or b.expires_at >= now()
    )
  limit 1;


  if not found then
    raise exception
      'El negocio ya no está disponible para publicidad.';
  end if;


  -- =======================================================
  -- 7. CONFIGURACION GLOBAL
  -- =======================================================

  select
    s.max_assets_interstitial,
    s.max_image_size_kb,
    s.max_video_size_kb
  into settings_row
  from public.ad_settings s
  where s.id = true
  limit 1;


  if not found then
    raise exception
      'No se encontró la configuración publicitaria.';
  end if;


  -- =======================================================
  -- 8. TITULO Y DESCRIPCION
  -- =======================================================

  clean_title :=
    trim(coalesce(p_title, ''));


  if char_length(clean_title) < 3
     or char_length(clean_title) > 120 then
    raise exception
      'El título debe tener entre 3 y 120 caracteres.';
  end if;


  clean_description :=
    nullif(
      trim(coalesce(p_description, '')),
      ''
    );


  if clean_description is not null
     and char_length(clean_description) > 500 then
    raise exception
      'La descripción no puede superar 500 caracteres.';
  end if;


  -- =======================================================
  -- 9. DURACION
  -- =======================================================

  if p_requested_days is null
     or p_requested_days < 1 then
    raise exception
      'Debes contratar al menos un día de publicidad.';
  end if;


  -- =======================================================
  -- 10. INICIO
  -- =======================================================

  if p_start_mode not in (
    'asap',
    'scheduled'
  ) then
    raise exception
      'La opción de inicio seleccionada no es válida.';
  end if;


  if p_start_mode = 'asap' then

    final_requested_start_at := null;

  else

    if p_requested_start_at is null then
      raise exception
        'Debes seleccionar fecha y hora de inicio.';
    end if;


    if p_requested_start_at <= now() then
      raise exception
        'La fecha y hora solicitadas deben estar en el futuro.';
    end if;


    final_requested_start_at :=
      p_requested_start_at;

  end if;


  -- =======================================================
  -- 11. MODO DE ASSETS
  -- =======================================================

  clean_asset_mode :=
    lower(
      trim(
        coalesce(
          p_asset_mode,
          ''
        )
      )
    );


  if clean_asset_mode not in (
    'images',
    'video'
  ) then
    raise exception
      'El formato del anuncio emergente no es válido.';
  end if;


  asset_count :=
    coalesce(
      array_length(
        p_storage_paths,
        1
      ),
      0
    );


  -- =======================================================
  -- 12. CANTIDAD
  -- =======================================================

  if clean_asset_mode = 'images' then

    if asset_count < 1
       or asset_count >
          settings_row.max_assets_interstitial then

      raise exception
        'La campaña emergente debe contener entre 1 y % imágenes.',
        settings_row.max_assets_interstitial;

    end if;


  elsif clean_asset_mode = 'video' then

    if asset_count <> 1 then
      raise exception
        'La campaña emergente con video debe contener exactamente un archivo.';
    end if;

  end if;


  -- =======================================================
  -- 13. EVITAR RUTAS DUPLICADAS
  -- =======================================================

  select
    count(*) -
    count(
      distinct trim(
        both '/'
        from trim(
          coalesce(
            u.path_value,
            ''
          )
        )
      )
    )
  into duplicate_path_count
  from unnest(p_storage_paths)
    as u(path_value);


  if duplicate_path_count > 0 then
    raise exception
      'No puedes utilizar el mismo archivo más de una vez.';
  end if;


  -- =======================================================
  -- 14. VALIDAR CADA OBJETO STORAGE
  -- =======================================================

  for asset_index in 1..asset_count loop

    clean_storage_path :=
      trim(
        both '/'
        from trim(
          coalesce(
            p_storage_paths[asset_index],
            ''
          )
        )
      );


    if clean_storage_path = '' then
      raise exception
        'Una de las rutas Storage está vacía.';
    end if;


    if split_part(
      clean_storage_path,
      '/',
      1
    ) <> business_row.id::text then

      raise exception
        'Uno de los archivos no pertenece al negocio anunciante.';

    end if;


    select
      o.metadata
    into storage_metadata
    from storage.objects o
    where o.bucket_id = 'ad-assets'
      and o.name = clean_storage_path
    limit 1;


    if not found then
      raise exception
        'No se encontró uno de los archivos del anuncio en Storage.';
    end if;


    storage_mime_type :=
      lower(
        coalesce(
          storage_metadata ->> 'mimetype',
          ''
        )
      );


    storage_size_bytes :=
      coalesce(
        nullif(
          storage_metadata ->> 'size',
          ''
        )::bigint,
        0
      );


    if storage_size_bytes <= 0 then
      raise exception
        'Uno de los archivos está vacío o no tiene tamaño válido.';
    end if;


    -- =====================================================
    -- IMAGENES
    -- =====================================================

    if clean_asset_mode = 'images' then

      if storage_mime_type not in (
        'image/jpeg',
        'image/png',
        'image/webp'
      ) then
        raise exception
          'Campaña B en modo imágenes sólo acepta JPEG, PNG o WebP.';
      end if;


      if storage_size_bytes >
         (
           settings_row.max_image_size_kb
           * 1024
         ) then

        raise exception
          'Cada imagen del anuncio puede pesar como máximo % KB.',
          settings_row.max_image_size_kb;

      end if;


    -- =====================================================
    -- VIDEO
    -- =====================================================

    elsif clean_asset_mode = 'video' then

      if storage_mime_type not in (
        'video/mp4',
        'video/webm'
      ) then
        raise exception
          'Campaña B en modo video sólo acepta MP4 o WebM.';
      end if;


      if storage_size_bytes >
         (
           settings_row.max_video_size_kb
           * 1024
         ) then

        raise exception
          'El video del anuncio puede pesar como máximo % KB.',
          settings_row.max_video_size_kb;

      end if;

    end if;

  end loop;


  -- =======================================================
  -- 15. DESTINO
  -- =======================================================

  if p_target_kind = 'business_page' then

    if p_target_contact_method_id is not null then
      raise exception
        'La página del negocio no requiere seleccionar un contacto.';
    end if;


    resolved_target_url :=
      '/negocio/' || business_row.slug;


    resolved_target_label :=
      'Ver negocio';


  elsif p_target_kind = 'contact' then

    if p_target_contact_method_id is null then
      raise exception
        'Debes seleccionar un contacto del negocio.';
    end if;


    select
      cm.id,
      cm.type,
      cm.label
    into contact_row
    from public.contact_methods cm
    where cm.id = p_target_contact_method_id
      and cm.business_id = business_row.id
      and cm.is_active = true
      and cm.is_approved = true
    limit 1;


    if not found then
      raise exception
        'El contacto seleccionado ya no está disponible.';
    end if;


    resolved_target_url :=
      public.get_ad_contact_target_url(
        business_row.id,
        p_target_contact_method_id
      );


    resolved_target_label :=
      left(
        coalesce(
          nullif(
            trim(contact_row.label),
            ''
          ),
          case lower(contact_row.type::text)
            when 'whatsapp' then 'WhatsApp'
            when 'phone' then 'Llamar'
            when 'email' then 'Enviar correo'
            when 'facebook' then 'Facebook'
            when 'instagram' then 'Instagram'
            when 'tiktok' then 'TikTok'
            when 'x' then 'X'
            when 'messenger' then 'Messenger'
            when 'website' then 'Sitio web'
            else 'Contactar'
          end
        ),
        80
      );


  else

    raise exception
      'El destino seleccionado no es válido.';

  end if;


  -- =======================================================
  -- 16. ACTUALIZAR CAMPANA
  -- =======================================================

  update public.ad_campaigns
  set
    title =
      clean_title,

    description =
      clean_description,

    price_mxn =
      p_requested_days * 100,

    requested_days =
      p_requested_days,

    daily_price_mxn =
      100,

    start_mode =
      p_start_mode,

    requested_start_at =
      final_requested_start_at,

    starts_at =
      null,

    ends_at =
      null,

    target_kind =
      p_target_kind,

    target_contact_method_id =
      case
        when p_target_kind = 'contact'
          then p_target_contact_method_id
        else null
      end,

    target_label =
      resolved_target_label,

    target_url =
      resolved_target_url,

    placement_scope = array[
      'home',
      'negocios',
      'productos',
      'noticias',
      'clima',
      'business_profile'
    ]::text[],

    priority =
      0,

    probability_weight =
      1,

    status =
      'pending_review'::public.ad_campaign_status,

    submitted_at =
      now(),

    reviewed_by =
      null,

    reviewed_at =
      null,

    rejection_reason =
      null,

    correction_requested_at =
      null,

    correction_notes =
      null,

    updated_at =
      now()

  where id = p_campaign_id;


  -- =======================================================
  -- 17. REEMPLAZAR FILAS DE ASSETS
  --
  -- Es seguro porque arriba comprobamos:
  -- - sin pago;
  -- - sin impresiones;
  -- - sin clics.
  --
  -- La eliminación física del objeto Storage anterior
  -- se realizará posteriormente desde Server Action.
  -- =======================================================

  delete from public.ad_assets
  where campaign_id = p_campaign_id;


  -- =======================================================
  -- 18. CREAR NUEVA COMPOSICION
  -- =======================================================

  for asset_index in 1..asset_count loop

    clean_storage_path :=
      trim(
        both '/'
        from trim(
          p_storage_paths[asset_index]
        )
      );


    insert into public.ad_assets (
      campaign_id,
      asset_type,
      url,
      storage_bucket,
      storage_path,
      alt_text,
      sort_order,
      duration_seconds,
      is_active
    )
    values (
      p_campaign_id,

      case
        when clean_asset_mode = 'images'
          then 'image'::public.ad_asset_type
        else 'video'::public.ad_asset_type
      end,

      null,

      'ad-assets',

      clean_storage_path,

      left(
        clean_title ||
        ' - anuncio de ' ||
        business_row.name,
        160
      ),

      asset_index - 1,

      null,

      true
    );

  end loop;


  return p_campaign_id;

end;
$function$;

ALTER FUNCTION public.resubmit_interstitial_ad_request_storage(p_campaign_id uuid, p_title text, p_description text, p_requested_days integer, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_asset_mode text, p_storage_paths text[]) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.resubmit_interstitial_ad_request_storage(p_campaign_id uuid, p_title text, p_description text, p_requested_days integer, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_asset_mode text, p_storage_paths text[]) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.resubmit_interstitial_ad_request_storage(p_campaign_id uuid, p_title text, p_description text, p_requested_days integer, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_asset_mode text, p_storage_paths text[]) TO postgres, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.set_owned_business_cover(p_business_id uuid, p_media_id uuid)
 RETURNS TABLE(previous_id uuid, previous_url text, previous_alt text, selected_id uuid, selected_url text, selected_alt text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

BEGIN

    -- =================================================
    -- 1. IDENTIDAD, EDAD Y PERFIL
    -- =================================================

    IF auth.uid() IS NULL

       OR public.is_current_user_adult()
            IS DISTINCT FROM true

       OR public.is_profile_complete(auth.uid())
            IS DISTINCT FROM true

    THEN

        RAISE EXCEPTION
            'Debes ser mayor de edad y completar tu perfil.'

        USING ERRCODE = '42501';

    END IF;


    -- =================================================
    -- 2. VALIDAR Y BLOQUEAR NEGOCIO
    -- =================================================

    PERFORM 1

    FROM public.businesses b

    WHERE b.id = p_business_id

      AND b.owner_id = auth.uid()

      AND b.status <>
          'archived'::public.business_status

    FOR UPDATE;


    IF NOT FOUND THEN

        RAISE EXCEPTION
            'Negocio no disponible.'

        USING ERRCODE = '42501';

    END IF;


    -- =================================================
    -- 3. VALIDAR Y BLOQUEAR IMAGEN
    -- =================================================

    PERFORM 1

    FROM public.business_media m

    WHERE m.business_id = p_business_id

      AND m.id = p_media_id

    FOR UPDATE;


    IF NOT FOUND THEN

        RAISE EXCEPTION
            'Imagen no disponible.'

        USING ERRCODE = 'P0002';

    END IF;


    -- =================================================
    -- 4. RECUPERAR PORTADA ANTERIOR
    -- =================================================

    SELECT

        m.id,

        m.url,

        m.alt_text

    INTO

        previous_id,

        previous_url,

        previous_alt

    FROM public.business_media m

    WHERE m.business_id = p_business_id

      AND m.is_cover IS TRUE

    ORDER BY m.id

    LIMIT 1;


    -- =================================================
    -- 5. RETIRAR PORTADA ANTERIOR
    -- =================================================

    UPDATE public.business_media m

    SET

        type = 'gallery',

        is_cover = false,

        updated_at = now()

    WHERE m.business_id = p_business_id

      AND m.is_cover IS TRUE

      AND m.id <> p_media_id;


    -- =================================================
    -- 6. ESTABLECER NUEVA PORTADA
    -- =================================================

    UPDATE public.business_media m

    SET

        type = 'cover',

        is_cover = true,

        is_active = true,

        updated_at = now()

    WHERE m.business_id = p_business_id

      AND m.id = p_media_id

    RETURNING

        m.id,

        m.url,

        m.alt_text

    INTO

        selected_id,

        selected_url,

        selected_alt;


    -- =================================================
    -- 7. VALIDACION FINAL
    -- =================================================

    IF NOT FOUND

       OR EXISTS (

           SELECT 1

           FROM public.business_media m

           WHERE m.business_id = p_business_id

             AND m.is_cover IS TRUE

             AND m.id <> p_media_id

       )

    THEN

        RAISE EXCEPTION
            'No se pudo cambiar la portada.';

    END IF;


    RETURN NEXT;

END;

$function$;

ALTER FUNCTION public.set_owned_business_cover(p_business_id uuid, p_media_id uuid) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.set_owned_business_cover(p_business_id uuid, p_media_id uuid) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.set_owned_business_cover(p_business_id uuid, p_media_id uuid) TO postgres, service_role, authenticated;

CREATE OR REPLACE FUNCTION public.submit_ad_request_storage(p_business_id uuid, p_title text, p_description text, p_requested_days integer, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_storage_bucket text, p_storage_path text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  current_user_id uuid;

  business_row record;
  contact_row record;

  clean_title text;
  clean_description text;

  clean_storage_bucket text;
  clean_storage_path text;

  storage_metadata jsonb;
  storage_mime_type text;
  storage_size_bytes bigint;

  resolved_target_url text;
  resolved_target_label text;

  new_campaign_id uuid;

  final_requested_start_at timestamptz;
begin


    -- L4.6.4C: adult access guard

    IF public.is_current_user_adult()
       IS DISTINCT FROM true
    THEN

        RAISE EXCEPTION
            'Debes ser mayor de edad para realizar esta operacion comercial.'

        USING ERRCODE = '42501';

    END IF;



  -- =======================================================
  -- 1. Usuario autenticado
  -- =======================================================

  current_user_id := auth.uid();

  if current_user_id is null then
    raise exception
      'Debes iniciar sesión para solicitar un anuncio.';
  end if;


  -- =======================================================
  -- 2. Perfil activo y completo
  -- =======================================================

  if not exists (
    select 1
    from public.profiles p
    where p.id = current_user_id
      and p.status = 'active'
      and p.profile_completed_at is not null
  ) then
    raise exception
      'Debes tener un perfil activo y completo para solicitar anuncios.';
  end if;


  -- =======================================================
  -- 3. Negocio propio, publicado y vigente
  -- =======================================================

  select
    b.id,
    b.name,
    b.slug,
    b.owner_id,
    b.status,
    b.is_published,
    b.expires_at
  into business_row
  from public.businesses b
  where b.id = p_business_id
    and b.owner_id = current_user_id
    and b.status = 'published'
    and b.is_published = true
    and (
      b.expires_at is null
      or b.expires_at >= now()
    )
  limit 1;

  if not found then
    raise exception
      'Sólo puedes solicitar anuncios para uno de tus negocios publicados.';
  end if;


  -- =======================================================
  -- 4. Título
  -- =======================================================

  clean_title := trim(coalesce(p_title, ''));

  if char_length(clean_title) < 3
     or char_length(clean_title) > 120 then
    raise exception
      'El título debe tener entre 3 y 120 caracteres.';
  end if;


  -- =======================================================
  -- 5. Descripción
  -- =======================================================

  clean_description :=
    nullif(trim(coalesce(p_description, '')), '');

  if clean_description is not null
     and char_length(clean_description) > 500 then
    raise exception
      'La descripción no puede superar 500 caracteres.';
  end if;


  -- =======================================================
  -- 6. Duración y precio
  -- =======================================================

  if p_requested_days is null
     or p_requested_days < 1 then
    raise exception
      'Debes contratar al menos un día de publicidad.';
  end if;


  -- =======================================================
  -- 7. Fecha solicitada
  -- =======================================================

  if p_start_mode not in ('asap', 'scheduled') then
    raise exception
      'La opción de inicio seleccionada no es válida.';
  end if;

  if p_start_mode = 'asap' then

    final_requested_start_at := null;

  else

    if p_requested_start_at is null then
      raise exception
        'Debes seleccionar fecha y hora para un anuncio programado.';
    end if;

    if p_requested_start_at <= now() then
      raise exception
        'La fecha y hora solicitadas deben estar en el futuro.';
    end if;

    final_requested_start_at :=
      p_requested_start_at;

  end if;


  -- =======================================================
  -- 8. Validar referencia Storage
  -- =======================================================

  clean_storage_bucket :=
    trim(coalesce(p_storage_bucket, ''));

  clean_storage_path :=
    trim(
      both '/'
      from trim(coalesce(p_storage_path, ''))
    );

  if clean_storage_bucket <> 'ad-assets' then
    raise exception
      'El archivo del anuncio debe almacenarse en ad-assets.';
  end if;

  if clean_storage_path = '' then
    raise exception
      'No se recibió la ruta del archivo del anuncio.';
  end if;

  if split_part(clean_storage_path, '/', 1)
     <> p_business_id::text then
    raise exception
      'La ruta Storage no pertenece al negocio seleccionado.';
  end if;


  -- =======================================================
  -- 9. El objeto debe existir físicamente
  -- =======================================================

  select o.metadata
  into storage_metadata
  from storage.objects o
  where o.bucket_id = clean_storage_bucket
    and o.name = clean_storage_path
  limit 1;

  if not found then
    raise exception
      'No se encontró el archivo del anuncio en Storage.';
  end if;


  storage_mime_type :=
    lower(
      coalesce(
        storage_metadata ->> 'mimetype',
        ''
      )
    );

  storage_size_bytes :=
    coalesce(
      nullif(
        storage_metadata ->> 'size',
        ''
      )::bigint,
      0
    );


  -- =======================================================
  -- 10. Campaña A sólo acepta imágenes
  -- =======================================================

  if storage_mime_type not in (
    'image/jpeg',
    'image/png',
    'image/webp'
  ) then
    raise exception
      'Campaña A sólo acepta imágenes JPEG, PNG o WebP.';
  end if;

  if storage_size_bytes <= 0 then
    raise exception
      'El archivo del anuncio está vacío o no tiene tamaño válido.';
  end if;

  if storage_size_bytes > (1000 * 1024) then
    raise exception
      'La imagen del anuncio no puede superar 1000 KB.';
  end if;


  -- =======================================================
  -- 11. Resolver destino
  -- =======================================================

  if p_target_kind = 'business_page' then

    if p_target_contact_method_id is not null then
      raise exception
        'La página del negocio no requiere seleccionar un contacto.';
    end if;

    resolved_target_url :=
      '/negocio/' || business_row.slug;

    resolved_target_label :=
      'Ver negocio';


  elsif p_target_kind = 'contact' then

    if p_target_contact_method_id is null then
      raise exception
        'Debes seleccionar un contacto del negocio.';
    end if;

    select
      cm.id,
      cm.type,
      cm.label
    into contact_row
    from public.contact_methods cm
    where cm.id = p_target_contact_method_id
      and cm.business_id = p_business_id
      and cm.is_active = true
      and cm.is_approved = true
    limit 1;

    if not found then
      raise exception
        'El contacto seleccionado no está disponible para este negocio.';
    end if;

    resolved_target_url :=
      public.get_ad_contact_target_url(
        p_business_id,
        p_target_contact_method_id
      );

    resolved_target_label :=
      left(
        coalesce(
          nullif(trim(contact_row.label), ''),
          case lower(contact_row.type::text)
            when 'whatsapp' then 'WhatsApp'
            when 'phone' then 'Llamar'
            when 'email' then 'Enviar correo'
            when 'facebook' then 'Facebook'
            when 'instagram' then 'Instagram'
            when 'tiktok' then 'TikTok'
            when 'x' then 'X'
            when 'messenger' then 'Messenger'
            when 'website' then 'Sitio web'
            else 'Contactar'
          end
        ),
        80
      );

  else

    raise exception
      'El destino seleccionado no es válido.';

  end if;


  -- =======================================================
  -- 12. Crear campaña
  -- =======================================================

  insert into public.ad_campaigns (
    advertiser_business_id,

    title,
    description,

    campaign_type,
    status,

    price_mxn,
    requested_days,
    daily_price_mxn,

    start_mode,
    requested_start_at,

    starts_at,
    ends_at,

    target_kind,
    target_contact_method_id,
    target_label,
    target_url,

    placement_scope,

    priority,
    probability_weight,

    created_by,
    submitted_at,

    reviewed_by,
    reviewed_at,

    rejection_reason,
    correction_requested_at,
    correction_notes
  )
  values (
    p_business_id,

    clean_title,
    clean_description,

    'fixed_banner'::public.ad_campaign_type,
    'pending_review'::public.ad_campaign_status,

    p_requested_days * 50,
    p_requested_days,
    50,

    p_start_mode,
    final_requested_start_at,

    null,
    null,

    p_target_kind,

    case
      when p_target_kind = 'contact'
        then p_target_contact_method_id
      else null
    end,

    resolved_target_label,
    resolved_target_url,

    array[
      'home',
      'negocios',
      'productos',
      'noticias',
      'clima',
      'business_profile'
    ]::text[],

    0,
    1,

    current_user_id,
    now(),

    null,
    null,

    null,
    null,
    null
  )
  returning id
  into new_campaign_id;


  -- =======================================================
  -- 13. Crear exactamente un asset Storage
  -- =======================================================

  insert into public.ad_assets (
    campaign_id,

    asset_type,

    url,
    storage_bucket,
    storage_path,

    alt_text,

    sort_order,
    duration_seconds,
    is_active
  )
  values (
    new_campaign_id,

    'image'::public.ad_asset_type,

    null,
    clean_storage_bucket,
    clean_storage_path,

    left(
      clean_title ||
      ' - anuncio de ' ||
      business_row.name,
      160
    ),

    0,
    null,
    true
  );


  return new_campaign_id;

end;
$function$;

ALTER FUNCTION public.submit_ad_request_storage(p_business_id uuid, p_title text, p_description text, p_requested_days integer, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_storage_bucket text, p_storage_path text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.submit_ad_request_storage(p_business_id uuid, p_title text, p_description text, p_requested_days integer, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_storage_bucket text, p_storage_path text) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.submit_ad_request_storage(p_business_id uuid, p_title text, p_description text, p_requested_days integer, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_storage_bucket text, p_storage_path text) TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.submit_business_for_review(p_business_id uuid, p_notes text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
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
  RETURN v_business.id;
END;
$function$;

ALTER FUNCTION public.submit_business_for_review(p_business_id uuid, p_notes text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.submit_business_for_review(p_business_id uuid, p_notes text) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.submit_business_for_review(p_business_id uuid, p_notes text) TO postgres, service_role, authenticated;

CREATE OR REPLACE FUNCTION public.submit_fixed_banner_priced(p_business_id uuid, p_title text, p_description text, p_requested_days integer, p_billing_unit text, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_storage_bucket text, p_storage_path text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  current_user_id uuid;

  business_row record;
  contact_row record;

  clean_title text;
  clean_description text;

  clean_storage_bucket text;
  clean_storage_path text;

  storage_metadata jsonb;
  storage_mime_type text;
  storage_size_bytes bigint;

  resolved_target_url text;
  resolved_target_label text;

  new_campaign_id uuid;

  final_requested_start_at timestamptz;
begin


    -- L4.6.4C: adult access guard

    IF public.is_current_user_adult()
       IS DISTINCT FROM true
    THEN

        RAISE EXCEPTION
            'Debes ser mayor de edad para realizar esta operacion comercial.'

        USING ERRCODE = '42501';

    END IF;



  current_user_id := auth.uid();

  if current_user_id is null then
    raise exception
      'Debes iniciar sesión para solicitar un anuncio.';
  end if;


  if not exists (
    select 1
    from public.profiles p
    where p.id = current_user_id
      and p.status = 'active'
      and p.profile_completed_at is not null
  ) then
    raise exception
      'Debes tener un perfil activo y completo para solicitar anuncios.';
  end if;


  select
    b.id,
    b.name,
    b.slug,
    b.owner_id,
    b.status,
    b.is_published,
    b.expires_at
  into business_row
  from public.businesses b
  where b.id = p_business_id
    and b.owner_id = current_user_id
    and b.status = 'published'
    and b.is_published = true
    and (
      b.expires_at is null
      or b.expires_at >= now()
    )
  limit 1;

  if not found then
    raise exception
      'Sólo puedes solicitar anuncios para uno de tus negocios publicados.';
  end if;


  clean_title := trim(coalesce(p_title, ''));

  if char_length(clean_title) < 3
     or char_length(clean_title) > 120 then
    raise exception
      'El título debe tener entre 3 y 120 caracteres.';
  end if;


  clean_description :=
    nullif(trim(coalesce(p_description, '')), '');

  if clean_description is not null
     and char_length(clean_description) > 500 then
    raise exception
      'La descripción no puede superar 500 caracteres.';
  end if;


  if p_billing_unit is null or p_billing_unit not in ('day', 'week')
     or (p_billing_unit = 'week' and p_requested_days % 7 <> 0) then
    raise exception 'Selecciona días completos o semanas de siete días.';
  end if;

  if p_requested_days is null
     or p_requested_days < 1 then
    raise exception
      'Debes contratar al menos un día de publicidad.';
  end if;


  if p_start_mode not in ('asap', 'scheduled') then
    raise exception
      'La opción de inicio seleccionada no es válida.';
  end if;

  if p_start_mode = 'asap' then
    final_requested_start_at := null;
  else
    if p_requested_start_at is null then
      raise exception
        'Debes seleccionar fecha y hora para un anuncio programado.';
    end if;

    if p_requested_start_at <= now() then
      raise exception
        'La fecha y hora solicitadas deben estar en el futuro.';
    end if;

    final_requested_start_at :=
      p_requested_start_at;
  end if;


  clean_storage_bucket :=
    trim(coalesce(p_storage_bucket, ''));

  clean_storage_path :=
    trim(
      both '/'
      from trim(coalesce(p_storage_path, ''))
    );

  if clean_storage_bucket <> 'ad-assets' then
    raise exception
      'El archivo del anuncio debe almacenarse en ad-assets.';
  end if;

  if clean_storage_path = '' then
    raise exception
      'No se recibió la ruta del archivo del anuncio.';
  end if;

  if split_part(clean_storage_path, '/', 1)
     <> p_business_id::text then
    raise exception
      'La ruta Storage no pertenece al negocio seleccionado.';
  end if;


  select o.metadata
  into storage_metadata
  from storage.objects o
  where o.bucket_id = clean_storage_bucket
    and o.name = clean_storage_path
  limit 1;

  if not found then
    raise exception
      'No se encontró el archivo del anuncio en Storage.';
  end if;


  storage_mime_type :=
    lower(
      coalesce(
        storage_metadata ->> 'mimetype',
        ''
      )
    );

  storage_size_bytes :=
    coalesce(
      nullif(
        storage_metadata ->> 'size',
        ''
      )::bigint,
      0
    );


  if storage_mime_type not in (
    'image/jpeg',
    'image/png',
    'image/webp'
  ) then
    raise exception
      'Campaña A sólo acepta imágenes JPEG, PNG o WebP.';
  end if;

  if storage_size_bytes <= 0 then
    raise exception
      'El archivo del anuncio está vacío o no tiene tamaño válido.';
  end if;

  if storage_size_bytes > (5 * 1024 * 1024) then
    raise exception
      'La imagen del anuncio no puede superar 5 MB.';
  end if;


  if p_target_kind = 'business_page' then

    if p_target_contact_method_id is not null then
      raise exception
        'La página del negocio no requiere seleccionar un contacto.';
    end if;

    resolved_target_url :=
      '/negocio/' || business_row.slug;

    resolved_target_label :=
      'Ver negocio';


  elsif p_target_kind = 'contact' then

    if p_target_contact_method_id is null then
      raise exception
        'Debes seleccionar un contacto del negocio.';
    end if;

    select
      cm.id,
      cm.type,
      cm.label
    into contact_row
    from public.contact_methods cm
    where cm.id = p_target_contact_method_id
      and cm.business_id = p_business_id
      and cm.is_active = true
      and cm.is_approved = true
    limit 1;

    if not found then
      raise exception
        'El contacto seleccionado no está disponible para este negocio.';
    end if;

    resolved_target_url :=
      public.get_ad_contact_target_url(
        p_business_id,
        p_target_contact_method_id
      );

    resolved_target_label :=
      left(
        coalesce(
          nullif(trim(contact_row.label), ''),
          case lower(contact_row.type::text)
            when 'whatsapp' then 'WhatsApp'
            when 'phone' then 'Llamar'
            when 'email' then 'Enviar correo'
            when 'facebook' then 'Facebook'
            when 'instagram' then 'Instagram'
            when 'tiktok' then 'TikTok'
            when 'x' then 'X'
            when 'messenger' then 'Messenger'
            when 'website' then 'Sitio web'
            else 'Contactar'
          end
        ),
        80
      );

  else

    raise exception
      'El destino seleccionado no es válido.';

  end if;


  insert into public.ad_campaigns (
    advertiser_business_id,
    title,
    description,
    campaign_type,
    status,
    price_mxn,
    billing_unit,
    requested_days,
    daily_price_mxn,
    start_mode,
    requested_start_at,
    starts_at,
    ends_at,
    target_kind,
    target_contact_method_id,
    target_label,
    target_url,
    placement_scope,
    priority,
    probability_weight,
    created_by,
    submitted_at,
    reviewed_by,
    reviewed_at,
    rejection_reason,
    correction_requested_at,
    correction_notes
  )
  values (
    p_business_id,
    clean_title,
    clean_description,
    'fixed_banner'::public.ad_campaign_type,
    'pending_review'::public.ad_campaign_status,
    case when p_billing_unit = 'week' then p_requested_days / 7 * 150::numeric else p_requested_days * 50::numeric end,
    p_billing_unit,
    p_requested_days,
    50,
    p_start_mode,
    final_requested_start_at,
    null,
    null,
    p_target_kind,
    case
      when p_target_kind = 'contact'
        then p_target_contact_method_id
      else null
    end,
    resolved_target_label,
    resolved_target_url,
    array[
      'home',
      'negocios',
      'productos',
      'noticias',
      'clima',
      'business_profile'
    ]::text[],
    0,
    1,
    current_user_id,
    now(),
    null,
    null,
    null,
    null,
    null
  )
  returning id
  into new_campaign_id;


  insert into public.ad_assets (
    campaign_id,
    asset_type,
    url,
    storage_bucket,
    storage_path,
    alt_text,
    sort_order,
    duration_seconds,
    is_active
  )
  values (
    new_campaign_id,
    'image'::public.ad_asset_type,
    null,
    clean_storage_bucket,
    clean_storage_path,
    left(
      clean_title ||
      ' - anuncio de ' ||
      business_row.name,
      160
    ),
    0,
    null,
    true
  );


  return new_campaign_id;

end;
$function$;

ALTER FUNCTION public.submit_fixed_banner_priced(p_business_id uuid, p_title text, p_description text, p_requested_days integer, p_billing_unit text, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_storage_bucket text, p_storage_path text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.submit_fixed_banner_priced(p_business_id uuid, p_title text, p_description text, p_requested_days integer, p_billing_unit text, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_storage_bucket text, p_storage_path text) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.submit_fixed_banner_priced(p_business_id uuid, p_title text, p_description text, p_requested_days integer, p_billing_unit text, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_storage_bucket text, p_storage_path text) TO postgres, service_role, authenticated;

CREATE OR REPLACE FUNCTION public.submit_interstitial_ad_request_storage(p_business_id uuid, p_title text, p_description text, p_requested_days integer, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_asset_mode text, p_storage_paths text[])
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  current_user_id uuid;

  business_row record;
  contact_row record;

  clean_title text;
  clean_description text;
  clean_asset_mode text;

  clean_storage_path text;

  storage_metadata jsonb;
  storage_mime_type text;
  storage_size_bytes bigint;

  resolved_target_url text;
  resolved_target_label text;

  new_campaign_id uuid;

  final_requested_start_at timestamptz;

  asset_count integer;
  asset_index integer;
begin


    -- L4.6.4C: adult access guard

    IF public.is_current_user_adult()
       IS DISTINCT FROM true
    THEN

        RAISE EXCEPTION
            'Debes ser mayor de edad para realizar esta operacion comercial.'

        USING ERRCODE = '42501';

    END IF;



  -- =======================================================
  -- 1. AUTENTICACION
  -- =======================================================

  current_user_id := auth.uid();

  if current_user_id is null then
    raise exception
      'Debes iniciar sesión para solicitar un anuncio.';
  end if;


  -- =======================================================
  -- 2. PERFIL ACTIVO Y COMPLETO
  -- =======================================================

  if not exists (
    select 1
    from public.profiles p
    where p.id = current_user_id
      and p.status = 'active'
      and p.profile_completed_at is not null
  ) then
    raise exception
      'Debes tener un perfil activo y completo para solicitar anuncios.';
  end if;


  -- =======================================================
  -- 3. NEGOCIO DEL USUARIO
  -- =======================================================

  select
    b.id,
    b.name,
    b.slug,
    b.owner_id,
    b.status,
    b.is_published,
    b.expires_at
  into business_row
  from public.businesses b
  where b.id = p_business_id
    and b.owner_id = current_user_id
    and b.status = 'published'
    and b.is_published = true
    and (
      b.expires_at is null
      or b.expires_at >= now()
    )
  limit 1;

  if not found then
    raise exception
      'Sólo puedes solicitar anuncios para uno de tus negocios publicados.';
  end if;


  -- =======================================================
  -- 4. TITULO
  -- =======================================================

  clean_title := trim(coalesce(p_title, ''));

  if char_length(clean_title) < 3
     or char_length(clean_title) > 120 then
    raise exception
      'El título debe tener entre 3 y 120 caracteres.';
  end if;


  -- =======================================================
  -- 5. DESCRIPCION
  -- =======================================================

  clean_description :=
    nullif(trim(coalesce(p_description, '')), '');

  if clean_description is not null
     and char_length(clean_description) > 500 then
    raise exception
      'La descripción no puede superar 500 caracteres.';
  end if;


  -- =======================================================
  -- 6. DURACION Y PRECIO
  -- =======================================================

  if p_requested_days is null
     or p_requested_days < 1 then
    raise exception
      'Debes contratar al menos un día de publicidad.';
  end if;


  -- =======================================================
  -- 7. INICIO
  -- =======================================================

  if p_start_mode not in ('asap', 'scheduled') then
    raise exception
      'La opción de inicio seleccionada no es válida.';
  end if;


  if p_start_mode = 'asap' then

    final_requested_start_at := null;

  else

    if p_requested_start_at is null then
      raise exception
        'Debes seleccionar fecha y hora para un anuncio programado.';
    end if;

    if p_requested_start_at <= now() then
      raise exception
        'La fecha y hora solicitadas deben estar en el futuro.';
    end if;

    final_requested_start_at :=
      p_requested_start_at;

  end if;


  -- =======================================================
  -- 8. MODO DE ASSETS
  -- =======================================================

  clean_asset_mode :=
    lower(trim(coalesce(p_asset_mode, '')));

  if clean_asset_mode not in (
    'images',
    'video'
  ) then
    raise exception
      'El formato del anuncio emergente no es válido.';
  end if;


  asset_count :=
    coalesce(array_length(p_storage_paths, 1), 0);


  -- =======================================================
  -- 9. CANTIDAD DE ASSETS
  -- =======================================================

  if clean_asset_mode = 'images' then

    if asset_count < 1
       or asset_count > 6 then
      raise exception
        'La campaña emergente debe contener entre 1 y 6 imágenes.';
    end if;

  elsif clean_asset_mode = 'video' then

    if asset_count <> 1 then
      raise exception
        'La campaña emergente con video debe contener exactamente un archivo.';
    end if;

  end if;


  -- =======================================================
  -- 10. EVITAR RUTAS DUPLICADAS
  -- =======================================================

  if (
    select count(*)
    from unnest(p_storage_paths) as path_value
  ) <>
  (
    select count(distinct trim(path_value))
    from unnest(p_storage_paths) as path_value
  ) then

    raise exception
      'No puedes utilizar el mismo archivo más de una vez.';

  end if;


  -- =======================================================
  -- 11. VALIDAR CADA OBJETO STORAGE
  -- =======================================================

  for asset_index in 1..asset_count loop

    clean_storage_path :=
      trim(
        both '/'
        from trim(
          coalesce(
            p_storage_paths[asset_index],
            ''
          )
        )
      );


    if clean_storage_path = '' then
      raise exception
        'Una de las rutas Storage está vacía.';
    end if;


    if split_part(
      clean_storage_path,
      '/',
      1
    ) <> p_business_id::text then

      raise exception
        'Uno de los archivos no pertenece al negocio seleccionado.';

    end if;


    select o.metadata
    into storage_metadata
    from storage.objects o
    where o.bucket_id = 'ad-assets'
      and o.name = clean_storage_path
    limit 1;


    if not found then
      raise exception
        'No se encontró uno de los archivos del anuncio en Storage.';
    end if;


    storage_mime_type :=
      lower(
        coalesce(
          storage_metadata ->> 'mimetype',
          ''
        )
      );


    storage_size_bytes :=
      coalesce(
        nullif(
          storage_metadata ->> 'size',
          ''
        )::bigint,
        0
      );


    if storage_size_bytes <= 0 then
      raise exception
        'Uno de los archivos está vacío o no tiene tamaño válido.';
    end if;


    -- =====================================================
    -- IMAGEN
    -- =====================================================

    if clean_asset_mode = 'images' then

      if storage_mime_type not in (
        'image/jpeg',
        'image/png',
        'image/webp'
      ) then
        raise exception
          'Campaña B en modo imágenes sólo acepta JPEG, PNG o WebP.';
      end if;


      if storage_size_bytes > (1000 * 1024) then
        raise exception
          'Cada imagen del anuncio puede pesar como máximo 1000 KB.';
      end if;


    -- =====================================================
    -- VIDEO
    -- =====================================================

    elsif clean_asset_mode = 'video' then

      if storage_mime_type not in (
        'video/mp4',
        'video/webm'
      ) then
        raise exception
          'Campaña B en modo video sólo acepta MP4 o WebM.';
      end if;


      if storage_size_bytes > (16000 * 1024) then
        raise exception
          'El video del anuncio puede pesar como máximo 16000 KB.';
      end if;

    end if;

  end loop;


  -- =======================================================
  -- 12. DESTINO
  -- =======================================================

  if p_target_kind = 'business_page' then

    if p_target_contact_method_id is not null then
      raise exception
        'La página del negocio no requiere seleccionar un contacto.';
    end if;


    resolved_target_url :=
      '/negocio/' || business_row.slug;

    resolved_target_label :=
      'Ver negocio';


  elsif p_target_kind = 'contact' then

    if p_target_contact_method_id is null then
      raise exception
        'Debes seleccionar un contacto del negocio.';
    end if;


    select
      cm.id,
      cm.type,
      cm.label
    into contact_row
    from public.contact_methods cm
    where cm.id = p_target_contact_method_id
      and cm.business_id = p_business_id
      and cm.is_active = true
      and cm.is_approved = true
    limit 1;


    if not found then
      raise exception
        'El contacto seleccionado no está disponible para este negocio.';
    end if;


    resolved_target_url :=
      public.get_ad_contact_target_url(
        p_business_id,
        p_target_contact_method_id
      );


    resolved_target_label :=
      left(
        coalesce(
          nullif(trim(contact_row.label), ''),
          case lower(contact_row.type::text)
            when 'whatsapp' then 'WhatsApp'
            when 'phone' then 'Llamar'
            when 'email' then 'Enviar correo'
            when 'facebook' then 'Facebook'
            when 'instagram' then 'Instagram'
            when 'tiktok' then 'TikTok'
            when 'x' then 'X'
            when 'messenger' then 'Messenger'
            when 'website' then 'Sitio web'
            else 'Contactar'
          end
        ),
        80
      );


  else

    raise exception
      'El destino seleccionado no es válido.';

  end if;


  -- =======================================================
  -- 13. CREAR CAMPAÑA
  -- =======================================================

  insert into public.ad_campaigns (
    advertiser_business_id,
    title,
    description,
    campaign_type,
    status,
    price_mxn,
    requested_days,
    daily_price_mxn,
    start_mode,
    requested_start_at,
    starts_at,
    ends_at,
    target_kind,
    target_contact_method_id,
    target_label,
    target_url,
    placement_scope,
    priority,
    probability_weight,
    created_by,
    submitted_at,
    reviewed_by,
    reviewed_at,
    rejection_reason,
    correction_requested_at,
    correction_notes
  )
  values (
    p_business_id,
    clean_title,
    clean_description,

    'interstitial'::public.ad_campaign_type,

    'pending_review'::public.ad_campaign_status,

    p_requested_days * 100,
    p_requested_days,
    100,

    p_start_mode,
    final_requested_start_at,

    null,
    null,

    p_target_kind,

    case
      when p_target_kind = 'contact'
        then p_target_contact_method_id
      else null
    end,

    resolved_target_label,
    resolved_target_url,

    array[
      'home',
      'negocios',
      'productos',
      'noticias',
      'clima',
      'business_profile'
    ]::text[],

    0,
    1,

    current_user_id,
    now(),

    null,
    null,
    null,
    null,
    null
  )
  returning id
  into new_campaign_id;


  -- =======================================================
  -- 14. CREAR ASSETS
  -- =======================================================

  for asset_index in 1..asset_count loop

    clean_storage_path :=
      trim(
        both '/'
        from trim(
          p_storage_paths[asset_index]
        )
      );


    insert into public.ad_assets (
      campaign_id,
      asset_type,
      url,
      storage_bucket,
      storage_path,
      alt_text,
      sort_order,
      duration_seconds,
      is_active
    )
    values (
      new_campaign_id,

      case
        when clean_asset_mode = 'images'
          then 'image'::public.ad_asset_type
        else 'video'::public.ad_asset_type
      end,

      null,

      'ad-assets',
      clean_storage_path,

      left(
        clean_title ||
        ' - anuncio de ' ||
        business_row.name,
        160
      ),

      asset_index - 1,

      null,

      true
    );

  end loop;


  return new_campaign_id;

end;
$function$;

ALTER FUNCTION public.submit_interstitial_ad_request_storage(p_business_id uuid, p_title text, p_description text, p_requested_days integer, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_asset_mode text, p_storage_paths text[]) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.submit_interstitial_ad_request_storage(p_business_id uuid, p_title text, p_description text, p_requested_days integer, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_asset_mode text, p_storage_paths text[]) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.submit_interstitial_ad_request_storage(p_business_id uuid, p_title text, p_description text, p_requested_days integer, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_asset_mode text, p_storage_paths text[]) TO postgres, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.suspend_business(p_business_id uuid, p_reason text, p_notes text DEFAULT NULL::text)
 RETURNS businesses
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_business public.businesses%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Debes iniciar sesión.';
  end if;

  if not public.has_permission('admin.review_businesses') then
    raise exception 'No tienes permiso para suspender negocios.';
  end if;

  if p_reason is null or char_length(trim(p_reason)) < 5 then
    raise exception 'Debes indicar una razón de suspensión válida.';
  end if;

  select *
  into v_business
  from public.businesses
  where id = p_business_id;

  if not found then
    raise exception 'Negocio no encontrado.';
  end if;

  update public.businesses
  set
    status = 'suspended',
    suspended_at = now(),
    suspended_by = auth.uid(),
    suspension_reason = trim(p_reason),
    is_published = false
  where id = p_business_id
  returning * into v_business;

  insert into public.business_review_logs (
    business_id,
    actor_id,
    action,
    notes
  )
  values (
    p_business_id,
    auth.uid(),
    'suspended',
    coalesce(p_notes, trim(p_reason))
  );

  return v_business;
end;
$function$;

ALTER FUNCTION public.suspend_business(p_business_id uuid, p_reason text, p_notes text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.suspend_business(p_business_id uuid, p_reason text, p_notes text) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.suspend_business(p_business_id uuid, p_reason text, p_notes text) TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.unsuspend_business(p_business_id uuid, p_notes text DEFAULT NULL::text)
 RETURNS businesses
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_business public.businesses%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Debes iniciar sesión.';
  end if;

  if not public.has_permission('admin.review_businesses') then
    raise exception 'No tienes permiso para quitar suspensión.';
  end if;

  select *
  into v_business
  from public.businesses
  where id = p_business_id;

  if not found then
    raise exception 'Negocio no encontrado.';
  end if;

  if v_business.status <> 'suspended' then
    raise exception 'Este negocio no está suspendido.';
  end if;

  update public.businesses
  set
    status = 'approved',
    suspended_at = null,
    suspended_by = null,
    suspension_reason = null,
    is_published = false
  where id = p_business_id
  returning * into v_business;

  insert into public.business_review_logs (
    business_id,
    actor_id,
    action,
    notes
  )
  values (
    p_business_id,
    auth.uid(),
    'unsuspended',
    p_notes
  );

  return v_business;
end;
$function$;

ALTER FUNCTION public.unsuspend_business(p_business_id uuid, p_notes text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.unsuspend_business(p_business_id uuid, p_notes text) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.unsuspend_business(p_business_id uuid, p_notes text) TO postgres, service_role;

CREATE OR REPLACE FUNCTION public.withdraw_ad_request(p_campaign_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_user_id uuid;
  v_campaign record;
BEGIN


    -- L4.6.4C: adult access guard

    IF public.is_current_user_adult()
       IS DISTINCT FROM true
    THEN

        RAISE EXCEPTION
            'Debes ser mayor de edad para realizar esta operacion comercial.'

        USING ERRCODE = '42501';

    END IF;



  -- 1. Autenticación
  v_user_id := auth.uid();

  IF v_user_id IS NULL THEN
    RAISE EXCEPTION
      'Debes iniciar sesión para retirar una solicitud.';
  END IF;

  IF p_campaign_id IS NULL THEN
    RAISE EXCEPTION
      'Debes seleccionar una solicitud válida.';
  END IF;

  -- 2. Perfil activo
  IF NOT EXISTS (
    SELECT 1
    FROM public.profiles AS p
    WHERE p.id = v_user_id
      AND p.status = 'active'::public.profile_status
  ) THEN
    RAISE EXCEPTION
      'Tu perfil debe estar activo para retirar solicitudes.';
  END IF;

  -- 3. Obtener y bloquear la campaña.
  -- La fila permanece bloqueada hasta finalizar la transacción.
  SELECT
    c.id,
    c.status,
    c.requested_days,
    c.created_by,
    c.advertiser_business_id
  INTO v_campaign
  FROM public.ad_campaigns AS c
  INNER JOIN public.businesses AS b
    ON b.id = c.advertiser_business_id
  WHERE c.id = p_campaign_id
    AND c.created_by = v_user_id
    AND b.owner_id = v_user_id
  FOR UPDATE OF c;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'No se encontró una solicitud que puedas retirar.';
  END IF;

  -- 4. Solo campañas del modelo actual
  IF v_campaign.requested_days IS NULL THEN
    RAISE EXCEPTION
      'Esta campaña no utiliza el flujo actual de solicitudes.';
  END IF;

  -- 5. Solo solicitudes pendientes
  IF v_campaign.status <>
     'pending_review'::public.ad_campaign_status THEN
    RAISE EXCEPTION
      'Solo puedes retirar solicitudes pendientes de revisión.';
  END IF;

  -- 6. No debe existir ningún registro de pago
  IF EXISTS (
    SELECT 1
    FROM public.ad_payments AS p
    WHERE p.campaign_id = p_campaign_id
  ) THEN
    RAISE EXCEPTION
      'No puedes retirar una solicitud que ya tiene un registro de pago.';
  END IF;

  -- 7. Retirar sin eliminar datos ni archivos
  UPDATE public.ad_campaigns
  SET
    status = 'withdrawn'::public.ad_campaign_status,
    updated_at = now()
  WHERE id = p_campaign_id;

END;
$function$;

ALTER FUNCTION public.withdraw_ad_request(p_campaign_id uuid) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.withdraw_ad_request(p_campaign_id uuid) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.withdraw_ad_request(p_campaign_id uuid) TO postgres, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.is_owned_business_folder(p_folder text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

BEGIN

    IF auth.uid() IS NULL

       OR p_folder IS NULL

    THEN

        RETURN false;

    END IF;


    IF p_folder !~

        '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'

    THEN

        RETURN false;

    END IF;


    RETURN public.is_business_owner(
        p_folder::uuid
    );

END;

$function$;

ALTER FUNCTION public.is_owned_business_folder(p_folder text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.is_owned_business_folder(p_folder text) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.is_owned_business_folder(p_folder text) TO postgres, service_role, authenticated;

CREATE OR REPLACE FUNCTION public.update_owned_business_classification(p_business_id uuid, p_expected_status text, p_type_id uuid, p_category_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone)
 RETURNS TABLE(id uuid)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

DECLARE

    v_requires_dates boolean;

    v_adult boolean;

BEGIN

    IF public.is_business_owner(p_business_id)
        IS DISTINCT FROM true

       OR public.is_profile_complete(auth.uid())
        IS DISTINCT FROM true

    THEN

        RAISE EXCEPTION
            'No tienes permiso para editar este negocio.'
        USING ERRCODE = '42501';

    END IF;


    IF p_expected_status IS NULL

       OR p_expected_status NOT IN (
           'draft',
           'rejected',
           'hidden'
       )

    THEN

        RAISE EXCEPTION
            'Estado no permitido.'
        USING ERRCODE = '22023';

    END IF;


    SELECT

        bt.requires_start_end_dates,

        bt.is_adult_related

    INTO

        v_requires_dates,

        v_adult

    FROM public.business_types bt

    JOIN public.categories c

        ON c.business_type_id = bt.id

    WHERE bt.id = p_type_id

      AND bt.is_active IS TRUE

      AND c.id = p_category_id

      AND c.is_active IS TRUE;


    IF NOT FOUND THEN

        RAISE EXCEPTION
            'Clasificacion invalida.'
        USING ERRCODE = '22023';

    END IF;


    IF v_requires_dates THEN

        IF p_starts_at IS NULL

           OR p_ends_at IS NULL

           OR p_ends_at < p_starts_at

        THEN

            RAISE EXCEPTION
                'Vigencia invalida.'
            USING ERRCODE = '22023';

        END IF;

    ELSE

        p_starts_at := NULL;

        p_ends_at := NULL;

    END IF;


    RETURN QUERY

    UPDATE public.businesses b

    SET

        business_type_id = p_type_id,

        category_id = p_category_id,

        status = CASE

            WHEN b.status = 'hidden'

            THEN 'draft'::public.business_status

            ELSE b.status

        END,

        is_adult_content = v_adult,

        requires_age_verification = v_adult,

        show_in_search = false,

        show_in_home = false,

        is_published = false,

        starts_at = p_starts_at,

        ends_at = p_ends_at,

        expires_at = p_ends_at,

        approved_at = NULL,

        approved_by = NULL,

        owner_confirmed_authorization = false

    WHERE b.id = p_business_id

      AND b.owner_id = auth.uid()

      AND b.status::text = p_expected_status

      AND b.status IN (
          'draft',
          'rejected',
          'hidden'
      )

    RETURNING b.id;

END;

$function$;

ALTER FUNCTION public.update_owned_business_classification(p_business_id uuid, p_expected_status text, p_type_id uuid, p_category_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.update_owned_business_classification(p_business_id uuid, p_expected_status text, p_type_id uuid, p_category_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.update_owned_business_classification(p_business_id uuid, p_expected_status text, p_type_id uuid, p_category_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone) TO postgres, service_role, authenticated;

CREATE OR REPLACE FUNCTION public.update_owned_business_content(p_business_id uuid, p_name text, p_short_description text, p_long_description text)
 RETURNS TABLE(id uuid, name text, short_description text, long_description text, slug text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

BEGIN

    IF public.is_business_owner(p_business_id)
        IS DISTINCT FROM true

       OR public.is_profile_complete(auth.uid())
        IS DISTINCT FROM true

    THEN

        RAISE EXCEPTION
            'No tienes permiso para editar este negocio.'
        USING ERRCODE = '42501';

    END IF;


    IF NULLIF(trim(p_name), '') IS NULL

       OR COALESCE(
           length(trim(p_short_description)), 0
       ) < 10

    THEN

        RAISE EXCEPTION
            'Nombre o descripcion invalida.'
        USING ERRCODE = '22023';

    END IF;


    RETURN QUERY

    UPDATE public.businesses b

    SET
        name = trim(p_name),

        short_description =
            trim(p_short_description),

        long_description =
            NULLIF(trim(p_long_description), '')

    WHERE b.id = p_business_id

      AND b.owner_id = auth.uid()

      AND b.status IN (
          'draft',
          'pending_review',
          'published',
          'hidden',
          'rejected'
      )

    RETURNING

        b.id,
        b.name::text,
        b.short_description::text,
        b.long_description::text,
        b.slug::text;

END;

$function$;

ALTER FUNCTION public.update_owned_business_content(p_business_id uuid, p_name text, p_short_description text, p_long_description text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.update_owned_business_content(p_business_id uuid, p_name text, p_short_description text, p_long_description text) FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

GRANT EXECUTE ON FUNCTION public.update_owned_business_content(p_business_id uuid, p_name text, p_short_description text, p_long_description text) TO postgres, service_role, authenticated;

NOTIFY pgrst, 'reload schema';

COMMIT;