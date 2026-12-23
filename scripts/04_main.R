#!/usr/bin/env Rscript
# Punto de entrada del objeto de datos Pedidos. Es el script que programa el cron.
#   --completo   reconstruye todo sin comparar con el corte anterior
#   --sin-etl    omite la lectura y solo valida el corte publicado
#   --validar    valida aunque el ETL no haya encontrado cambios
# No hay 03_mail.R: este objeto no envía correo. Los demás scripts conservan su número.

# Global ----
invisible(Sys.setlocale("LC_CTYPE", "C.UTF-8"))
source(file.path(Sys.getenv("PEDIDOS_DIR_BASE", unset = "/home/compartido/data/Pedidos"),
                 "scripts", "00_config.R"), encoding = "UTF-8")
opciones <- commandArgs(trailingOnly = TRUE)
desconocidas <- setdiff(opciones, c("--completo", "--sin-etl", "--validar"))
if (length(desconocidas)) stop("Opción desconocida: ", paste(desconocidas, collapse = ", "))

# Cada paso corre en su propio proceso. Un paso que falla detiene la orquestación
ejecutar_paso <- function(script, argumentos = character()) {
  estado <- system2(file.path(R.home("bin"), "Rscript"),
                    c(shQuote(file.path(DIR_SCRIPTS, script)), argumentos), env = "LC_ALL=C.UTF-8")
  if (estado != 0L) stop(script, " terminó con error ", estado, call. = FALSE)
}
huella <- function() unname(tools::md5sum(RUTA_OBJETO))

# Orquestación ----
dir.create(DIR_DATOS, showWarnings = FALSE)
bloqueo <- filelock::lock(RUTA_ORQUESTADOR, timeout = 0)
if (is.null(bloqueo)) stop("Ya hay una orquestación en curso", call. = FALSE)
tryCatch({
  previa <- huella()
  if (!"--sin-etl" %in% opciones) ejecutar_paso("01_etl.R", intersect(opciones, "--completo"))
  hubo_cambios <- !identical(previa, huella())
  if (hubo_cambios || any(c("--validar", "--sin-etl") %in% opciones)) ejecutar_paso("02_validate.R")
}, finally = filelock::unlock(bloqueo))
