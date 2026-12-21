esquema_hechos <- function(f) {
  lapply(c(f[c("pedidos", "lineas")], f$ciclo), function(d) lapply(d, class))
}

diferencias_esquema <- function(antes, ahora) {
  salida <- data.frame(fuente = character(), cambio = character(), columna = character(),
                       anterior = character(), actual = character())
  texto <- function(x) paste(x, collapse = "/")
  for (n in union(names(antes), names(ahora))) {
    a <- antes[[n]]
    b <- ahora[[n]]
    if (identical(a, b)) next
    for (k in union(names(a), names(b))) {
      if (identical(a[[k]], b[[k]])) next
      cambio <- if (is.null(a[[k]])) "agregada" else if (is.null(b[[k]])) "ausente" else "tipo"
      salida <- rbind(salida, data.frame(fuente = n, cambio = cambio, columna = k,
                                        anterior = texto(a[[k]]), actual = texto(b[[k]])))
    }
    if (setequal(names(a), names(b)) && !identical(names(a), names(b))) {
      salida <- rbind(salida, data.frame(fuente = n, cambio = "orden", columna = "", anterior = "", actual = ""))
    }
  }
  salida
}

verificar_esquema <- function(antes, actual, registrar = NULL) {
  if (identical(antes, actual)) return(invisible(TRUE))
  d <- diferencias_esquema(antes, actual)
  detalle <- if (nrow(d)) paste(d$fuente, d$cambio, d$columna, d$anterior, d$actual, collapse = " | ") else
    "estructura u orden de fuentes"
  mensaje <- paste("Cambio de esquema.", detalle, "Se conserva el corte anterior.")
  if (is.function(registrar)) registrar(mensaje)
  stop(mensaje, call. = FALSE)
}

# TOP (0) conserva la proyección de las ocho consultas sin traer filas de negocio.
diagnosticar_esquema <- function(ruta = "Pedidos.rds", consulta = racafeBD::ConsultaSistema) {
  antes <- readRDS(ruta)$metadata$indice$esquema
  if (!length(antes)) stop("El archivo no contiene el esquema del índice.")
  leer <- function(sql) {
    stopifnot(startsWith(sql, "SELECT "))
    sql <- sub("^SELECT ", "SELECT TOP (0) ", sql)
    bruto <- consulta("syscafe", sql)
    stopifnot(is.data.frame(bruto), nrow(bruto) == 0L)
    if (grepl(" AS fp_env_ce", sql, fixed = TRUE)) bruto <- fechas_embarques(bruto)
    .dp_resultado_sql(function(...) bruto, sql)
  }
  f <- leer_hechos("1 = 0", leer, format(Sys.Date() + 1, "%Y%m%d"))
  f$lineas <- lineas_contrato(f$lineas, names(antes$lineas))
  diferencias_esquema(antes, esquema_hechos(f))
}

# Campos de EXPPEDI1 sin uso en la ficha v3. Respetar índices que ya los incluyan.
lineas_contrato <- function(d, esperadas = character()) {
  adicionales <- c("PdcEmbCan", "UMeEmbCod", "PdcEmbKAdi")
  quitar <- setdiff(intersect(names(d), adicionales), esperadas)
  if (!length(quitar)) return(d)
  if (anyDuplicated(names(d))) stop("Columnas duplicadas en EXPPEDI1.")
  d[quitar] <- NULL
  for (atributo in c("numericas", "instantes")) {
    campos <- attr(d, atributo, exact = TRUE)
    if (!is.null(campos)) attr(d, atributo) <- setdiff(campos, quitar)
  }
  d
}
