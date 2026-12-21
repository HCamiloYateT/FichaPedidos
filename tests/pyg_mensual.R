source("DataPrep.R")
dia <- as.Date("2026-12-16")
archivo <- tempfile()
ruta <- tempfile()
Sys.setenv(CRM_PYG_LOTE_RDS = archivo, DB_NAME = "a")
saveRDS(data.frame(x = 1), archivo)
m <- mensual_pyg(ruta, dia, "incremental", message)
nuevo <- data.frame(x = 1:20)
saveRDS(nuevo, archivo)
stopifnot(identical(m$obtener(NULL)$pyg, nuevo))
m$guardar()
Sys.setenv(DB_NAME = "b")
stopifnot(identical(m$obtener(NULL)$pyg, nuevo))
cache <- mensual_pyg(ruta, dia, "incremental", message)
stopifnot(identical(cache$obtener(NULL)$pyg, nuevo))
saveRDS(data.frame(x = 1:100), archivo)
stopifnot(inherits(try(cache$verificar(), silent = TRUE), "try-error"))
source("tests/datos.R")
f <- datos(dia)
saveRDS(f$pyg, archivo)
extraer <- function(corte, obtener_pyg, solo_comunes = FALSE) {
  f$pyg <- obtener_pyg(NULL)$pyg
  f
}
anterior <- ejecutar("initial", ruta, corte = dia)
f$lineas$PdcCan[1] <- "7"
escribir <- function(x, tmp) {
  saveRDS(x, tmp)
  saveRDS(nuevo, archivo)
}
fallo <- try(ejecutar("incremental", ruta, corte = dia, escribir = escribir, selectiva = FALSE), silent = TRUE)
stopifnot(inherits(fallo, "try-error"), grepl("primer acceso", fallo), identical(readRDS(ruta)$metadata, anterior))
message("PyG mensual OK")
