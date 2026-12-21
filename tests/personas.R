source("DataPrep.R")
source("tests/datos.R")
dia <- as.Date("2026-12-16")
ruta <- tempfile()
f <- datos(dia)
ejecutar("initial", ruta, datos, dia)
completas <- comunes <- puntuales <- 0L
inestable <- FALSE
extraer <- function(corte, obtener_pyg, solo_comunes = FALSE) {
  if (solo_comunes) comunes <<- comunes + 1L else completas <<- completas + 1L
  if (solo_comunes && inestable) f$catalogos$personas$PerRazSoc[1] <- "Cambio posterior"
  f
}
verificar <- function(corte, cabecera) {
  puntuales <<- puntuales + 1L
  seleccionar <- function(d) d[id(d) %in% id(cabecera), , drop = FALSE]
  list(pedidos = cabecera, lineas = seleccionar(f$lineas), ciclo = lapply(f$ciclo, seleccionar))
}
probar <- function(n) {
  m <- ejecutar("incremental", ruta, corte = dia, releer = verificar)
  ref <- ejecutar("full", tempfile(), function(corte) f, dia)
  stopifnot(identical(m$firma, ref$firma), m$reconstruidos == n)
}
f$catalogos$personas$PerRazSoc[1] <- "Nuevo nombre"
probar(0)
f$lineas$PdcCan[1] <- "7"
f$catalogos$personas$PerRazSoc[1] <- "Nombre actualizado"
probar(1)
f$catalogos$personas <- f$catalogos$personas[-1, ]
probar(0)
stopifnot(completas == 3L, comunes == 3L, puntuales == 1L)
anterior <- readRDS(ruta)
inestable <- TRUE
f$catalogos$personas$PerRazSoc[1] <- "Otra razón"
fallo <- try(probar(0), silent = TRUE)
stopifnot(inherits(fallo, "try-error"), identical(anterior, readRDS(ruta)))
message("Personas OK")
