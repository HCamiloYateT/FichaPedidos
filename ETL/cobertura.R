# Analizar un corte ya publicado sin consultar las fuentes ni modificarlo.
cobertura_anual <- function(datos) {
  p <- datos$pedidos
  l <- datos$lineas_pedido
  stopifnot(inherits(p$fecha_creacion, "Date"), !anyDuplicated(p$pedido_id), !anyNA(p$pedido_id))
  anio <- format(p$fecha_creacion, "%Y")
  anio[is.na(anio)] <- "Sin fecha"
  indice <- match(l$pedido_id, p$pedido_id)
  if (anyNA(indice)) stop("Hay líneas sin cabecera.")
  detalle <- data.frame(Anio = anio[indice], LinNegCod = l$LinNegCod, LinNegNom = l$LinNegNom)
  claves <- c("Anio", "LinNegCod", "LinNegNom")
  grupos <- lapply(detalle, function(x) match(x, unique(x)))
  filas <- split(seq_len(nrow(l)), do.call(paste, grupos))
  negocios <- detalle[vapply(filas, function(i) i[1L], integer(1)), , drop = FALSE]
  negocios$Pedidos <- vapply(filas, function(i) length(unique(l$pedido_id[i])), integer(1))
  negocios$Lineas <- lengths(filas)
  negocios <- negocios[do.call(order, negocios[claves]), , drop = FALSE]
  rownames(negocios) <- NULL

  cantidades <- tabulate(indice, nbins = nrow(p))
  totales <- aggregate(list(Pedidos = rep(1L, nrow(p)), Lineas = cantidades, SinDetalle = cantidades == 0L),
                       list(Anio = anio), sum)
  list(negocios = negocios, totales = totales)
}
