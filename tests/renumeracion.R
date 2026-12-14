source("DataPrep.R")
source("tests/datos.R")
dia <- as.Date("2026-01-01")
n <- 1976L
f <- datos(dia)
expandir <- function(d) {
  d <- d[rep(1L, n), ]
  d$PdcCod <- sprintf("%02d", seq_len(n))
  d
}
f$pedidos <- expandir(f$pedidos)
f$lineas <- expandir(f$lineas)
e <- expandir(f$ciclo$embarques)
e$CECns <- e$consecutivo <- e$PdcCod
e$CEFacPag <- "Pendiente"
f$ciclo$embarques <- e
ruta <- tempfile()
ejecutar("initial", ruta, function(corte) f, dia)
i <- seq_len(1972L)
e$CECns[i] <- e$consecutivo[i] <- as.character(i + 1L)
e$CEFacPag[1:12] <- "Total"
f$ciclo$embarques <- e
f$lineas$PdcCan[1973:1976] <- "8"
lecturas <- 0L
extraer <- function(corte, obtener_pyg, solo_comunes = FALSE) {
  if (!solo_comunes) lecturas <<- lecturas + 1L
  f
}
puntual <- function(corte, cabecera) {
  stopifnot(nrow(cabecera) == n)
  f
}
m <- ejecutar("incremental", ruta, corte = dia, releer = puntual)
ref <- ejecutar("full", tempfile(), function(corte) f, dia)
stopifnot(lecturas == 1L, m$reconstruidos == n, identical(m$firma, ref$firma))
d <- f$pedidos
d$CiaCod[n] <- "20"
sql <- predicado_pedidos(d)
stopifnot(grepl("pd.CiaCod = '20' AND pd.PdcCod IN ('1976')", sql, fixed = TRUE),
          grepl("IN ('01','02'", sql, fixed = TRUE))
d$PdcCod[n] <- "invalido'"
stopifnot(inherits(try(predicado_pedidos(d), silent = TRUE), "try-error"))
message("Renumeración masiva OK")
