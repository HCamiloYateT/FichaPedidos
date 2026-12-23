# Reglas, incremental y publicación, sin conexión a bases.
# Desde la raíz: Rscript tests/prueba_etl.R
Sys.setenv(PEDIDOS_DIR_BASE = getwd())
source("scripts/01_etl.R", encoding = "UTF-8")
source("scripts/02_validate.R", encoding = "UTF-8")
source("tests/datos.R", encoding = "UTF-8")
.registrar <- function(...) invisible(NULL)

# Simulación ----
dia <- as.Date("2026-06-01")
error_de <- function(expr) tryCatch({ force(expr); "" }, error = conditionMessage)
# Cada barrido y cada relectura toma el siguiente estado. El último se repite
correr <- function(ruta, barridos, puntuales = list(), corte = dia, completo = FALSE) {
  cuenta <- c(barridos = 0L, puntuales = 0L)
  tomar <- function(tipo, estados) {
    cuenta[[tipo]] <<- cuenta[[tipo]] + 1L
    estados[[min(cuenta[[tipo]], length(estados))]]
  }
  m <- ejecutar(completo, ruta, corte,
                leer = function(corte) fuentes_de(tomar("barridos", barridos), corte),
                releer = function(ids, corte) fuentes_de(tomar("puntuales", puntuales), corte, ids))
  invisible(c(m, list(cuenta = cuenta)))
}
tablas_de <- function(ruta) { x <- readRDS(ruta); x$metadata <- NULL; x }
igual_a_completo <- function(ruta, s, corte = dia) {
  otra <- file.path(tempfile(), "Pedidos.rds")
  correr(otra, list(s), corte = corte)
  stopifnot(identical(tablas_de(ruta), tablas_de(otra)))
}
carpeta <- tempfile()
ruta <- file.path(carpeta, "Pedidos.rds")
s <- datos_syscafe()

# Reglas de negocio ----
m <- correr(ruta, list(s))
x <- readRDS(ruta)
stopifnot(
  m$modo == "completo", identical(x$pedidos$pedido_id, c("10-1", "10-100000", "10-2")),
  # Se conservan todas las columnas de cada fuente
  all(names(s$EXPCUALO) %in% names(x$lotes)), all(names(s$EXPPEDI1) %in% names(x$lineas)),
  all(names(s$FCTFACNA) %in% names(x$facturas_nacionales)),
  all(names(s$TESHCARE) %in% names(x$cartera)),
  # 1753-01-01 y textos vacíos son ausentes; las eñes sobreviven
  is.na(x$pedidos$fecha_cierre_comercial[2]), identical(x$pedidos$PdcObs, c("ñandú", NA, NA)),
  !any(grepl("^1753", unlist(lapply(x$pedidos, as.character)))),
  sum(!is.na(x$embarques$fecha_envio_documentos)) == 1L,
  # Las medidas no se subestiman y la unidad cae a la cabecera
  identical(x$pedidos$kg, c(140, NA, 214.5)), identical(x$pedidos$sacos, c(2, NA, NA)),
  identical(x$pedidos$diferencial_venta, c(-5, NA, NA)),
  # Cartera: solo cortes cerrados. Un lote puede estar en dos facturas y en dos pedidos
  max(x$cartera$fecha_corte_cartera) == dia - 1L,
  sum(x$facturas_exterior_lotes$lote == "500") == 2L,
  setequal(x$lotes$pedido_id[x$lotes$lote == "500"], c("10-1", "10-2")),
  # Una fecha programable puede superar el corte
  all(x$embarques$fecha_buque > dia), all(x$eventos$pedido_id %in% x$pedidos$pedido_id)
)
h <- buscar_hallazgos(x)
stopifnot(h$activos_sin_lineas$pedido_id == "10-100000", h$lote_nal_sin_asignar$lote == "777",
          nrow(h$lote_ext_sin_asignar) == 0L, h$anuladas_ext_con_saldo$factura == "71",
          nrow(h$exterior_sin_lotes) == 0L, nrow(h$reserva_repetida) == 0L)
cat("Reglas de negocio OK\n")

# Incremental igual a completo ----
m <- correr(ruta, list(s))
stopifnot(m$id == x$metadata$id, m$cuenta[["barridos"]] == 1L)
desordenada <- s
desordenada$EXPPEDI1 <- rev(s$EXPPEDI1[3:1, ])
stopifnot(correr(ruta, list(desordenada))$id == x$metadata$id)

cambios <- list(
  cantidad       = function(s) { s$EXPPEDI1$PdcCan[1] <- 9; s },
  estado_lote    = function(s) { s$EXPCUALO$CLLotEst[1] <- "I"; s },
  embarque_nuevo = function(s) { s$EXPCUAEM <- rbind(s$EXPCUAEM, transform(s$EXPCUAEM[1, ],
                                 CECns = 10, CEPdcResNr = "R3")); s },
  anulacion      = function(s) { s$FCTFACCA$FctFecAnu[1] <- s$FCTFACCA$FctFec[1]; s },
  linea_nueva    = function(s) { s$EXPPEDI1 <- rbind(s$EXPPEDI1, transform(s$EXPPEDI1[1, ],
                                 PdcLin = 2)); s },
  pedido_nuevo   = function(s) { s$EXPPEDID <- rbind(s$EXPPEDID, transform(s$EXPPEDID[1, ],
                                 PdcCod = 4)); s },
  baja           = function(s) { s$EXPPEDID <- s$EXPPEDID[s$EXPPEDID$PdcCod != 4, ]; s }
)
for (caso in names(cambios)) {
  s <- cambios[[caso]](s)
  m <- correr(ruta, list(s))
  igual_a_completo(ruta, s)
  stopifnot(m$modo == "incremental", m$cuenta[["barridos"]] == 2L, m$cuenta[["puntuales"]] == 0L,
            m$reconstruidos == if (caso == "baja") 0L else 1L, m$retirados == (caso == "baja"))
}
s$NUNIMEDI$UMeFac[1] <- 60
m <- correr(ruta, list(s))
igual_a_completo(ruta, s)
# El cambio de día cierra el corte de cartera de ayer
m <- correr(ruta, list(s), corte = dia + 1L)
igual_a_completo(ruta, s, dia + 1L)
stopifnot(m$filas[["cartera"]] == 3L, m$reconstruidos == 1L)
dia <- dia + 1L
cat("Incremental igual a completo OK\n")

# Cambios entre lecturas ----
con <- function(s, valor, fila = 1L) { s$EXPCUAEM$CECns[fila] <- valor; s }
rechaza <- function(patron, ...) {
  antes <- tools::md5sum(ruta)
  mensaje <- error_de(correr(ruta, ...))
  if (!grepl(patron, mensaje)) stop("Se esperaba '", patron, "' y se obtuvo: ", mensaje)
  stopifnot(identical(antes, tools::md5sum(ruta)))
}
# Cambia entre barridos y la verificación confirma el segundo
m <- correr(ruta, list(con(s, 20), con(s, 21)), list(con(s, 21)))
stopifnot(m$cuenta[["puntuales"]] == 1L)
igual_a_completo(ruta, con(s, 21))
# Vuelve a cambiar y dos lecturas puntuales seguidas coinciden
m <- correr(ruta, list(con(s, 30), con(s, 31)), list(con(s, 32)))
stopifnot(m$cuenta[["puntuales"]] == 2L)
igual_a_completo(ruta, con(s, 32))
s <- con(s, 32)
# Nunca se estabiliza
rechaza("Persiste el conflicto en embarques \\(CECns\\)", list(con(s, 40), con(s, 41)),
        list(con(s, 42), con(s, 43)))
# Un pedido ajeno que cambia en el segundo barrido espera a la próxima ejecución
ajeno <- con(s, 50)
ajeno$EXPPEDI1$PdcCan[2] <- 99
m <- correr(ruta, list(con(s, 50), ajeno))
stopifnot(m$reconstruidos == 1L, m$cuenta[["puntuales"]] == 0L)
igual_a_completo(ruta, con(s, 50))
m <- correr(ruta, list(ajeno))
igual_a_completo(ruta, ajeno)
s <- ajeno
# Una fecha de texto convertida solo en la relectura no es un cambio
s$EXPPEDID$PdcFecTxt <- c("2026-01-05 10:30:00", "2026-01-06", "sin fecha")
rechaza("pedidos: columna nueva PdcFecTxt", list(s))
correr(ruta, list(s), completo = TRUE)
correr(ruta, list(con(s, 60), con(s, 61)), list(con(s, 61)))
s <- con(s, 61)
cat("Cambios entre lecturas OK\n")

# Fallos que conservan el corte ----
otra <- s
otra$EXPPEDI1$PdcCan <- as.character(otra$EXPPEDI1$PdcCan)
rechaza("PdcCan pasó de numeric a character", list(otra))
otra <- s
otra$EXPCUALO$CLPdcLin[1] <- 77
rechaza("Filas sin línea de pedido en lotes", list(otra))
otra <- con(s, 70)
otra$NUNIMEDI$UMeFac[1] <- 61
rechaza("catálogos cambiaron", list(con(s, 70), otra))
otra <- s
otra$EXPPEDID <- rbind(s$EXPPEDID, transform(s$EXPPEDID[1, ], PdcCod = 5))
rechaza("apareció o desapareció", list(otra, s))
rechaza("no puede retroceder", list(s), corte = dia - 5L)
bloqueo <- filelock::lock(paste0(ruta, ".lock"), timeout = 0)
salida <- system2(file.path(R.home("bin"), "Rscript"), c("-e", shQuote(sprintf(
  "cat(is.null(filelock::lock('%s.lock', timeout = 0)))", ruta))), stdout = TRUE)
invisible(filelock::unlock(bloqueo))
stopifnot(salida == "TRUE", !length(list.files(carpeta, "^[.]pedidos-", all.files = TRUE)))
dañado <- readRDS(ruta)
dañado$pedidos$kg[1] <- 1
stopifnot(grepl("firma distinta", error_de(validar(dañado))))
cat("Fallos que conservan el corte OK\n")

# Respaldos ----
respaldos <- list.files(file.path(carpeta, "respaldos"), full.names = TRUE)
stopifnot(length(respaldos) > 5L)
invisible(lapply(respaldos, function(r) validar(readRDS(r))))
viejo <- file.path(carpeta, "respaldos", "Pedidos_20200101T000000.000-1.rds")
ajeno <- file.path(carpeta, "respaldos", "nota.rds")
stopifnot(file.copy(ruta, c(viejo, ajeno)))
.rotar_respaldos(ruta)
stopifnot(!file.exists(viejo), file.exists(ajeno), all(file.exists(respaldos)))
cat("Respaldos OK\n")
