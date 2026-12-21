source("DataPrep.R")
source("tests/datos.R")
dia <- as.Date("2026-12-16")
probar <- function(caso) {
  ruta <- tempfile()
  lote <- function(i) {
    f <- datos(dia)
    f$pedidos <- transform(f$pedidos, PdcAsgCaf = as.character(i), PdcAsgDol = as.character(i * 2),
                           PdcFecCmp = as.character(dia - i), PdcCafCmp = as.character(i * 3))
    f
  }
  anterior <- ejecutar("initial", ruta, function(corte) lote(1), dia)
  barridos <- puntuales <- 0L
  extraer <- function(corte, obtener_pyg, solo_comunes = FALSE) {
    barridos <<- barridos + 1L
    lote(barridos + 1L)
  }
  releer_fuente <- function(corte, fuente) {
    stopifnot(fuente == "pedidos")
    p <- lote(4)$pedidos
    if (caso == "ajeno") p$CliNit[1] <- "B"
    p
  }
  environment(actualizar_cabeceras) <- environment()
  environment(ejecutar) <- environment()
  verificar <- function(corte, cabecera) {
    puntuales <<- puntuales + 1L
    f <- lote(if (caso == "inestable" && puntuales == 2L) 5 else 4)
    if (caso == "lineas" && puntuales == 2L) f$lineas$PdcCan[1] <- "8"
    f
  }
  m <- try(ejecutar("incremental", ruta, corte = dia, releer = verificar, selectiva = FALSE), silent = TRUE)
  if (caso == "estable") {
    ref <- ejecutar("full", tempfile(), function(corte) lote(4), dia)
    stopifnot(identical(m$firma, ref$firma), barridos == 2L, puntuales == 2L)
  } else stopifnot(inherits(m, "try-error"), identical(readRDS(ruta)$metadata, anterior))
}
for (caso in c("estable", "inestable", "ajeno", "lineas")) probar(caso)
message("Cabeceras OK")
