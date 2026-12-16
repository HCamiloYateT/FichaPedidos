source("DataPrep.R")
source("tests/datos.R")
dia <- as.Date("2026-12-16")
probar <- function(persistente) {
  ruta <- tempfile()
  base <- datos(dia)
  previo <- ejecutar("initial", ruta, datos, dia)
  f <- base
  f$ciclo$embarques$consecutivo <- "2"
  nuevas <- f$ciclo$cartera_pedidos[0, ]
  completas <- verificaciones <- relecturas <- 0L
  extraer <- function(corte, obtener_pyg, solo_comunes = FALSE) {
    if (!solo_comunes) completas <<- completas + 1L
    f
  }
  releer_fuente <- function(corte, fuente) {
    stopifnot(fuente == "cartera_pedidos")
    relecturas <<- relecturas + 1L
    if (persistente) f$ciclo$cartera_pedidos else nuevas
  }
  environment(ejecutar) <- environment()
  puntual <- function(corte, cabecera) {
    verificaciones <<- verificaciones + 1L
    f$pedidos <- cabecera
    f$lineas <- f$lineas[1, , drop = FALSE]
    f$ciclo$cartera_pedidos <- nuevas
    f
  }
  m <- try(ejecutar("incremental", ruta, corte = dia, releer = puntual), silent = TRUE)
  stopifnot(completas == 1L, verificaciones == 2L, relecturas == 1L)
  if (persistente) {
    stopifnot(inherits(m, "try-error"), identical(readRDS(ruta)$metadata, previo))
  } else {
    f$ciclo$cartera_pedidos <- nuevas
    ref <- ejecutar("full", tempfile(), function(corte) f, dia)
    stopifnot(identical(m$firma, ref$firma), m$filas[["cartera_pedidos"]] == 0L)
  }
}
probar(FALSE)
probar(TRUE)
invisible(releer_fuente(dia, "cartera_pedidos", function(bd, sql) {
  stopifnot(grepl("FROM TESHCARE", sql), grepl("20261217", sql))
  data.frame(total = 1L)
}))
message("Cartera OK")
