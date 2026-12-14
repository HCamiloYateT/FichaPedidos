publicar <- function(x, ruta, escribir = saveRDS) {
  validar(x)
  tmp <- tempfile(".pedidos-", dirname(ruta))
  on.exit(if (file.exists(tmp)) unlink(tmp))
  escribir(x, tmp)
  stopifnot(Sys.chmod(tmp, "0640"))
  copia <- readRDS(tmp)
  validar(copia)
  stopifnot(identical(x, copia))
  if (file.exists(ruta)) {
    respaldo <- paste0(ruta, ".bak-", x$metadata$id)
    if (!file.link(ruta, respaldo)) stop("No se pudo preservar el corte anterior.")
  }
  if (!file.rename(tmp, ruta)) stop("Falló el reemplazo atómico.")
}

ejecutar <- function(modo, ruta = Sys.getenv("FICHA_PEDIDOS_RDS", "/home/compartido/data/Pedidos.rds"),
                     leer = extraer, corte = Sys.Date(), escribir = saveRDS) {
  stopifnot(modo %in% c("initial", "full"), dir.exists(dirname(ruta)), !dir.exists(ruta))
  mascara <- Sys.umask("0077")
  on.exit(Sys.umask(mascara))
  bloqueo <- paste0(ruta, ".lock")
  if (!dir.create(bloqueo, mode = "0700", showWarnings = FALSE)) stop("Bloqueo ocupado o sin permisos.")
  on.exit(unlink(bloqueo, recursive = TRUE), add = TRUE)
  inicio <- Sys.time()
  token <- paste(format(inicio, "%Y%m%dT%H%M%OS6"), Sys.getpid(), sep = "-")
  log <- paste0(ruta, ".", format(inicio, "%Y%m%d"), ".log")
  registrar <- function(...) cat(token, modo, format(Sys.time()), ..., "\n", file = log, append = TRUE)
  estado <- "fallo"
  fase <- "inicio"
  registrar("inicio")
  on.exit(registrar(estado, fase, "segundos", as.numeric(difftime(Sys.time(), inicio, units = "secs")),
                    "bytes", file.size(ruta)), add = TRUE, after = FALSE)
  if (modo == "initial" && file.exists(ruta)) stop("Ya existe un corte.")
  previo <- NULL
  fase <- "extracción"
  f <- normalizar(leer(corte))
  fuentes <- c(f$catalogos, f$ciclo, f[c("pedidos", "lineas", "ofertas", "pyg", "mercado")])
  filas <- vapply(fuentes, nrow, integer(1))
  registrar(paste(names(filas), filas, sep = "="))
  fase <- "transformación"
  x <- construir(f, corte, previo)
  x$metadata <- list(version = 1L, id = token, inicio = inicio, modo = modo, corte = corte, filas = filas,
                     fuentes = c(syscafe = f$nombres, PYG = f$origen, mercado = "CRMINDICADORES"),
                     firma = firma(list(corte, x)))
  fase <- "publicación"
  publicar(x, ruta, escribir)
  estado <- "publicado"
  tryCatch(rotar(ruta), error = function(e) registrar("rotación pendiente"))
  invisible(x$metadata)
}

rotar <- function(ruta) {
  limite <- as.integer(Sys.getenv("FICHA_RETENCION_DIAS", "30"))
  if (is.na(limite) || limite < 1) return(invisible(NULL))
  rutas <- list.files(dirname(ruta), full.names = TRUE)
  nombres <- basename(rutas)
  prefijo <- paste0(basename(ruta), ".")
  sufijo <- substring(nombres, nchar(prefijo) + 1L)
  propios <- startsWith(nombres, prefijo) & grepl("^([0-9]{8}[.]log|bak-[0-9]{8}T[0-9]{6}[.][0-9]+-[0-9]+)$", sufijo)
  archivos <- rutas[propios]
  viejos <- which(file.mtime(archivos) < Sys.time() - limite * 86400)
  respaldos <- archivos[startsWith(sufijo[propios], "bak-")]
  conservar <- if (length(respaldos)) tail(sort(respaldos), 1L) else character()
  borrar <- setdiff(archivos[viejos], conservar)
  if (length(borrar) && !all(file.remove(borrar))) warning("Rotación incompleta.")
}
