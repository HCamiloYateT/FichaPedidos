# Solo lectura. Configurar pyg.cierre según el último mes publicado.
auditoria_pyg <- local({
  cierre <- getOption("pyg.cierre","2026-10")
  meses <- getOption("pyg.meses",24L)
  n <- getOption("pyg.por_estrato",3L)
  stopifnot(length(cierre)==1, grepl("^[0-9]{4}-(0[1-9]|1[012])$",cierre),
            meses %in% 1:120, n %in% 1:100)
  fin <- as.Date(paste0(cierre,"-01"))
  inicio <- tail(seq(fin,by="-1 month",length.out=meses),1)
  hasta <- seq(fin,by="month",length.out=2)[2]
  ruta <- Sys.getenv("CRM_PYG_LOTE_RDS")
  if (!nzchar(ruta)) ruta <- "/home/compartido/data/PyGLote/pyglote_historico.rds"
  bruto <- readRDS(ruta)
  crm <- racafeBD::CargarDatos("CRMNALMARLOT")
  sql <- sprintf("
    SELECT CONVERT(char(7),h.FcnFec,23) mes,d.PdcCod pedido,d.PdcLin linea,
      l.LinNegCod negocio,p.PdcTipCaf tipo,p.CliNit cliente,d.FcnPrf prefijo,
      d.FcnNum factura,d.FcnLot lote,d.FcnKilLot kg,d.FcnValLot venta,h.FcnEtd estado,
      CASE WHEN h.FcnFecAnu >= '17530102' OR d.FcnLotAnu IN ('S','1') THEN 1 ELSE 0 END anulada
    FROM FCTFACN1 d JOIN FCTFACNA h ON h.CiaCod=d.CiaCod AND h.FcnPrf=d.FcnPrf AND h.FcnNum=d.FcnNum
    LEFT JOIN EXPPEDID p ON p.CiaCod=d.CiaCod AND p.PdcCod=d.PdcCod
    LEFT JOIN EXPPEDI1 l ON l.CiaCod=d.CiaCod AND l.PdcCod=d.PdcCod AND l.PdcLin=d.PdcLin
    WHERE d.CiaCod=10 AND h.FcnFec >= '%s' AND h.FcnFec < '%s'",
    format(inicio,"%Y%m%d"),format(hasta,"%Y%m%d"))
  x <- as.data.frame(racafeBD::ConsultaSistema("syscafe",sql))
  names(x) <- tolower(names(x))
  if (!nrow(x)) stop("Sin detalle nacional en el intervalo.")
  id <- function(v) {
    s <- toupper(trimws(as.character(v)))
    s <- sub("[.]0+$","",s)
    s <- sub("^0+([1-9][0-9]*)$","\\1",s)
    s[!grepl("[[:alnum:]]",s) | s %in% c("0","NA","NULL")] <- NA_character_
    s
  }
  num <- function(v) as.numeric(as.character(v))
  claves <- c("pedido","factura","lote")
  for (k in c(claves,"negocio","tipo","cliente","prefijo")) x[[k]] <- id(x[[k]])
  llave <- function(d) {
    z <- paste(d$pedido,d$factura,d$lote,sep="/")
    z[!complete.cases(d[claves])] <- NA_character_
    z
  }
  multiple <- function(z) duplicated(z) | duplicated(z,fromLast=TRUE)
  x$key <- llave(x)
  x$kg <- num(x$kg)
  x$venta <- num(x$venta)
  x$ambiguo <- multiple(x$key) | is.na(x$key)
  x <- x[order(x$mes,x$negocio,x$tipo,x$pedido,x$factura,x$lote),]
  cat("Nacional | compañía 10 | mes de factura",format(inicio,"%Y-%m"),"a",cierre,"\n")
  print(table(x$estado,x$anulada,useNA="ifany"))
  leer <- function(d,fuente) {
    d <- as.data.frame(d)
    names(d) <- toupper(trimws(names(d)))
    stopifnot(!anyDuplicated(names(d)),all(c("PED_SISTEMA","FACTURA","LOTE") %in% names(d)))
    if (fuente=="RDS") {
      stopifnot("TIP" %in% names(d))
      d <- d[id(d$TIP) %in% "NAL",,drop=FALSE]
    }
    campo <- function(...) {
      a <- intersect(c(...),names(d))
      if (length(a)) return(d[[a[1]]])
      cat(fuente,"sin campo",list(...)[[1]],"\n")
      rep(NA_real_,nrow(d))
    }
    y <- data.frame(pedido=id(d$PED_SISTEMA),factura=id(d$FACTURA),lote=id(d$LOTE),
      negocio=id(campo("LINNEG","LIN_NEG")),cliente=id(campo("CLIENTE")),suc=id(campo("SUCURSAL")),
      kg=num(campo("KILOS")),venta=num(campo("VR_FACTURA_COMER")),
      mp=num(campo("MATERIA_PRIMA_COMER")),ajuste=num(campo("AJUSTE_COSTO_VENTAS")),
      margen=num(campo("MNFCC","MARGEN")))
    y$key <- llave(y)
    cat(fuente,"filas leídas",nrow(y),"sin llave completa",sum(is.na(y$key)),"\n")
    j <- match(x$key,y$key,incomparables=NA)
    estado <- ifelse(is.na(x$key),"sin llave",ifelse(is.na(j),"ausente",
              ifelse(multiple(y$key)[j],"varias","una")))
    j[estado!="una" | x$ambiguo] <- NA_integer_
    z <- y[j,,drop=FALSE]
    z$estado <- estado
    z
  }
  r <- leer(bruto,"RDS")
  cna <- leer(crm,"CRM")
  x$rds <- r$estado
  x$crm <- cna$estado
  x$mp_rds <- r$mp
  x$mp_crm <- cna$mp
  x$mnfcc_rds <- r$margen
  x$mnfcc_crm <- cna$margen
  activo <- x$anulada==0
  alertas <- list()
  marcar <- function(nombre,cond) {
    alertas[[nombre]] <<- which(cond)
  }
  marcar("Llave incompleta",is.na(x$key))
  marcar("Varios detalles ERP por llave",x$ambiguo & !is.na(x$key))
  marcar("Anulada con registro financiero",!activo & (x$rds %in% c("una","varias") |
                                                        x$crm %in% c("una","varias")))
  marcar("Solo RDS",activo & x$rds=="una" & x$crm=="ausente")
  marcar("Sin ambas fuentes",activo & x$rds=="ausente" & x$crm=="ausente")
  marcar("Solo CRM",activo & x$crm=="una" & x$rds=="ausente")
  for (f in c("RDS","CRM")) {
    z <- if (f=="RDS") r else cna
    ok <- activo & !x$ambiguo & z$estado=="una"
    marcar(paste(f,"varias filas"),activo & z$estado=="varias")
    marcar(paste(f,"cliente o negocio distinto"),ok & (z$cliente!=x$cliente | z$negocio!=x$negocio))
    marcar(paste(f,"sucursal distinta del prefijo"),ok & z$suc!=x$prefijo)
    marcar(paste(f,"kg distintos"),ok & abs(z$kg-x$kg)>0.01)
    marcar(paste(f,"venta distinta"),ok & abs(z$venta-x$venta)>1)
    marcar(paste(f,"kg o venta sin comparar"),ok & !complete.cases(z[c("kg","venta")],x[c("kg","venta")]))
    marcar(paste(f,"margen ausente"),ok & is.na(z$margen))
    for (campo in c("mp","ajuste")) {
      i <- which(ok & is.finite(z[[campo]]) & z[[campo]]!=0 & is.finite(x$kg))
      grupo <- split(i,paste(x$lote[i],round(z[[campo]][i],2)))
      riesgo <- Filter(function(a) length(unique(x$factura[a]))>1 && length(unique(x$kg[a]))>1,grupo)
      marcar(paste(f,campo,"repetido con kg distintos"),seq_len(nrow(x)) %in% unlist(riesgo))
    }
  }
  cat("Cobertura de detalles vigentes. Una fila indica coincidencia por pedido, factura y lote.\n")
  print(table(RDS=x$rds[activo],CRM=x$crm[activo]))
  estrato <- paste(x$mes,x$negocio,x$tipo)
  grupos <- split(which(activo & !is.na(x$pedido)),estrato[activo & !is.na(x$pedido)])
  # Espaciar la selección a lo largo del consecutivo de cada estrato.
  muestra <- do.call(rbind,lapply(grupos,function(i) {
    p <- unique(x$pedido[i])
    a <- i[match(p[round(seq(1,length(p),length.out=min(n,length(p))))],x$pedido[i])]
    x[a,c("mes","negocio","tipo","pedido")]
  }))
  cat("Muestra por mes, negocio y tipo. Pedidos únicos",length(unique(muestra$pedido)),"\n")
  if (length(grupos)) print(data.frame(estrato=names(grupos),
    pedidos=sapply(grupos,function(i) length(unique(x$pedido[i]))),
    muestra=sapply(grupos,function(i) {
      p <- unique(x$pedido[i])
      paste(p[round(seq(1,length(p),length.out=min(n,length(p))))],collapse=", ")
    }),
    detalles=lengths(grupos),sin_crm=sapply(grupos,function(i) sum(x$crm[i]=="ausente")),
    sin_rds=sapply(grupos,function(i) sum(x$rds[i]=="ausente"))),row.names=FALSE)
  cat("Señales sobre todo el período. Pueden coincidir en un mismo detalle.\n")
  print(data.frame(control=names(alertas),filas=lengths(alertas),
    pedidos=sapply(alertas,function(i) length(unique(na.omit(x$pedido[i])))),
    ejemplos=sapply(alertas,function(i) paste(head(unique(x$pedido[i]),5),collapse=", "))),row.names=FALSE)
  cols <- c("mes","negocio","tipo","pedido","factura","lote","kg","venta","rds","crm","mp_rds","mp_crm")
  prioridad <- unique(c(unlist(alertas[grep("repetido",names(alertas))]),unlist(lapply(alertas,head,3))))
  cat("Ejemplos priorizados. La repetición de costos requiere validar el prorrateo.\n")
  print(x[head(prioridad,40),cols],row.names=FALSE)
  cat("Control solicitado\n")
  print(x[x$pedido %in% as.character(getOption("pyg.control",character())),cols],row.names=FALSE)
  list(muestra=muestra,detalle=x,alertas=alertas,rds=r,crm=cna)
})
