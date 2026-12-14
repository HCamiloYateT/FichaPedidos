source("DataPrep.R")
source("tests/datos.R")
dia <- as.Date("2026-01-01")
ruta <- tempfile()
archivo <- tempfile()
Sys.setenv(CRM_PYG_LOTE_RDS = archivo)
f <- datos(dia)
f$origen <- "RDS"
saveRDS(f$pyg, archivo)
lecturas <- comunes <- mensuales <- 0L
original <- leer_pyg
leer_pyg <- function(...) {
  mensuales <<- mensuales + 1L
  original(...)
}
extraer <- function(corte, obtener_pyg, solo_comunes = FALSE) {
  if (solo_comunes) comunes <<- comunes + 1L else lecturas <<- lecturas + 1L
  f$pyg <- obtener_pyg(NULL)$pyg
  f
}
puntual <- function(corte, cabecera) {
  seleccionar <- function(d) d[id(d) %in% id(cabecera), , drop = FALSE]
  list(pedidos = cabecera, lineas = seleccionar(f$lineas), ciclo = lapply(f$ciclo, seleccionar))
}
ejecutar("initial", ruta, corte = dia)
f$lineas$PdcCan[1] <- "7"
x <- ejecutar("incremental", ruta, corte = dia, releer = puntual)
ref <- ejecutar("full", tempfile(), function(corte) f, dia)
stopifnot(identical(x$firma, ref$firma), lecturas == 2, comunes == 1, mensuales == 1)
ejecutar("incremental", ruta, corte = dia, refrescar_pyg = TRUE)
stopifnot(mensuales == 2)
f$lineas$PdcCan[1] <- "8"
malo <- function(...) {
  d <- puntual(...)
  d$lineas$PdcCan[1] <- "9"
  d
}
fallo <- try(ejecutar("incremental", ruta, corte = dia, releer = malo), silent = TRUE)
stopifnot(inherits(fallo, "try-error"), readRDS(ruta)$metadata$id == x$id)
ejecutar("incremental", ruta, corte = dia, selectiva = FALSE)
stopifnot(lecturas == 6, mensuales == 2)
nuevo <- mensual_pyg(ruta, dia + 31, "incremental", message)$obtener(NULL)
stopifnot(mensuales == 3)
saveRDS(f$pyg, archivo, compress = FALSE)
actual <- mensual_pyg(ruta, dia, "incremental", message)$obtener(NULL)
stopifnot(mensuales == 4, identical(actual, nuevo))
message("Optimización OK")
