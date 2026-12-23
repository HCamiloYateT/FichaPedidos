# Ejecuta las consultas del ETL en SQLite y las compara con su equivalente en R.
# Solo se traducen CONVERT y COUNT_BIG: uniones y filtros son los que van a SysCafe.
# Desde la raíz: Rscript tests/prueba_sql.R (requiere RSQLite)
Sys.setenv(PEDIDOS_DIR_BASE = getwd())
source("scripts/01_etl.R", encoding = "UTF-8")
source("tests/datos.R", encoding = "UTF-8")
.registrar <- function(...) invisible(NULL)
dia <- as.Date("2026-06-01")

# La conexión vive en memoria mientras exista la función devuelta
motor <- function(s) {
  con <- DBI::dbConnect(RSQLite::SQLite(), ":memory:")
  for (tabla in names(s)) DBI::dbWriteTable(con, tabla, .estabilizar(s[[tabla]]))
  function(sql) {
    stopifnot(startsWith(sql, "SELECT "))
    sql <- gsub("CONVERT\\(date, '(\\d{4})(\\d{2})(\\d{2})', 112\\)", "'\\1-\\2-\\3'", sql)
    sql <- gsub("CONVERT\\(nvarchar\\(max\\), ([.A-Za-z]+), 126\\)", "\\1", sql)
    postprocesar(DBI::dbGetQuery(con, gsub("COUNT_BIG", "COUNT", sql)))
  }
}
base <- datos_syscafe()
esperado <- transformar(fuentes_de(base, dia), dia)
comprobar <- function(consulta) {
  orden <- function(x) lapply(x, function(d) .ordenar(d[sort(names(d))]))
  stopifnot(all.equal(orden(transformar(leer_fuentes(dia, consulta), dia)), orden(esperado)))
}

# Las consultas devuelven lo mismo que la simulación, con todas las columnas ----
comprobar(motor(base))

# Filas que no pertenecen al corte ----
s <- base
otra <- function(tabla, ...) s[[tabla]] <<- rbind(s[[tabla]], transform(s[[tabla]][1, ], ...))
futuro <- as.POSIXct("2026-06-02", tz = "UTC")
otra("EXPPEDID", PdcCod = 9, PdcFecCre = futuro)
otra("EXPPEDI1", PdcCod = 9)
otra("EXPCUALO", CLPdcCod = 9)
otra("EXPCUALO", CLPdcLin = 5)
otra("FCTFACCA", FctNum = 90, FctFec = futuro)
otra("TESHCARE", PerCod = 901)
otra("TESHCARE", LinNegCod = 10000)
otra("TESHCARE", TCEFch = as.POSIXct("2026-06-01", tz = "UTC"))
comprobar(motor(s))

# Número de factura exterior repetido ----
# En otro prefijo no se puede saber a cuál pertenece el lote: se excluye el detalle, no la cabecera
s <- base
otra("FCTFACCA", FctPrf = "X")
f <- leer_fuentes(dia, motor(s))$hechos
stopifnot(nrow(f$facturas_exterior) == 3L, f$facturas_exterior_lotes$FctNum == 71)
# En otra línea del mismo pedido decide la asignación del lote
s <- base
otra("EXPPEDI1", PdcLin = 2)
otra("FCTFACCA", PdcLin = 2)
f <- leer_fuentes(dia, motor(s))$hechos$facturas_exterior_lotes
stopifnot(nrow(f) == 2L, f$linea == "1")

# La relectura trae los pedidos completos y solo esos ----
completo <- leer_fuentes(dia, motor(base))$hechos
for (ids in list("10-1", c("10-1", "10-2"))) {
  stopifnot(is.null(.diferencias(.filtrar(completo, ids), releer_pedidos(ids, dia, motor(base)))))
}
error <- tryCatch(releer_pedidos("10-1' OR 1=1", dia, motor(base)), error = conditionMessage)
stopifnot(grepl("Llave no apta", error))

# Una lectura cortada no pasa el conteo ----
cortada <- function(sql) { d <- motor(base)(sql); if (grepl("COUNT", sql)) d else head(d, 1L) }
error <- tryCatch(leer_fuentes(dia, cortada), error = conditionMessage)
stopifnot(grepl("Lectura incompleta", error))
cat("Consultas SQL OK\n")
