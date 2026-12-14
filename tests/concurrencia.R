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

# La cabecera cambia dos veces. Una tercera consulta restringida confirma la última versión.
primera <- b
primera$pedidos$PdcEst[1] <- "B"
segunda <- primera
segunda$pedidos$PdcEst[1] <- "C"
puntual <- function(corte, cabecera) {
  stopifnot(nrow(cabecera) == 1L, cabecera$PdcCod == "01")
  list(pedidos = cabecera, lineas = segunda$lineas[1, ], ciclo = segunda$ciclo)
}
intentar <- function(releer) {
  i <- 0L
  ejecutar("incremental", ruta, function(corte) {
    i <<- i + 1L
    if (i == 1L) primera else segunda
  }, dia, releer = releer)
}
error <- try(intentar(function(corte, cabecera) {
  x <- puntual(corte, cabecera)
  x$ciclo$lotes$kg_despacho <- "99"
  x
}), silent = TRUE)
stopifnot(inherits(error, "try-error"), identical(anterior, readRDS(ruta)))
intentar(puntual)
equivale(segunda)
cat("Relectura puntual OK\n")

# Simulación del SQL con las ocho consultas restringidas y precisión de columna diferente.
muestra <- puntual(dia, segunda$pedidos[1, ])
tablas <- c(muestra[c("pedidos", "lineas")], muestra$ciclo)
tablas$lineas$PdcCan <- 7
segunda$lineas$PdcCan[1] <- "7.000"
i <- 0L
consulta <- function(bd, sql) {
  i <<- i + 1L
  stopifnot(grepl("pd.CiaCod = '10' AND pd.PdcCod = '01'", sql, fixed = TRUE))
  tablas[[i]]
}
resuelto <- resolver_cabecera(primera, segunda, id(segunda$pedidos)[1], dia,
                              function(corte, cabecera) releer_pedido(corte, cabecera, consulta))
stopifnot(i == 8L, resuelto$pedidos$PdcEst[1] == "C")
