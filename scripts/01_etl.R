#!/usr/bin/env Rscript
# ETL de pedidos: lee SysCafe, confirma los pedidos que cambiaron y publica Pedidos.rds.
#   Rscript 01_etl.R              incremental, o completo si no existe un corte utilizable
#   Rscript 01_etl.R --completo   reconstruye sin comparar con el corte anterior
# Con source() solo carga las funciones.

# Global ----
# El cron arranca sin UTF-8 y daña tildes y eñes
invisible(Sys.setlocale("LC_CTYPE", "C.UTF-8"))
source(file.path(Sys.getenv("PEDIDOS_DIR_BASE", unset = "/home/compartido/data/Pedidos"),
                 "scripts", "00_config.R"), encoding = "UTF-8")
suppressPackageStartupMessages(library(dplyr))

## Llaves ----
# Columnas que ubican cada fila en su pedido y su línea. El sufijo _ref viene de una unión.
.LLAVES <- list(
  pedidos                   = c("CiaCod", "PdcCod"),
  lineas                    = c("CiaCod", "PdcCod", "PdcLin"),
  lotes                     = c("CiaCod", "CLPdcCod", "CLPdcLin"),
  embarques                 = c("CiaCod", "CEPdcCod", "CEPdcLin"),
  facturas_exterior         = c("CiaCod", "PdcCod", "PdcLin"),
  facturas_exterior_lotes   = c("CiaCod", "pedido_ref", "linea_ref"),
  facturas_nacionales       = c("CiaCod", "pedido_ref", "linea_ref"),
  facturas_nacionales_lotes = c("CiaCod", "PdcCod", "PdcLin"),
  cartera                   = c("CiaCod", "TCEPdcRef", "TCEPdcLin")
)

## Columnas derivadas ----
# Nombre publicado = columna de SysCafe. Las que empiezan por fecha_ salen como Date, las de
# .MEDIDAS como número y el resto como texto. La columna original siempre se conserva.
.DERIVADAS <- list(
  pedidos = c(estado = "PdcEst", fecha_creacion = "PdcFecCre",
              fecha_cierre_comercial = "PdcCerrFec"),
  lineas = c(cantidad = "PdcCan", fecha_estimada = "PdcFecEst", fecha_embarque = "PdcFecEmb"),
  lotes = c(sucursal = "CLSucCod", lote = "CLLotCod", estado = "CLLotEst",
            cantidad_asignada = "CLLotCan", fecha_asignacion = "CLLotFec",
            fecha_produccion = "CLLotFecPr", sacos_produccion = "CLLotSacPr",
            fecha_despacho = "CLLotFchDe", kg_despacho = "CLLotTKilD",
            sacos_despacho = "CLLotSacDe", fecha_envio_factura = "CLFecEnvFa"),
  embarques = c(anio_embarque = "CEAnoEmb", consecutivo = "CECns", reserva = "CEPdcResNr",
                estado = "CEPdcEstEm", confirmacion = "CECnfEmb",
                fecha_embarque = "CEPdcFecEm", fecha_buque = "CEPdcFecBu",
                fecha_cierre_puerto = "CEPdcFecCi", fecha_envio_confirmacion = "CEFecEnvCe",
                fecha_envio_documentos = "CEFecEnvFa", fecha_entrega_documentos = "CEFecEntFa",
                fecha_pago_logistica = "CEFecPago", factura = "CENumFac"),
  facturas_exterior = c(prefijo = "FctPrf", factura = "FctNum", estado = "FctEtd",
                        estado_contable = "FctEtdCtb", fecha_factura = "FctFec",
                        fecha_vencimiento = "FctFecVto", fecha_anulacion = "FctFecAnu",
                        fecha_cancelacion = "FctFecCan", fecha_contabilizacion = "FctFecCtbS",
                        fecha_envio_documentos = "FctFecEnv",
                        fecha_entrega_documentos = "FctFecEntD", kg_facturados = "FctKil",
                        valor = "FctVal", saldo = "FctSal"),
  facturas_exterior_lotes = c(prefijo = "prefijo_ref", factura = "FctNum", sucursal = "FctSucCod",
                              lote = "FctLot", lote_anulado = "FctLotAnu",
                              kg_facturados = "FctKilLot", valor = "FctValLot",
                              numero_cierre = "DXNumCie", anio_cierre = "DxAno"),
  facturas_nacionales = c(prefijo = "FcnPrf", factura = "FcnNum", estado = "FcnEtd",
                          fecha_factura = "FcnFec", fecha_vencimiento = "FcnFecVto",
                          fecha_anulacion = "FcnFecAnu", fecha_cancelacion = "FcnFecCan",
                          valor = "FcnVal", saldo = "FcnSal"),
  facturas_nacionales_lotes = c(prefijo = "FcnPrf", factura = "FcnNum", sucursal = "FcnSucCod",
                                lote = "FcnLot", lote_anulado = "FcnLotAnu",
                                kg_facturados = "FcnKilLot", valor = "FcnValLot"),
  cartera = c(tipo = "TCETip", prefijo = "TCEFctPrf", factura = "TCEFctNum", estado = "TCEEst",
              fecha_corte_cartera = "TCEFch", fecha_emision = "TCEFchDoc",
              fecha_vencimiento = "TCEFchVto", moneda = "TCESgl", valor = "TCETot",
              saldo = "TCESal")
)
.MEDIDAS <- c("cantidad", "cantidad_asignada", "sacos_produccion", "sacos_despacho", "kg_despacho",
              "kg_facturados", "valor", "saldo")

# Fechas que pueden estar en el futuro. Las demás, si superan el corte, son un error de captura
.PROGRAMABLES <- c("fecha_estimada", "fecha_embarque", "fecha_buque", "fecha_cierre_puerto",
                   "fecha_vencimiento")

## Eventos ----
# Cada ciclo conserva sus fechas: no existe una fecha universal de cierre del pedido.
.EVENTOS <- tibble::tribble(
  ~tabla,                ~campo,                     ~ciclo,      ~tipo,
  "pedidos",             "fecha_creacion",           "comercial", "registrado",
  "pedidos",             "fecha_cierre_comercial",   "comercial", "registrado",
  "lineas",              "fecha_estimada",           "operativo", "programado",
  "lineas",              "fecha_embarque",           "operativo", "programado",
  "lotes",               "fecha_asignacion",         "operativo", "registrado",
  "lotes",               "fecha_produccion",         "operativo", "registrado",
  "lotes",               "fecha_despacho",           "operativo", "registrado",
  "embarques",           "fecha_cierre_puerto",      "operativo", "programado",
  "embarques",           "fecha_buque",              "operativo", "programado",
  "embarques",           "fecha_embarque",           "operativo", "programado",
  "embarques",           "fecha_envio_confirmacion", "operativo", "registrado",
  "embarques",           "fecha_envio_documentos",   "operativo", "registrado",
  "embarques",           "fecha_entrega_documentos", "operativo", "registrado",
  "facturas_exterior",   "fecha_factura",            "cartera",   "registrado",
  "facturas_exterior",   "fecha_vencimiento",        "cartera",   "programado",
  "facturas_exterior",   "fecha_anulacion",          "cartera",   "registrado",
  "facturas_exterior",   "fecha_cancelacion",        "cartera",   "registrado",
  "facturas_nacionales", "fecha_factura",            "cartera",   "registrado",
  "facturas_nacionales", "fecha_vencimiento",        "cartera",   "programado",
  "facturas_nacionales", "fecha_anulacion",          "cartera",   "registrado",
  "facturas_nacionales", "fecha_cancelacion",        "cartera",   "registrado"
)

# Utilidades ----
.registrar <- function(...) message(format(Sys.time(), "%Y-%m-%d %H:%M:%S"), " | ", ...)

.detener <- function(...) stop(..., ". Se conserva el corte anterior.", call. = FALSE)

# Las consultas usan SELECT * y SQL Server no distingue mayúsculas: el nombre real puede variar
.col <- function(d, campo) {
  i <- match(toupper(campo), toupper(names(d)))
  if (is.na(i)) .detener("Falta la columna ", campo)
  d[[i]]
}

# Aplicar una función solo a los valores distintos: cartera repite los mismos en cada corte
.por_valor <- function(x, f) {
  distintos <- unique(x)
  f(distintos)[match(x, distintos)]
}

# Códigos como texto, sin notación científica ni espacios. Un código en blanco es ausente
.codigo <- function(x) {
  .por_valor(x, function(v) {
    v <- trimws(racafeCore::IdentificadorTexto(v))
    v[!nzchar(v)] <- NA_character_
    v
  })
}

.numero <- function(x) {
  if (is.numeric(x)) return(as.double(x))
  valido <- grepl("^[-+]?[0-9]+([.][0-9]+)?$", trimws(x))
  y <- rep(NA_real_, length(x))
  y[valido] <- as.double(trimws(x[valido]))
  y
}

# 1753-01-01 es la fecha ausente de SysCafe. Se admite AAAA-MM-DD con hora opcional y DD-MM-AA
.fecha <- function(x) {
  .por_valor(as.character(x), function(v) {
    v <- sub("^(\\d{2})-(\\d{2})-(\\d{2})$", "20\\3-\\2-\\1", trimws(v))
    v[!grepl("^\\d{4}-\\d{2}-\\d{2}([ T]|$)", v)] <- NA_character_
    dia <- substr(v, 1L, 10L)
    fecha <- as.Date(dia, format = "%Y-%m-%d")
    fecha[which(dia == "1753-01-01")] <- NA
    fecha
  })
}

# Textos sin contenido real. El guion se respeta porque PdcSig lo usa como signo
.limpiar_texto <- function(x) {
  .por_valor(x, function(v) {
    v <- trimws(v)
    v[grepl("^(NA|NULL|[/|[:space:]]*|1753-01-01.*)$", v)] <- NA_character_
    v
  })
}

.ordenar <- function(d) {
  if (nrow(d)) d <- d[do.call(order, c(unname(as.list(d)), list(method = "radix"))), , drop = FALSE]
  rownames(d) <- NULL
  d
}

.firma <- function(x) digest::digest(x, algo = "sha256", serializeVersion = 2)

# Lectura ----
# Tipos estables entre lecturas: número o texto. racafeBD convierte a fecha las columnas "fec"
# según el contenido de todo el lote, así que las fechas se tipifican después de comparar.
.estabilizar <- function(d) {
  if (!is.data.frame(d) || anyDuplicated(toupper(names(d)))) {
    .detener("SysCafe devolvió una estructura incompatible")
  }
  d <- as.data.frame(d)
  d[] <- lapply(d, function(x) {
    if (inherits(x, "POSIXt")) return(format(x, "%Y-%m-%d %H:%M:%S"))
    if (is.numeric(x) && !inherits(x, c("Date", "integer64", "difftime"))) return(as.double(x))
    as.character(x)
  })
  d
}

# Leer y contrastar contra un conteo independiente con el mismo FROM y los mismos filtros
.leer_sql <- function(sql, nombre, consulta) {
  .registrar("Leyendo ", nombre)
  d <- .estabilizar(consulta(sql))
  desde <- regexpr(" FROM ", sql, fixed = TRUE)
  total <- consulta(paste0("SELECT COUNT_BIG(*) AS total", substring(sql, desde)))
  if (!isTRUE(as.numeric(total[[1]]) == nrow(d))) .detener("Lectura incompleta en ", nombre)
  d
}

.syscafe <- function(sql) racafeBD::ConsultaSistema("syscafe", sql)

# Campos de texto con fechas y observaciones mezcladas. Se piden con alias sin "fec" para que
# racafeBD no los convierta unas veces sí y otras no.
.FECHAS_TEXTO <- c("CEFecEnvCe", "CEFecEnvFa", "CEFecEntFa", "CEFecPago", "CEPdcMPFec")

.restaurar_fechas <- function(d) {
  for (i in seq_along(.FECHAS_TEXTO)) {
    d[[match(toupper(.FECHAS_TEXTO[i]), toupper(names(d)))]] <- as.character(d[[paste0("txt_", i)]])
    d[[paste0("txt_", i)]] <- NULL
  }
  d
}

# Consultas de hechos. Todas parten de los pedidos que cumplen `limite`.
.consultas <- function(limite, corte) {
  antes_de <- function(campo, dia) {
    sprintf("%s < CONVERT(date, '%s', 112)", campo, format(dia, "%Y%m%d"))
  }
  # Fila cuya línea existe y pertenece a un pedido del corte
  en_linea <- function(cia, pedido, linea, extra = "") {
    paste("EXISTS (SELECT 1 FROM EXPPEDI1 p1 INNER JOIN EXPPEDID pd",
          "ON pd.CiaCod = p1.CiaCod AND pd.PdcCod = p1.PdcCod WHERE", limite,
          "AND p1.CiaCod =", cia, "AND p1.PdcCod =", pedido, "AND p1.PdcLin =", linea, extra, ")")
  }
  exterior <- paste(en_linea("h.CiaCod", "h.PdcCod", "h.PdcLin"), "AND",
                    antes_de("h.FctFec", corte + 1))
  nacional <- paste0("(h.FcnFec IS NULL OR ", antes_de("h.FcnFec", corte + 1), ")")
  lote_en <- function(cabecera) {
    paste0("EXISTS (SELECT 1 FROM EXPCUALO l WHERE l.CiaCod = d.CiaCod ",
           "AND l.CLSucCod = d.FctSucCod AND l.CLLotCod = d.FctLot ",
           "AND l.CLPdcCod = ", cabecera, ".PdcCod AND l.CLPdcLin = ", cabecera, ".PdcLin)")
  }
  misma <- "FROM FCTFACCA otra WHERE otra.CiaCod = h.CiaCod AND otra.FctNum = h.FctNum"
  textos <- paste0("CONVERT(nvarchar(max), e.", .FECHAS_TEXTO, ", 126) AS txt_",
                   seq_along(.FECHAS_TEXTO), collapse = ", ")
  c(
    pedidos = paste("SELECT pd.* FROM EXPPEDID pd WHERE", limite),
    lineas = paste("SELECT l1.* FROM EXPPEDI1 l1 WHERE EXISTS (SELECT 1 FROM EXPPEDID pd",
                   "WHERE pd.CiaCod = l1.CiaCod AND pd.PdcCod = l1.PdcCod AND", limite, ")"),
    lotes = paste("SELECT a.* FROM EXPCUALO a WHERE",
                  en_linea("a.CiaCod", "a.CLPdcCod", "a.CLPdcLin")),
    embarques = paste0("SELECT e.*, ", textos, " FROM EXPCUAEM e WHERE ",
                       en_linea("e.CiaCod", "e.CEPdcCod", "e.CEPdcLin")),
    facturas_exterior = paste("SELECT h.* FROM FCTFACCA h WHERE", exterior),
    # FCTFACC2 no trae prefijo ni pedido. Un número repetido en otro prefijo o pedido es ambiguo y
    # se excluye. Si solo cambia la línea, la asignación del lote debe señalar una única línea.
    facturas_exterior_lotes = paste(
      "SELECT d.*, h.PdcCod AS pedido_ref, h.PdcLin AS linea_ref, h.FctPrf AS prefijo_ref",
      "FROM FCTFACCA h INNER JOIN FCTFACC2 d ON d.CiaCod = h.CiaCod AND d.FctNum = h.FctNum",
      "WHERE NOT EXISTS (SELECT 1", misma, "AND (otra.FctPrf IS NULL OR otra.FctPrf <> h.FctPrf",
      "OR otra.PdcCod IS NULL OR otra.PdcCod <> h.PdcCod))",
      "AND ((SELECT COUNT(*)", misma, ") = 1 OR (", lote_en("h"), "AND NOT EXISTS (SELECT 1", misma,
      "AND otra.PdcLin <> h.PdcLin AND", lote_en("otra"), "))) AND", exterior),
    # Una factura nacional puede cubrir varios pedidos: la cabecera se repite por pedido y línea
    facturas_nacionales = paste(
      "SELECT h.*, r.PdcCod AS pedido_ref, r.PdcLin AS linea_ref FROM FCTFACNA h",
      "INNER JOIN (SELECT DISTINCT d.CiaCod, d.FcnPrf, d.FcnNum, d.PdcCod, d.PdcLin",
      "FROM FCTFACN1 d WHERE", en_linea("d.CiaCod", "d.PdcCod", "d.PdcLin"), ") r",
      "ON r.CiaCod = h.CiaCod AND r.FcnPrf = h.FcnPrf AND r.FcnNum = h.FcnNum WHERE", nacional),
    facturas_nacionales_lotes = paste(
      "SELECT d.* FROM FCTFACN1 d LEFT JOIN FCTFACNA h ON h.CiaCod = d.CiaCod",
      "AND h.FcnPrf = d.FcnPrf AND h.FcnNum = d.FcnNum WHERE",
      en_linea("d.CiaCod", "d.PdcCod", "d.PdcLin"), "AND", nacional),
    # El corte de cartera del día puede estar incompleto: solo se leen días anteriores
    cartera = paste("SELECT c.* FROM TESHCARE c WHERE",
                    en_linea("c.CiaCod", "c.TCEPdcRef", "c.TCEPdcLin",
                             "AND p1.LinNegCod = c.LinNegCod AND pd.CliNit = c.PerCod"),
                    "AND", antes_de("c.TCEFch", corte))
  )
}

.leer_hechos <- function(filtro, corte, consulta) {
  creados <- sprintf("(pd.PdcFecCre IS NULL OR pd.PdcFecCre < CONVERT(date, '%s', 112))",
                     format(corte + 1, "%Y%m%d"))
  sql <- .consultas(paste(c(filtro, creados), collapse = " AND "), corte)
  hechos <- lapply(names(sql), function(nombre) {
    d <- .leer_sql(sql[[nombre]], nombre, consulta)
    if (nombre == "embarques") d <- .restaurar_fechas(d)
    .con_llaves(d, nombre)
  })
  stats::setNames(hechos, names(sql))
}

# Agregar pedido_id (compañía-pedido) y línea como texto a cada tabla
.con_llaves <- function(d, nombre) {
  llave <- lapply(.LLAVES[[nombre]], function(campo) .codigo(.col(d, campo)))
  if (any(vapply(llave, anyNA, logical(1)))) .detener("Llaves vacías en ", nombre)
  propias <- list(pedido_id = paste(llave[[1]], llave[[2]], sep = "-"))
  if (length(llave) == 3L) propias$linea <- llave[[3]]
  .ordenar(data.frame(propias, d, check.names = FALSE))
}

# Catálogos propios del pedido. Personas, clientes y productos pertenecen a otros modelos de datos
.CATALOGOS <- c(unidades = "NUNIMEDI", formas_pago = "NFORPAG", lineas_negocio = "NLINEANE",
                paises = "NPAISES", puertos = "NPUERTOS")

leer_fuentes <- function(corte, consulta = .syscafe) {
  catalogos <- lapply(names(.CATALOGOS), function(nombre) {
    .ordenar(.leer_sql(paste("SELECT x.* FROM", .CATALOGOS[[nombre]], "x"), nombre, consulta))
  })
  f <- list(hechos = .leer_hechos(NULL, corte, consulta),
            catalogos = stats::setNames(catalogos, names(.CATALOGOS)))
  .revisar_relaciones(f$hechos)
  f
}

# Leer de nuevo pedidos completos, con las mismas consultas del barrido
releer_pedidos <- function(ids, corte, consulta = .syscafe) {
  if (!all(grepl("^[0-9A-Za-z]+-[0-9A-Za-z_]+$", ids))) .detener("Llave no apta para releer")
  por_compania <- split(sub("^[^-]+-", "", ids), sub("-.*$", "", ids))
  pares <- sprintf("(pd.CiaCod = '%s' AND pd.PdcCod IN ('%s'))", names(por_compania),
                   vapply(por_compania, paste, character(1), collapse = "','"))
  .leer_hechos(paste0("(", paste(pares, collapse = " OR "), ")"), corte, consulta)
}

.revisar_relaciones <- function(hechos) {
  linea_id <- function(d) paste(d$pedido_id, d$linea)
  if (!nrow(hechos$pedidos)) .detener("SysCafe no devolvió pedidos")
  if (anyDuplicated(hechos$pedidos$pedido_id)) .detener("Pedidos repetidos")
  if (anyDuplicated(linea_id(hechos$lineas))) .detener("Líneas repetidas")
  if (!all(hechos$lineas$pedido_id %in% hechos$pedidos$pedido_id)) .detener("Líneas sin cabecera")
  for (nombre in setdiff(names(hechos), c("pedidos", "lineas"))) {
    if (!all(linea_id(hechos[[nombre]]) %in% linea_id(hechos$lineas))) {
      .detener("Filas sin línea de pedido en ", nombre)
    }
  }
}

# Detección de cambios ----
# Una firma por pedido y tabla. No depende del orden de las filas ni de las columnas.
.firmar_pedidos <- function(d) {
  d <- .ordenar(d[sort(names(d), method = "radix")])
  firmas <- vapply(split(seq_len(nrow(d)), d$pedido_id),
                   function(i) .firma(lapply(d, `[`, i)), character(1))
  firmas[order(names(firmas), method = "radix")]
}

indexar <- function(f) {
  clases <- function(d) vapply(d[sort(names(d), method = "radix")], class, character(1))
  list(hechos = lapply(f$hechos, .firmar_pedidos), catalogos = vapply(f$catalogos, .firma, ""),
       esquema = lapply(f$hechos, clases))
}

# Pedidos cuya firma difiere en alguna tabla, por tabla
.pedidos_distintos <- function(a, b) {
  Map(function(x, y) {
    ids <- union(names(x), names(y))
    ids[is.na(x[ids]) | is.na(y[ids]) | x[ids] != y[ids]]
  }, a$hechos, b$hechos)
}

# Un cambio de nombres o tipos se diagnostica antes de reconstruir. El orden no cuenta
.verificar_esquema <- function(antes, ahora) {
  if (identical(antes, ahora)) return(invisible(TRUE))
  detalle <- unlist(lapply(union(names(antes), names(ahora)), function(tabla) {
    a <- antes[[tabla]]
    b <- ahora[[tabla]]
    comunes <- intersect(names(a), names(b))
    cambio <- comunes[a[comunes] != b[comunes]]
    c(sprintf("%s: columna nueva %s", tabla, setdiff(names(b), names(a))),
      sprintf("%s: columna ausente %s", tabla, setdiff(names(a), names(b))),
      sprintf("%s: %s pasó de %s a %s", tabla, cambio, a[cambio], b[cambio]))
  }))
  .detener("Cambio de esquema. ", paste(detalle, collapse = " | "),
           ". Si el cambio es válido, ejecutar con --completo")
}

# Confirmación ----
.filtrar <- function(hechos, ids) {
  lapply(hechos, function(d) d[d$pedido_id %in% ids, , drop = FALSE])
}

# Tablas y columnas distintas entre dos lecturas de los mismos pedidos. No expone valores
.diferencias <- function(a, b) {
  salida <- lapply(names(a), function(tabla) {
    x <- a[[tabla]]
    y <- b[[tabla]]
    if (!setequal(names(x), names(y))) return(paste(tabla, "(columnas)"))
    if (nrow(x) != nrow(y)) return(sprintf("%s (%d y %d filas)", tabla, nrow(x), nrow(y)))
    y <- y[names(x)]
    # racafeBD quita la hora a una columna "fec" solo si todo el lote es convertible
    for (campo in grep("fec", names(x), ignore.case = TRUE, value = TRUE)) {
      solo_dia <- function(v) is.character(v) && all(nchar(v[!is.na(v)]) == 10L)
      if (!is.character(x[[campo]]) || solo_dia(x[[campo]]) == solo_dia(y[[campo]])) next
      x[[campo]] <- substr(x[[campo]], 1L, 10L)
      y[[campo]] <- substr(y[[campo]], 1L, 10L)
    }
    x <- .ordenar(x)
    y <- .ordenar(y)
    campos <- names(x)[!mapply(identical, x, y)]
    if (length(campos)) sprintf("%s (%s)", tabla, paste(campos, collapse = ", "))
  })
  unlist(salida)
}

# Segundo barrido y verificación puntual. Devuelve las fuentes con los pedidos ya confirmados.
#   - Pedido modificado que coincide en ambos barridos: confirmado.
#   - Pedido modificado que cambió entre barridos: se consulta de nuevo hasta obtener dos lecturas
#     seguidas iguales. Si no se logra, no se publica.
#   - Pedido que solo cambió en el segundo barrido: queda para la próxima ejecución.
confirmar <- function(primera, indice, afectados, corte, leer, releer) {
  .registrar("Segundo barrido para confirmar ", length(afectados), " pedidos")
  segunda <- leer(corte)
  indice_2 <- indexar(segunda)
  .verificar_esquema(indice$esquema, indice_2$esquema)
  if (!identical(indice$catalogos, indice_2$catalogos)) .detener("Los catálogos cambiaron al leer")

  por_tabla <- .pedidos_distintos(indice, indice_2)
  distintos <- unique(unlist(por_tabla, use.names = FALSE))
  conflicto <- intersect(distintos, afectados)
  .registrar("Pedidos en conflicto: ", length(conflicto), ". Para la próxima ejecución: ",
             length(setdiff(distintos, afectados)))
  if (!length(conflicto)) return(primera)

  tablas <- names(por_tabla)[vapply(por_tabla, function(x) any(x %in% conflicto), logical(1))]
  .registrar("Tablas en conflicto: ", paste(tablas, collapse = ", "))
  en_ambas <- intersect(primera$hechos$pedidos$pedido_id, segunda$hechos$pedidos$pedido_id)
  if (!all(conflicto %in% en_ambas)) .detener("Un pedido apareció o desapareció entre lecturas")
  if (length(conflicto) > LIMITE_PUNTUAL) .detener("Demasiados pedidos en conflicto")

  # La verificación puntual acepta el segundo barrido o dos lecturas puntuales iguales
  referencia <- .filtrar(segunda$hechos, conflicto)
  for (intento in 1:2) {
    .registrar("Verificación puntual ", intento, " de ", length(conflicto), " pedidos")
    actual <- releer(conflicto, corte)
    diferencias <- .diferencias(referencia, actual)
    if (!length(diferencias)) break
    .registrar("Diferencias en ", paste(diferencias, collapse = "; "))
    referencia <- actual
  }
  if (length(diferencias)) {
    .detener("Persiste el conflicto en ", paste(diferencias, collapse = "; "))
  }
  .reemplazar(primera, referencia, conflicto)
}

.reemplazar <- function(f, nuevos, ids) {
  f$hechos <- Map(function(d, n) {
    .ordenar(rbind(d[!d$pedido_id %in% ids, , drop = FALSE], n[names(d)]))
  }, f$hechos, nuevos)
  .revisar_relaciones(f$hechos)
  f
}

# Transformación ----
# Conserva todas las columnas de la fuente y agrega las derivadas con tipo definido
.publicable <- function(d, nombre, corte) {
  derivadas <- .DERIVADAS[[nombre]]
  nuevas <- lapply(names(derivadas), function(campo) {
    x <- .col(d, derivadas[[campo]])
    if (campo %in% .MEDIDAS) return(.numero(x))
    if (!startsWith(campo, "fecha_")) return(.limpiar_texto(.codigo(x)))
    fecha <- .fecha(x)
    if (!campo %in% .PROGRAMABLES) fecha[which(fecha > corte)] <- NA
    fecha
  })
  propias <- names(d) %in% c("pedido_id", "linea")
  d[!propias] <- lapply(d[!propias], function(x) if (is.character(x)) .limpiar_texto(x) else x)
  names(nuevas) <- names(derivadas)
  data.frame(d[propias], nuevas, d[!propias], check.names = FALSE)
}

# Kilos y sacos por línea. La unidad de la línea prevalece sobre la de la cabecera
.medir_lineas <- function(lineas, pedidos, unidades) {
  siglas <- toupper(.codigo(.col(unidades, "UMeSgl")))
  nombres <- toupper(.codigo(.col(unidades, "UMeNom")))
  es_saco <- siglas %in% c("SAC", "SACO", "SACOS") | grepl("^SACOS?\\b", nombres)
  factores <- data.frame(unidad = .codigo(.col(unidades, "UMeCod")),
                         factor_kg = .numero(.col(unidades, "UMeFac")),
                         factor_sacos = ifelse(es_saco, 1, NA_real_))
  if (anyDuplicated(factores$unidad)) .detener("Unidades repetidas en el catálogo")
  cabecera <- .codigo(.col(pedidos, "UMeCod"))[match(lineas$pedido_id, pedidos$pedido_id)]
  unidad <- coalesce(.codigo(.col(lineas, "UMeCod")), cabecera)
  factores <- factores[match(unidad, factores$unidad), ]
  if (any(factores$factor_kg <= 0, na.rm = TRUE)) .detener("Factor de unidad no positivo")
  lineas %>%
    mutate(unidad = .env$unidad, kg = cantidad * factores$factor_kg,
           sacos = cantidad * factores$factor_sacos, .after = cantidad)
}

# Diferencial con signo, solo para pedidos con todas sus líneas en Diferenciados (20000).
# Un signo en blanco significa cero. Por eso se lee de la fuente, antes de limpiar textos.
.diferencial <- function(pedidos, lineas) {
  signo <- trimws(.col(pedidos, "PdcSig"))
  puntos <- .numero(.col(pedidos, "PdcPtos"))
  negocio <- .codigo(.col(lineas, "LinNegCod")) %in% "20000"
  exclusivos <- setdiff(lineas$pedido_id[negocio], lineas$pedido_id[!negocio])
  case_when(!pedidos$pedido_id %in% exclusivos ~ NA_real_, signo == "+" ~ puntos,
            signo == "-" ~ -puntos, signo == "" ~ 0)
}

.eventos <- function(tablas) {
  filas <- lapply(seq_len(nrow(.EVENTOS)), function(i) {
    e <- .EVENTOS[i, ]
    d <- tablas[[e$tabla]]
    d <- d[!is.na(d[[e$campo]]), , drop = FALSE]
    d %>%
      transmute(pedido_id, linea = if (e$tabla == "pedidos") NA_character_ else d$linea,
                fecha = .data[[e$campo]], ciclo = e$ciclo, etapa = sub("^fecha_", "", e$campo),
                tipo = e$tipo, tabla = e$tabla)
  })
  .ordenar(distinct(bind_rows(filas)))
}

transformar <- function(f, corte) {
  tablas <- Map(.publicable, f$hechos, names(f$hechos), MoreArgs = list(corte = corte))
  if (any(.fecha(.col(f$hechos$pedidos, "PdcFecCre")) > corte, na.rm = TRUE)) {
    .detener("Hay pedidos creados después del corte")
  }
  tablas$lineas <- .medir_lineas(tablas$lineas, tablas$pedidos, f$catalogos$unidades)
  # Un total con una línea sin factor queda ausente, no subestimado
  totales <- tablas$lineas %>%
    group_by(pedido_id) %>%
    summarise(kg = racafeCore::SumaEstricta(kg), sacos = racafeCore::SumaEstricta(sacos))
  i <- match(tablas$pedidos$pedido_id, totales$pedido_id)
  tablas$pedidos <- tablas$pedidos %>%
    mutate(kg = totales$kg[i], sacos = totales$sacos[i],
           diferencial_venta = .diferencial(f$hechos$pedidos, f$hechos$lineas),
           .after = fecha_cierre_comercial)
  tablas$eventos <- .eventos(tablas)
  c(tablas, f$catalogos)
}

# Publicación ----
validar <- function(x) {
  m <- x$metadata
  tablas <- c(names(.LLAVES), "eventos", names(.CATALOGOS))
  revisiones <- c(
    "versión distinta"           = identical(m$version, VERSION_OBJETO),
    "tablas incompletas"         = identical(names(x), c(tablas, "metadata")),
    "firma distinta"             = identical(m$firma, .firma(x[tablas])),
    "sin pedidos"                = NROW(x$pedidos) > 0L,
    "pedidos repetidos"          = !anyDuplicated(x$pedidos$pedido_id),
    "líneas repetidas"           = !anyDuplicated(x$lineas[c("pedido_id", "linea")]),
    "fecha de creación sin tipo" = inherits(x$pedidos$fecha_creacion, "Date")
  )
  if (!all(revisiones)) {
    .detener("Corte inválido: ", paste(names(revisiones)[!revisiones], collapse = ", "))
  }
  invisible(x)
}

# Escribir en un temporal, releer, conservar el corte anterior y reemplazar de forma atómica
publicar <- function(x, ruta) {
  validar(x)
  tmp <- tempfile(".pedidos-", dirname(ruta), ".rds")
  on.exit(unlink(tmp))
  saveRDS(x, tmp)
  Sys.chmod(tmp, "0640")
  if (!identical(readRDS(tmp), x)) .detener("El archivo escrito no coincide")
  if (file.exists(ruta)) {
    respaldos <- file.path(dirname(ruta), "respaldos")
    dir.create(respaldos, showWarnings = FALSE)
    # Enlace físico: respalda el corte anterior sin copiarlo y sin que deje de estar disponible
    respaldo <- sub("[.]rds$", paste0("_", x$metadata$id, ".rds"), basename(ruta))
    if (!file.link(ruta, file.path(respaldos, respaldo))) .detener("No se pudo respaldar el corte")
  }
  if (!file.rename(tmp, ruta)) .detener("Falló el reemplazo del archivo")
}

# El nombre lleva la fecha de reemplazo: la de modificación es la del corte original
.rotar_respaldos <- function(ruta) {
  patron <- "_\\d{8}T\\d{6}[.]\\d{3}-\\d+[.]rds$"
  archivos <- sort(list.files(file.path(dirname(ruta), "respaldos"), patron, full.names = TRUE))
  dia <- as.Date(sub(".*_(\\d{8})T.*", "\\1", basename(archivos)), format = "%Y%m%d")
  viejos <- setdiff(archivos[dia < Sys.Date() - DIAS_RESPALDO], utils::tail(archivos, 1L))
  if (!all(file.remove(viejos))) .registrar("Rotación de respaldos incompleta")
}

# Ejecución ----
# El corte se usa para comparar solo si es legible, válido y de la versión vigente
.leer_previo <- function(ruta) {
  if (!file.exists(ruta)) return(NULL)
  previo <- tryCatch(readRDS(ruta), error = function(e) .detener("Corte ilegible"))
  if (!identical(previo$metadata$version, VERSION_OBJETO)) return(NULL)
  validar(previo)$metadata
}

ejecutar <- function(completo = FALSE, ruta = RUTA_OBJETO, corte = Sys.Date(),
                     leer = leer_fuentes, releer = releer_pedidos) {
  dir.create(dirname(ruta), showWarnings = FALSE)
  bloqueo <- filelock::lock(paste0(ruta, ".lock"), timeout = 0)
  if (is.null(bloqueo)) stop("Ya hay un ETL de pedidos en curso", call. = FALSE)
  on.exit(filelock::unlock(bloqueo))

  ## Primera lectura ----
  inicio <- Sys.time()
  id <- paste0(format(inicio, "%Y%m%dT%H%M%OS3"), "-", Sys.getpid())
  previo <- if (!completo) .leer_previo(ruta)
  modo <- if (is.null(previo)) "completo" else "incremental"
  .registrar("Proceso ", id, " | modo ", modo, " | corte ", format(corte))
  if (!is.null(previo) && corte < previo$corte) .detener("El corte no puede retroceder")
  f <- leer(corte)
  indice <- indexar(f)
  lectura <- Sys.time()

  ## Pedidos nuevos, modificados y retirados ----
  ids <- names(indice$hechos$pedidos)
  afectados <- ids
  retirados <- character()
  confirmacion <- as.POSIXct(NA)
  if (!is.null(previo)) {
    .verificar_esquema(previo$indice$esquema, indice$esquema)
    if (identical(indice, previo$indice) && corte == previo$corte) {
      .registrar("Sin cambios")
      return(invisible(previo))
    }
    cambios <- .pedidos_distintos(previo$indice, indice)
    .registrar("Cambios por tabla: ", paste(names(cambios), lengths(cambios), collapse = ", "))
    afectados <- unique(unlist(cambios, use.names = FALSE))
    retirados <- setdiff(names(previo$indice$hechos$pedidos), ids)

    ## Segunda lectura y verificación puntual ----
    if (length(afectados) || !identical(indice$catalogos, previo$indice$catalogos)) {
      confirmado <- confirmar(f, indice, afectados, corte, leer, releer)
      if (!identical(confirmado, f)) indice <- indexar(confirmado)
      f <- confirmado
      confirmacion <- Sys.time()
    }
  }

  ## Reconstrucción y publicación ----
  # Se transforma todo el corte en memoria: el resultado es igual al de una carga completa y las
  # fechas futuras que ya se cumplieron se actualizan aunque el pedido no haya cambiado.
  x <- transformar(f, corte)
  x$metadata <- list(version = VERSION_OBJETO, id = id, modo = modo, corte = corte, inicio = inicio,
                     lectura = lectura, confirmacion = confirmacion, publicacion = Sys.time(),
                     filas = vapply(x, nrow, integer(1)),
                     reconstruidos = length(setdiff(afectados, retirados)),
                     retirados = length(retirados), indice = indice, firma = .firma(x))
  publicar(x, ruta)
  .rotar_respaldos(ruta)
  .registrar("Publicado. Reconstruidos ", x$metadata$reconstruidos, ", retirados ",
             x$metadata$retirados)
  invisible(x$metadata)
}

# Solo se ejecuta con Rscript. Con source() quedan disponibles las funciones
if (sys.nframe() == 0L) ejecutar(completo = "--completo" %in% commandArgs(trailingOnly = TRUE))
