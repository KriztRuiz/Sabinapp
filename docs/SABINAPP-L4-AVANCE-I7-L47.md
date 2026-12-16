# Sabinapp L4 - Cierre de permisos de telemetria, catalogos y control provisional adolescente

## Evidencia
- Render 072bfb2 Live confirmado por captura. Migracion l4_restrict_direct_ad_event_privileges aplicada: anon/authenticated sin permisos directos de tabla o columna sobre ad_impressions y ad_clicks; service_role conserva lectura/escritura.
- Prueba posterior con tres perfiles activos: RPC administrativa devuelve exactamente los conteos de las 14 campanas para quienes tienen permiso; no devuelve filas a los demas. RPC de propietario sigue ejecutable. 108 impresiones, 12 clics conservados.
- Auditoria de catalogos: anon podia consultar 20 identificadores de creadores de tags y 13 de business_tags. Migracion l4_restrict_public_catalog_actor_reads aplicada: retiro SELECT created_by de tags, business_tags, coupons, home_sections; updated_by de home_sections y blocked_reason de tags. No se suprimen filas. Mantiene columnas publicas, incluido code de coupons (decision sobre emision/canje pendiente). Restriccion de insercion de tags a adultos completos; asociaciones publicas exigen negocio elegible y tag activo/no bloqueado. Anon conserva 20 etiquetas y 13 asociaciones. Cuatro rutas de beta HTTP 200, landings con fotos firmadas.
- SQL completo: docs/sql/sabinapp-l4-catalog-actor-privacy.sql.

## L4.7 - Medida provisional (NO autorizacion de representante)
El documento aprobado docs/legal/SABINAPP-DECISIONES-PRIVACIDAD.md de 2026-12-06 exige deshabilitar comentarios/resenas hasta validar representacion. Antes, los perfiles de 13 a 17 podian publicar sin dicha evidencia. Se instala can_publish_my_community_content() y se ajustan has_permission y create_my_news_comment; resenas se protegen por has_permission. Se conserva perfil completo y rol registrado, lectura publica y reporte privado de contenido (canal de seguridad). coupons.receive queda suspendido para menores hasta habilitacion. No se deshabilitan cuentas ni se recaban datos del tutor. Esta medida sustituye el resultado anterior E.5 que permitia publicar a menores por edad declarada.
- Migracion l4_hold_minor_publication_until_authorization; SQL completo docs/sql/sabinapp-l4-minor-publication-hold.sql.
- Prueba reproducible docs/sql/l4-inventario/prueba-transaccional-l47-pausa-publicacion.sql: adulto sintetico publica resena/comentario, adolescente sintetico con perfil completo no publica ni puede recibir cupones, conserva reporte privado. ROLLBACK; 3 perfiles, 3 resenas, 3 comentarios, 3 reportes; 0 perfiles sinteticos persistentes.
- UI: dashboard y perfil explican pausa; landings y noticias consultan permiso efectivo, no presentan formulario de publicacion si falta. Reportes se mantienen.
- Ruta beta /api/version expone solo 7 caracteres de RENDER_GIT_COMMIT cuando rama beta y SHA valido; sin secretos, Cache-Control no-store. En otras ramas devuelve 404. Sirve para verificar despliegue sin capturas.

## Riesgos y decisiones pendientes
- L4.7: definir mecanismo de acreditacion del representante, evidencia necesaria, canal privado de revocacion, responsable y respuesta ante disputas; no considerar email/checkbox prueba suficiente por si solo. No abrir produccion a menores hasta validacion profesional y pruebas. Se propone moderacion manual con cuenta adulta y evidencia minima (no almacenar identificaciones por defecto); pendiente de aprobacion.
- L4.8: perfil conserva privacy_accepted_at sin version; no retroasignar versiones a aceptaciones historicas. Inventariar documento y version antes de exigir nueva aceptacion.
- L4.10: plazos concretos no aprobados; no programar borrados. Agregados antes de purga, evaluar retencion diferenciada y respaldo.
- I.7: pendientes pruebas de sesiones privadas reales, cupones con datos, moderacion administrativa, concurrencia, campanas activas, auditabilidad de escrituras en business_change_events. Las 48 tablas tienen RLS; ello no garantiza que cada politica sea correcta. No certificar produccion.
