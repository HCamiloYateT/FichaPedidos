source("DataPrep.R")
# El lote histórico contiene una cadena que impide la conversión de toda la columna.
historico <- data.frame(CiaCod = "10", PdcCod = c("01", "02"), PdcLin = "1",
                        fp_env_ce = c("2026-01-01T10:30:00.123", "pendiente|sin confirmar"),
                        fp_env_fa = c("2026-01-02", NA_character_), fp_mp = c("2026-01-03", ""))
historico$CEFecEnvCe <- historico$fecha_envio_confirmacion <- historico$fp_env_ce
historico$CEFecEnvFa <- historico$fecha_envio_documentos <- historico$fp_env_fa
historico$CEPdcMPFec <- historico$fp_mp
puntual <- historico[1, ]
for (campo in grep("fec", names(puntual), value = TRUE, ignore.case = TRUE)) {
  puntual[[campo]] <- as.Date(puntual[[campo]])
}

# Usar el SELECT del ETL con transporte simulado y control de conteo.
leer_lote <- function(lote) {
  leer <- function(sql) {
    if (!grepl(" FROM EXPCUAEM ", sql, fixed = TRUE)) return(data.frame())
    for (alias in c("fp_env_ce", "fp_env_fa", "fp_mp")) stopifnot(grepl(paste("AS", alias), sql))
    consultar("syscafe", sql, function(bd, sentencia) {
      if (startsWith(sentencia, "SELECT COUNT_BIG")) return(data.frame(total = nrow(lote)))
      lote
    })
  }
  leer_hechos("1 = 1", leer, "20260105")$ciclo$embarques
}
a <- leer_lote(historico)
b <- leer_lote(puntual)
stopifnot(!any(startsWith(names(a), "fp_")), identical(a$fecha_envio_confirmacion, historico$fp_env_ce),
          identical(a$fecha_envio_documentos, historico$fp_env_fa), identical(a$CEPdcMPFec, historico$fp_mp),
          identical(.dp_fecha_ciclo(a$CEFecEnvCe), as.Date(c("2026-01-01", NA))))
comparar_puntual(a[1, ], b, "embarques")
puntual$fp_env_ce <- "2026-01-01T10:30:00.124"
error <- tryCatch(comparar_puntual(a[1, ], leer_lote(puntual), "embarques", invisible), error = conditionMessage)
stopifnot(grepl("CEFecEnvCe", error), grepl("fecha_envio_confirmacion", error))
stopifnot(nrow(leer_lote(historico[0, ])) == 0L)
cat("Fechas de embarques OK\n")
