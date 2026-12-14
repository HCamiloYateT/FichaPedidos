#!/usr/bin/env Rscript
archivo <- sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)[1])
raiz <- dirname(normalizePath(archivo, mustWork = TRUE))
Sys.setenv(TZ = "America/Bogota")
for (ruta in list.files(file.path(raiz, "ETL"), pattern = "[.]R$", full.names = TRUE)) source(ruta, encoding = "UTF-8")
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1L || !startsWith(args, "--mode=")) {
  stop("Se requiere --mode=initial, --mode=incremental o --mode=full")
}
ejecutar(sub("^--mode=", "", args))
