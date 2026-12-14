source("ETL/fuentes.R")
Sys.unsetenv("FICHA_NOMCOM")
for (tabla in c("NNOMCOM", "NMARCOM")) {
  nombre <- catalogo_comercial(function(sql) {
    stopifnot(grepl("COL_LENGTH", sql), !grepl("FROM NNOMCOM", sql))
    data.frame(catalogo = tabla)
  })
  stopifnot(identical(nombre, tabla))
}
error <- function(expr) tryCatch({ force(expr); "" }, error = conditionMessage)
stopifnot(grepl("permisos", error(catalogo_comercial(function(sql) data.frame(catalogo = NA_character_)))))
sql <- "SELECT pd.* FROM EXPPEDID pd WHERE EXISTS (SELECT 1 FROM EXPPEDI1 p WHERE p.PdcCod = pd.PdcCod)"
simular <- function(bd, sentencia) {
  if (identical(sql, sentencia)) return(data.frame(PdcCod = "01"))
  stopifnot(identical(sentencia, sub("pd.*", "COUNT_BIG(*) AS total", sql, fixed = TRUE)))
  data.frame(total = 1L)
}
stopifnot(nrow(consultar("syscafe", sql, simular)) == 1L)
fallar <- function(bd, sentencia) stop("ODBC 00000")
stopifnot(grepl("EXPPEDID | lectura] ODBC 00000", error(consultar("syscafe", sql, fallar)), fixed = TRUE))
fallar_conteo <- function(bd, sentencia) {
  if (identical(sql, sentencia)) return(data.frame(PdcCod = "01"))
  fallar(bd, sentencia)
}
stopifnot(grepl("EXPPEDID | conteo] ODBC 00000", error(consultar("syscafe", sql, fallar_conteo)), fixed = TRUE))
cat("Diagnóstico SQL OK\n")
