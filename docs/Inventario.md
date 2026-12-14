# Inventario de la ficha

## Revisiones consultadas

- [CRM_Diferenciados](https://github.com/HCamiloYateT/CRM_Diferenciados/tree/7a547b4559a9aeae84bcd8cbbe902e28ff274ce2) · `7a547b4559a9aeae84bcd8cbbe902e28ff274ce2`
- [Libreria-Racafe](https://github.com/HCamiloYateT/Libreria-Racafe/tree/8667b5d944d2c89aaa77e0b441ef9e6d5d22c589) · `8667b5d944d2c89aaa77e0b441ef9e6d5d22c589`
- [Compartido](https://github.com/HCamiloYateT/Compartido/tree/7dc5f85fb0e0540b7cf3b0408a3e2329c2890584) · `7dc5f85fb0e0540b7cf3b0408a3e2329c2890584`
- [racafeModulos](https://github.com/HCamiloYateT/racafeModulos/tree/4d8786738270cf57e73bd7b26bd661cce31edb60) · `4d8786738270cf57e73bd7b26bd661cce31edb60`
- [PlantillaBs4Dash](https://github.com/HCamiloYateT/PlantillaBs4Dash/tree/30f12b7d5e23855aa3e4f25621bc534145e2675e) · `30f12b7d5e23855aa3e4f25621bc534145e2675e`

## Dependencias por archivo del CRM

Rastreo léxico recursivo de símbolos con punto inicial y constantes desde ambos puntos de entrada. Cada número identifica la línea de definición. Puede incluir ramas opcionales. El registro .fuentes se recorta por tabla. Las llamadas dinámicas y los símbolos inyectados requieren prueba en R.

### APP/global.R

`.url_compartido_pedidos` (17), `.compartido_local` (19), `.banderas_locales` (20), `.url_banderas` (21)

### APP/misc/compartido/componentes.R

`.disponible_api` (3), `.nota` (7), `.nota_pie_crm` (15), `.tabla_ui` (46), `.formato_fecha_crm` (53), `.meses_abreviados_crm` (64), `.formato_moneda_crm` (75), `.tabla_server` (82), `.cliente_etiqueta` (135), `.selector_clientes` (175)

### APP/misc/datos/publicacion_ui.R

`.estado_fuente` (13), `.tabla_fuente` (35)

### APP/misc/modules/indicadores_mercado/constantes.R

`.IND_CLAVES_CANON` (2), `.IND_NOMBRES_VISIBLES` (29), `.IND_UNIDADES` (60), `.IND_DECIMALES` (63)

### APP/misc/modules/indicadores_mercado/datos.R

`.ValorColumnaIndicador` (153), `.LeerHistoricoIndicadores` (197)

### APP/misc/modules/operacion/cartera.R

`.cartera_fecha` (3), `.cartera_moneda` (5), `.cartera_modelo` (11), `.cartera_resumen` (86), `.cartera_metricas` (102), `.cartera_vista` (116)

### APP/misc/modules/operacion/cierre_financiero.R

`.cierre_importes` (3), `.cierre_suma` (7), `.cierre_ratio` (11), `.cierre_modelo` (13), `.cierre_formato` (28), `.cierre_estado` (33), `.cierre_tabla_estado` (42), `.cierre_tasa` (51), `.cierre_cascada` (58), `.cierre_lotes` (95)

### APP/misc/modules/operacion/facturacion.R

`.factura_llave` (3), `.factura_modelo` (12), `.factura_suma` (69), `.factura_monto` (73), `.factura_indicadores` (93), `.factura_tabla` (99), `.factura_fichas` (121)

### APP/misc/modules/operacion/funciones.R

`.bandera_pais` (3)

### APP/misc/modules/operacion/trazabilidad.R

`.traza_nombres_eventos` (3), `.traza_mes_bolsa` (13), `.traza_vancouver_completa` (23), `.traza_eje_mercado` (36), `.traza_columnas` (50), `.TrazabilidadUI` (69), `.traza_campo` (103), `.traza_peso` (111), `.traza_caja` (117), `.traza_sumar_etapa` (128), `.traza_lotes_70` (142), `.traza_fechas` (157), `.traza_referencia` (163), `.traza_opciones` (170), `.traza_mercado` (180), `.traza_atributos_linea` (194), `.traza_formato_linea` (208), `.traza_composicion` (217), `.traza_tarjetas_lineas` (228), `.traza_mercado_principales` (268), `.traza_mercado_historico` (272), `.traza_estadisticas_mercado` (288), `.traza_mercado_colapsable` (302), `.traza_mercado_numero` (309), `.traza_moneda_indicador` (313), `.traza_mercado_porcentaje` (319), `.traza_resumen_lotes` (323), `.TrazabilidadServer` (346)

### APP/misc/modules/vista.R

`.formato_cantidad` (64)

### DataPrep.R

`.dp_col` (349), `.dp_id_pedido` (361), `.dp_numero` (366), `.dp_fecha` (374), `.dp_suma` (391), `.prod_texto` (459), `.prod_coalesce` (465), `.prod_id` (470), `.prod_codigo` (476), `.dp_catalogo_valor` (658), `.dp_nombre_sucursal` (685), `.dp_eventos_ciclo` (729), `.dp_clave_pyg` (800)

## API con espacio de nombres

- **bs4Dash** · tabsetPanel
- **gt** · cell_text, cells_body, tab_style
- **plotly** · add_bars, add_markers, config, layout, plot_ly, plotlyOutput, renderPlotly, style
- **racafeBD** · CargarDatos
- **racafeCore** · SumaEstricta
- **racafeForms** · racafeButtonDownload, racafeFormMessage, racafeFormRow, racafeInputRadio, racafeInputSelect, racafeMetric, racafeNoticeList, racafePanel, racafeStatusBadge
- **racafeGraph** · racafeWaterfallChart, tema_racafe_plotly
- **racafeModulos** · TablaVancouverServer, TablaVancouverUI, cajaValor_server, cajaValor_ui
- **racafeShiny** · racafeCollapsible, racafeCollapsibleListItem, racafeCompositionList, racafeDetailColumns, racafeDetailValue, racafeItemList, racafePreloader, racafeProcessList, racafeStepper, racafeTableVancouver, updateRacafeStepper
- **shiny** · selectizeInput, tagAppendAttributes, tagAppendChildren
- **stats** · na.omit, quantile, setNames, weighted.mean
- **tools** · toTitleCase
- **utils** · modifyList
- **writexl** · write_xlsx

## IDs literales y prefijos NS

avance, cartera_excel, cascada_cierre, cierre_excel, composicion_lineas, contexto_mercado, cronologia, cuadro_embarques, detalle_cartera, detalle_mercado, facturacion_excel, ficha, fichas_facturacion, fichas_lotes, historico, indicador, kpis_mercado, lineas_completas, logistica, logistica_excel, lotes_excel, margen_total, mercado_excel, panel_oferta, pasos, pedido, pestana, tablero_mercado, ventana, vista_facturacion


## Entradas

indicador, pedido, pestana, ventana, vista_facturacion


## Salidas estáticas

avance, cartera_excel, cascada_cierre, cierre_excel, composicion_lineas, contexto_mercado, cronologia, detalle_cartera, detalle_mercado, facturacion_excel, ficha, fichas_facturacion, fichas_lotes, historico, kpis_mercado, lineas_completas, logistica, logistica_excel, lotes_excel, margen_total, mercado_excel, panel_oferta, tablero_mercado


## Reactivos locales

cantidades, cartera, cierre_con_margen, cierre_financiero, composicion, datos, detalle_lineas, detalle_oferta, embarques, estadisticas, exterior, facturacion, facturas_lotes, ficha, financiera, historico, indicadores_cartera, indicadores_cierre, indicadores_mercado, indicadores_pedido, kg, lineas, lotes, mcff, mercado, oferta, operaciones_logisticas, pasos, pyg, resumen_cartera, resumen_lotes, ventana_mercado


## Columnas y miembros accedidos con $

COP, CiaCod, Fecha, FechaActualizacion, ISO2Dtn, Línea, MNFCC, Movimiento, PaisDtn, PdcCod, PdcLin, PerCod, PerRazSoc, UMeCod, Unidad, Valor, actual, anulacion, anulada, anulada_al_corte, asignados, avance, calidad, cantidad, cartera_excel, cascada_cierre, ciclo_dias, cierre_excel, clave_incompleta, clave_repetida, cliente, clientes, composicion_lineas, contexto_mercado, corte, cronologia, datos, desactualizada, description, despacho, despacho_pedido, despacho_registrado, details, detalle, detalle_cartera, detalle_mercado, diferencia, div, embarque, emision, estado, etapa, etiqueta, facturacion_excel, facturas, fecha, fecha_asignacion, fecha_buque, fecha_creacion, fecha_despacho, fecha_embarque_linea, fecha_estimada, fecha_factura, fecha_pago_registrada, fecha_produccion, fecha_zarpe_efectivo, ficha, fichas_facturacion, fichas_lotes, fuente, fuentes, grupos, h5, h6, historial, historico, html, icon, icono, id, indicador, instruccion_despacho, kg, kg_despacho, kpis_mercado, li, libras_pyg, lineas, lineas_completas, lineas_pedido, logistica, logistica_excel, lote, lote_anulado, lote_clave, lotes, lotes_excel, manifiesto, margen_total, mercado_excel, mnfcc_usd, moneda, naviera, nombre_sucursal, notas, ns, observaciones, ol, operacional, panel_oferta, participacion, pedido, pedido_id, pedidos, percentil, periodo_cabecera, pestana, precio, preparacion, procedencia, procod, producidos, progress, promedio, rango, raw_lineas, raw_pedidos, raw_unidades, registros, resumen, sacos, sacos_70, sacos_cierre_70, sacos_facturados_70, section, secuencia, small, span, status, strong, sucursal, sucursal_nombre, summary, tablas, table, tablero_mercado, tbody, td, th, thead, title, tooltip, tr, unidad_presentacion, valor, ventana, vinculos, vista_facturacion, volumen

## Recursos remotos según APP/global.R

Se verificó cada objeto Git en Compartido. La columna corta es el identificador del contenido en el HEAD consultado para comparar con el fijado.

|Revisión fijada|Ruta|Blob fijado|Blob actual|
|---|---|---|---|
|f95a29a33f3d2b36d19bae5a46bb89a01f61381e|Styles/style.css|2f7e52a68dae|03967c179645|
|f95a29a33f3d2b36d19bae5a46bb89a01f61381e|Scripts/clipboard.js|919a87619195|919a87619195|
|f95a29a33f3d2b36d19bae5a46bb89a01f61381e|Scripts/forms.js|5c250196b457|5c250196b457|
|f95a29a33f3d2b36d19bae5a46bb89a01f61381e|Scripts/controlbar.js|b46f419004cf|b46f419004cf|
|f95a29a33f3d2b36d19bae5a46bb89a01f61381e|Scripts/interactions.js|c5a1295dc88b|c5a1295dc88b|
|f95a29a33f3d2b36d19bae5a46bb89a01f61381e|Scripts/crm-kanban.js|82b3715a94e4|82b3715a94e4|
|f95a29a33f3d2b36d19bae5a46bb89a01f61381e|Styles/crm-nacional.css|fc029c51617f|fc029c51617f|
|f95a29a33f3d2b36d19bae5a46bb89a01f61381e|Scripts/crm-diferenciados.js|57c9accd1900|57c9accd1900|
|f95a29a33f3d2b36d19bae5a46bb89a01f61381e|img/logo2.png|fc594888eba5|fc594888eba5|
|78e6a22f97b9228b291558efaa37bc4776b89b54|Styles/crm-diferenciados.css|76f286a9f812|76f286a9f812|
|78e6a22f97b9228b291558efaa37bc4776b89b54|img/banderas|90f448f4cc55|90f448f4cc55|
|d9b77e42e9754b8555c32e5b14757c152f97d04d|Styles/mercado-pedido.css|bcabcbb02380|246d9a5d53d8|
|a3abde6c1e36fb3c1c72b5d108b39cc20839b7a0|Styles/composicion-lineas.css|d69dfb5a12c5|d69dfb5a12c5|
|a3abde6c1e36fb3c1c72b5d108b39cc20839b7a0|Scripts/controles-colapsables.js|9a427f5147f1|9a427f5147f1|

## Ruta de extracción

APP/global.R carga shiny, bs4Dash, recursos y auxiliares. APP/ui.R y APP/server.R montan el CRM. La entrada detalle se traduce a Trazabilidad en operacion/constantes.R y modulo.R. Conservar el anidamiento de NS de detalle y trazabilidad. APP_SINGLE admite sidebar desactivado. Conservar su contenedor mínimo, idioma y zona horaria, contrastando dependencias HTML, preloader y estilos del body con el CRM. Omitir mapas, cohortes, captura y navegación del CRM. Conservar el operador de valor por defecto `%||%` y el subconjunto de .fuentes de config/vistas.R.

El selector remoto busca pedido, referencia, cliente o razón social. El observador conserva la selección por intersección y valida pedido_solicitado. El detalle exige una única cabecera. Preservar .crm-pedido-detalle, .crm-pedido-selector y .crm-pedido-ficha.

|Orden|Pestaña|Dependencia funcional|
|---|---|---|
|1|Líneas de embarque|Composición, tarjetas, preparación, calidad, unidades y Excel|
|2|Mercado al crear el pedido|Oferta por compañía y fecha, cajas, ventana, estadísticos, serie Plotly y Excel|
|3|Lotes|Resumen, asignación, producción, despacho, advertencias y Excel por etapa|
|4|Logística|Embarques, vínculos, stepper, documentos, tabla y Excel|
|5|Facturación|Vista por factura o lote, nacionales y exterior según modelo, exportación de exterior y lotes|
|6|Cartera y pagos|Cruces, saldos, vencimientos y observaciones al corte|
|7|Cierre financiero|PyG, referencias, desglose, cascada y Excel|
|8|Cronología|Eventos publicados o reconstruidos y lista colapsable|

Los IDs calculados incluyen valor_pedido_, valor_cierre_, caja_mercado_, evento_, ciclo_ y lotes_. Mantener los sufijos por fila, indicador o pedido. Revisar también las descargas construidas con el nombre de tabla.

## Recursos y paquetes

Compartido HEAD declara 1.2.4. El CRM puede sustituir archivos remotos mediante CRM_COMPARTIDO_DIR, con comprobaciones de banderas y selectores .crm-mercado-dimensiones y .crm-lineas-toggle. Capturar las versiones efectivamente servidas antes de comparar pantallas. La tabla incluye recursos del contenedor. No trasladar Kanban ni controlbar por defecto. Conservar orden y cascada de CSS base, nacional, diferenciados, mercado y composición hasta demostrar equivalencia.

controles-colapsables.js usa DOMContentLoaded, click y toggle sobre details, data-racafe-colapsable y data-racafe-colapsables, actualiza etiquetas y aplica color y peso. crm-diferenciados.js registra el mensaje Shiny crm-carga para el overlay global. Verificar qué dependencias de formularios, portapapeles e interacciones necesita el contenedor aislado.

Versiones en DESCRIPTION de referencia: racafeForms 0.8.1, racafeShiny 1.6.0, racafeGraph 1.1.1, racafeCore 1.0.1, racafeBD 1.0.0 y racafeModulos 0.6.7. Revisar R/TablaVancouver.R y R/cajaValor.R del último paquete. Las ramas .disponible_api y requireNamespace pueden alterar el HTML si faltan exportaciones. Validar en el entorno objetivo, incluyendo gt, plotly, writexl y htmltools. Reservar racafeBD para el ETL.

**Riesgo de paridad.** Styles/style.css y Styles/mercado-pedido.css difieren entre las revisiones fijadas y HEAD. No sustituir por la última versión sin contrastar la instalación de referencia.
