.IND_CLAVES_CANON <- c(
  "TRM", "PrecioNY", "PrecioCarga", "Diferencial", "UGCRacafe",
  "PrecioBolsa", "PrecioFNC", "UGCFNC",
  "CALConsumo", "COMConsumo", "CALPasilla", "COMMolidos",
  "COMSoluble", "CALRipio", "COMRipio", "COMRobusta"
)
.traza_mercado_historico <- function(datos) {
  if (!is.data.frame(datos) || !"FechaActualizacion" %in% names(datos)) return(NULL)
  fecha <- as.Date(datos$FechaActualizacion, tz = "America/Bogota")
  grupos <- split(which(!is.na(fecha)), fecha[!is.na(fecha)])
  resultado <- lapply(.IND_CLAVES_CANON, function(clave) {
    v <- suppressWarnings(as.numeric(as.character(.dp_col(datos, clave))))
    v[!is.finite(v)] <- NA_real_
    vapply(grupos, function(filas) {
      valores <- unique(v[filas])
      if (length(valores) == 1L) valores else NA_real_
    }, numeric(1), USE.NAMES = FALSE)
  })
  data.frame(FechaActualizacion = as.Date(names(grupos) %||% character()),
             stats::setNames(resultado, .IND_CLAVES_CANON))
}

`%||%` <- function(x, y) if (is.null(x)) y else x

ordenar <- function(d) {
  stopifnot(is.data.frame(d), !anyDuplicated(names(d)), ncol(d) > 0L)
  if (nrow(d)) d <- d[do.call(order, c(unname(as.list(d)), list(method = "radix"))), , drop = FALSE]
  rownames(d) <- NULL
  d
}

ciclo_obligatorio <- list(
  lotes = c("sucursal", "lote", "fecha_asignacion", "fecha_produccion", "fecha_despacho", "kg_despacho"),
  embarques = c("anio_embarque", "consecutivo", "preparacion_codigo", "fecha_buque"),
  facturas_exterior = c("prefijo", "factura", "fecha_factura", "fecha_anulacion", "estado", "valor", "saldo"),
  facturas_exterior_lotes = c("prefijo", "factura", "sucursal", "lote", "numero_cierre", "anio_cierre"),
  facturas_nacionales_lotes = c("prefijo", "factura", "sucursal", "lote", "fecha_factura"),
  cartera_pedidos = c("tipo", "factura", "PerCod", "fecha_cartera", "valor", "saldo", "moneda")
)

exigir <- function(d, campos) {
  if (!is.data.frame(d) || !all(campos %in% names(d))) stop("Esquema incompleto.")
}

id <- function(d) .dp_id_pedido(d$CiaCod, d$PdcCod)

normalizar <- function(f) {
  requeridos <- list(personas = c("PerCod", "PerRazSoc"), clientes = c("CliNit", "CiuExtCod"),
                     ciudades = c("CiuExtCod", "PaiExtCod"), paises = c("PaiCod", "PaiNom", "PaiSglDian"),
                     puertos = c("PaiCod", "PueCod", "PueNom"), marcas = c("MrcCod", "MrcNom"),
                     unidades = c("UMeCod", "UMeFac", "UMeSgl", "UMeNom"), nombres = c("MCCod", "MCNom"),
                     pagos = c("ForPagCod", "ForPagNom"), preparaciones = c("CodPre", "NomPre"),
                     negocios = c("CiaCod", "LinNegCod", "LinNegNom"),
                     productos = c("CiaCod", "LinProCod", "LinProNom"))
  for (n in names(requeridos)) exigir(f$catalogos[[n]], requeridos[[n]])
  exigir(f$ofertas, c("CiaCod", "fecha", "secuencia", "sacos", "calidad", "embarque", "precio", "notas"))
  stopifnot(nrow(f$catalogos$unidades) > 0, nrow(f$catalogos$negocios) > 0, all(f$ofertas$CiaCod == "10"))
  exigir(f$pedidos, c("CiaCod", "PdcCod", "CliNit", "PdcFecCre", "PdcEst"))
  exigir(f$lineas, c("CiaCod", "PdcCod", "PdcLin", "LinNegCod", "PdcCan"))
  exigir(f$mercado, c("FechaActualizacion", .IND_CLAVES_CANON))
  stopifnot(nrow(f$pedidos) > 0, nrow(f$mercado) > 0, nrow(f$pyg) > 0,
            all(id(f$lineas) %in% id(f$pedidos)),
            setequal(names(f$ciclo), names(ciclo_obligatorio)))
  f$lineas$LinNegCod <- as.character(f$lineas$LinNegCod)
  .dp_clave(f$pedidos, c("CiaCod", "PdcCod"), "cabeceras")
  .dp_clave(f$lineas, c("CiaCod", "PdcCod", "PdcLin"), "líneas")
  llaves <- .prod_id(id(f$lineas), f$lineas$PdcLin)
  for (n in names(ciclo_obligatorio)) {
    d <- f$ciclo[[n]]
    exigir(d, c("CiaCod", "PdcCod", "PdcLin", ciclo_obligatorio[[n]]))
    if (!all(.prod_id(id(d), d$PdcLin) %in% llaves)) stop("Ciclo sin línea.")
  }
  f$catalogos <- lapply(f$catalogos, ordenar)
  f$ciclo <- lapply(f$ciclo, ordenar)
  for (n in c("pedidos", "lineas", "ofertas", "pyg", "mercado")) f[[n]] <- ordenar(f[[n]])
  f
}

firma <- function(x) digest::digest(x, algo = "sha256", serializeVersion = 2)

validar <- function(x) {
  m <- x$metadata
  x$metadata <- NULL
  stopifnot(identical(m$version, 3L), inherits(m$corte, "Date"), identical(m$firma, firma(list(m$corte, x, m$indice))))
  p <- x$pedidos
  l <- x$lineas_pedido
  stopifnot(nrow(p) > 0, inherits(p$fecha_creacion, "Date"), is.double(l$cantidad),
            identical(p$pedido_id, id(p)), is.character(l$LinNegCod),
            all(is.na(p$PerCod) | p$PerCod %in% x$clientes$PerCod), nrow(x$mercado_historico) > 0)
  relacion <- ordenar(unique(l[c("pedido_id", "LinNegCod")]))
  stopifnot(identical(relacion, x$pedidos_negocios))
  vinculados <- .prod_id(x$margenes$pedido_id, x$margenes$LinNegCod)
  stopifnot(all(vinculados %in% .prod_id(relacion$pedido_id, relacion$LinNegCod)))
  claves <- list(pedidos = "pedido_id", lineas_pedido = c("pedido_id", "PdcLin"), unidades = "UMeCod",
                 clientes = "PerCod", margenes = "margen_id", ciclo_pedido_eventos = "evento_id",
                 mercado_historico = "FechaActualizacion", offer_list = c("CiaCod", "fecha", "secuencia"))
  for (n in c(names(ciclo_obligatorio), "cierres_financieros_ref")) {
    claves[[n]] <- "registro_id"
    d <- x[[n]]
    stopifnot(all(.prod_id(d$pedido_id, d$PdcLin) %in% .prod_id(l$pedido_id, l$PdcLin)))
  }
  for (n in names(claves)) {
    d <- x[[n]]
    exigir(d, claves[[n]])
    stopifnot(!anyNA(d[claves[[n]]]), !anyDuplicated(d[claves[[n]]]), all(d$pedido_id %in% p$pedido_id))
  }
  for (campo in c("kg", "sacos", "valor")) {
    total <- .dp_agregar(l$pedido_id, l[[campo]], p$pedido_id)
    if (campo == "valor") total[is.na(p$moneda)] <- NA_real_
    stopifnot(isTRUE(all.equal(p[[campo]], total, tolerance = 1e-12)))
  }
  x$metadata <- m
  invisible(x)
}
