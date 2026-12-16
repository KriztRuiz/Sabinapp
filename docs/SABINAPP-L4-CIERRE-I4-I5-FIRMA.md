# L4 I.4/I.5 - Activacion y control de firma publica

## Activacion confirmada
- Render beta 092046b Live, confirmado por captura del titular.
- Migracion l4_restrict_direct_business_item_price_reads aplicada: anon/authenticated sin SELECT de price; auth conserva INSERT/UPDATE bajo RLS. Anon: 43 items visibles, 38 precios visibles, cero precios ocultos expuestos; 52 items y 1 precio oculto conservados.
- business-media actualizado a privado por Storage API updateBucket, no se modificaron filas de storage.objects. Se conservaron 19 archivos, 5 MiB y MIME JPEG/PNG/WebP; ad-assets conserva 11 objetos privados. URL publica antigua HTTP 400, firma elegible HTTP 200, firma sin referencia rechazada.
- Siete rutas beta HTTP 200; productos y landings con fotos usan URL firmada, no URL publica antigua.

## I.5.1 - Firma publica controlada
- RPC get_eligible_business_media_paths(text[]) SECURITY INVOKER solo service_role, limita lote a 100, filtra existencia y elegibilidad. SQL docs/sql/sabinapp-l4-business-media-server-signing.sql aplicado.
- lib/storage/business-media-urls.ts verifica paths autorizados y firma por 600 s con cliente administrativo exclusivamente de servidor; previews privadas siguen usando la sesion. No se exponen claves administrativas.
- Prueba API real: 17 autorizadas, 2 sin referencia rechazadas; anon no ejecuta RPC; descarga HTTP 200. Prueba SQL reversible de retirada de politica publica y ACL: anon 0 objetos; service_role 17 elegibles.
- NO ejecutar docs/sql/sabinapp-l4-business-media-server-signing-permissions.sql hasta confirmar nuevo despliegue. Hasta entonces anon aun puede solicitar firma directa a Storage.
- Limites: propietario/admin autorizado conserva lectura directa y capacidad de firmar; no se revocan URLs previamente emitidas, imagenes descargadas ni cache. Existe una ventana entre autorizacion y firma. Revisar duplicados, concurrencia, pruebas privadas y proteccion de identidad/retencion en fases restantes.
