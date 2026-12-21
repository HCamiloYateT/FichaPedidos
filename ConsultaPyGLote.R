# source("ConsultaPyGLote.R", encoding="UTF-8")
# Lee únicamente el histórico PyGLote. Reutiliza consulta_pedido si corresponde al pedido solicitado.
# Sin consulta previa: options(consulta.pedido=..., pyg.facturas=c(...), pyg.lotes=c(...)).
# No sustituye el PyG nacional. Los cruces son candidatos y pueden incluir otras operaciones.
consulta_pyg <- NULL
consulta_pyg <- local({
  id <- function(x) {
    if (!length(x)) return(character())
    y <- if (is.numeric(x)) format(x,scientific=FALSE,trim=TRUE,digits=15) else as.character(x)
    y <- sub("[.]0+$","",trimws(y))
    y <- sub("^0+(?=[0-9]+$)","",y,perl=TRUE)
    y[is.na(x) | y %in% c("","0","NA","NULL")] <- NA_character_
    y
  }
  campo <- function(x,n) {
    j <- match(toupper(n),toupper(trimws(names(x))))
    if (!is.na(j)) x[[j]]
  }
  claves <- function(...) unique(Filter(function(x) !is.na(x),unlist(lapply(list(...),id),use.names=FALSE)))
  base <- get0("consulta_pedido",ifnotfound=NULL)
  anterior <- id(campo(base$EXPPEDID,"PdcCod"))
  pedido <- id(getOption("consulta.pedido",anterior))
  if (length(pedido)!=1L || is.na(pedido) || !grepl("^[1-9][0-9]{0,9}$",pedido))
    stop("Define options(consulta.pedido=...) con el número de sistema")
  if (!identical(pedido,anterior)) base <- NULL
  ruta <- Sys.getenv("CRM_PYG_LOTE_RDS")
  if (!nzchar(ruta)) ruta <- "/home/compartido/data/PyGLote/pyglote_historico.rds"
  if (!file.exists(ruta)) stop("No se encontró el histórico. Define CRM_PYG_LOTE_RDS con la ruta correcta.")
  d <- readRDS(ruta)
  if (!is.data.frame(d)) stop("El histórico debe ser una tabla")
  d <- as.data.frame(d)
  names(d) <- toupper(trimws(names(d)))
  if (anyDuplicated(names(d))) stop("Columnas ambiguas en el histórico")
  faltan <- setdiff(c("PED_SISTEMA","FACTURA","LOTE"),names(d))
  if (length(faltan)) stop("Faltan columnas en el RDS: ",paste(faltan,collapse=", "))
  n <- base$FCTFACN1
  f <- claves(campo(n,"FcnNum"),getOption("pyg.facturas"))
  l <- claves(campo(n,"FcnLot"),campo(base$EXPCUALO,"CLLotCod"),getOption("pyg.lotes"))
  cat("PyGLote bruto | pedido",pedido,"| archivo",basename(ruta),"| filas",nrow(d),"\n")
  cat("Facturas:",f,"\nLotes:",l,"\n")
  if (!length(f) || !length(l)) cat("Búsqueda parcial: faltan identificadores de factura o lote.\n")
  a <- id(d$PED_SISTEMA)==pedido
  a[is.na(a)] <- FALSE
  b <- id(d$FACTURA) %in% f
  c_lote <- id(d$LOTE) %in% l
  sel <- which(a | b | c_lote)
  x <- d[sel,,drop=FALSE]
  x$por_pedido <- a[sel]
  x$por_factura <- b[sel]
  x$por_lote <- c_lote[sel]
  cat("Coincidencias por pedido",sum(a),"| factura",sum(b),"| lote",sum(c_lote),
      "| filas distintas por posición",length(sel),"\n")
  cliente <- claves(campo(base$EXPPEDID,"CliNit"))
  if (length(cliente) && "CLIENTE" %in% names(x)) x$mismo_cliente <- id(x$CLIENTE) %in% cliente
  num <- id(x$FACTURA)
  lote <- id(x$LOTE)
  comparar <- function(tab,fac,lot) {
    if (!is.data.frame(tab) || !nrow(tab)) return(NULL)
    fo <- id(campo(tab,fac))
    lo <- id(campo(tab,lot))
    stopifnot(length(fo)==nrow(tab),length(lo)==nrow(tab))
    do.call(rbind,lapply(seq_len(nrow(tab)),function(i) {
      j <- which(num==fo[i] & lote==lo[i])
      k <- j[x$por_pedido[j]]
      data.frame(factura=fo[i],lote=lo[i],filas_par=length(j),con_pedido=length(k),
                 revision=if (!length(j)) "sin par" else if (!length(k)) "revisar pedido" else
                   if (length(k)>1L) "varias filas" else "coincidencia candidata")
    }))
  }
  detalle <- comparar(n,"FcnNum","FcnLot")
  if (!is.null(detalle)) {
    detalle$prefijo <- campo(n,"FcnPrf")
    detalle$kg_syscafe <- campo(n,"FcnKilLot")
    detalle$valor_syscafe <- campo(n,"FcnValLot")
    cat("Detalle nacional de SysCafe frente al RDS, sin exigir cliente, sucursal o negocio\n")
    print(detalle,row.names=FALSE,max=length(detalle)*nrow(detalle)+1L)
  } else cat("Sin detalle nacional en memoria. Solo se muestran las coincidencias por identificador.\n")
  if (length(sel)) {
    cat("Filas originales y motivos del cruce. No sumar coincidencias parciales o repetidas.\n")
    for (i in seq(1L,nrow(x),by=20L)) {
      y <- x[i:min(i+19L,nrow(x)),,drop=FALSE]
      print(y,row.names=FALSE,max=ncol(y)*nrow(y)+1L)
    }
  } else cat("Ninguna coincidencia con los identificadores buscados en este archivo.\n")
  list(pedido=pedido,filas=x,conciliacion=detalle)
})
