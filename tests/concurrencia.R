source("DataPrep.R")
source("tests/datos.R")
dia <- as.Date("2026-01-01")
ruta <- tempfile()
ejecutar("initial", ruta, datos, dia)
a <- datos(dia)
a$lineas$PdcCan[1] <- "7"
b <- a
b$lineas$PdcCan[2] <- "8"
probar <- function(primera, segunda) {
  i <- 0L
  ejecutar("incremental", ruta, function(corte) {
    i <<- i + 1L
    if (i == 1L) primera else segunda
  }, dia)
}
equivale <- function(f) {
  ref <- ejecutar("full", tempfile(), function(corte) f, dia)
  stopifnot(identical(readRDS(ruta)$metadata$firma, ref$firma))
}
probar(a, b)
equivale(a)
probar(b, b)
equivale(b)
anterior <- readRDS(ruta)
rechazar <- function(primera, segunda, fuente) {
  mensaje <- tryCatch(probar(primera, segunda), error = conditionMessage)
  stopifnot(is.character(mensaje), grepl(fuente, mensaje), identical(anterior, readRDS(ruta)))
}
candidato <- b
candidato$lineas$PdcCan[1] <- "9"
otro <- candidato
otro$ciclo$lotes$kg_despacho <- "42"
rechazar(candidato, otro, "lotes")
otro <- candidato
otro$catalogos$unidades$UMeFac <- "60"
rechazar(candidato, otro, "unidades")
sin_segundo <- b
sin_segundo$pedidos <- b$pedidos[1, ]
sin_segundo$lineas <- b$lineas[1, ]
rechazar(sin_segundo, b, "pedidos")
cat("Confirmación concurrente OK\n")
