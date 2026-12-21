# options(consulta.pedido = número de sistema); source("ConsultaPedido.R", encoding="UTF-8")
# Uso interno. El resultado completo queda en consulta_pedido, en memoria. No escribe archivos.
# SysCafe y CRM en vivo. No se consulta Pedidos.rds ni el archivo externo de PyG.
consulta_pedido <- local({
  pedido <- getOption("consulta.pedido", Sys.getenv("CONSULTA_PEDIDO"))
  if (identical(pedido,"") && interactive()) pedido <- readline("Número de sistema del pedido: ")
  if (is.numeric(pedido)) pedido <- format(pedido, scientific=FALSE, trim=TRUE)
  stopifnot(is.character(pedido), length(pedido)==1L, !is.na(pedido), grepl("^[1-9][0-9]{0,9}$",pedido))
  if (!requireNamespace("racafeBD",quietly=TRUE)) stop("Se requiere racafeBD")
  cat("Consulta interna | compañía 10 | pedido",pedido,"|",
      format(Sys.time(),tz="America/Bogota"),"Bogotá\n")
  cat("Datos de origen. 1753-01-01 y textos de fecha con solo separadores representan ausencias.\n")
  datos <- list()
  estado <- character()
  imprimir <- function(d) {
    if (!nrow(d)) return(invisible(NULL))
    for (i in seq(1L,nrow(d),by=25L)) {
      filas <- i:min(i+24L,nrow(d))
      print(as.data.frame(d[filas,,drop=FALSE]),max=length(filas)*ncol(d)+1L,row.names=FALSE)
    }
  }
  bloque <- function(nombre, expr) {
    cat("\n==",nombre,"==\n")
    tryCatch({
      d <- as.data.frame(expr)
      estado[nombre] <<- paste(nrow(d),"filas,",ncol(d),"campos")
      datos[[nombre]] <<- d
      cat(estado[[nombre]],"\n")
      imprimir(d)
      d
    },error=function(e) {
      estado[nombre] <<- "ERROR"
      cat("Error en",nombre,conditionMessage(e),"\n")
      NULL
    })
  }
  sql <- function(q) racafeBD::ConsultaSistema("syscafe",q)
  # Recuperar nombres reales para seleccionar todas las columnas, incluso las agregadas recientemente.
  # Los alias neutros evitan la conversión automática de campos que contienen 'fec' en racafeBD.
  directas <- strsplit(paste("EXPPEDID EXPPEDI1 CobPdcCr CobPxAsC CobPxAsD EmpCmp EXPACFW1 EXPFIJAC",
    "EXPCCLF EXPCEMBA EXPCREC EXPDLLOT EXPEXTCT TEXPPNDC TEXPPSAN EXPVEPED FCTFNAL FCTPYGPR FCTTEMVA",
    "PrefXCon CobPdcIn CobPdcMd CobAsgDo CobAsgCa COPASGPE AUDEXPPE EXPPEDTY CopPPxA EXPLOT1",
    "EXPVPEDT EXPCERTI EXPFNCR1 EXPLCAM EXPPCEXC FCTPREFA TEXPPNDE EXCPPXA PnaCrc1 EXPPENGE AreAsgPe"),
    " ",fixed=TRUE)[[1]]
  nacional <- c("FCTFACNA","FCTFACN3","FCTFACN2","FCNFACNA","FCNBNAC1","FCTFAFNA","FCNCTBCA")
  exterior <- strsplit(paste("FCTFACC2 FCTFACC3 FCTFACC4 FCTFACC1 FCTPAGPC FCTFACSA FCTCTBCA FCTCTBV1",
    "FCTCTBA1 PrfTotIA FCTFACNO FCTVENTA FCTCTBV2 CCOMOVC1 FCTCTBVT FCTCTBAN FCTRESP2 FrwFct EXPCTRD1 FCTCTBC3"),
    " ",fixed=TRUE)[[1]]
  otras <- c("EXPCUALO","EXPCUAEM","FCTFACN1","FCTFACCA","TESHCARE","NFORPAG","NUNIMEDI","NLINEANE","NTIPPROD")
  tablas <- unique(c(directas,nacional,exterior,otras))
  meta <- sql(paste0("SELECT TABLE_NAME tabla,COLUMN_NAME campo,DATA_TYPE tipo FROM INFORMATION_SCHEMA.COLUMNS ",
    "WHERE TABLE_SCHEMA=OBJECT_SCHEMA_NAME(OBJECT_ID(TABLE_NAME)) AND TABLE_NAME IN ('",
    paste(tablas,collapse="','"),"') ORDER BY TABLE_NAME,ORDINAL_POSITION"))
  names(meta) <- tolower(names(meta))
  campos <- function(t) meta[toupper(meta$tabla)==toupper(t),,drop=FALSE]
  consultar <- function(t, filtro, nombre=t, orden="") {
    stopifnot(t %in% tablas)
    m <- campos(t)
    if (!nrow(m)) {
      estado[nombre] <<- "sin metadatos visibles"
      return(NULL)
    }
    bloque(nombre,{
      ref <- paste0("x.[",gsub("]","]]",m$campo,fixed=TRUE),"]")
      temporal <- m$tipo %in% c("date","datetime","datetime2","smalldatetime","datetimeoffset","time")
      ref[temporal] <- paste0("CONVERT(varchar(48),",ref[temporal],",126)")
      select <- paste0(ref," AS v",seq_along(ref),collapse=",")
      d <- sql(paste("SELECT",select,"FROM",t,"x WHERE",filtro,orden))
      stopifnot(is.data.frame(d),ncol(d)==nrow(m))
      names(d) <- m$campo
      d
    })
  }
  filtro <- function(k) paste0("x.CiaCod=10 AND x.",k,"=",pedido)
  col <- function(d,k) {
    j <- match(toupper(k),toupper(names(d)))
    if (is.na(j)) return(character())
    d[[j]]
  }
  cab <- consultar("EXPPEDID",filtro("PdcCod"))
  if (is.null(cab) || nrow(cab)!=1L) stop("No se pudo identificar una cabecera única en compañía 10")
  tipo <- trimws(as.character(col(cab,"PdcTipCaf")))
  cat("Tipo de café:",if (!length(tipo) || is.na(tipo) || !nzchar(tipo)) "sin dato" else
    if (tipo=="E") "Excelso" else "Coproducto","| Venta nacional:",col(cab,"PdcVtaNal"),"\n")
  lin <- consultar("EXPPEDI1",filtro("PdcCod"),orden="ORDER BY x.PdcLin")
  lot <- consultar("EXPCUALO",filtro("CLPdcCod"),orden="ORDER BY x.CLPdcLin,x.CLLotCod")
  consultar("EXPCUAEM",filtro("CEPdcCod"),orden="ORDER BY x.CEPdcLin,x.CECns")
  for (k in c("ForPagCod","UMeCod")) {
    consultar(if (k=="ForPagCod") "NFORPAG" else "NUNIMEDI",
      sprintf("EXISTS (SELECT 1 FROM EXPPEDID p WHERE p.CiaCod=10 AND p.PdcCod=%s AND p.%s=x.%s)",pedido,k,k))
  }
  for (k in c("LinNegCod","LinProCod")) {
    consultar(if (k=="LinNegCod") "NLINEANE" else "NTIPPROD",
      sprintf("x.CiaCod=10 AND EXISTS (SELECT 1 FROM EXPPEDI1 p WHERE p.CiaCod=x.CiaCod
        AND p.PdcCod=%s AND p.%s=x.%s)",pedido,k,k))
  }
  # Sin filtros de estado, anulación, vigencia, mercado ni fecha.
  nal <- consultar("FCTFACN1",filtro("PdcCod"))
  ext <- consultar("FCTFACCA",filtro("PdcCod"))
  por_nal <- function(prf,num) sprintf("EXISTS (SELECT 1 FROM FCTFACN1 n WHERE n.CiaCod=x.CiaCod
    AND n.PdcCod=%s AND n.FcnPrf=x.%s AND n.FcnNum=x.%s)",pedido,prf,num)
  por_ext <- function(num) sprintf("EXISTS (SELECT 1 FROM FCTFACCA e WHERE e.CiaCod=x.CiaCod
    AND e.PdcCod=%s AND e.FctNum=x.%s)",pedido,num)
  cat("\nContexto de facturas completas. Los importes compartidos no se atribuyen íntegros al pedido.\n")
  for (t in nacional) consultar(t,paste("x.CiaCod=10 AND",por_nal("FcnPrf","FcnNum")))
  for (t in exterior) consultar(t,paste("x.CiaCod=10 AND",por_ext("FctNum")))
  bloque("Participación nacional por pedido en documentos relacionados",sql(paste(
    "SELECT x.FcnPrf,x.FcnNum,x.PdcCod,x.FcnLotAnu,COUNT(*) detalles,SUM(x.FcnKilLot) kg,",
    "SUM(x.FcnValLot) valor FROM FCTFACN1 x WHERE x.CiaCod=10 AND",por_nal("FcnPrf","FcnNum"),
    "GROUP BY x.FcnPrf,x.FcnNum,x.PdcCod,x.FcnLotAnu ORDER BY 1,2,3")))
  cat("\nCartera histórica completa, incluido el día en curso. Verificar tipo, cliente, prefijo y moneda.\n")
  cartera <- consultar("TESHCARE",paste0("x.CiaCod=10 AND (x.TCEPdcRef=",pedido," OR ",
    por_nal("TCEFctPrf","TCEFctNum")," OR EXISTS (SELECT 1 FROM FCTFACCA e WHERE e.CiaCod=x.CiaCod ",
    "AND e.PdcCod=",pedido," AND e.FctNum=x.TCEFctNum AND e.FctPrf=x.TCEFctPrf))"),
    orden="ORDER BY x.TCEFctPrf,x.TCEFctNum,x.SucCod,x.TCETip,x.TCEFch")
  for (t in setdiff(directas,c("EXPPEDID","EXPPEDI1"))) consultar(t,filtro("PdcCod"))

  # CRM nacional: buscar por cualquier clave. Mantener filas repetidas, ceros y textos originales.
  numeros <- function(...) {
    y <- unlist(lapply(list(...),function(x) {
      if (is.numeric(x)) format(x,scientific=FALSE,trim=TRUE) else trimws(as.character(x))
    }),use.names=FALSE)
    y <- sub("[.]0+$","",y)
    y <- sub("^0+","",y)
    unique(y[!is.na(y) & grepl("^[1-9][0-9]*$",y)])
  }
  facturas <- numeros(col(nal,"FcnNum"))
  lotes <- numeros(col(lot,"CLLotCod"),col(nal,"FcnLot"))
  cat("Facturas nacionales consultadas:",facturas,"\nLotes consultados:",lotes,"\n")
  normal <- function(x) sub("^0+","",sub("[.]0+$","",trimws(as.character(x))))
  crm <- function() {
    filtro_crm <- function(campo,ids) {
      if (!length(ids)) return("1=0")
      # Los únicos literales interpolados son dígitos validados.
      stopifnot(all(grepl("^[1-9][0-9]*$",ids)))
      sprintf("TRIM(CAST(%s AS CHAR)) REGEXP '^0*(%s)([.]0+)?$'",campo,paste(ids,collapse="|"))
    }
    q <- paste(filtro_crm("PED_SISTEMA",pedido),
               "OR",filtro_crm("FACTURA",facturas),"OR",filtro_crm("LOTE",lotes))
    d <- racafeBD::CargarDatos("CRMNALMARLOT",condicion=q)
    stopifnot(is.data.frame(d))
    hit <- function(k,ids) {
      if (!toupper(k) %in% toupper(names(d))) return(rep(NA,nrow(d)))
      normal(col(d,k)) %in% ids
    }
    d$por_pedido <- hit("PED_SISTEMA",pedido)
    d$por_factura <- hit("FACTURA",facturas)
    d$por_lote <- hit("LOTE",lotes)
    d$cliente_coincide <- hit("CLIENTE",numeros(col(cab,"CliNit")))
    negocio <- if ("LINNEG" %in% toupper(names(d))) "LINNEG" else "LIN_NEG"
    d$linea_coincide <- hit(negocio,numeros(col(lin,"LinNegCod")))
    if (nrow(d)) {
      par <- function(a,b) paste(normal(a),normal(b),sep="/")
      d$par_factura_lote <- par(col(d,"FACTURA"),col(d,"LOTE")) %in%
        par(col(nal,"FcnNum"),col(nal,"FcnLot"))
    }
    d
  }
  cat("\nCoincidencias parciales de PyG son candidatos. No se suman ni se asignan automáticamente.\n")
  resultados <- bloque("CRMNALMARLOT",crm())
  if (!is.null(resultados) && !is.null(nal) && nrow(nal)) {
    bloque("Conciliación por detalle nacional",{
      cruce <- function(i) {
        fac <- normal(col(nal,"FcnNum")[i])
        lote <- normal(col(nal,"FcnLot")[i])
        a <- normal(col(resultados,"FACTURA")) %in% fac
        b <- normal(col(resultados,"LOTE")) %in% lote
        data.frame(prefijo=col(nal,"FcnPrf")[i],factura=fac,lote=lote,
          filas_factura=sum(a),filas_lote=sum(b),filas_par=sum(a & b),
          par_y_pedido=sum(a & b & resultados$por_pedido),
          par_pedido_cliente=sum(a & b & resultados$por_pedido & resultados$cliente_coincide))
      }
      do.call(rbind,lapply(seq_len(nrow(nal)),cruce))
    })
  }
  cat("\nResumen de consultas. ERROR o metadatos ausentes no equivalen a cero registros.\n")
  imprimir(data.frame(fuente=names(estado),resultado=unname(estado)))
  datos$estado_consultas <- estado
  datos
})
