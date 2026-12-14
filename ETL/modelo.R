# Adaptado de CRM_Diferenciados 7a547b4559a9aeae84bcd8cbbe902e28ff274ce2
transformar <- function(f, fecha_corte) {
  pedidos <- f$pedidos
  lineas <- f$lineas
  catalogos <- f$catalogos
  paises <- catalogos$paises
  paises$iso2 <- toupper(trimws(paises$PaiSglDian))
  paises$iso2[!is.na(paises$iso2) & !grepl("^[A-Z]{2}$", paises$iso2)] <- NA_character_
  ciclo <- f$ciclo
  ## Homologación de pedidos, líneas y unidades ----
  ids <- unique(pedidos$CliNit)
  ids <- ids[!is.na(ids) & nzchar(ids)]
  nombre <- .dp_catalogo_valor(ids, catalogos$personas, "PerCod", "PerRazSoc")
  ciudad <- .dp_catalogo_valor(ids, catalogos$clientes, "CliNit", "CiuExtCod")
  codigo_pais <- .dp_catalogo_valor(ciudad, catalogos$ciudades, "CiuExtCod", "PaiExtCod")
  clientes <- data.frame(PerCod = ids, PerRazSoc = nombre, CiuExtCod = ciudad, PaiCod = codigo_pais,
                          Pais = .dp_catalogo_valor(codigo_pais, paises, "PaiCod", "PaiNom"),
                          ISO2 = .dp_catalogo_valor(codigo_pais, paises, "PaiCod", "iso2"))
  clientes$CiuExtNom <- .dp_catalogo_valor(ciudad, catalogos$ciudades, "CiuExtCod", "CiuExtNom")
  for (campo in c("ForPagNom", "ForPagFrf", "ForPagPlz")) {
    etiqueta <- .dp_catalogo_valor(.dp_col(pedidos, "ForPagCod"), catalogos$pagos, "ForPagCod", campo)
    pedidos <- .dp_completar(pedidos, campo, etiqueta)
  }
  lineas <- .dp_completar(lineas, "MCCod", .dp_col(lineas, "NomComCod"))
  lineas <- .dp_completar(lineas, "MrcNom",
                          .dp_catalogo_valor(.dp_col(lineas, "MrcCod"), catalogos$marcas, "MrcCod", "MrcNom"))
  lineas <- .dp_completar(lineas, "MCNom",
                          .dp_catalogo_valor(lineas$MCCod, catalogos$nombres, "MCCod", "MCNom"))
  for (campo in c("productos", "negocios")) {
    cat <- catalogos[[campo]]
    codigo <- if (campo == "productos") "LinProCod" else "LinNegCod"
    etiqueta <- paste0(sub("Cod$", "", codigo), "Nom")
    cat$llave <- .prod_id(cat$CiaCod, cat[[codigo]])
    llave <- .prod_id(lineas$CiaCod, .dp_col(lineas, codigo))
    lineas <- .dp_completar(lineas, etiqueta, .dp_catalogo_valor(llave, cat, "llave", etiqueta))
  }
  puertos <- catalogos$puertos
  puertos$llave <- .prod_id(puertos$PaiCod, puertos$PueCod)
  for (lado in c("Ori", "Dtn")) {
    pais <- .dp_col(lineas, paste0("PaiCod", lado))
    puerto <- .dp_col(lineas, paste0("PueCod", lado))
    lineas <- .dp_completar(lineas, paste0("Pais", lado), .dp_catalogo_valor(pais, paises, "PaiCod", "PaiNom"))
    lineas <- .dp_completar(lineas, paste0("ISO2", lado), .dp_catalogo_valor(pais, paises, "PaiCod", "iso2"))
    lineas <- .dp_completar(lineas, paste0("Puerto", lado),
                            .dp_catalogo_valor(.prod_id(pais, puerto), puertos, "llave", "PueNom"))
  }
  unidades_raw <- catalogos$unidades
  ids_unidad <- unique(unidades_raw$UMeCod[!is.na(unidades_raw$UMeCod)])
  siglas <- .dp_catalogo_valor(ids_unidad, unidades_raw, "UMeCod", "UMeSgl")
  nombres <- .dp_catalogo_valor(ids_unidad, unidades_raw, "UMeCod", "UMeNom")
  kg <- .dp_catalogo_valor(ids_unidad, unidades_raw, "UMeCod", "UMeFac")
  # La unidad de sacos procede del catálogo. El factor kg no implica un peso universal por saco.
  saco <- toupper(trimws(siglas)) %in% c("SAC", "SACO", "SACOS") |
    grepl("^SACOS?([[:space:]]|$)", toupper(trimws(nombres)))
  unidades <- data.frame(UMeCod = ids_unidad, UMeNom = nombres, UMeSgl = siglas,
                          KgPorUnidad = kg, SacosPorUnidad = ifelse(saco, "1", NA_character_))
  raw_pedidos <- pedidos
  raw_lineas <- lineas
  raw_clientes <- clientes
  raw_unidades <- unidades

  ## Consolidación de la base analítica ----
  .dp_clave(raw_pedidos, c("CiaCod", "PdcCod"), "pedidos")
  .dp_clave(raw_lineas, c("CiaCod", "PdcCod", "PdcLin"), "lineas")
  .dp_clave(raw_clientes, "PerCod", "clientes")
  cab <- raw_pedidos
  pedido_id <- id(cab)
  lineas <- raw_lineas
  linea_id <- id(lineas)
  if (any(!linea_id %in% pedido_id)) stop("Hay líneas sin cabecera.", call. = FALSE)
  cab$CliNit[!nzchar(trimws(cab$CliNit))] <- NA_character_
  fecha <- .dp_fecha(cab$PdcFecCre)
  if (any(fecha > fecha_corte, na.rm = TRUE)) stop("Hay pedidos creados después del corte.", call. = FALSE)
  periodo <- .dp_periodo(.dp_col(cab, "PdcAnoEmb"), .dp_col(cab, "PdcMesEmb"))
  fact_pedidos <- data.frame(pedido_id, CiaCod = cab$CiaCod, PdcCod = cab$PdcCod, PerCod = cab$CliNit,
                            fecha_creacion = fecha, fecha_creacion_original = cab$PdcFecCre,
                            estado_original = .dp_col(cab, "PdcEst"), periodo_cabecera = periodo)
  fact_pedidos$cantidad_cabecera <- .dp_numero(.dp_col(cab, "PdcCanTot"))
  fact_pedidos$unidad_cabecera <- .dp_col(cab, "UMeCod")
  unidad <- .dp_col(lineas, "UMeCod")
  falta_unidad <- is.na(unidad)
  unidad[falta_unidad] <- .dp_col(cab, "UMeCod")[match(linea_id[falta_unidad], pedido_id)]
  origen_unidad <- ifelse(is.na(unidad), NA_character_, ifelse(falta_unidad, "cabecera", "linea"))
  cantidad <- .dp_numero(lineas$PdcCan)
  factor_kg <- factor_sacos <- rep(NA_real_, length(unidad))
  if (is.null(raw_unidades)) raw_unidades <- data.frame(UMeCod = character())
  .dp_clave(raw_unidades, "UMeCod", "unidades")
  dim_unidades <- data.frame(UMeCod = raw_unidades$UMeCod,
                             nombre = raw_unidades$UMeNom, sigla = raw_unidades$UMeSgl,
                             factor_kg = .dp_numero(.dp_col(raw_unidades, "KgPorUnidad")),
                             factor_sacos = .dp_numero(.dp_col(raw_unidades, "SacosPorUnidad")))
  if (nrow(dim_unidades)) {
    indice <- match(unidad, raw_unidades$UMeCod)
    factor_kg <- dim_unidades$factor_kg[indice]
    factor_sacos <- dim_unidades$factor_sacos[indice]
    if (any(c(factor_kg, factor_sacos) <= 0, na.rm = TRUE)) stop("Factor de unidad no positivo.", call. = FALSE)
  }
  kg <- cantidad * factor_kg
  sacos <- cantidad * factor_sacos
  fecha_embarque <- .dp_col(lineas, "PdcFecEmb")
  valor <- .dp_numero(.dp_col(lineas, "ValorLinea"))
  moneda <- .dp_col(lineas, "MonedaLinea")
  valor[is.na(moneda) | !grepl("^[A-Z]{3}$", moneda)] <- NA_real_
  moneda[is.na(valor)] <- NA_character_
  preparacion_codigo <- trimws(.dp_col(lineas, "PdcPrep"))
  embarques <- ciclo$embarques
  if (is.null(embarques)) embarques <- data.frame(CiaCod = character(), PdcCod = character(), PdcLin = character())
  clave_embarque <- .prod_id(.dp_id_pedido(embarques$CiaCod, embarques$PdcCod), embarques$PdcLin)
  preparacion_embarque <- trimws(.dp_col(embarques, "preparacion_codigo"))
  preparacion_embarque[which(preparacion_embarque == "0")] <- NA_character_
  catalogo_embarque <- data.frame(clave = clave_embarque, preparacion = preparacion_embarque)
  falta_preparacion <- is.na(preparacion_codigo) | preparacion_codigo %in% c("", "0")
  preparacion_codigo[falta_preparacion] <- .dp_catalogo_valor(.prod_id(linea_id, lineas$PdcLin),
    catalogo_embarque, "clave", "preparacion")[falta_preparacion]
  preparacion <- .dp_catalogo_valor(preparacion_codigo, catalogos$preparaciones, "CodPre", "NomPre")
  texto <- which(is.na(preparacion) & grepl("[[:alpha:]]", preparacion_codigo))
  preparacion[texto] <- preparacion_codigo[texto]
  fact_lineas <- data.frame(pedido_id = linea_id, PdcLin = lineas$PdcLin, LinNegCod = lineas$LinNegCod,
                           cantidad_original = lineas$PdcCan, cantidad, UMeCod = unidad,
                           origen_unidad = as.character(origen_unidad), factor_kg, factor_sacos, kg, sacos,
                           unidad_presentacion = .dp_catalogo_valor(unidad, raw_unidades, "UMeCod", "UMeNom"),
                           preparacion_codigo, preparacion,
                           valor, moneda,
                           fecha_embarque_original = fecha_embarque, fecha_embarque_linea = .dp_fecha(fecha_embarque),
                           LinProCod = .dp_col(lineas, "LinProCod"), MCCod = .dp_col(lineas, "MCCod"),
                           MrcCod = .dp_col(lineas, "MrcCod"), PaiCodDtn = .dp_col(lineas, "PaiCodDtn"),
                           PaiCodOri = .dp_col(lineas, "PaiCodOri"), PueCodDtn = .dp_col(lineas, "PueCodDtn"),
                           PueCodOri = .dp_col(lineas, "PueCodOri"),
                           producto_homologado = rep(NA_character_, nrow(lineas)))
  for (campo in c("ProCod", "ProNom")) {
    origen <- match(tolower(campo), tolower(names(lineas)))
    if (!is.na(origen)) fact_lineas[[campo]] <- lineas[[origen]]
  }
  for (campo in c("ForPagCod", "ForPagNom", "ForPagFrf", "ForPagPlz", "PdcUsu", "PdcCntCli",
                  "PdcLotNyc", "PcLotNyc", "PdcPrePes", "PdcBasMes", "PdcSig", "PdcPtos", "PdcVtaNal")) {
    fact_pedidos[[campo]] <- .dp_col(cab, campo)
  }
  signo <- .dp_col(cab, "PdcSig")
  puntos <- .dp_numero(.dp_col(cab, "PdcPtos"))
  fact_pedidos$diferencial_venta <- as.numeric(ifelse(signo == "+", puntos, ifelse(signo == "-", -puntos,
    ifelse(!is.na(signo) & trimws(signo) == "", 0, NA_real_))))
  etiquetas <- c("LinNegNom", "LinProNom", "MrcNom", "MCNom", "PaisDtn", "ISO2Dtn", "PuertoDtn",
                 "PaisOri", "ISO2Ori", "PuertoOri")
  for (campo in etiquetas) fact_lineas[[campo]] <- .dp_col(lineas, campo)
  # El catálogo de la compañía prevalece. Estos nombres no restringen la extracción.
  negocios <- c("10000" = "Convencionales", "20000" = "Diferenciados", "21000" = "A la medida",
                "11000" = "Coproductos")
  fact_lineas <- .dp_completar(fact_lineas, "LinNegNom", unname(negocios[fact_lineas$LinNegCod]))
  diferenciados <- unique(linea_id[which(lineas$LinNegCod == "20000")])
  otros <- unique(linea_id[which(is.na(lineas$LinNegCod) | lineas$LinNegCod != "20000")])
  fact_pedidos$diferencial_venta[!pedido_id %in% setdiff(diferenciados, otros)] <- NA_real_
  fact_pedidos$kg <- .dp_agregar(linea_id, kg, pedido_id)
  fact_pedidos$sacos <- .dp_agregar(linea_id, sacos, pedido_id)
  monedas <- split(moneda, linea_id)
  moneda_pedido <- vapply(monedas, function(x) {
    if (anyNA(x) || length(unique(x)) != 1L) NA_character_ else x[[1L]]
  }, character(1))
  fact_pedidos$moneda <- unname(moneda_pedido[match(pedido_id, names(moneda_pedido))])
  fact_pedidos$valor <- .dp_agregar(linea_id, valor, pedido_id)
  fact_pedidos$valor[is.na(fact_pedidos$moneda)] <- NA_real_
  dim_clientes <- data.frame(PerCod = raw_clientes$PerCod, PerRazSoc = .dp_col(raw_clientes, "PerRazSoc"),
                            codigo_pais = .dp_col(raw_clientes, "PaiCod"), pais = .dp_col(raw_clientes, "Pais"),
                            iso2 = .dp_col(raw_clientes, "ISO2"))

  fact_lineas$calidad <- .dp_col(lineas, "PdcCalClf")
  tablas <- list(clientes = dim_clientes, unidades = dim_unidades, pedidos = fact_pedidos, lineas_pedido = fact_lineas)
  tablas$pedidos$fecha_cierre_comercial <- .dp_fecha(.dp_col(cab, "PdcCerrFec"))
  tablas$lineas_pedido$fecha_estimada <- .dp_fecha_ciclo(.dp_col(lineas, "PdcFecEst"))
  tablas$pedidos$fecha_cierre_comercial[which(tablas$pedidos$fecha_cierre_comercial > fecha_corte)] <- NA
  for (nombre in names(ciclo)) {
    d <- .dp_normalizar_ciclo(ciclo[[nombre]], tablas$lineas_pedido, fecha_corte, nombre)
    if ("sucursal" %in% names(d)) d$sucursal_nombre <- .dp_nombre_sucursal(d$sucursal, .dp_col(d, "sucursal_nombre"))
    tablas[[nombre]] <- d
  }
  tablas
}
finalizar <- function(tablas, f, corte) {
  tablas$pedidos <- ordenar(tablas$pedidos)
  tablas$lineas_pedido <- ordenar(tablas$lineas_pedido)
  for (nombre in names(f$ciclo)) {
    d <- tablas[[nombre]]
    d$registro_id <- NULL
    d <- ordenar(d)
    d$registro_id <- seq_len(nrow(d))
    tablas[[nombre]] <- d
  }
  detalle <- tablas$facturas_exterior_lotes
  if (!is.null(detalle)) {
    numero <- .dp_numero(as.character(detalle$numero_cierre))
    anio <- .dp_numero(as.character(detalle$anio_cierre))
    filas <- which(numero > 0 & anio >= 1900)
    campos <- c("registro_id", "pedido_id", "PdcLin", "prefijo", "factura", "sucursal", "lote",
                "numero_cierre", "anio_cierre", "clave_repetida", "clave_incompleta")
    tablas$cierres_financieros_ref <- detalle[filas, campos, drop = FALSE]
  }
  detalle <- tablas$lineas_pedido
  tablas$pedidos_negocios <- unique(detalle[c("pedido_id", "LinNegCod")])
  tablas$margenes <- .dp_margenes_pyg(f$pyg, tablas$pedidos, tablas$pedidos_negocios, corte)
  tablas$ciclo_pedido_eventos <- .dp_eventos_ciclo(tablas)
  tablas$offer_list <- f$ofertas
  tablas$mercado_historico <- .traza_mercado_historico(f$mercado)
  lapply(tablas, ordenar)
}
