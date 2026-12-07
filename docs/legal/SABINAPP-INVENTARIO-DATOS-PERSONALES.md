# Sabinapp 1.0 — Inventario de datos personales y tratamientos

Fecha: 2026-12-04. Estado: diagnóstico parcial, no aviso de privacidad definitivo.
Evidencia: inspección del código de la rama beta, commit base 1271801, y consulta de metadatos PostgreSQL en modo solo lectura de la instancia configurada en .env.local. No se inspeccionaron registros personales individuales. No extrapolar a producción.

## Clasificación operativa
Público: contenido expresamente autorizado. Personal privado: identidad y perfil. Confidencial: pagos, denuncias, auditoría. Restringido crítico: credenciales y tokens. No sustituye clasificación jurídica. RLS habilitado en las 46 tablas públicas; condiciones y privilegios efectivos pendientes.

## Inventario de las 46 tablas
| Tablas | Datos y finalidad observados o inferidos del esquema | Acceso objetivo |
|---|---|---|
| profiles | id, email, nombre, username, teléfono, nacimiento, sexo, estado y aceptación | Titular y administración autorizada |
| roles, permissions, role_permissions, user_roles, admin_role_change_events | Roles, asignaciones, actores, trazabilidad | Administración autorizada |
| businesses, business_members, business_member_permissions | Titularidad, integrantes, permisos, publicación, autorización | Separar datos públicos y administrativos |
| business_hours, business_items, business_locations, business_media, business_settings, business_tags, contact_methods | Horarios, productos, imágenes, domicilio, coordenadas, contactos, preferencias | Solo contenido autorizado para publicación; gestión por titular autorizado |
| business_types, categories, tags | Catálogos, creador de etiquetas cuando corresponda | Catálogo público; metadatos internos restringidos |
| business_change_events, business_review_logs | Actores, correo de actor, instantáneas antes/después, notas | Moderación autorizada; minimizar copias |
| business_subscriptions, plans | Suscripciones, precios y límites | Planes públicos; suscripciones privadas |
| ad_campaigns, ad_assets, ad_settings | Campañas, archivos, responsables, revisión, configuración | Separar publicación aprobada de gestión privada |
| ad_payments | Referencias, importes, actores, notas | Finanzas y titular autorizado |
| ad_clicks, ad_impressions, ad_event_rate_counters | Sesión, ruta, campaña, negocio, hora, contadores | Métricas restringidas; agregación |
| contact_clicks, page_views | viewer_id, path, referrer, user_agent, hora | Verificar uso efectivo y necesidad |
| search_logs | user_id, query, normalized_query, resultados, clic | Verificar uso efectivo, minimizar consultas libres |
| coupons, coupon_redemptions | Promociones, creador, usuario que canjea | Promoción pública aprobada; canje privado |
| home_sections, home_section_items | Contenido y responsables de edición | Separar contenido publicado de gestión |
| reviews, news_comments | Usuario, texto, moderación, calificación | Publicación moderada; proteger identificadores y notas |
| reports | Denunciante, contacto, denunciado, descripción, notas | Confidencial; acceso según rol |
| local_news | Noticias, resumen, fuente y fechas | Noticias publicadas |
| news_candidates, news_candidate_sources, news_fetch_runs, news_search_queries, news_sources | Fuentes, extractos, resultados IA, consultas y actores | Administración editorial |

Auth y Storage: 27 y 10 tablas de sistema respectivamente; no se auditaron registros ni todas sus columnas. Los accesos objetivo son propuestas, no comprobación de permisos efectivos.

## Tratamiento confirmado en código
- Registro: email, contraseña a Supabase Auth, nombre, nacimiento, sexo y aceptación; edad declarada entre 13 y 120. Perfil: username y teléfono opcionales. is_adult_verified se calcula a partir de fecha declarada, no verifica identidad.
- privacy_accepted_at se conserva; no se detectó versión documental en el flujo inspeccionado. Revisar evidencia histórica y acceso.
- Eventos de publicidad: eventType, campaignId, assetId, pagePath, businessId, sessionKey; endpoint /api/ads/events llama register_limited_public_ad_event. No incluye IP explícita en cuerpo. Revisar logs de infraestructura.
- No se encontraron referencias a search_logs, page_views o contact_clicks en la búsqueda literal del código app/components/lib de esta intervención; no demuestra inactividad (RPC, SQL, otros clientes o versiones).
- Cookies de Supabase Auth: sesión; nombres y vigencia reales pendientes.
- sessionStorage sabinapp_ad_session_key: identificador aleatorio de sesión publicitaria, no necesariamente anónimo.
- localStorage sabinapp:interstitial:last-shown-at:v1 y prefijo sabinapp:interstitial:user:: frecuencia/estado; duración y limpieza pendientes.
- localStorage sabinapp:interstitial:clicked-destination:v1: vigencia lógica de dos minutos, eliminación al consumir o detectar caducidad; no es borrado automático garantizado.
- Turnstile: prevención de abuso; revisar cookies, tratamiento y proveedores.

## Storage
ad-assets: privado, 16777216 bytes (16 MiB). business-media: público, 5242880 bytes (5 MiB). Revisar URLs firmadas, objetos de negocios no publicados, retiro y copias. No se consultaron archivos individuales. No confundir límite de bucket con límite comercial o de aplicación.

## Retención propuesta (pendiente de aprobación)
Búsquedas individuales 30 días; visitas, contactos y eventos publicitarios 90 días; registros administrativos 12–24 meses según finalidad; agregados realmente anónimos según necesidad. Perfiles mientras exista finalidad; pagos, denuncias y evidencias legales según obligaciones y responsabilidades. Definir bloqueo, supresión, excepciones, respaldos y responsables antes de automatizar. No ejecutar borrados todavía.

## Proveedores y destinatarios
Supabase (Auth, DB, Storage); Render (hosting); Cloudflare Turnstile; OpenAI (noticias); MET Norway (clima); enlaces externos de contacto. Verificar regiones, subencargados, contratos, datos enviados, logs y correo transaccional. No afirmar transferencias concretas sin evidencia.

## Pendientes P0
- [ ] Aprobar edad mínima, transición para cuentas existentes y necesidad de sexo/nacimiento/nombre según rol.
- [ ] Verificar privilegios efectivos, condiciones RLS, RPC y permisos de columnas.
- [ ] Revisar exposición de archivos no publicados y metadatos privados.
- [ ] Verificar recolección efectiva y retención, cron y políticas de respaldo.
- [ ] Definir responsable, domicilio y canal ARCO operativo.
- [ ] Diseñar versiones legales, evidencias, revocación y derechos ARCO.
- [ ] Redactar aviso integral y simplificado tras resolver decisiones.
- [ ] Probar aislamiento, eliminación y manejo de incidentes.

No se modificó la base de datos. Este inventario es revisable y no certifica cumplimiento.

## Decisión del fundador — 2026-12-06

Edad mínima 13 años con protección reforzada; sexo opcional; nacimiento completo y nombre completo obligatorios; teléfono opcional; métricas individuales limitadas y agregadas. Sustituye propuestas previas incompatibles. Véase `SABINAPP-DECISIONES-PRIVACIDAD.md` para requisitos P0 y secuencia. No activar registro público de adolescentes hasta validar protecciones. Sin cambios de esquema ni borrados en esta fase.
