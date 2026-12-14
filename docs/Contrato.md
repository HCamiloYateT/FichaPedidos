# Pedidos.rds · propuesta v1 para contrastar

Lista nombrada de tablas y metadata en /home/compartido/data/Pedidos.rds, sustituible por FICHA_PEDIDOS_RDS. No persistir estructuras reactivas. Versión propuesta independiente del v1 de ContratosOperacionales, que deriva prototipos de la propia extracción. Fijar prototipos externos tras perfilar un corte autorizado.

## Relaciones

~~~text
clientes 1 ── 0..N pedidos 1 ── 0..N lineas_pedido N ── 0..1 unidades
                     │                    │
                     │                    └─ 0..N filas por cada tabla de ciclo
                     ├─ 0..N margenes
                     └─ 0..N ciclo_pedido_eventos

pedido + compañía + fecha de creación → última oferta aplicable y sus secuencias
fecha de creación → indicadores del día y ventana histórica
~~~

## Diccionario mínimo

Claves obligatorias, únicas y sin NA. Referencias obligatorias salvo indicación. Códigos y originales en character, fechas normalizadas Date, cantidades e importes double, indicadores de validación logical. Los demás atributos admiten NA si la fuente o la regla lo permiten. Los campos opcionales deben mantener su clase incluso sin registros. Los nombres SQL y claves de negocio candidatas están en [Fuentes](Fuentes.md).

|Tabla|Clave y relación|Campos y reglas principales|
|---|---|---|
|clientes|PerCod|PerRazSoc, codigo_pais, pais, iso2. Solo clientes necesarios|
|pedidos|pedido_id, FK PerCod si está informado|CiaCod, PdcCod, fecha_creacion, fecha_creacion_original, estado_original, periodo_cabecera, fecha_cierre_comercial, cantidad_cabecera, unidad_cabecera, PdcUsu, PdcCntCli, condiciones ForPag, diferencial_venta, kg, sacos, valor, moneda|
|lineas_pedido|pedido_id + PdcLin, FK pedido y UMeCod si homologada|LinNegCod original de cualquier negocio, admite NA, cantidad_original, cantidad, origen_unidad, factor_kg, factor_sacos, kg, sacos, unidad_presentacion, preparacion_codigo, preparacion, valor, moneda, fecha_embarque_original, fecha_embarque_linea, fecha_estimada, LinProCod, MCCod, MrcCod, países y puertos de origen y destino|
|unidades|UMeCod|nombre, sigla, factor_kg en kg por unidad y factor_sacos en sacos por unidad|
|lotes|registro_id, FK línea|sucursal, lote, fecha_asignacion, cantidad_asignada, fecha_produccion, sacos_produccion, fecha_despacho, kg_despacho, sacos_despacho, estado, instruccion_despacho|
|embarques|registro_id, FK línea|anio_embarque, consecutivo, preparacion_codigo, fechas de embarque y buque, naviera, reserva, puertos, lotes_registrados, instruccion_despacho, guía, confirmación, entrega y referencia_pago|
|facturas_exterior|registro_id, FK línea|prefijo, factura, fecha_factura, fecha_anulacion, anulada_al_corte, estado, estado_contable, kg_facturados, valor, saldo, fecha_vencimiento y documentos|
|facturas_exterior_lotes y facturas_nacionales_lotes|registro_id por tabla, FK línea|prefijo, factura, sucursal, lote, kg_facturados, valor, lote_anulado. Exterior agrega numero_cierre y anio_cierre. Nacional agrega fecha_factura y estado|
|cierres_financieros_ref|registro_id heredado del detalle exterior, FK línea|Solo número positivo y año desde 1900. Es referencia, no fecha de cierre|
|cartera_pedidos|registro_id, FK línea|factura, tipo, PerCod, fecha_cartera, fecha_vencimiento, valor, saldo, codigo_moneda, moneda y estado. Sin asignación por número ambiguo|
|margenes|margen_id, FK pedido y negocio|LinNegCod, PerCod, sucursal, lote, factura, fecha, MNFCC en COP, sacos_cierre_70, kilos_pyg, libras_pyg, tasa_factura, partidas y conciliación COP, mnfcc_usd, mcff_centavos_usd_lb|
|ciclo_pedido_eventos|evento_id, FK pedido, PdcLin nullable|fecha, etapa, fuente, campo, tipo y registro_id como texto cuando existe. Derivar tras PyG con .dp_eventos_ciclo|
|offer_list|CiaCod + fecha + secuencia|sacos numérico, calidad, embarque, precio y notas como texto. Última fecha no posterior a creación, todas sus secuencias|
|mercado_historico (nuevo)|FechaActualizacion normalizada por día|TRM, PrecioNY, PrecioCarga, Diferencial, UGCRacafe, PrecioBolsa, PrecioFNC, UGCFNC, CALConsumo, COMConsumo, CALPasilla, COMMolidos, COMSoluble, CALRipio, COMRipio, COMRobusta. Aplicar .IND_UNIDADES y .IND_DECIMALES. Valores no finitos o contradictorios del día quedan NA|

## Reglas que condicionan la equivalencia

- pedido_id concatena longitud en bytes de CiaCod, dos puntos, CiaCod y PdcCod sin otro separador. No convertir identificadores a números. registro_id, margen_id y evento_id son enteros secuenciales del corte. Validar clave_repetida y clave_incompleta sin descartar silenciosamente filas. No mezclar hechos uno a muchos en una unión plana.
- UMeCod de línea prevalece, con respaldo de cabecera si NA. Factores presentes positivos. Sacos del catálogo solo para unidades de saco. Los equivalentes de 70 kg se calculan aparte, despacho solo con fecha y kg positivos. Suma estricta con NA. Valor total solo si la moneda es única y conocida. Diferencial según PdcSig y PdcPtos, signo vacío implica cero.
- Preparación de línea ausente, vacía o cero admite código de embarque inequívoco. En ciclo, ocultar fechas posteriores al corte salvo buque, embarque registrado, cierre de puerto y vencimiento. Anulación exterior fechada al corte da TRUE, ausencia queda NA. Para avance facturado conservar estado C, fecha y exclusión de anulados, con grano distinto por tipo de factura.
- PyG requiere LINNEG coincidente y FECFACTURA hasta corte. CLIENTE + PED_SISTEMA + LINNEG debe resolver un único pedido. Excluir grupos duplicados o incompletos de LINNEG, SUCURSAL, LOTE, FACTURA, CLIENTE y PED_SISTEMA. Conservar exclusiones en conteos. SACOS70 faltante usa KILOS/70. Convertir con tasa positiva. Conservar gastos de DataPrep.R 808–811, margen reportado y calculado separados.
- PdcUsu es un código, sin directorio verificado. El selector prueba PdcRefCli y luego PdcCntCli. La proyección actual no garantiza el primero. No cambiar la etiqueta por iniciativa propia. No se certifican zarpe efectivo, exportaciones, movimientos históricos de pago ni fecha real de cierre financiero.

## Adaptador y permisos

Construir publicaciones() con operacional$tablas y operacional$manifiesto$procedencia (corte, fuentes, pendientes). Mantener .estado_fuente y .tabla_fuente. Recrear raw_pedidos, raw_lineas y raw_unidades como data.frame con fuente y columna lista datos, únicamente con campos necesarios. Para EXPPEDID conservar CiaCod, PdcCod, PdcPrePes, PdcSig, PdcPtos, PdcLotNyc, PcLotNyc y PdcBasMes. Para EXPPEDI1 añadir PdcLin, PdcPrep y PdcCalClf a la clave de cabecera. Para NUNIMEDI bastan UMeCod y UMeNom en el respaldo de presentación. Sustituir la lectura directa de .LeerHistoricoIndicadores por la tabla del mismo corte.

operativo() entrega clientes, pedidos y lineas_pedido autorizados. El CRM usa .filtrar_operacional con filtros comerciales y asesor provisional. No equivale a autorización. No importar el usuario de respaldo de server.R. Aplicar permisos por identidad verificada a ambas vistas, incluidos datos crudos, líneas completas, márgenes, eventos y descargas. Denegar ante rol desconocido. La autorización efectiva sigue pendiente de contraste.

Caché por proceso con reactivePoll sobre identidad del archivo reemplazado. Validar antes de intercambiar el objeto completo, conservar último válido ante errores y registrar fuera de UI. Si no hay corte válido usar error corporativo. No reconstruir la UI en cada sondeo. Verificar pedido, pestaña y estado de colapsables cuando cambia el corte o se revoca acceso.

## Publicación y aceptación futura

metadata contendrá versión, generación, modo, zona, instante y fecha de corte, procedencia, firmas, límites por fuente cuando existan, conteos y calidad. Registrar fallos, duración y tamaño en logs externos sin datos personales. Reutilizar validación de esquema, referencias y relectura del CRM. Su vigente.rds apunta a generaciones y no sirve directamente como Pedidos.rds.

Bloquear antes de leer, liberar al salir. initial rechaza destino existente, incremental exige corte válido y full reconstruye explícitamente. Validar integridad y totales por moneda, escribir temporal restringido en el mismo directorio, releer y comparar, respaldar el anterior y reemplazar atómicamente en Linux comprobando resultados. Retención configurable. Probar restauración desde respaldo verificado. Sin cambios operacionales, evitar reescritura si no hay marcas que avanzar.

Probar con datos sintéticos y luego comparar con el CRM al mismo corte, roles, versiones y resolución. Exigir equivalencia de las ocho pestañas, estados, Excel y cálculos. Comparar incremental y full ordenando por claves y excluyendo metadata. Probar fallos de fuente, bloqueo, escritura, lectura concurrente y recuperación. No hay resultados de ejecución en esta etapa.

## Cobertura vigente en v3

El producto central cubre todas las compañías y negocios disponibles en las fuentes autorizadas. La referencia de la ficha de Diferenciados sigue siendo el subconjunto 20000. El código original de cada detalle gobierna la clasificación. El catálogo de compañía y los nombres de la fuente prevalecen. Los nombres auxiliares se aplican solo si faltan.

|Código|Nombre auxiliar|
|---|---|
|10000|Convencionales|
|20000|Diferenciados|
|21000|A la medida|
|11000|Coproductos|

No hay fecha de activación programada ni filas artificiales. Un código nuevo se incorpora con el primer registro real. Un detalle sin negocio permanece sin clasificar. Una cabecera sin detalle conserva sus campos originales y sus totales derivados quedan en NA. Si falta cliente, PerCod es NA y no se adjudica PyG.

pedidos_negocios contiene las parejas distintas pedido_id y LinNegCod observadas. No sumar totales de cabecera después de unir esta tabla. Para un informe por negocio agrupar lineas_pedido por pedido, negocio y moneda. Los totales de pedidos incluyen el detalle completo y el valor solo se calcula para una moneda común conocida.

El diferencial calculado en cabecera queda reservado a pedidos exclusivamente 20000. PyG conserva MNFCC y partidas informadas por negocio. Los cálculos de conciliación y margen convertido del CRM se reservan a 20000. Los registros ambiguos entre compañías no se atribuyen. Cartera exige coincidencia de negocio con la línea del pedido. No se amplían permisos de la ficha. Antes de exponer pedidos mixtos, limitar detalle y eventos por autorización y recalcular totales visibles.
