source("DataPrep.R")
source("tests/datos.R")
dia <- as.Date("2026-01-01")
probar <- function(persistente) {
  ruta <- tempfile()
  base <- datos(dia)
  lote <- function(n) {
    f <- base
    e <- f$ciclo$embarques[rep(1, n), ]
    e$consecutivo <- as.character(seq_len(n))
    f$ciclo$embarques <- e
    f
  }
  previo <- ejecutar("initial", ruta, datos, dia)
  completas <- puntuales <- 0L
  extraer_sim <- function(corte, obtener_pyg, solo_comunes = FALSE) {
    if (!solo_comunes) completas <<- completas + 1L
    lote(if (completas == 1L || persistente) 64L else 66L)
  }
  environment(ejecutar) <- environment()
  extraer <- extraer_sim
  verificar <- function(corte, cabecera) {
    puntuales <<- puntuales + 1L
    f <- lote(66L)
    f$pedidos <- cabecera
    f$lineas <- f$lineas[id(f$lineas) %in% id(cabecera), , drop = FALSE]
    f
  }
  m <- try(ejecutar("incremental", ruta, corte = dia, releer = verificar), silent = TRUE)
  stopifnot(completas == 2L, puntuales == 2L)
  if (persistente) {
    stopifnot(inherits(m, "try-error"), identical(readRDS(ruta)$metadata, previo))
  } else {
    ref <- ejecutar("full", tempfile(), function(corte) lote(66L), dia)
    stopifnot(identical(m$firma, ref$firma), m$filas[["embarques"]] == 66L)
  }
}
probar(FALSE)
probar(TRUE)
message("Reconfirmación 64/66 OK")
