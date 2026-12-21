source("DataPrep.R")
source("tests/datos.R")
dia <- as.Date("2026-12-16")
ruta <- tempfile()
f <- datos(dia)
base <- ejecutar("initial", ruta, datos, dia)
agregar <- function(d) transform(d, PdcEmbCan = "4", UMeEmbCod = "XX", PdcEmbKAdi = "1")
f$lineas <- agregar(f$lineas)
leer <- function(corte) f
m <- ejecutar("incremental", ruta, leer, dia)
stopifnot(identical(base, m), identical(base$firma, ejecutar("full", tempfile(), leer, dia)$firma))
f$lineas$PdcCan[1] <- "7"
extraer <- function(corte, obtener_pyg, solo_comunes = FALSE) f
llamadas <- 0L
puntual <- function(corte, cabecera) {
  llamadas <<- llamadas + 1L
  seleccionar <- function(d) d[id(d) %in% id(cabecera), , drop = FALSE]
  lineas <- seleccionar(f$lineas)
  attr(lineas, "numericas") <- c("PdcCan", "PdcEmbCan", "PdcEmbKAdi")
  stopifnot(identical(attr(lineas_contrato(lineas), "numericas"), "PdcCan"))
  list(pedidos = cabecera, lineas = lineas, ciclo = lapply(f$ciclo, seleccionar))
}
m <- ejecutar("incremental", ruta, corte = dia, releer = puntual)
ref <- ejecutar("full", tempfile(), leer, dia)
stopifnot(llamadas == 1L, m$reconstruidos == 1L, identical(m$firma, ref$firma))
f$lineas$Desconocida <- "xx"
error <- tryCatch(ejecutar("incremental", ruta, leer, dia), error = conditionMessage)
stopifnot(grepl("agregada Desconocida", error), identical(readRDS(ruta)$metadata, m))
message("EXPPEDI1 OK")
