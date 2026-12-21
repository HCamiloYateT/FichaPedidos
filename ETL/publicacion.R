publicar <- function(x, ruta, escribir = saveRDS, verificar = NULL) {
  validar(x)
  tmp <- tempfile(".pedidos-", dirname(ruta))
  on.exit(if (file.exists(tmp)) unlink(tmp))
  escribir(x, tmp)
  stopifnot(Sys.chmod(tmp, "0640"))
  copia <- readRDS(tmp)
  validar(copia)
  stopifnot(identical(x, copia))
  if (is.function(verificar)) verificar()
  if (file.exists(ruta)) {
    respaldo <- paste0(ruta, ".bak-", x$metadata$id)
    if (!file.link(ruta, respaldo)) stop("No se pudo preservar el corte anterior.")
  }
  if (!file.rename(tmp, ruta)) stop("Falló el reemplazo atómico.")
}

ejecutar <- function(modo, ruta = Sys.getenv("FICHA_PEDIDOS_RDS", "/home/compartido/data/Pedidos.rds"),
                     leer = extraer, corte = Sys.Date(), escribir = saveRDS,
                     releer = if (identical(leer, extraer)) releer_pedido else NULL,
                     refrescar_pyg = FALSE, selectiva = TRUE) {
  stopifnot(modo %in% c("initial", "full", "incremental"), dir.exists(dirname(ruta)), !dir.exists(ruta))
  mascara <- Sys.umask("0077")
  on.exit(Sys.umask(mascara))
  bloqueo <- paste0(ruta, ".lock")
  if (!dir.create(bloqueo, mode = "0700", showWarnings = FALSE)) stop("Bloqueo ocupado o sin permisos.")
  on.exit(unlink(bloqueo, recursive = TRUE), add = TRUE)
  inicio <- Sys.time()
  token <- paste(format(inicio, "%Y%m%dT%H%M%OS6"), Sys.getpid(), sep = "-")
  log <- paste0(ruta, ".", format(inicio, "%Y%m%d"), ".log")
  registrar <- function(...) cat(token, modo, format(Sys.time()), ..., "\n", file = log, append = TRUE)
  tiempos <- function(etapa, t) {
    delta <- proc.time() - t
    registrar("segundos", etapa, delta[["elapsed"]], "cpu", sum(delta[1:2]))
  }
  medir <- function(etapa, expr) {
    force(etapa)
    t <- proc.time()
    on.exit(tiempos(etapa, t))
    force(expr)
  }
  opciones <- options(FichaPedidos.medir = medir)
  on.exit(options(opciones), add = TRUE)
  estado <- "fallo"
  fase <- "inicio"
  registrar("inicio")
  on.exit(registrar(estado, fase, "segundos", as.numeric(difftime(Sys.time(), inicio, units = "secs")),
                    "bytes", file.size(ruta)), add = TRUE, after = FALSE)
  if (modo == "initial" && file.exists(ruta)) stop("Ya existe un corte.")
  previo <- NULL
  if (modo == "incremental") {
    fase <- "lectura"
    if (!file.exists(ruta)) stop("Falta el corte. Ejecutar initial explícitamente.")
    previo <- tryCatch(medir("lectura RDS", readRDS(ruta)), error = function(e) stop("Corte ilegible. Revisar respaldo."))
    if (!is.list(previo)) stop("Estructura inválida.")
    if (is.null(previo$metadata$indice)) stop("Corte sin índice. Ejecutar full explícitamente.")
    if (!identical(previo$metadata$version, 3L)) stop("Cambió la cobertura. Ejecutar --mode=full explícitamente.")
    medir("validar previo", validar(previo))
    if (corte < previo$metadata$corte) stop("No se permite retroceder el corte.")
  }
  fase <- "extracción"
  corporativo <- identical(leer, extraer)
  if (corporativo) mensual <- mensual_pyg(ruta, corte, modo, registrar, refrescar_pyg)
  guardar_cache <- function() {
    if (corporativo) tryCatch(mensual$guardar(), error = function(e) registrar("PyG sin caché"))
  }
  extraer_corte <- function(solo_comunes = FALSE) {
    withCallingHandlers({
      datos <- if (corporativo) leer(corte, obtener_pyg = mensual$obtener, solo_comunes = solo_comunes) else leer(corte)
      if (solo_comunes) {
        datos$catalogos <- lapply(datos$catalogos, ordenar)
        for (n in c("mercado", "pyg", "ofertas")) datos[[n]] <- ordenar(datos[[n]])
        indexar_comunes(datos)
      } else {
        datos$lineas <- lineas_contrato(datos$lineas, names(previo$metadata$indice$esquema$lineas))
        if (!is.null(previo)) {
          esperado <- previo$metadata$indice$esquema
          actual <- esquema_hechos(datos)
          for (n in names(esperado)) {
            columnas <- names(esperado[[n]])
            if (identical(columnas, names(actual[[n]])) || anyDuplicated(names(actual[[n]])) ||
                !setequal(columnas, names(actual[[n]]))) next
            registrar("orden de columnas restaurado", n)
            if (n %in% c("pedidos", "lineas")) datos[[n]] <- datos[[n]][columnas] else
              datos$ciclo[[n]] <- datos$ciclo[[n]][columnas]
          }
          if ("LinNegCod" %in% names(datos$lineas)) datos$lineas$LinNegCod <- as.character(datos$lineas$LinNegCod)
          verificar_esquema(esperado, esquema_hechos(datos), registrar)
        }
        normalizar(datos)
      }
    }, warning = function(w) {
      registrar("advertencia de extracción")
      stop("Extracción con advertencias. Verificar fuentes y conversiones.", call. = FALSE)
    })
  }
  f <- medir("extracción", extraer_corte())
  fin_lectura <- Sys.time()
  registrar("corte", as.character(corte), "PyG", f$origen, "nombres", f$nombres)
  fuentes <- c(f$catalogos, f$ciclo, f[c("pedidos", "lineas", "ofertas", "pyg", "mercado")])
  filas <- vapply(fuentes, nrow, integer(1))
  registrar(paste(names(filas), filas, sep = "="))
  fase <- "transformación"
  indice <- medir("índice", indexar(f))
  plan <- comparar(indice, previo, corte)
  if (plan$global && !is.null(previo)) {
    registrar("reconstrucción global", "cambio de día", corte != previo$metadata$corte,
              "corte anterior", as.character(previo$metadata$corte))
  }
  registrar("pedidos a reconstruir", length(plan$ids), "retirados", length(plan$bajas))
  for (n in names(plan$cambios)) registrar(n, "grupos altas bajas cambios", lengths(plan$cambios[[n]]))
  if (!is.null(previo)) {
    if (identical(indice, previo$metadata$indice) && corte == previo$metadata$corte) {
      if (corporativo) mensual$verificar()
      guardar_cache()
      estado <- "sin_cambios"
      return(invisible(previo$metadata))
    }
    fase <- "confirmación"
    claves <- c(f$pedidos$CiaCod[id(f$pedidos) %in% plan$ids], f$pedidos$PdcCod[id(f$pedidos) %in% plan$ids])
    sin_personas <- names(indice$comunes) != "personas"
    comunes_estables <- identical(indice$comunes[sin_personas], previo$metadata$indice$comunes[sin_personas])
    if (isTRUE(plan$personas) && !plan$global) registrar("actualización de razones sociales")
    puntual <- corporativo && selectiva && is.function(releer) && !plan$global && !length(plan$bajas) &&
      (length(plan$ids) > 0L || isTRUE(plan$personas)) && length(plan$ids) <= limite_selectivo && comunes_estables &&
      setequal(plan$ids, unlist(plan$cambios, use.names = FALSE)) &&
      !anyNA(claves) && all(grepl("^[A-Za-z0-9_-]+$", claves))
    t <- proc.time()
    intento_selectivo <- puntual
    solo_cartera <- FALSE
    if (puntual) {
      registrar("confirmación selectiva", length(plan$ids))
      if (!identical(indice$comunes, extraer_corte(TRUE))) stop("Fuentes comunes inestables. Se conserva el corte.")
      if (length(plan$ids)) puntual <- tryCatch(
        resolver_pedidos(f, f, plan$ids, corte, releer, registrar, solo_verificar = TRUE),
        cabecera_distinta = function(e) FALSE,
        saldo_exterior_distinto = function(e) {
          registrar(conditionMessage(e), "paso a confirmación completa")
          FALSE
        },
        filas_selectivas = function(e) {
          registrar(conditionMessage(e))
          if (identical(e$fuente, "cartera_pedidos")) return("cartera")
          message(conditionMessage(e), " Se repetirá la lectura completa y la verificación puntual.")
          FALSE
        }
      )
      solo_cartera <- identical(puntual, "cartera")
    }
    if (!isTRUE(puntual)) {
      if (solo_cartera) {
        registrar("confirmación de cartera y pedidos completos", length(plan$ids))
        segunda <- f
        segunda$ciclo$cartera_pedidos <- medir("relectura cartera", withCallingHandlers(
          releer_fuente(corte, "cartera_pedidos"),
          warning = function(w) stop("Advertencia al releer cartera. Se conserva el corte anterior.")
        ))
        segunda <- normalizar(segunda)
        verificacion <- indice
        cartera <- segunda$ciclo$cartera_pedidos
        verificacion$esquema$cartera_pedidos <- lapply(cartera, class)
        verificacion$grupos$cartera_pedidos <- por_pedido(cartera)
      } else {
        registrar("confirmación completa")
        segunda <- medir("segunda extracción", extraer_corte())
        verificacion <- medir("segundo índice", indexar_confirmacion(f, segunda, indice, registrar))
      }
      conflicto <- confirmar(indice, verificacion, plan, registrar, puntual = is.function(releer))
      if (intento_selectivo) {
        # Reconfirmar todo el conjunto original, incluso si ambos barridos coinciden.
        # confirmar() ya rechazó bajas en disputa, cambios comunes y más de 25 conflictos.
        conflicto <- plan$ids
      }
      if (length(conflicto)) {
        fase <- "confirmación puntual"
        registrar(fase)
        message("Verificando pedidos completos en SysCafe: ", length(conflicto))
        resuelto <- tryCatch(resolver_pedidos(f, segunda, conflicto, corte, releer, registrar),
                             cabecera_distinta = function(e) e,
                             saldo_exterior_distinto = function(e) NULL)
        if (inherits(resuelto, "cabecera_distinta")) {
          if (!corporativo) stop(resuelto)
          registrar("relectura de cabeceras", length(conflicto))
          segunda <- actualizar_cabeceras(segunda, conflicto, corte, resuelto$campos)
          verificacion$grupos$pedidos <- por_pedido(segunda$pedidos)
          resuelto <- tryCatch(resolver_pedidos(f, segunda, conflicto, corte, releer, registrar),
            cabecera_distinta = function(e) stop(conditionMessage(e), ". Se conserva el corte anterior."))
        }
        if (is.null(resuelto)) {
          if (!corporativo) stop("Conflicto en facturas_exterior.FctSalXObl")
          registrar("relectura de facturas por diferencia en FctSalXObl")
          segunda <- actualizar_facturas(segunda, conflicto, corte)
          verificacion$grupos$facturas_exterior <- por_pedido(segunda$ciclo$facturas_exterior)
          resuelto <- tryCatch(resolver_pedidos(f, segunda, conflicto, corte, releer, registrar),
            saldo_exterior_distinto = function(e) {
              registrar("FctSalXObl inestable")
              stop("Persiste la diferencia en facturas_exterior.FctSalXObl. Se conserva el corte anterior.")
            })
        }
        f <- resuelto
        hechos <- c(f[c("pedidos", "lineas")], f$ciclo)
        for (n in names(hechos)) {
          fuentes[[n]] <- hechos[[n]]
          if (!identical(indice$esquema[[n]], lapply(hechos[[n]], class))) stop("Cambio de esquema en ", n)
          originales <- indice$grupos[[n]]
          siguientes <- verificacion$grupos[[n]]
          if (identical(originales, siguientes)) next
          if (identical(names(originales), names(siguientes))) {
            # Las firmas de pedidos ajenos a la confirmación siguen siendo las del primer barrido.
            ids <- intersect(conflicto, names(originales))
            originales[ids] <- siguientes[ids]
            indice$grupos[[n]] <- originales
          } else {
            indice$grupos[[n]] <- por_pedido(hechos[[n]])
          }
        }
        filas <- vapply(fuentes, nrow, integer(1))
        registrar("filas confirmadas", paste(names(filas), filas, sep = "="))
        plan <- comparar(indice, previo, corte)
        registrar("pedidos confirmados", length(conflicto), "pedidos a reconstruir", length(plan$ids))
        fin_lectura <- Sys.time()
      }
      rm(segunda)
    }
    fin_lectura <- Sys.time()
    tiempos("confirmación", t)
  }
  if (!is.null(previo)) {
    comunes <- indice$comunes
    registrar("fuentes comunes modificadas", names(comunes)[comunes != previo$metadata$indice$comunes])
  }
  fase <- "reconstrucción"
  x <- medir("reconstrucción", reconstruir(f, corte, previo, plan))
  x$metadata <- list(version = 3L, id = token, inicio = inicio, fin_lectura = fin_lectura,
                     modo = modo, corte = corte, filas = filas,
                     fuentes = c(syscafe = f$nombres, PYG = f$origen, mercado = "CRMINDICADORES"),
                     indice = indice, reconstruidos = length(plan$ids), retirados = length(plan$bajas),
                     firma = medir("firma final", firma(list(corte, x, indice))))
  fase <- "publicación"
  medir("publicación", publicar(x, ruta, escribir, if (corporativo) mensual$verificar else NULL))
  guardar_cache()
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
