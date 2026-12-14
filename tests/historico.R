for (r in list.files("ETL", full.names = TRUE)) source(r)
source("tests/datos.R")
ruta <- tempfile(fileext = ".rds")
falla <- function(expr) stopifnot(inherits(try(force(expr), silent = TRUE), "try-error"))
m <- ejecutar("initial", ruta, datos)
x <- readRDS(ruta)
validar(x)
stopifnot(all(x$pedidos$kg == 140), all(x$pedidos$valor == 10), nrow(x$margenes) == 1)
falla(ejecutar("initial", ruta, datos))
falla(ejecutar("full", ruta, function(corte) stop("error")))
falla(ejecutar("full", ruta, datos, escribir = function(x, ruta) saveRDS(NULL, ruta)))
dir.create(paste0(ruta, ".lock"))
falla(ejecutar("full", ruta, datos))
unlink(paste0(ruta, ".lock"), recursive = TRUE)
stopifnot(identical(x, readRDS(ruta)))
m2 <- ejecutar("full", ruta, datos)
stopifnot(identical(m$firma, m2$firma), identical(x, readRDS(paste0(ruta, ".bak-", m2$id))))
cat("Histórico OK\n")

# Recorrer las consultas reales con un adaptador SQL simulado de solo lectura.
d <- datos(Sys.Date())
tablas <- c(d$catalogos[c("personas", "clientes", "ciudades", "paises", "puertos", "marcas", "productos",
                         "negocios", "unidades", "preparaciones", "pagos")],
            list(data.frame(MCCod = character(), MCNom = character()), data.frame(MCCod = "1", MCNom = "N"),
                 data.frame(CiaCod = "10", OffLisFec = "2020-01-01", OffLisSec = "1", OffLisSac = "10",
                            OffLisCal = "A", OffLisEmb = "E", OffLisPre = "P", OffLisNot = "N"),
                 d$pedidos, d$lineas), d$ciclo)
i <- 0L
consulta <- function(bd, sql) {
  stopifnot(bd == "syscafe", startsWith(sql, "SELECT "))
  stopifnot(!grepl("20000", sql, fixed = TRUE))
  i <<- i + 1L
  tablas[[i]]
}
cargar <- function(tabla, ...) if (tabla == "CRMINDICADORES") d$mercado else d$pyg
Sys.unsetenv(c("FICHA_NOMCOM", "CRM_PYG_LOTE_RDS", "CRM_PYG_LOTE_XLSX"))
if (!file.exists("/home/compartido/data/PyGLote/pyglote_historico.rds")) {
  ejecutar("initial", tempfile(), function(corte) extraer(corte, consulta, cargar))
  stopifnot(i == length(tablas))
  cat("Consultas simuladas OK\n")
}
