# L4 - Cierre I.3G y avance I.4
Fecha: 2026-12-15 (America/Monterrey).

## I.3G
Render beta confirmo commit b971fe7 Live. Migracion l4_restrict_direct_community_table_privileges aplicada. Los roles anon/authenticated no tienen permisos de tabla ni columna en reviews, news_comments y reports; service_role conserva acceso. get_public_profile_labels(uuid[]) revocada para clientes. Prueba comunitaria E5/F10 repetida correctamente tras revocacion, rollback verificado: 3 perfiles, 3 resenas, 3 comentarios, 3 reportes, cero registros sinteticos persistentes. Cuatro rutas publicas respondieron HTTP 200. Moderacion administrativa y concurrencia siguen pendientes de prueba final.

## I.4
52 items; un precio oculto de item elegible era consultable directamente por anon. Se instalaron las RPC get_public_business_item_prices y get_private_business_item_prices (l4_business_item_price_read_rpcs); el SQL esta en docs/sql/sabinapp-l4-item-price-rpcs.sql. Se adapta portada, productos, landing, edicion y vistas previas. La RPC publica devuelve NULL para precios ocultos, la privada exige adulto, perfil completo y propiedad o permiso de revision administrativa. Pruebas con rollback: bloqueo de lectura directa simulado, visibilidad del item conservada, precio privado disponible al propietario, no disponible a cuenta ajena, escritura conservada mediante ACL y RLS. Ningun dato de prueba persistente. Lint/build Next 16.4.6, 30/30, BUILD_EXIT=0.
El archivo docs/sql/sabinapp-l4-item-price-permissions.sql contiene la revocacion definitiva. NO ejecutar antes de confirmar que la beta usa las RPC nuevas. La lectura directa de price sigue habilitada hasta ese momento.
Limites: no se han probado todas las mutaciones desde la interfaz, ni el caso administrador con sesion real. La separacion protege la columna price, no cifras que un propietario escriba voluntariamente en descripciones.

## I.5 inventario inicial
ad-assets privado: 11 objetos. business-media publico: 19 objetos, 17 referenciados y elegibles, 2 sin referencia estructurada. No se debe borrar ninguno sin revisar referencias legacy. El bucket publico permite URLs conocidas aun cuando la fila de negocio deje de ser elegible. Pendiente revisar politicas, URLs legacy y migrar clientes a URLs firmadas antes de cambiar visibilidad.
