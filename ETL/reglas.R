# Adaptado de CRM_Diferenciados 7a547b4559a9aeae84bcd8cbbe902e28ff274ce2
.dp_col <- function(datos, nombre) {
  if (nombre %in% names(datos)) return(datos[[nombre]])
  rep(NA_character_, nrow(datos))
}

.dp_clave <- function(datos, columnas, fuente) {
  clave <- datos[columnas]
  invalida <- Reduce(`|`, lapply(clave, function(x) is.na(x) | x == "" | trimws(x) != x))
  if (any(invalida)) stop("Identificadores vacíos o con espacios externos en ", fuente, ".", call. = FALSE)
  if (anyDuplicated(clave)) stop("Clave duplicada en ", fuente, ".", call. = FALSE)
}

.dp_id_pedido <- function(compania, pedido) {
  if (!length(compania)) return(character())
  paste0(nchar(compania, type = "bytes"), ":", compania, pedido)
}

.dp_numero <- function(valor) {
  valido <- !is.na(valor) & grepl("^[-+]?[0-9]+([.][0-9]+)?$", valor)
  convertido <- rep(NA_real_, length(valor))
  convertido[valido] <- suppressWarnings(as.numeric(valor[valido]))
  convertido[!is.finite(convertido)] <- NA_real_
  convertido
}

.dp_fecha <- function(valor) {
  # Se conserva el día fuente y por separado el valor original, incluida la hora si existe.
  patron <- "^[0-9]{4}-[0-9]{2}-[0-9]{2}([ T]([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]([.][0-9]+)?)?$"
  dia <- ifelse(!is.na(valor) & grepl(patron, valor), substr(valor, 1L, 10L), NA_character_)
  fecha <- as.Date(as.character(dia), format = "%Y-%m-%d")
  invalida <- is.na(fecha) | format(fecha, "%Y-%m-%d") != dia | dia == "1753-01-01"
  fecha[invalida] <- NA
  fecha
}

.dp_periodo <- function(anio, mes) {
  valido <- !is.na(anio) & grepl("^[1-9][0-9]{3}$", anio) & !is.na(mes) & grepl("^(0?[1-9]|1[0-2])$", mes)
  periodo <- rep(NA_character_, length(anio))
  periodo[valido] <- sprintf("%s-%02d", anio[valido], as.integer(mes[valido]))
  periodo
}

.dp_suma <- function(x) {
  if (requireNamespace("racafeCore", quietly = TRUE) && "SumaEstricta" %in% getNamespaceExports("racafeCore")) {
    return(racafeCore::SumaEstricta(x))
  }
  if (anyNA(x)) NA_real_ else sum(x)
}

.dp_agregar <- function(clave, cantidad, universo) {
  grupos <- split(cantidad, clave)
  totales <- vapply(grupos, .dp_suma, numeric(1))
  unname(totales[match(universo, names(totales))])
}

.prod_id <- function(compania, codigo) {
  id <- .dp_id_pedido(compania, codigo)
  id[is.na(codigo) | is.na(compania)] <- NA_character_
  id
}
.dp_resultado_sql <- function(consulta, sql) {
  datos <- consulta("syscafe", sql)
  if (!is.data.frame(datos) || anyDuplicated(names(datos))) {
    stop("SysCafe devolvió una estructura incompatible.", call. = FALSE)
  }
  datos[] <- lapply(datos, function(x) {
    if (!is.numeric(x) || inherits(x, c("Date", "POSIXt", "integer64"))) return(as.character(x))
    salida <- as.character(x)
    salida[!is.na(x)] <- trimws(format(x[!is.na(x)], scientific = FALSE, digits = 17L, trim = TRUE))
    salida
  })
  datos
}

.dp_catalogo_valor <- function(claves, catalogo, clave, valor) {
  if (!all(c(clave, valor) %in% names(catalogo))) return(rep(NA_character_, length(claves)))
  grupos <- split(as.character(catalogo[[valor]]), catalogo[[clave]])
  unicos <- vapply(grupos, function(x) {
    valores <- unique(x[!is.na(x) & nzchar(x)])
    if (length(valores) == 1L) valores[[1L]] else NA_character_
  }, character(1))
  unname(unicos[match(claves, names(unicos))])
}

.dp_completar <- function(datos, campo, valor) {
  actual <- .dp_col(datos, campo)
  faltan <- is.na(actual) | !nzchar(trimws(actual))
  actual[faltan] <- valor[faltan]
  datos[[campo]] <- actual
  datos
}

# Normalización del ciclo del pedido ----

.dp_fecha_ciclo <- function(x) {
  x <- trimws(as.character(x))
  corta <- grepl("^[0-9]{2}-[0-9]{2}-[0-9]{2}$", x)
  x[corta] <- sub("^(..)-(..)-(..)$", "20\\3-\\2-\\1", x[corta])
  .dp_fecha(x)
}

.dp_nombre_sucursal <- function(codigo, nombre = rep(NA_character_, length(codigo))) {
  sucursales <- c("15" = "BACHUÉ", "20" = "MEDELLÍN", "26" = "POPAYÁN", "30" = "ARMENIA",
                  "32" = "ARENALES", "35" = "PEREIRA", "50" = "BUCARAMANGA", "55" = "HUILA")
  etiqueta <- unname(sucursales[sub("^0+", "", trimws(as.character(codigo)))])
  faltan <- is.na(etiqueta)
  etiqueta[faltan] <- trimws(nombre[faltan])
  etiqueta[!is.na(etiqueta) & (!nzchar(etiqueta) | grepl("^[0-9]+$", etiqueta))] <- NA_character_
  etiqueta
}

.dp_normalizar_ciclo <- function(d, lineas, corte, nombre) {
  if (is.null(d)) return(NULL)
  d$pedido_id <- .dp_id_pedido(d$CiaCod, d$PdcCod)
  llaves <- .prod_id(d$pedido_id, d$PdcLin)
  d <- d[!is.na(llaves) & llaves %in% .prod_id(lineas$pedido_id, lineas$PdcLin), , drop = FALSE]
  fechas <- names(d)[startsWith(names(d), "fecha_")]
  programables <- c("fecha_buque", "fecha_embarque_registrada", "fecha_cierre_puerto", "fecha_vencimiento")
  for (campo in fechas) {
    original <- .dp_fecha_ciclo(d[[campo]])
    d[[campo]] <- original
    if (!campo %in% programables) d[[campo]][which(original > corte)] <- NA
  }
  montos <- intersect(c("cantidad_asignada", "sacos_produccion", "sacos_despacho", "kg_despacho",
                        "kg_facturados", "sacos_operacion", "valor", "saldo"), names(d))
  for (campo in montos) d[[campo]] <- .dp_numero(d[[campo]])
  if ("kg_facturados" %in% names(d)) d$sacos_facturados_70 <- d$kg_facturados / 70
  if ("kg_despacho" %in% names(d)) {
    verificado <- !is.na(d$fecha_despacho) & !is.na(d$kg_despacho) & d$kg_despacho > 0
    d$sacos_despachados_70 <- as.numeric(ifelse(verificado, d$kg_despacho / 70, NA_real_))
  }
  if (nombre == "facturas_exterior") {
    d$anulada_al_corte <- ifelse(!is.na(d$fecha_anulacion), TRUE, NA)
  }
  d$registro_id <- seq_len(nrow(d))
  llave <- switch(nombre, lotes = c("sucursal", "lote"),
                  embarques = c("anio_embarque", "consecutivo"),
                  facturas_exterior = c("prefijo", "factura"),
                  cartera_pedidos = c("tipo", "factura", "PerCod", "fecha_cartera"),
                  c("prefijo", "factura", "sucursal", "lote"))
  campos <- d[c("pedido_id", "PdcLin", llave)]
  d$clave_repetida <- duplicated(campos) | duplicated(campos, fromLast = TRUE)
  d$clave_incompleta <- Reduce(`|`, lapply(campos, function(x) is.na(x) | !nzchar(trimws(x))))
  d
}

.dp_eventos_ciclo <- function(tablas) {
  eventos <- function(d, campo, etapa, fuente, tipo = "registrado") {
    if (is.null(d) || !campo %in% names(d)) return(NULL)
    filas <- which(!is.na(d[[campo]]))
    data.frame(pedido_id = d$pedido_id[filas], PdcLin = .dp_col(d, "PdcLin")[filas], fecha = d[[campo]][filas],
               etapa = rep(etapa, length(filas)), fuente = rep(fuente, length(filas)),
               campo = rep(campo, length(filas)),
               tipo = rep(tipo, length(filas)),
               registro_id = as.character(.dp_col(d, if (fuente == "margenes") "margen_id" else "registro_id")[filas]))
  }
  d <- do.call(rbind, list(
    eventos(tablas$pedidos, "fecha_creacion", "creacion", "pedidos"),
    eventos(tablas$pedidos, "fecha_cierre_comercial", "cierre_comercial", "pedidos"),
    eventos(tablas$lineas_pedido, "fecha_embarque_linea", "embarque_programado", "lineas_pedido", "programado"),
    eventos(tablas$lineas_pedido, "fecha_estimada", "fecha_estimada_linea", "lineas_pedido", "programado"),
    eventos(tablas$lotes, "fecha_asignacion", "asignacion", "lotes"),
    eventos(tablas$lotes, "fecha_produccion", "produccion", "lotes"),
    eventos(tablas$lotes, "fecha_despacho", "despacho", "lotes"),
    eventos(tablas$embarques, "fecha_cierre_puerto", "fecha_cierre_puerto", "embarques", "referencia"),
    eventos(tablas$embarques, "fecha_envio_confirmacion", "envio_confirmacion", "embarques"),
    eventos(tablas$embarques, "fecha_zarpe_efectivo", "zarpe_efectivo", "embarques"),
    eventos(tablas$embarques, "fecha_bl", "fecha_bl", "embarques"),
    eventos(tablas$embarques, "fecha_buque", "fecha_buque", "embarques", "referencia"),
    eventos(tablas$embarques, "fecha_embarque_registrada", "embarque_registrado", "embarques", "referencia"),
    eventos(tablas$embarques, "fecha_envio_documentos", "envio_documentos", "embarques"),
    eventos(tablas$embarques, "fecha_entrega_documentos", "entrega_documentos", "embarques"),
    eventos(tablas$embarques, "fecha_pago_registrada", "pago_registrado", "embarques"),
    eventos(tablas$facturas_nacionales_lotes, "fecha_factura", "facturacion", "facturas_nacionales_lotes"),
    eventos(tablas$facturas_exterior, "fecha_envio_documentos", "envio_documentos", "facturas_exterior"),
    eventos(tablas$facturas_exterior, "fecha_entrega_documentos", "entrega_documentos", "facturas_exterior"),
    eventos(tablas$facturas_exterior, "fecha_factura", "facturacion", "facturas_exterior"),
    eventos(tablas$facturas_exterior, "fecha_anulacion", "anulacion_factura", "facturas_exterior"),
    eventos(tablas$facturas_exterior, "fecha_contabilizacion", "contabilizacion", "facturas_exterior"),
    eventos(tablas$cartera_pedidos, "fecha_cartera", "cartera", "cartera_pedidos"),
    eventos(tablas$margenes, "periodo_pyg", "periodo_pyg", "margenes", "referencia"),
    eventos(tablas$margenes, "fecha", "referencia_factura_pyg", "margenes", "referencia")
  ))
  d <- d[order(d$pedido_id, d$fecha, d$etapa), , drop = FALSE]
  d$evento_id <- seq_len(nrow(d))
  d
}
.dp_clave_pyg <- function(x) {
  x <- trimws(as.character(x))
  numericos <- which(grepl("^[0-9]+([.]0+)?$", x))
  x[numericos] <- sub("^0+(?=[0-9])", "", sub("[.]0+$", "", x[numericos]), perl = TRUE)
  x[!nzchar(x)] <- NA_character_
  x
}

.PYG_GASTOS_COMERCIALES <- c("FLETES", "GASTOS_PUERTO", "PROVISION_GTOS_PTO", "PROVISION_ESCOLTA",
  "GASTOS_EMPAQUE", "CONTRIBUCION", "SEGUROS", "REGISTRO_BNA", "PESOS_COMISION_AGEN",
  "PESOS_COMIS_VENDED_AG", "OTROS_COSTOS")
.PYG_GASTOS_FINANCIEROS <- c("INTERESES_PREF", "GASTOS_OF_PPAL", "CUATRO_MIL")

.dp_excel_pyg <- function(ruta) {
  hojas <- readxl::excel_sheets(ruta)
  bases <- hojas[grepl("^BASE( [0-9]{4})?$", hojas, ignore.case = TRUE)]
  if (length(bases) == 0L) stop("El archivo PyG debe contener una hoja BASE o BASE AAAA.")
  base <- sort(bases, decreasing = TRUE)[1L]
  as.data.frame(readxl::read_excel(ruta, sheet = base))
}

.dp_margenes_pyg <- function(pyg, pedidos, negocios, corte) {
  campos <- c("LINNEG", "CLIENTE", "PED_SISTEMA", "SUCURSAL", "LOTE", "FACTURA", "FECFACTURA", "MNFCC")
  if (!is.data.frame(pyg)) stop("El PyG no contiene una tabla.")
  names(pyg) <- toupper(trimws(names(pyg)))
  equivalencias <- c(MNFCC = "MARGEN", LINNEG = "LIN_NEG", FECFACTURA = "FEC_FACTURA", SACOS70 = "SS_70_KLS")
  for (nombre in names(equivalencias)) {
    alterno <- equivalencias[[nombre]]
    if (!nombre %in% names(pyg) && alterno %in% names(pyg)) pyg[[nombre]] <- pyg[[alterno]]
  }
  if (!all(campos %in% names(pyg))) stop("El PyG no contiene los campos requeridos.")
  importes <- c("VR_FACTURA_COMER", "LLAM_MARG_COMER", "COSTO_VENTAS_COMER",
                .PYG_GASTOS_COMERCIALES, .PYG_GASTOS_FINANCIEROS)
  opcionales <- c("SACOS70", "KILOS", "TASA_FACT", "OBS", "MARCA", "FECHA_CORTE_ARCHIVO", "ANOMES_FACT", importes)
  campos <- c(campos, intersect(opcionales, names(pyg)))
  d <- pyg[campos]
  total <- nrow(d)
  d$fecha <- .dp_fecha(as.character(d$FECFACTURA))
  d <- d[which(d$fecha <= corte), , drop = FALSE]
  # Sin compañía en PyG, solo aceptar un pedido inequívoco para cliente, número y negocio.
  negocio_id <- match(negocios$pedido_id, pedidos$pedido_id)
  llave <- function(cliente, codigo, negocio) {
    .prod_id(.prod_id(.dp_clave_pyg(cliente), .dp_clave_pyg(codigo)), .dp_clave_pyg(negocio))
  }
  llaves <- llave(pedidos$PerCod[negocio_id], pedidos$PdcCod[negocio_id], negocios$LinNegCod)
  ambigua <- duplicated(llaves) | duplicated(llaves, fromLast = TRUE)
  clave_pyg <- llave(d$CLIENTE, d$PED_SISTEMA, d$LINNEG)
  vinculo <- match(clave_pyg, llaves)
  validos <- which(!is.na(clave_pyg) & !is.na(vinculo) & !ambigua[vinculo])
  d <- d[validos, , drop = FALSE]
  indice <- negocio_id[vinculo[validos]]
  d$LINNEG <- negocios$LinNegCod[vinculo[validos]]
  clave <- c("LINNEG", "SUCURSAL", "LOTE", "FACTURA", "CLIENTE", "PED_SISTEMA")
  # El PyG puede traer varias filas por lote. Se excluyen las claves repetidas hasta confirmar su grano.
  claves_lote <- as.data.frame(lapply(d[clave], .dp_clave_pyg))
  completos <- stats::complete.cases(claves_lote)
  unicos <- completos & !duplicated(claves_lote) & !duplicated(claves_lote, fromLast = TRUE)
  d <- d[unicos, , drop = FALSE]
  indice <- indice[unicos]
  if (length(validos) != total || any(!unicos)) {
    message("PyG: se omitieron filas sin fecha de corte aplicable o sin vínculo único.")
  }
  monto <- suppressWarnings(as.numeric(as.character(d$MNFCC)))
  monto[!is.finite(monto)] <- NA_real_
  sacos <- .dp_numero(trimws(as.character(.dp_col(d, "SACOS70"))))
  kilos <- .dp_numero(trimws(as.character(.dp_col(d, "KILOS"))))
  sacos[is.na(sacos)] <- kilos[is.na(sacos)] / 70
  partidas <- as.data.frame(stats::setNames(lapply(importes, function(campo) {
    .dp_numero(trimws(as.character(.dp_col(d, campo))))
  }), importes))
  gastos_comerciales <- rowSums(partidas[.PYG_GASTOS_COMERCIALES])
  gastos_financieros <- rowSums(partidas[.PYG_GASTOS_FINANCIEROS])
  ingresos <- partidas$VR_FACTURA_COMER + partidas$LLAM_MARG_COMER
  costos <- partidas$COSTO_VENTAS_COMER + gastos_comerciales + gastos_financieros
  calculado <- ingresos - costos
  tasa <- .dp_numero(trimws(as.character(.dp_col(d, "TASA_FACT"))))
  libras <- ifelse(is.finite(kilos) & kilos > 0, kilos / 0.45359237, NA_real_)
  margen_usd <- ifelse(is.finite(tasa) & tasa > 0, monto / tasa, NA_real_)
  anomes <- trimws(as.character(.dp_col(d, "ANOMES_FACT")))
  periodo_factura <- .dp_periodo(substr(anomes, 1L, 4L), substr(anomes, 5L, 6L))
  periodo_factura[!grepl("^[0-9]{6}$", anomes)] <- NA_character_
  resultado <- data.frame(margen_id = seq_len(nrow(d)), pedido_id = pedidos$pedido_id[indice],
    LinNegCod = d$LINNEG, PerCod = pedidos$PerCod[indice],
    sucursal = d$SUCURSAL, lote = d$LOTE, factura = d$FACTURA, fecha = d$fecha,
    MNFCC = monto, sacos_cierre_70 = sacos, kilos_pyg = kilos, tasa_factura = tasa, libras_pyg = libras,
    ingresos_cop = ingresos, costos_cop = costos, gastos_comerciales_cop = gastos_comerciales,
    gastos_financieros_cop = gastos_financieros, mnfcc_calculado_cop = calculado,
    diferencia_mnfcc_cop = calculado - monto, mnfcc_usd = margen_usd,
    mcff_centavos_usd_lb = 100 * margen_usd / libras, observacion_pyg = .dp_col(d, "OBS"),
    marca_pyg = .dp_col(d, "MARCA"),
    periodo_pyg = .dp_fecha(as.character(.dp_col(d, "FECHA_CORTE_ARCHIVO"))),
    periodo_factura_pyg = periodo_factura)
  # Mantener los importes informados. La conciliación del CRM solo está validada para Diferenciados.
  calculados <- c("ingresos_cop", "costos_cop", "gastos_comerciales_cop", "gastos_financieros_cop",
                  "mnfcc_calculado_cop", "diferencia_mnfcc_cop", "mnfcc_usd", "mcff_centavos_usd_lb")
  for (campo in calculados) resultado[[campo]][resultado$LinNegCod != "20000"] <- NA_real_
  cbind(resultado, partidas)
}
