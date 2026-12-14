for (r in list.files("ETL", full.names = TRUE)) source(r)
source("tests/datos.R")
n <- 1000L
f <- datos(Sys.Date())
f$pedidos <- f$pedidos[rep(1L, n), ]
f$lineas <- f$lineas[rep(1L, n), ]
f$pedidos$PdcCod <- f$lineas$PdcCod <- sprintf("%02d", seq_len(n))
ruta <- tempfile()
leer <- function(corte) f
print(system.time(ejecutar("initial", ruta, leer)))
f$lineas$PdcCan[n] <- "8"
print(system.time(m <- ejecutar("incremental", ruta, leer)))
stopifnot(m$reconstruidos == 1L)
completo <- ejecutar("full", tempfile(), leer)
stopifnot(identical(m$firma, completo$firma))
cat(n, "pedidos, bytes", file.size(ruta), "\n")
