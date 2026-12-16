source("DataPrep.R")
source("tests/datos.R")
ruta <- tempfile()
dia <- as.Date("2026-12-14")
anterior <- getOption("FichaPedidos.medir")
leer <- function(corte) {
  consultar("syscafe", "SELECT * FROM EXPPEDID WHERE codigo = 'privado'", function(bd, sql) data.frame(total = 1L))
  datos(corte)
}
ejecutar("initial", ruta, leer, dia)
ejecutar("incremental", ruta, leer, dia + 2)
stopifnot(identical(getOption("FichaPedidos.medir"), anterior))
log <- readLines(paste0(ruta, ".", format(Sys.Date(), "%Y%m%d"), ".log"))
stopifnot(sum(grepl("consulta .*EXPPEDID .*lectura.* cpu ", log)) == 3,
          sum(grepl("consulta .*EXPPEDID .*conteo.* cpu ", log)) == 3,
          any(grepl("cambio de día TRUE", log)), !any(grepl("privado", log)))
fallo <- try(ejecutar("incremental", ruta, function(...) stop("fallo"), dia + 2), silent = TRUE)
stopifnot(inherits(fallo, "try-error"), identical(getOption("FichaPedidos.medir"), anterior))
message("Medición OK")
