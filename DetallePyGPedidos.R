# options(pyg.pedidos=c(...)) antes de source(). Solo lectura y consola.
detalle_pyg <- local({
  pedidos <- unique(trimws(as.character(getOption("pyg.pedidos"))))
  if (!length(pedidos) || any(!grepl("^[1-9][0-9]{0,9}$",pedidos)))
    stop("Defina pyg.pedidos con los números de pedido.")
  sql <- sprintf("
    SELECT d.PdcCod pedido,d.PdcLin linea,l.LinNegCod negocio,p.PdcTipCaf tipo,p.CliNit cliente,
      d.FcnPrf prefijo,d.FcnNum factura,d.FcnLot lote, d.FcnKilLot kg,d.FcnValLot venta,
      d.FcnLotAnu anula_lote,h.FcnEtd estado,CONVERT(char(10),h.FcnFec,23) fecha,
      CONVERT(char(10),NULLIF(h.FcnFecAnu,'17530101'),23) anulacion,
      h.FcnVal total_doc,h.FcnValUsd usd_doc,h.FcnValTrm trm_doc
    FROM FCTFACN1 d LEFT JOIN FCTFACNA h ON h.CiaCod=d.CiaCod AND h.FcnPrf=d.FcnPrf AND h.FcnNum=d.FcnNum
    LEFT JOIN EXPPEDID p ON p.CiaCod=d.CiaCod AND p.PdcCod=d.PdcCod
    LEFT JOIN EXPPEDI1 l ON l.CiaCod=d.CiaCod AND l.PdcCod=d.PdcCod AND l.PdcLin=d.PdcLin
    WHERE d.CiaCod=10 AND d.PdcCod IN (%s)
    ORDER BY d.PdcCod,d.FcnNum,d.FcnLot",paste(pedidos,collapse=","))
  e <- as.data.frame(racafeBD::ConsultaSistema("syscafe",sql))
  names(e) <- tolower(names(e))
  ruta <- Sys.getenv("CRM_PYG_LOTE_RDS")
  if (!nzchar(ruta)) ruta <- "/home/compartido/data/PyGLote/pyglote_historico.rds"
  id <- function(v) {
    s <- toupper(trimws(as.character(v)))
    s <- sub("[.]0+$","",s)
    s <- sub("^0+([1-9][0-9]*)$","\\1",s)
    s[!grepl("[[:alnum:]]",s) | s %in% c("0","NA","NULL")] <- NA_character_
    s
  }
  num <- function(v) as.numeric(as.character(v))
  claves <- c("pedido","factura","lote")
  key <- function(d) {
    k <- paste(d$pedido,d$factura,d$lote,sep="/")
    k[!complete.cases(d[claves])] <- NA_character_
    k
  }
  for (k in c(claves,"negocio","cliente")) e[[k]] <- id(e[[k]])
  e$key <- key(e)
  e$kg <- num(e$kg)
  e$venta <- num(e$venta)
  par <- function(f,l) ifelse(is.na(f)|is.na(l),NA_character_,paste(f,l,sep="/"))
  pares <- na.omit(par(e$factura,e$lote))
  leer <- function(d,fuente) {
    d <- as.data.frame(d)
    names(d) <- toupper(trimws(names(d)))
    stopifnot(!anyDuplicated(names(d)),all(c("PED_SISTEMA","FACTURA","LOTE") %in% names(d)))
    if (fuente=="RDS") stopifnot("TIP" %in% names(d))
    pos <- which(id(d$PED_SISTEMA) %in% pedidos | par(id(d$FACTURA),id(d$LOTE)) %in% pares)
    d <- d[pos,,drop=FALSE]
    campo <- function(...) {
      a <- intersect(c(...),names(d))
      if (length(a)) return(d[[a[1]]])
      rep(NA_character_,nrow(d))
    }
    z <- data.frame(fuente=rep(fuente,length(pos)),fila=pos,pedido=id(d$PED_SISTEMA),
      factura=id(d$FACTURA),lote=id(d$LOTE),tip=id(campo("TIP")),suc=id(campo("SUCURSAL")),
      cliente=id(campo("CLIENTE")),negocio=id(campo("LINNEG","LIN_NEG")),
      fecha=as.character(campo("FECFACTURA","FEC_FACTURA")),periodo=campo("ANOMES_FACT"),
      kg=num(campo("KILOS")),venta=num(campo("VR_FACTURA_COMER")),usd=num(campo("USD_VR_FACTURA")),
      mp=num(campo("MATERIA_PRIMA_COMER")),ajuste=num(campo("AJUSTE_COSTO_VENTAS")),
      costo=num(campo("COSTO_VENTAS_COMER")),mnfcc=num(campo("MNFCC","MARGEN")))
    z$key <- key(z)
    z$cruce <- ifelse(is.na(z$key) | !z$key %in% na.omit(e$key),"candidato",
                      ifelse(fuente=="RDS" & !z$tip %in% "NAL","otro TIP","exacto"))
    list(filas=z,original=d)
  }
  r <- leer(readRDS(ruta),"RDS")
  cna <- leer(racafeBD::CargarDatos("CRMNALMARLOT"),"CRM")
  z <- rbind(r$filas,cna$filas)
  imprimir <- function(d) if (nrow(d)) print(d,row.names=FALSE,digits=12,max=.Machine$integer.max) else cat("Sin filas\n")
  cat("SysCafe nacional | compañía 10 | importes del documento completo, incluso si es compartido\n")
  imprimir(unique(e[c("prefijo","factura","fecha","estado","anulacion","total_doc","usd_doc","trm_doc")]))
  cat("Detalle ERP por línea\n")
  imprimir(e[c(claves,"linea","negocio","tipo","cliente","prefijo","anula_lote","kg","venta")])
  cat("Movimientos originales por posición. Candidatos y otros TIP excluidos de los netos.\n")
  imprimir(z[order(z$pedido,z$factura,z$lote,z$fuente),setdiff(names(z),"key")])
  medidas <- c("kg","venta","mp","ajuste","costo","mnfcc")
  neto <- function(v) if (!length(v) || any(!is.finite(v))) NA_real_ else sum(v)
  grupos <- split(seq_len(nrow(e)),e$key)
  resumir <- function(i) {
    a <- e[i,,drop=FALSE]
    k <- a$key[1]
    b <- z[z$cruce=="exacto" & z$key==k,,drop=FALSE]
    res <- data.frame(llave=k,erp=nrow(a),estado=paste(unique(a$estado),collapse="/"),
                      kg_erp=neto(a$kg),venta_erp=neto(a$venta))
    for (f in c("RDS","CRM")) {
      m <- b[b$fuente==f,,drop=FALSE]
      res[[f]] <- nrow(m)
      valores <- vapply(m[medidas],neto,numeric(1))
      for (v in medidas) res[[paste0(v,"_",f)]] <- valores[v]
      res[[paste0("cero_",f)]] <- if (nrow(m)<2 || anyNA(valores)) NA else all(abs(valores)<0.005)
    }
    res
  }
  resumen <- do.call(rbind,lapply(grupos,resumir))
  if (length(grupos)) {
    cat("Netos por pedido/factura/lote. Cero evalúa las seis medidas con al menos dos movimientos.\n")
    cat("NA indica ausencia o dato insuficiente. Verificar cliente, negocio, moneda y período antes de interpretar.\n")
    imprimir(resumen)
    delta <- resumen[resumen$RDS>0 & resumen$CRM>0,c("llave","RDS","CRM"),drop=FALSE]
    i <- match(delta$llave,resumen$llave)
    for (v in medidas) delta[[v]] <- resumen[[paste0(v,"_CRM")]][i] - resumen[[paste0(v,"_RDS")]][i]
    cat("Diferencias aritméticas CRM menos RDS, solo con ambas fuentes\n")
    imprimir(delta)
  } else delta <- NULL
  cat("Sin detalle nacional ERP:",paste(setdiff(pedidos,e$pedido),collapse=", "),
      "| filas ERP sin llave:",sum(is.na(e$key)),"\n")
  list(erp=e,movimientos=z,resumen=resumen,diferencias=delta,rds=r$original,crm=cna$original)
})
