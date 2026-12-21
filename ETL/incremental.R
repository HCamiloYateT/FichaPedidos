# Una firma por grupo y fuente. Las repeticiones se conservan en el contenido.
por_pedido <- function(d) {
  grupos <- split(seq_len(nrow(d)), id(d))
  vapply(grupos, function(i) firma(lapply(d, `[`, i)), character(1))
}

indexar_comunes <- function(f) {
  comunes <- c(f$catalogos, f[c("mercado", "pyg", "ofertas", "origen", "nombres")])
  vapply(comunes, firma, character(1))
}

indexar <- function(f) {
  hechos <- c(f[c("pedidos", "lineas")], f$ciclo)

  list(grupos = lapply(hechos, por_pedido), comunes = indexar_comunes(f),
       esquema = lapply(hechos, function(d) lapply(d, class)))
}

comparar <- function(indice, previo, corte) {
  antes <- previo$metadata$indice
  ids <- names(indice$grupos$pedidos)
  if (is.null(antes)) return(list(ids = ids, bajas = character(), cambios = list(), global = TRUE))
  verificar_esquema(antes$esquema, indice$esquema)
  comparar_grupos <- function(a, b) {
    comunes <- intersect(names(a), names(b))
    list(altas = setdiff(names(b), names(a)), bajas = setdiff(names(a), names(b)),
         cambios = comunes[a[comunes] != b[comunes]])
  }
  cambios <- Map(comparar_grupos, antes$grupos, indice$grupos)
  afectados <- unique(unlist(cambios, use.names = FALSE))
  # Una dimensión común puede alterar pedidos históricos y el corte enmascara fechas futuras.
  # NPERSONA solo alimenta clientes$PerRazSoc. Comparar por posición por el doble "nombres" de v3.
  catalogos <- !names(indice$comunes) %in% c("mercado", "ofertas", "pyg", "personas")
  personas <- !identical(antes$comunes["personas"], indice$comunes["personas"])
  global <- !identical(antes$comunes[catalogos], indice$comunes[catalogos]) || corte != previo$metadata$corte
  list(ids = if (global) ids else intersect(ids, afectados), bajas = cambios$pedidos$bajas,
       cambios = cambios, global = global, personas = personas)
}

reconstruir <- function(f, corte, previo, plan) {
  if (plan$global) return(finalizar(transformar(f, corte), f, corte))
  ids <- plan$ids
  base <- previo[c("clientes", "unidades", "pedidos", "lineas_pedido", names(f$ciclo))]
  if (isTRUE(plan$personas)) {
    base$clientes$PerRazSoc <- .dp_catalogo_valor(base$clientes$PerCod, f$catalogos$personas, "PerCod", "PerRazSoc")
  }
  quitar <- c(ids, plan$bajas)
  if (length(ids)) {
    filtrar <- function(d) d[id(d) %in% ids, , drop = FALSE]
    parte <- f
    parte$pedidos <- filtrar(f$pedidos)
    parte$lineas <- filtrar(f$lineas)
    parte$ciclo <- lapply(f$ciclo, filtrar)
    nuevas <- transformar(parte, corte)
    base$clientes <- unique(rbind(base$clientes, nuevas$clientes))
  }
  for (n in c("pedidos", "lineas_pedido", names(f$ciclo))) {
    d <- base[[n]]
    d <- d[!d$pedido_id %in% quitar, , drop = FALSE]
    base[[n]] <- if (length(ids)) rbind(d, nuevas[[n]]) else d
  }
  base$clientes <- base$clientes[base$clientes$PerCod %in% base$pedidos$PerCod, , drop = FALSE]
  # Resolver ambigüedades de PyG sobre todo el universo y reasignar ordinales antes de crear eventos.
  finalizar(base, f, corte)
}

# Confirmar el conjunto completo de pedidos en conflicto, incluidas sus dependencias.
confirmar <- function(indice, segunda, plan, registrar, puntual = FALSE) {
  if (!identical(indice$esquema, segunda$esquema)) {
    fuentes <- names(Filter(Negate(isTRUE), Map(identical, indice$esquema, segunda$esquema)))
    registrar("cambio de esquema", fuentes)
    stop("Cambió el esquema durante la confirmación en ", paste(fuentes, collapse = ", "), call. = FALSE)
  }
  # v3 usa "nombres" para el catálogo y para el nombre físico de su fuente.
  # Distinguirlos por posición sin modificar las firmas que ya están en disco.
  comunes <- indice$comunes
  if (!identical(names(comunes), names(segunda$comunes))) stop("Cambió la lista de fuentes comunes.")
  distintas <- make.unique(names(comunes))[comunes != segunda$comunes]
  comunes_estables <- !length(distintas)
  afectados <- unique(unlist(plan$cambios, use.names = FALSE))
  conflictos <- character()
  diferidos <- character()
  for (nombre in names(indice$grupos)) {
    a <- indice$grupos[[nombre]]
    b <- segunda$grupos[[nombre]]
    ids <- union(names(a), names(b))
    cambios <- ids[is.na(a[ids]) | is.na(b[ids]) | a[ids] != b[ids]]
    if (!length(cambios)) next
    conflicto <- intersect(cambios, afectados)
    conflictos <- union(conflictos, conflicto)
    diferidos <- union(diferidos, setdiff(cambios, afectados))
    registrar("confirmación", nombre, "distintos", length(cambios), "en conflicto", length(conflicto))
    if (length(conflicto)) distintas <- union(distintas, nombre)
  }
  if (puntual && comunes_estables && length(conflictos) > 0L && length(conflictos) <= 25L &&
      all(conflictos %in% names(indice$grupos$pedidos)) && all(conflictos %in% names(segunda$grupos$pedidos))) {
    return(conflictos)
  }
  if (length(distintas)) {
    detalle <- paste0("Confirmación inestable en ", paste(distintas, collapse = ", "),
                      ". Pedidos en conflicto: ", length(conflictos), ". Se conserva el corte anterior.")
    registrar(detalle)
    stop(detalle, call. = FALSE)
  }
  if (length(diferidos)) {
    detalle <- paste("Pedidos con cambios posteriores a la primera lectura, para el próximo ciclo:", length(diferidos))
    registrar(detalle)
    message(detalle)
  }
  NULL
}

# La precisión de format() depende del lote. POSIXt admite medianoche implícita.
# Solo se normalizan copias para comparar, sin cambiar datos ni firmas del contrato v3.
comparar_puntual <- function(esperado, observado, fuente, registrar = message, selectiva = FALSE) {
  conflicto <- function(motivo) {
    texto <- paste0("Persiste el conflicto en ", fuente, ". ", motivo, ". Se conserva el corte anterior.")
    registrar(texto)
    stop(texto, call. = FALSE)
  }
  if (!setequal(names(esperado), names(observado)) || anyDuplicated(names(observado))) {
    conflicto("Columnas incompatibles")
  }
  if (nrow(esperado) != nrow(observado)) {
    if (selectiva) {
      texto <- sprintf("Filas distintas en %s. Primera lectura %d, selectiva %d.", fuente, nrow(esperado), nrow(observado))
      stop(errorCondition(texto, class = "filas_selectivas", fuente = fuente))
    }
    conflicto(sprintf("Filas del segundo barrido y de la verificación puntual: %d y %d",
                      nrow(esperado), nrow(observado)))
  }
  numericas <- attr(observado, "numericas", exact = TRUE)
  instantes <- attr(observado, "instantes", exact = TRUE)
  observado <- observado[names(esperado)]
  for (campo in numericas) {
    convertir <- function(x) {
      valor <- suppressWarnings(as.numeric(x))
      if (any(!is.na(x) & !is.finite(valor))) conflicto(paste("Número inválido en", campo))
      valor
    }
    esperado[[campo]] <- convertir(esperado[[campo]])
    observado[[campo]] <- convertir(observado[[campo]])
  }
  for (campo in instantes) {
    completar <- function(x) sub("^([0-9]{4}-[0-9]{2}-[0-9]{2})$", "\\1 00:00:00", x)
    esperado[[campo]] <- completar(esperado[[campo]])
    observado[[campo]] <- completar(observado[[campo]])
  }
  a <- ordenar(esperado)
  b <- ordenar(observado)
  distintos <- names(a)[!vapply(names(a), function(k) identical(a[[k]], b[[k]]), logical(1))]
  if (length(distintos)) {
    if (identical(fuente, "pedidos") && all(distintos %in% c("PdcAsgCaf", "PdcAsgDol", "PdcFecCmp", "PdcCafCmp"))) {
      texto <- paste("Diferencia en pedidos", paste(distintos, collapse = ", "))
      registrar(texto)
      stop(errorCondition(texto, class = "cabecera_distinta", campos = distintos))
    }
    if (identical(fuente, "facturas_exterior") && identical(distintos, "FctSalXObl")) {
      stop(errorCondition("Diferencia en facturas_exterior.FctSalXObl", class = "saldo_exterior_distinto"))
    }
    conflicto(paste("Columnas distintas tras ordenar", paste(distintos, collapse = ", ")))
  }
  invisible(TRUE)
}

resolver_pedidos <- function(f, segunda, clave, corte, releer, registrar = message, solo_verificar = FALSE) {
  cabecera <- segunda$pedidos[id(segunda$pedidos) %in% clave, , drop = FALSE]
  puntual <- withCallingHandlers(releer(corte, cabecera), warning = function(w) {
    stop("Advertencia en la lectura puntual. Se conserva el corte anterior.", call. = FALSE)
  })
  hechos <- function(x) c(x[c("pedidos", "lineas")], x$ciclo)
  puntual$lineas <- lineas_contrato(puntual$lineas, names(segunda$lineas))
  actual <- hechos(puntual)
  referencia <- hechos(segunda)
  stopifnot(identical(names(actual), names(referencia)))
  for (n in names(referencia)) {
    d <- referencia[[n]]
    esperado <- d[id(d) %in% clave, , drop = FALSE]
    comparar_puntual(esperado, actual[[n]], n, registrar, selectiva = solo_verificar)
  }
  if (solo_verificar) return(invisible(TRUE))
  reemplazar <- function(a, b) {
    ordenar(rbind(a[!id(a) %in% clave, , drop = FALSE], b[id(b) %in% clave, , drop = FALSE]))
  }
  f$pedidos <- reemplazar(f$pedidos, segunda$pedidos)
  f$lineas <- reemplazar(f$lineas, segunda$lineas)
  f$ciclo <- Map(reemplazar, f$ciclo, segunda$ciclo)
  f
}

# Conservar el formato del barrido histórico. Solo se admiten cambios del campo en disputa.
actualizar_facturas <- function(segunda, claves, corte, leer = releer_facturas) {
  previa <- segunda$ciclo$facturas_exterior
  nueva <- withCallingHandlers(leer(corte), warning = function(w) stop("Advertencia al releer facturas."))
  stopifnot(identical(lapply(previa, class), lapply(nueva, class)))
  afectadas <- id(previa) %in% claves
  seleccion <- nueva[id(nueva) %in% claves, , drop = FALSE]
  campos <- setdiff(names(previa), "FctSalXObl")
  stopifnot(identical(ordenar(previa[afectadas, campos, drop = FALSE]), ordenar(seleccion[campos])))
  segunda$ciclo$facturas_exterior <- ordenar(rbind(previa[!afectadas, , drop = FALSE], seleccion))
  segunda
}

# Reutilización limitada a dos lecturas normalizadas de la misma ejecución.
firmas_confirmacion <- function(a, b, firmas, fuente, registrar) {
  simples <- function(d) all(vapply(d, function(x) is.character(x) && is.null(attributes(x)), logical(1)))
  if (!identical(names(a), names(b)) || nrow(a) != nrow(b) || !simples(a) || !simples(b)) {
    registrar("reindexación completa", fuente)
    return(por_pedido(b))
  }
  claves <- id(b)
  if (!identical(id(a), claves)) {
    registrar("realineación completa", fuente)
    return(por_pedido(b))
  }
  distintas <- rep(FALSE, nrow(b))
  for (campo in names(b)) {
    x <- a[[campo]]
    y <- b[[campo]]
    # Comparar bytes y codificación sin convertir números o fechas.
    ex <- Encoding(x)
    ey <- Encoding(y)
    if (identical(ex, ey) && identical(x, y)) next
    Encoding(x) <- Encoding(y) <- "bytes"
    distintas <- distintas | ex != ey | xor(is.na(x), is.na(y)) | (!is.na(x) & !is.na(y) & x != y)
  }
  cambios <- unique(claves[distintas])
  registrar("firmas", fuente, "reutilizadas", length(firmas) - length(cambios), "recalculadas", length(cambios))
  if (length(cambios)) {
    nuevas <- por_pedido(b[claves %in% cambios, , drop = FALSE])
    stopifnot(setequal(names(nuevas), cambios))
    firmas[names(nuevas)] <- nuevas
  }
  firmas
}

indexar_confirmacion <- function(f, segunda, indice, registrar) {
  hechos <- function(x) c(x[c("pedidos", "lineas")], x$ciclo)
  a <- hechos(f)
  b <- hechos(segunda)
  stopifnot(identical(names(a), names(b)))
  grupos <- indice$grupos
  for (n in names(b)) {
    grupos[[n]] <- firmas_confirmacion(a[[n]], b[[n]], grupos[[n]], n, registrar)
  }
  list(grupos = grupos, comunes = indexar_comunes(segunda),
       esquema = lapply(b, function(d) lapply(d, class)))
}

# Mantener el formato del lote histórico y sustituir únicamente las cabeceras en disputa.
actualizar_cabeceras <- function(segunda, claves, corte, campos) {
  previa <- segunda$pedidos
  nueva <- withCallingHandlers(releer_fuente(corte, "pedidos"), warning = function(w) {
    stop("Advertencia al releer cabeceras. Se conserva el corte anterior.")
  })
  if (anyDuplicated(names(nueva)) || !setequal(names(nueva), names(previa))) stop("Cambio de esquema en pedidos.")
  nueva <- nueva[names(previa)]
  if (!identical(lapply(previa, class), lapply(nueva, class))) stop("Cambio de tipo en pedidos.")
  afectadas <- id(previa) %in% claves
  seleccion <- nueva[id(nueva) %in% claves, , drop = FALSE]
  resto <- setdiff(names(previa), campos)
  if (anyDuplicated(id(seleccion)) || !setequal(id(seleccion), claves) ||
      !identical(ordenar(previa[afectadas, resto, drop = FALSE]), ordenar(seleccion[resto]))) {
    stop("Cambios adicionales en cabeceras. Se conserva el corte anterior.")
  }
  segunda$pedidos <- ordenar(rbind(previa[!afectadas, , drop = FALSE], seleccion))
  segunda
}
