#!/usr/bin/env Rscript
# source() puede ser llamado desde otro script con su propio --file.
.archivo_cli <- sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE))
.directo <- !interactive() && sys.nframe() == 0L && length(.archivo_cli) > 0L

.raiz_pedidos <- function() {
  candidatos <- unlist(lapply(rev(sys.frames()), function(marco) marco$ofile), use.names = FALSE)
  if (.directo) candidatos <- .archivo_cli[1L]
  for (archivo in c(candidatos, "DataPrep.R")) {
    if (!identical(basename(archivo), "DataPrep.R") || !file.exists(archivo)) next
    raiz <- dirname(normalizePath(archivo, mustWork = TRUE))
    if (file.exists(file.path(raiz, "ETL", "publicacion.R"))) return(raiz)
  }
  stop("Abre la carpeta FichaPedidos o usa source() con la ruta completa a DataPrep.R.", call. = FALSE)
}

Sys.setenv(TZ = "America/Bogota")
.directorio_etl <- file.path(.raiz_pedidos(), "ETL")
for (.modulo in list.files(.directorio_etl, pattern = "[.]R$", full.names = TRUE)) {
  source(.modulo, local = TRUE, encoding = "UTF-8")
}

if (.directo) {
  .argumentos <- commandArgs(trailingOnly = TRUE)
  if (length(.argumentos) != 1L || !startsWith(.argumentos, "--mode=")) {
    stop("Se requiere --mode=initial, --mode=incremental o --mode=full")
  }
  ejecutar(sub("^--mode=", "", .argumentos))
}
