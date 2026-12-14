source("DataPrep.R")
source("tests/datos.R")
dia <- as.Date("2026-01-01")
probar <- function(inestable) {
  ruta <- tempfile()
  lote <- function(valor) {
    f <- datos(dia)
    f$ciclo$facturas_exterior$FctSalXObl <- as.character(valor)
    f
  }
  previo <- ejecutar("initial", ruta, function(corte) lote(1), dia)
  barridos <- puntuales <- 0L
  extraer <- function(corte, obtener_pyg, solo_comunes = FALSE) {
    barridos <<- barridos + 1L
    lote(barridos + 1L)
  }
  releer_facturas <- function(corte) lote(4)$ciclo$facturas_exterior
  environment(actualizar_facturas) <- environment()
  environment(ejecutar) <- environment()
  verificar <- function(corte, cabecera) {
    puntuales <<- puntuales + 1L
    f <- lote(if (inestable && puntuales > 1L) 5 else 4)
    f$pedidos <- cabecera
    f$lineas <- f$lineas[1, , drop = FALSE]
    f
  }
  m <- try(ejecutar("incremental", ruta, corte = dia, releer = verificar, selectiva = FALSE), silent = TRUE)
  stopifnot(barridos == 2L, puntuales == 2L)
  if (inestable) {
    stopifnot(inherits(m, "try-error"), identical(readRDS(ruta)$metadata, previo))
  } else {
    ref <- ejecutar("full", tempfile(), function(corte) lote(4), dia)
    stopifnot(identical(m$firma, ref$firma))
  }
}
probar(FALSE)
probar(TRUE)
cat("Saldo exterior OK\n")
consultas <- character()
releer_facturas(dia, function(bd, sql) {
  consultas <<- c(consultas, sql)
  data.frame(FctSalXObl = 1)
}) -> muestra
stopifnot(length(consultas) == 1L, grepl("FROM FCTFACCA h WHERE", consultas),
          grepl("20260102", consultas), muestra$FctSalXObl == "1")
f <- datos(dia)
f$ciclo$facturas_exterior$FctSalXObl <- "10"
otro <- function(corte) transform(f$ciclo$facturas_exterior, saldo = "20")
fallo <- try(actualizar_facturas(f, id(f$pedidos), dia, otro), silent = TRUE)
stopifnot(inherits(fallo, "try-error"))
