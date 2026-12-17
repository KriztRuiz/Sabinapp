# Sabinapp — decisiones de privacidad y protección de adolescentes

Aprobación del fundador: 2026-12-06. Alcance: Sabinapp 1.0. Sustituye la propuesta previa de excluir cuentas de menores; no autoriza lanzamiento sin controles.

## Decisiones aprobadas
- Edad mínima: 13 años, con protección reforzada.
- Sexo: opcional, sin penalización por omitirlo.
- Fecha de nacimiento completa: obligatoria.
- Nombre completo: obligatorio para todos, privado por defecto.
- Teléfono personal: opcional.
- Métricas individuales: retención limitada y estadísticas agregadas.

## Fundamento y condiciones pendientes
LFPDPPP: principios de finalidad y proporcionalidad, consentimiento y seguridad (arts. 5–8, 18–21): https://www.ordenjuridico.gob.mx/Documentos/Federal/html/wo125102.html
LGDNNA: intimidad y protección de datos (art. 76): https://www.gob.mx/sipinna/articulos/privacidad-de-datos-personales-de-ninas-ninos-y-adolescentes-es-derecho-humano-que-debe-respetarse
Representación civil: https://www.hcnl.gob.mx/trabajo_legislativo/leyes/codigos/codigo_civil_para_el_estado_de_nuevo_leon/
Verificar normativa vigente y representación aplicable con asesoría puntual. Los 13 años son decisión de producto, no umbral legal general de consentimiento autónomo. Justificar necesidad de nombre y fecha completa; sexo opcional no exime de finalidad.

## Requisitos P0 propuestos para implementación
- 13–17: cuenta restringida hasta acreditar autorización del representante cuando corresponda; diseñar mecanismo proporcional, revocable, con evidencia versionada y sin publicar datos familiares. No guardar identificaciones indiscriminadamente.
- Menores de 13: impedir registro; contemplar detección y respuesta a cuentas existentes sin borrado automático.
- Edad declarada no equivale a verificación documental; proteger fecha contra modificaciones que eludan controles; evaluar transición a 18 años.
- No publicar nombre completo, nacimiento, sexo, teléfono ni identificadores de menores; alias no identificable para participación autorizada.
- Sin contratación comercial autónoma, administración de negocios, campañas o contenido adulto para menores; verificar permisos servidor/RLS/RPC.
- Sin publicidad personalizada ni perfiles conductuales de menores; minimizar telemetría y evitar asociar identidad a métricas; revisar exposición anónima y anuncios por contexto.
- Comentarios/reseñas de adolescentes: deshabilitados hasta validar autorización, moderación y prevención de divulgación de datos/contacto. Canal de denuncia y retiro.
- Aviso en lenguaje claro para adolescentes y representante; ARCO, revocación, seguridad, retención y gestión de incidentes.
- No abrir registro de menores en producción hasta superar pruebas y revisión legal. Mantener beta controlada.

## Secuencia
1. Auditar SQL efectivo, triggers, constraints, RLS y RPC de perfiles, comunidad, negocios y anuncios.
2. Hacer sexo opcional en DB y código coordinadamente; revisar completitud de perfil, metadata Auth y UI.
3. Diseñar flujo de autorización y permisos de menores; validar servidor y acceso directo API.
4. Versionar documentos y aceptación; implementar ARCO y retención.
5. Pruebas de límites 12/13/17/18, ausencia de sexo, cambio de nacimiento, autorización revocada, accesos directos y privacidad pública.
6. Lint/build, pruebas beta, revisión profesional y salida P0.

No se aprueban plazos concretos de retención todavía. No modificar ni eliminar registros existentes sin plan.

## Decision del fundador - 2026-12-16: patrimonio estadistico y resumen personal

Se aprueba maximizar la conservacion de informacion con utilidad comercial, historica o funcional, siempre que sea licita, necesaria y proporcional a una finalidad documentada. Se permite un archivo estadistico sin fecha de caducidad predeterminada para datos efectivamente disociados, sujeto a revision periodica del riesgo de reidentificacion y de la finalidad. No se autoriza conservar indefinidamente todo dato personal por defecto ni captar datos por una utilidad futura indeterminada.

Se aprueba incluir a adolescentes de 13 a 17 anos en el futuro resumen personal Sabinapp Wrapped, sin exclusion automatica por edad. Esta decision ajusta el requisito anterior de no crear perfiles conductuales: se admiten contadores personales minimizados para una funcionalidad voluntaria, privada y solicitada por el propio usuario; se mantiene la prohibicion de publicidad conductual, venta de perfiles, inferencias sensibles y recomendaciones comerciales basadas en el comportamiento de menores. La vinculacion general del representante no acredita consentimiento especifico para esta finalidad adicional.

Condiciones de salida: aviso claro y versionado; autorizacion especifica del representante acreditado y asentimiento del adolescente; opcion desactivada inicialmente para toda cuenta; activacion solo despues de pruebas y revision profesional. Revocacion sencilla, sin afectar funciones esenciales; transicion a 18 con nueva eleccion propia. No permitir acceso automatico del representante a resumenes de actividad ni publicar clasificaciones individuales. Los derechos legales de representacion se tramitan por el canal privado correspondiente. Compartir sera una accion voluntaria del titular sobre una vista previa minimizada, sin identificadores, edad, ubicaciones precisas, historiales ni inferencias sensibles. No compartir automaticamente.

No se habilita recoleccion adicional, aprobacion de menores, publicacion de documentos legales ni purgas por esta decision. Los plazos concretos de evidencia personal y eventos brutos siguen sujetos a validacion. Vease SABINAPP-L410-RETENCION-DATOS.md y SABINAPP-L410-ESTADISTICAS-HISTORICAS.md.
