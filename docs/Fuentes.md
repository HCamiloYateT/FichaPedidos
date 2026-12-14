# Fuentes y estrategia de actualización

[DataPrep.R de referencia](https://github.com/HCamiloYateT/CRM_Diferenciados/blob/7a547b4559a9aeae84bcd8cbbe902e28ff274ce2/DataPrep.R#L891-L1343) · líneas 1–346 persistencia, 347–453 conversiones y contratos, 454–641 atribución y publicación, 642–888 normalización y PyG, 889–1394 ejecución y opción Connect. No reproducir el despliegue Connect. Los agregados de cohortes, segmentación, productos, jerarquías y destinos no son entradas directas de la ficha.

## Lectura y cobertura

racafeBD/R/01_base_datos.R conecta ConsultaSistema("syscafe", sql) a ContabRacafe por SQL Server con ODBC 18. Los nombres no califican esquema. .dp_resultado_sql rechaza columnas duplicadas y convierte a texto, evitando notación científica. Los asteriscos impiden conocer por código todas las columnas y tipos. Validar metadatos con acceso de lectura antes de fijar proyecciones. CargarDatos usa ConectarBD, RMySQL y DB_NAME, no la conexión de SysCafe.

Para **cada fila** de las matrices, el volumen histórico y la primera fecha disponible son desconocidos. Ninguna consulta demuestra una fecha de última modificación fiable, secuencia global monotónica, auditoría, CDC o registro de bajas. Las fechas citadas son de negocio. Los consecutivos identifican registros dentro de su contexto. La ausencia de evidencia en el código no descarta mecanismos en la base.

H = CiaCod + PdcCod. L = H + PdcLin. Corte inclusivo en Bogotá con límite SQL anterior al día siguiente. No hay límite inferior ni filtro general de compañía en pedidos. El CRM original filtra 20000. FichaPedidos incluye todas las cabeceras al corte y todas sus líneas. El histórico reconstruye el estado disponible, no versiones pasadas de cada fila.

## SysCafe · hechos

|Origen y líneas de consulta|Grano, campos y filtro adicional|Comparación propuesta e impacto|
|---|---|---|
|EXPPEDID 940–941|H, pd.*, PdcFecCre nula o hasta corte, incluso sin detalle|Comparar por H. Recargar también destino anterior de cambios de cliente y reevaluar PyG|
|EXPPEDI1 942–949|L, p1.*, cualquier negocio y cabecera elegible|Comparar por L. Reconstruir H completo incluso si sale la última línea|
|EXPCUALO 962–968|L por CLPdcCod/CLPdcLin, CLSucCod y CLLotCod. Asignación, producción, despacho, cantidades, estado, instrucción y envío|Comparar multiconjunto por L. Invalidar transporte, factura exterior por lote y eventos|
|EXPCUAEM 969–980|L por CEPdcCod/CEPdcLin, CEAnoEmb y CECns. e.*, preparación, fechas, buque, puertos, reserva, lotes, guía, pago registrado|Comparar por L. Recalcular preparación de línea, vínculos y logística|
|FCTFACCA 950–951, 981–985|L, FctPrf y FctNum, h.*, FctFec hasta corte. Anulación, estados, kg, valor, saldo y vencimiento|Revisar todas las cabeceras del mismo número y compañía, incluso fuera del subconjunto cambiado|
|FCTFACC2 986–995|d.*, FctSucCod, FctLot, kg, valor, anulación y cierre. Join por compañía y número. Se excluyen prefijos o pedidos ambiguos. Si hay varias líneas debe resolver EXPCUALO sin conflicto|Comparar grupo completo de factura y lote. Rehacer atribución y cierres|
|FCTFACN1 957–960, 996–998|L, FcnPrf, FcnNum, FcnLot, FcnSucCod, kg, valor y anulación|Comparar detalle por factura y reconstruir todos sus pedidos|
|FCTFACNA 957–960|LEFT JOIN por compañía, prefijo y número. FcnFec nula o hasta corte, FcnEtd|Cruzar cabeceras cambiadas con detalle anterior y actual. Preservar detalles sin cabecera|
|TESHCARE 999–1006|L por TCEPdcRef/TCEPdcLin, negocio coincidente, PerCod igual a CliNit, TCEFch hasta corte. Tipo, factura, moneda, saldo, valor y vencimiento|Comparar todas las observaciones de L. Recalcular cartera, sin inferir movimientos de pago|
|EXPOFFLL 930–938|CiaCod 10, OffLisFec hasta corte y OffLisSec. Sacos, calidad, embarque, precio y notas|Comparar por compañía, día y secuencia. Reevaluar desde la fecha alterada hasta la próxima oferta aplicable|

## Catálogos · consulta completa por corte

DataPrep.R 910–924 y 1016–1064. Sin fecha de cambio proyectada. Comparar claves y valores antes/después, incluidas bajas confirmadas. Las claves son de búsqueda, no restricciones físicas verificadas. Recalcular todos los pedidos vinculados a cada cambio.

|Tabla|Clave de búsqueda|Valores e impacto|
|---|---|---|
|NPERSONA|PerCod|PerRazSoc para selector y cliente|
|NCLIENTE|CliNit|CiuExtCod. El CRM también trae CliCont, CliTel, CliConCom, CliTelCom y CliEmlCom. Excluir contactos innecesarios|
|NCIUEXT|CiuExtCod|CiuExtNom, PaiExtCod hacia país del cliente|
|NPAISES|PaiCod|Todas las columnas, PaiNom y PaiSglDian para ISO2, banderas y destinos|
|NPUERTOS|PaiCod + PueCod|PueNom de origen y destino|
|NMARCAS|MrcCod|MrcNom en línea|
|NTIPPROD|CiaCod + LinProCod|LinProNom de producto|
|NLINEANE|CiaCod + LinNegCod|LinNegNom, sin filtro|
|NUNIMEDI|UMeCod|UMeNom, UMeFac, UMeSgl. Recalcular factores y totales|
|NPREPARA|CodPre|NomPre, MrcCla. Preparación de línea o embarque|
|NFORPAG|ForPagCod|ForPagNom, ForPagFrf, ForPagPlz en cabecera|
|NNOMCOM o NMARCOM|MCCod|MCNom. Sondeo sin filas de NNOMCOM, alternativa si faltan campos. Distinguir error de acceso de diferencia de esquema|

## Fuentes complementarias

|Origen|Grano y reglas|Estrategia|
|---|---|---|
|CRMINDICADORES, MySQL|APP/misc/modules/indicadores_mercado/datos.R 197 y trazabilidad.R 272–286, 426. SELECT * sin filtro. FechaActualizacion y 16 claves de .IND_CLAVES_CANON|Leer completo en ETL, comparar por día y columna. Cambios históricos afectan ventanas posteriores. No usar FechaActualizacion como cursor|
|PyG por lote|DataPrep.R 800–888, 1314–1339. CRM_PYG_LOTE_RDS, luego CRM_PYG_LOTE_XLSX. Sin rutas explícitas, pyglote_historico.rds en el directorio compartido PyGLote si existe, si no CRMNALMARLOT MySQL sin filtro de negocio|Fijar el origen por ejecución. Verificar archivo estable, firma completa y esquema, o comparar consulta completa. Reprocesar pedidos vinculados antes y después. No cambiar de fuente ante error|
|CRM_LOTES_PRODUCTOS_CSV|Opcional, UTF-8. CiaCod, CLPdcCod, CLPdcLin, CLLotCod, CLLinNegCo 20000 y SacosAsignados. Atribución certificada de productos|Comparar archivo completo si se incluye. No sustituye EXPCUALO. Queda fuera del mínimo de la ficha|

## Incremental propuesto

1. Empezar con lectura completa por fuente y reconstrucción selectiva. No prometer extracción incremental. Guardar en el mismo corte firmas por partición y vínculos necesarios, sin exponerlos al cliente Shiny. Usar codificación canónica con tipos, NA, orden estable y multiplicidad. Particionar por compañía y grupos de claves estables, no solo por creación.
2. Comparar ambos sentidos, detectar altas, modificaciones, cambios de clave y posibles bajas. Verificar cobertura, conteos independientes y fin de lectura. Confirmar ausencias con segunda lectura consistente. Si hay error, truncamiento, cambio incompatible o ausencia dudosa, abortar. Una anulación conserva el registro. No heredar los tryCatch que omiten ciclo o PyG.
3. Unir pedidos anteriores y actuales afectados por la matriz. Reconstruir su conjunto completo, eventos y agregados. Al cambiar el día revisar fechas antes enmascaradas, vencimientos y nuevos registros elegibles aunque la fila fuente sea idéntica. Recalcular identificadores ordinales en orden estable y sus referencias. Comparar contra full al mismo corte.
4. Si se certifica una marca por fuente, capturar límite superior en esa fuente, leer desde la última marca menos solapamiento configurable hasta el límite inclusivo, desempatar por llave estable y deduplicar versiones verificadas. No colapsar hechos legítimos idénticos. Avanzar solo al publicar. Sin bajas explícitas, conciliar todo diariamente como propuesta inicial y medir coste. Hasta certificar marcas, conciliación completa en cada ejecución.
5. Registrar inicio y fin por fuente, versión o firma, conteos y diferencias. Solicitar instantánea consistente por motor si está autorizada. ConsultaSistema abre conexiones separadas. No hay garantía de transacción común entre consultas, MySQL y archivos. Repetir lecturas inestables o descartar el corte.

Antes de optimizar, medir filas y bytes por fuente, mínimos y máximos de fechas, nulos, duplicados, huérfanos, ambigüedades, duración y carga. Comparar una corrección antigua, factura tardía, cambio de catálogo, anulación y eliminación comprobada. Un barrido total cada minuto podría ser inviable.
