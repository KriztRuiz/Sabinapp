# L4.10 - Patrimonio estadistico y Sabinapp Wrapped

Decision de producto: 2026-12-16. Alcance: preparar infraestructura para Sabinapp 1.0; interfaces avanzadas posteriores. No autoriza despliegue de seguimiento personal ni supresion de registros.

## Tres productos
- Sabinas en cifras: estadisticas de actividad dentro de Sabinapp, no estimaciones representativas de toda la economia municipal. Tendencias por categoria, periodo, productos y negocios cuando la publicacion no identifique visitantes ni perjudique derechos de terceros. Archivo indefinido de informacion efectivamente anonima.
- Mi negocio en Sabinapp: totales comerciales de su negocio y publicidad para propietarios autorizados, sin historial ni identidad de visitantes. Conservar totales historicos cuando sea licito y necesario; publicar resultados de negocios concretos solo con base y alcance adecuados. Un negocio de persona fisica puede implicar datos personales.
- Mi ano en Sabinapp: resumen privado y opcional, tambien para adolescentes de 13 a 17 anos con autorizacion especifica de representante acreditado y asentimiento. Contadores por periodos y categorias no sensibles; evitar seguimiento de rutas, horarios exactos, contactos, texto libre de busquedas e inferencias sobre salud, religion, sexualidad, politica u otras categorias sensibles. No crear perfil para anuncios, recomendaciones comerciales conductuales o venta de datos de menores.

## Arquitectura propuesta, no implementada
1. Eventos estrictamente necesarios para finalidad documentada, sin nueva captura por defecto. Separar medicion operativa, archivo comercial y resumen voluntario. No vincular un visitante anonimo a una cuenta retroactivamente.
2. Agregados de campanas por activo/tipo, incluyendo marca de actividad previa; verificar todas las RPC y restricciones de reenvio antes de retirar eventos. Distinguir appearance/asset y preservar conteos.
3. Agregados de plataforma por periodo/categoria y negocio/producto cuando sea seguro. No conservar identificadores de visitantes, session_key, IP, user_agent, referrer, consultas literales ni combinaciones de alta granularidad. Definir umbrales minimos de contribuyentes y supresion de celdas pequenas, incluyendo cruces, diferencias entre periodos y riesgo de reidentificacion. No publicar hasta validar umbrales y metodologia; no asumir que un conteo es anonimo por si solo.
4. Resumen personal separado de agregados publicos. Preferencias y autorizaciones versionadas, desactivado inicialmente, consentimiento especifico verificable y revocable, RPC propia sin acceso entre usuarios. Contadores anuales minimizados en lugar de bitacora personal indefinida. Historico personal mientras siga siendo necesario para la funcion elegida; revision periodica y tratamiento ARCO. No considerar el resumen asociado a cuenta como anonimo.
5. Al revocar: detener nueva captura personal y gestionar supresion/bloqueo de resumen identificable segun finalidad y obligaciones; conservar solo agregados ya efectivamente anonimizados. Al cumplir 18: renovar la eleccion del titular antes de continuar esta finalidad opcional. Sin acceso automatico de tutores a la actividad del menor; atender facultades legales por canal acreditado.
6. Compartir: vista previa y confirmacion voluntaria, exportacion minimizada sin nombre completo, edad, identificadores, fechas exactas, ubicaciones precisas, historial ni categorias sensibles; sin ranking individual publico ni enlace persistente por defecto. Revisar riesgos particulares de adolescentes y politicas de redes externas.

## Retencion y pruebas
El archivo no personal/disociado puede conservarse sin fecha fija mientras mantenga valor y licitud; revisar periodicamente finalidad, anonimato y seguridad. Los eventos identificables no se guardan para siempre por su posible utilidad comercial. No aplicar plazos legales universales: definir ventanas por finalidad, bloqueo y obligaciones. Conservar evidencia exigible de forma restringida; no comercializar datos personales.

Antes de activar: revision del aviso y alcance de autorizacion, pruebas de aislamiento/edad/revocacion, conciliacion de metricas antes y despues, datos escasos y reidentificacion, restauracion de backups y supresion, control de acceso y concurrencia. Los 88 eventos antiguos detectados en beta no se eliminan en esta fase. Las 3 cuentas historicas no reciben consentimiento retroactivo. No ampliar permisos ni activar cron adicional.

## Referencias juridicas para revision profesional
LFPDPPP (DOF 20-03-2025; revisar texto vigente y reformas), arts. 3 (disociacion), 7 (consentimiento/representacion), 10-12 (calidad, finalidad y proporcionalidad): https://www.ordenjuridico.gob.mx/Documentos/Federal/html/wo125102.html
LGDNNA, art. 76 y proteccion de intimidad: https://www.gob.mx/sipinna/es/articulos/derecho-a-la-intimidad-de-la-ninez-y-la-adolescencia-essuderecho?idiom=es
La edad minima de 13 es decision de producto, no umbral general de consentimiento autonomo. La revision profesional de representacion y tratamiento de menores sigue pendiente.
