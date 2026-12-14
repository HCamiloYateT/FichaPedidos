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
resuelto <- resolver_pedidos(primera, segunda, id(segunda$pedidos)[1], dia,
                              function(corte, cabecera) releer_pedido(corte, cabecera, consulta))
stopifnot(i == 8L, resuelto$pedidos$PdcEst[1] == "C")

# Tres conflictos de embarques y un cuarto pedido ajeno al cambio.
base <- datos(dia)
base$pedidos <- base$pedidos[c(1, 2, 1, 2), ]
base$lineas <- base$lineas[c(1, 2, 1, 2), ]
base$pedidos$PdcCod <- base$lineas$PdcCod <- c("01", "02", "03", "04")
base$ciclo$embarques <- base$ciclo$embarques[rep(1, 4), ]
base$ciclo$embarques$PdcCod <- base$pedidos$PdcCod
ejecutar("full", ruta, function(corte) base, dia)
anterior <- readRDS(ruta)
primera <- base
primera$ciclo$embarques$consecutivo[1:3] <- "2"
segunda <- primera
segunda$ciclo$embarques$consecutivo[1:3] <- "3"
segunda$ciclo$embarques <- segunda$ciclo$embarques[-2, ]
segunda$ciclo$embarques$consecutivo[3] <- "9"
revisar <- function(corte, cabecera) {
  stopifnot(identical(cabecera$PdcCod, c("01", "02", "03")))
  filtrar <- function(d) d[d$PdcCod != "04", , drop = FALSE]
  tablas <- c(list(cabecera, filtrar(segunda$lineas)), lapply(segunda$ciclo, filtrar))
  i <- 0L
  releer_pedido(corte, cabecera, function(bd, sql) {
    i <<- i + 1L
    stopifnot(grepl(" OR ", sql), grepl("pd.PdcCod = '03'", sql), !grepl("pd.PdcCod = '04'", sql))
    tablas[[i]]
  })
}
error <- try(intentar(function(corte, cabecera) {
  d <- revisar(corte, cabecera)
  d$ciclo$embarques$consecutivo[1] <- "7"
  d
}), silent = TRUE)
stopifnot(inherits(error, "try-error"), identical(anterior, readRDS(ruta)))
m <- intentar(revisar)
stopifnot(m$filas[["embarques"]] == 3L, m$reconstruidos == 3L)
segunda$ciclo$embarques$consecutivo[3] <- "1"
equivale(segunda)
cat("Tres conflictos de embarques OK\n")
