source("DataPrep.R")
Sys.setenv(TZ = "America/Bogota")
bruto <- data.frame(CiaCod = "10", PdcCod = c("001", "002"), importe = c(1.1, 0.000001),
                    instante = as.POSIXct(c("2026-01-01 00:00:00", "2026-01-02 09:00:00")))
completa <- .dp_resultado_sql(function(...) bruto, "")
esperado <- completa[1, , drop = FALSE]
puntual <- releer_pedido(Sys.Date(), esperado, function(...) bruto[1, , drop = FALSE])$pedidos
stopifnot(esperado$importe != puntual$importe)
esperado$instante <- "2026-01-01 00:00:00"
comparar_puntual(esperado, puntual, "pedidos")
rechazar <- function(d, campo) {
  log <- character()
  error <- tryCatch(comparar_puntual(esperado, d, "pedidos", function(x) log <<- x), error = conditionMessage)
  stopifnot(is.character(error), identical(log, error), grepl(campo, log), !grepl("001", log))
}
d <- puntual
d$importe <- "1.1000000000000003"
rechazar(d, "importe")
d <- puntual
d$PdcCod <- "1"
rechazar(d, "PdcCod")
d <- puntual
d$instante <- "2026-01-01 00:00:01"
rechazar(d, "instante")
rechazar(puntual[0, ], "Filas")
cat("Precisión y diagnóstico OK\n")
