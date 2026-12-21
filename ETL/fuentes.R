# Adaptado de CRM_Diferenciados 7a547b4559a9aeae84bcd8cbbe902e28ff274ce2
extraer <- function(corte, consulta = consultar, cargar = consultar_mysql,
                   obtener_pyg = leer_pyg, solo_comunes = FALSE) {
  ## Configuración del corte ----
  fecha_corte <- .dp_fecha(as.character(corte))
  if (length(fecha_corte) != 1L || is.na(fecha_corte) || !identical(as.character(fecha_corte), as.character(corte))) {
    stop("Indique una fecha de corte YYYY-MM-DD.", call. = FALSE)
  }

  leer <- function(sql) .dp_resultado_sql(consulta, sql)
  fecha_sql <- format(fecha_corte + 1, "%Y%m%d")
  limite <- paste0("(pd.PdcFecCre IS NULL OR pd.PdcFecCre < CONVERT(date, '", fecha_sql, "', 112))")


  ## Catálogos y tablas de homologación ----
  # Los catálogos pertenecen a SysCafe y no alteran la granularidad de los hechos.
  sql <- c(personas = "SELECT PerCod, PerRazSoc FROM NPERSONA",
           clientes = "SELECT CliNit, CiuExtCod FROM NCLIENTE",
           ciudades = "SELECT CiuExtCod, CiuExtNom, PaiExtCod FROM NCIUEXT",
           paises = "SELECT * FROM NPAISES",
           puertos = "SELECT PaiCod, PueCod, PueNom FROM NPUERTOS",
           marcas = "SELECT MrcCod, MrcNom FROM NMARCAS",
           productos = "SELECT CiaCod, LinProCod, LinProNom FROM NTIPPROD",
           negocios = "SELECT CiaCod, LinNegCod, LinNegNom FROM NLINEANE",
           unidades = "SELECT UMeCod, UMeNom, UMeFac, UMeSgl FROM NUNIMEDI",
           preparaciones = "SELECT CodPre, NomPre, MrcCla FROM NPREPARA",
           pagos = "SELECT ForPagCod, ForPagNom, ForPagFrf, ForPagPlz FROM NFORPAG")
  catalogos <- lapply(sql, leer)
  tabla_nombres <- catalogo_comercial(leer)
  catalogos$nombres <- leer(paste("SELECT MCCod, MCNom FROM", tabla_nombres))

  ## Extracción de pedidos y tablas individuales ----
  ofertas <- leer(paste("SELECT CiaCod, OffLisFec, OffLisSec, OffLisSac, OffLisCal, OffLisEmb, OffLisPre, OffLisNot",
                        "FROM EXPOFFLL WHERE CiaCod = 10 AND OffLisFec < CONVERT(date,",
                        paste0("'", fecha_sql, "', 112)")))
  fechas_oferta <- .dp_fecha(ofertas$OffLisFec)
  vigentes <- which(!is.na(fechas_oferta) & fechas_oferta <= fecha_corte & ofertas$CiaCod == "10")
  ofertas <- unique(data.frame(CiaCod = ofertas$CiaCod[vigentes], fecha = fechas_oferta[vigentes],
                               secuencia = ofertas$OffLisSec[vigentes], sacos = .dp_numero(ofertas$OffLisSac[vigentes]),
                               calidad = trimws(ofertas$OffLisCal[vigentes]),
                               embarque = trimws(ofertas$OffLisEmb[vigentes]),
                               precio = trimws(ofertas$OffLisPre[vigentes]),
                               notas = trimws(ofertas$OffLisNot[vigentes])))

  hechos <- if (!solo_comunes) leer_hechos(limite, leer, fecha_sql)
  pedidos <- hechos$pedidos
  lineas <- hechos$lineas
  ciclo <- hechos$ciclo
  mensual <- obtener_pyg(cargar)
  pyg <- mensual$pyg
  origen <- mensual$origen
  mercado <- cargar("CRMINDICADORES")
  list(catalogos = catalogos, ofertas = ofertas, pedidos = pedidos, lineas = lineas, ciclo = ciclo,
       pyg = pyg, mercado = mercado, origen = origen, nombres = tabla_nombres)
}

catalogo_comercial <- function(leer) {
  tabla <- Sys.getenv("FICHA_NOMCOM")
  if (tabla %in% c("NNOMCOM", "NMARCOM")) return(tabla)
  if (nzchar(tabla)) stop("FICHA_NOMCOM debe ser NNOMCOM o NMARCOM.", call. = FALSE)

  # Consultar metadatos evita ejecutar un SELECT contra un objeto que no existe.
  sql <- paste("SELECT CASE",
               "WHEN COL_LENGTH('NNOMCOM', 'MCCod') IS NOT NULL AND COL_LENGTH('NNOMCOM', 'MCNom') IS NOT NULL",
               "THEN 'NNOMCOM'",
               "WHEN COL_LENGTH('NMARCOM', 'MCCod') IS NOT NULL AND COL_LENGTH('NMARCOM', 'MCNom') IS NOT NULL",
               "THEN 'NMARCOM' END AS catalogo")
  tabla <- leer(sql)$catalogo
  if (length(tabla) != 1L || !tabla %in% c("NNOMCOM", "NMARCOM")) {
    stop("SysCafe no muestra MCCod y MCNom en NNOMCOM ni NMARCOM. Verifica esquema y permisos.", call. = FALSE)
  }
  tabla
}

# racafeBD intenta convertir las columnas con "fec" según el contenido de todo el lote.
# Las proyecciones auxiliares conservan la representación de SQL Server en ambas lecturas.
fechas_embarques <- function(datos) {
  campos <- c(CEFecEnvCe = "fp_env_ce", CEFecEnvFa = "fp_env_fa", CEPdcMPFec = "fp_mp",
              CEFecEntFa = "fp_ent_fa", CEFecPago = "fp_pago",
              fecha_entrega_documentos = "fp_ent_fa", fecha_pago_registrada = "fp_pago",
              fecha_envio_confirmacion = "fp_env_ce", fecha_envio_documentos = "fp_env_fa")
  exigir(datos, c(names(campos), unname(campos)))
  for (nombre in names(campos)) datos[[nombre]] <- as.character(datos[[campos[[nombre]]]])
  datos[unique(unname(campos))] <- NULL
  datos
}

medir_consulta <- function(etiqueta, expr) {
  medir <- getOption("FichaPedidos.medir")
  if (is.function(medir)) medir(paste("consulta", etiqueta), expr) else force(expr)
}

consultar <- function(bd, sql, ejecutar_sql = racafeBD::ConsultaSistema) {
  desde <- regexpr(" FROM ", sql, fixed = TRUE)[1L]
  origen <- if (desde < 0L) "NNOMCOM/NMARCOM" else sub(" .*", "", substring(sql, desde + 6L))
  if (grepl("JOIN FCTFACC2", sql, fixed = TRUE)) origen <- "FCTFACCA/FCTFACC2"
  solicitar <- function(sentencia, paso) {
    etiqueta <- paste0("[SysCafe | ", origen, " | ", paso, "]")
    message(etiqueta)
    tryCatch(medir_consulta(etiqueta, ejecutar_sql(bd, sentencia)), error = function(e) {
      stop(paste(etiqueta, conditionMessage(e)), call. = FALSE)
    })
  }
  datos <- solicitar(sql, if (desde < 0L) "metadatos" else "lectura")
  if (desde < 0L) return(datos)
  if (origen == "EXPCUAEM" && grepl(" AS fp_env_ce", sql, fixed = TRUE)) {
    datos <- fechas_embarques(datos)
  }

  # Las consultas del ETL son SELECT simples. Conservar FROM, uniones y filtros sin repetir alias de la proyección.
  if (!grepl("^SELECT ", sql) || grepl("^SELECT (DISTINCT|TOP) ", sql)) stop("Revisar consulta de conteo.")
  conteo <- paste0("SELECT COUNT_BIG(*) AS total", substring(sql, desde))
  total <- solicitar(conteo, "conteo")
  if (!is.data.frame(datos) || !isTRUE(as.numeric(total[[1]]) == nrow(datos))) {
    stop("Lectura SQL incompleta en ", origen, ".", call. = FALSE)
  }
  datos
}

consultar_mysql <- function(tabla) {
  sql <- switch(tabla, CRMINDICADORES = "SELECT COUNT(*) AS total FROM CRMINDICADORES",
                CRMNALMARLOT = "SELECT COUNT(*) AS total FROM CRMNALMARLOT",
                stop("Fuente desconocida."))
  datos <- medir_consulta(paste("MySQL", tabla, "lectura"), racafeBD::CargarDatos(tabla))
  total <- medir_consulta(paste("MySQL", tabla, "conteo"), racafeBD::Consulta(sql))
  if (!is.data.frame(datos) || !isTRUE(as.numeric(total[[1]]) == nrow(datos))) stop("Lectura MySQL incompleta.")
  datos
}

leer_hechos <- function(limite, leer, fecha_sql, solo_fuente = NULL) {
  enlace <- "p1.CiaCod = pd.CiaCod AND p1.PdcCod = pd.PdcCod"
  cabeceras <- paste("SELECT pd.* FROM EXPPEDID pd WHERE", limite)
  if (identical(solo_fuente, "pedidos")) return(leer(cabeceras))
  pedidos <- if (is.null(solo_fuente)) leer(cabeceras)
  lineas <- if (is.null(solo_fuente)) leer(paste("SELECT p1.* FROM EXPPEDI1 p1 WHERE EXISTS (SELECT 1 FROM EXPPEDID pd WHERE",
                       enlace, "AND", paste0(limite, ")")))
  desde_linea <- function(compania, pedido, linea, negocio = NULL) {
    paste("EXISTS (SELECT 1 FROM EXPPEDI1 p1 INNER JOIN EXPPEDID pd",
          "ON pd.CiaCod = p1.CiaCod AND pd.PdcCod = p1.PdcCod",
          "WHERE", limite, if (!is.null(negocio)) paste("AND p1.LinNegCod =", negocio) else "",
          "AND p1.CiaCod =", compania, "AND p1.PdcCod =", pedido, "AND p1.PdcLin =", paste0(linea, ")"))
  }
  exterior <- paste(desde_linea("h.CiaCod", "h.PdcCod", "h.PdcLin"),
                    "AND h.FctFec < CONVERT(date,", paste0("'", fecha_sql, "', 112)"))
  lote_en_linea <- function(cabecera) {
    paste("EXISTS (SELECT 1 FROM EXPCUALO l WHERE l.CiaCod = d.CiaCod",
          "AND l.CLSucCod = d.FctSucCod AND l.CLLotCod = d.FctLot",
          paste0("AND l.CLPdcCod = ", cabecera, ".PdcCod AND l.CLPdcLin = ", cabecera, ".PdcLin)"))
  }
  nacional <- paste("FROM FCTFACN1 d LEFT JOIN FCTFACNA h ON d.CiaCod = h.CiaCod",
                    "AND d.FcnPrf = h.FcnPrf AND d.FcnNum = h.FcnNum",
                    "WHERE", desde_linea("d.CiaCod", "d.PdcCod", "d.PdcLin"),
                    "AND (h.FcnFec IS NULL OR h.FcnFec < CONVERT(date,", paste0("'", fecha_sql, "', 112))"))
  consultas <- list(
    lotes = paste("SELECT l.CiaCod, l.CLPdcCod AS PdcCod, l.CLPdcLin AS PdcLin,",
      "l.CLSucCod AS sucursal, l.CLSucNom AS sucursal_nombre, l.CLLotCod AS lote,",
      "l.CLLotFec AS fecha_asignacion, l.CLLotCan AS cantidad_asignada,",
      "l.CLLotFecPr AS fecha_produccion, l.CLLotSacPr AS sacos_produccion, l.CLLotFchDe AS fecha_despacho,",
      "l.CLLotTKilD AS kg_despacho, l.CLLotSacDe AS sacos_despacho, l.CLLotEst AS estado,",
      "l.CLIDeCod AS instruccion_despacho, l.CLFecEnvFa AS fecha_envio_factura",
      "FROM EXPCUALO l WHERE", desde_linea("l.CiaCod", "l.CLPdcCod", "l.CLPdcLin")),
    embarques = paste("SELECT e.*, e.CEPdcCod AS PdcCod, e.CEPdcLin AS PdcLin,",
      "CONVERT(nvarchar(max), e.CEFecEnvCe, 126) AS fp_env_ce,",
      "CONVERT(nvarchar(max), e.CEFecEnvFa, 126) AS fp_env_fa,",
      "CONVERT(nvarchar(max), e.CEFecEntFa, 126) AS fp_ent_fa,",
      "CONVERT(nvarchar(max), e.CEFecPago, 126) AS fp_pago,",
      "CONVERT(nvarchar(max), e.CEPdcMPFec, 126) AS fp_mp,",
      "e.CEAnoEmb AS anio_embarque, e.CECns AS consecutivo, e.CEIdSuc AS sucursal,",
      "e.CEPdcFecEm AS fecha_embarque_registrada, e.CEPdcFecBu AS fecha_buque, e.CECnfEmb AS confirmacion,",
      "e.CECodPre AS preparacion_codigo, e.CEPdcEstEm AS estado, e.CEBuqNom AS buque,",
      "e.CENavNom AS naviera, e.CELMaNom AS linea_maritima, e.CEPdcResNr AS reserva, e.CEAgente AS agente_carga,",
      "e.CELotes AS lotes_registrados, e.CEInsDes AS instruccion_despacho, e.CESacDes AS sacos_operacion,",
      "e.CEPueNomOr AS puerto_origen, e.CEPueNomDt AS puerto_destino, e.CEPaiNomDt AS pais_destino,",
      "e.CEPdcFecCi AS fecha_cierre_puerto, e.CEFecEnvCe AS fecha_envio_confirmacion,",
      "e.CENumFac AS factura_referenciada, e.CECurrier AS mensajeria, e.CEGuia AS guia,",
      "e.CEFecEnvFa AS fecha_envio_documentos, e.CEFecEntFa AS fecha_entrega_documentos,",
      "e.CEFecPago AS fecha_pago_registrada, e.CEFacPag AS referencia_pago",
      "FROM EXPCUAEM e WHERE", desde_linea("e.CiaCod", "e.CEPdcCod", "e.CEPdcLin")),
    facturas_exterior = paste("SELECT h.*, h.FctPrf AS prefijo, h.FctNum AS factura,",
      "h.FctFec AS fecha_factura, h.FctFecAnu AS fecha_anulacion, h.FctEtd AS estado, h.FctEtdCtb AS estado_contable,",
      "h.FctKil AS kg_facturados, h.FctVal AS valor, h.FctSal AS saldo, h.FctFecVto AS fecha_vencimiento,",
      "h.FctFecEnv AS fecha_envio_documentos, h.FctFecEntD AS fecha_entrega_documentos,",
      "h.FctGuiEnv AS guia, h.FctFecCtbS AS fecha_contabilizacion FROM FCTFACCA h WHERE", exterior),
    facturas_exterior_lotes = paste("SELECT d.*, h.PdcCod, h.PdcLin, h.FctPrf AS prefijo, h.FctNum AS factura,",
      "d.FctSucCod AS sucursal, d.FctLot AS lote, d.FctKilLot AS kg_facturados,",
      "d.FctValLot AS valor, d.FctLotAnu AS lote_anulado, d.DXNumCie AS numero_cierre, d.DxAno AS anio_cierre",
      "FROM FCTFACCA h INNER JOIN FCTFACC2 d ON d.CiaCod = h.CiaCod AND d.FctNum = h.FctNum",
      "WHERE NOT EXISTS (SELECT 1 FROM FCTFACCA otra WHERE otra.CiaCod = h.CiaCod AND otra.FctNum = h.FctNum",
      "AND (otra.FctPrf IS NULL OR otra.FctPrf <> h.FctPrf OR otra.PdcCod IS NULL OR otra.PdcCod <> h.PdcCod))",
      "AND (NOT EXISTS (SELECT 1 FROM FCTFACCA otra WHERE otra.CiaCod = h.CiaCod AND otra.FctNum = h.FctNum",
      "GROUP BY otra.CiaCod, otra.FctNum HAVING COUNT(*) > 1) OR (", lote_en_linea("h"),
      "AND NOT EXISTS (SELECT 1 FROM FCTFACCA otra WHERE otra.CiaCod = h.CiaCod AND otra.FctNum = h.FctNum",
      "AND otra.PdcLin <> h.PdcLin AND", paste0(lote_en_linea("otra"), "))) AND"), exterior),
    facturas_nacionales_lotes = paste("SELECT d.CiaCod, d.PdcCod, d.PdcLin, d.FcnPrf AS prefijo, d.FcnNum AS factura,",
      "d.FcnLot AS lote, d.FcnSucCod AS sucursal, d.FcnKilLot AS kg_facturados, d.FcnValLot AS valor,",
      "d.FcnLotAnu AS lote_anulado, h.FcnFec AS fecha_factura, h.FcnEtd AS estado", nacional),
    cartera_pedidos = paste("SELECT c.CiaCod, c.TCEPdcRef AS PdcCod, c.TCEPdcLin AS PdcLin,",
      "c.TCEFctNum AS factura, c.TCETip AS tipo, c.PerCod, c.TCEFch AS fecha_cartera,",
      "c.TCEFchVto AS fecha_vencimiento, c.TCETot AS valor, c.TCESal AS saldo,",
      "c.TCECupMda AS codigo_moneda, c.TCESgl AS moneda, c.TCEEst AS estado",
      "FROM TESHCARE c WHERE",
      desde_linea("c.CiaCod", "c.TCEPdcRef", "c.TCEPdcLin", "c.LinNegCod"),
      "AND EXISTS (SELECT 1 FROM EXPPEDID p WHERE p.CiaCod = c.CiaCod AND p.PdcCod = c.TCEPdcRef",
      "AND p.CliNit = c.PerCod) AND c.TCEFch < CONVERT(date,", paste0("'", fecha_sql, "', 112)")))

  if (!is.null(solo_fuente)) {
    stopifnot(solo_fuente %in% c("facturas_exterior", "cartera_pedidos"))
    return(leer(consultas[[solo_fuente]]))
  }
  ciclo <- lapply(consultas, leer)
  list(pedidos = pedidos, lineas = lineas, ciclo = ciclo)
}

limite_selectivo <- 2000L

predicado_pedidos <- function(cabecera) {
  stopifnot(nrow(cabecera) >= 1L, nrow(cabecera) <= limite_selectivo, !anyDuplicated(id(cabecera)))
  claves <- c(cabecera$CiaCod, cabecera$PdcCod)
  if (anyNA(claves) || !all(grepl("^[A-Za-z0-9_-]+$", claves))) stop("Clave no apta para consulta puntual.")
  if (nrow(cabecera) <= 25L) {
    pares <- sprintf("(pd.CiaCod = '%s' AND pd.PdcCod = '%s')", cabecera$CiaCod, cabecera$PdcCod)
  } else {
    # Mantener la asociación compañía-pedido incluso cuando se repite un número entre compañías.
    grupos <- split(as.character(cabecera$PdcCod), as.character(cabecera$CiaCod))
    pares <- vapply(names(grupos), function(cia) {
      sprintf("(pd.CiaCod = '%s' AND pd.PdcCod IN ('%s'))", cia, paste(grupos[[cia]], collapse = "','"))
    }, character(1))
  }
  paste0("(", paste(pares, collapse = " OR "), ")")
}

releer_pedido <- function(corte, cabecera, consulta = consultar) {
  fecha <- format(corte + 1, "%Y%m%d")
  limite <- paste0(predicado_pedidos(cabecera), " AND ",
                   "(pd.PdcFecCre IS NULL OR pd.PdcFecCre < CONVERT(date, '", fecha, "', 112))")
  leer <- function(sql) {
    bruto <- consulta("syscafe", sql)
    d <- .dp_resultado_sql(function(...) bruto, sql)
    numerica <- function(x) is.numeric(x) && !inherits(x, c("Date", "POSIXt", "integer64"))
    attr(d, "instantes") <- names(bruto)[vapply(bruto, inherits, logical(1), what = "POSIXt")]
    attr(d, "numericas") <- names(bruto)[vapply(bruto, numerica, logical(1))]
    d
  }
  leer_hechos(limite, leer, fecha)
}

releer_fuente <- function(corte, fuente, consulta = consultar) {
  fecha <- format(corte + 1, "%Y%m%d")
  limite <- paste0("(pd.PdcFecCre IS NULL OR pd.PdcFecCre < CONVERT(date, '", fecha, "', 112))")
  leer_hechos(limite, function(sql) .dp_resultado_sql(consulta, sql), fecha, solo_fuente = fuente)
}


releer_facturas <- function(corte, consulta = consultar) {
  releer_fuente(corte, "facturas_exterior", consulta)
}
