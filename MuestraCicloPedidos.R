# source("MuestraCicloPedidos.R", encoding = "UTF-8") o Rscript --vanilla MuestraCicloPedidos.R
# Opcional antes de source(): options(ciclo.meses=6, ciclo.por_estrato=1, ciclo.semilla=17, ciclo.hasta="2026-11")
# Tipo predeterminado: café E/N. Para contrato: options(ciclo.tipo="contrato").
# "hasta" limita el mes de CREACIÓN. Se sigue cada pedido hasta la última evidencia disponible hoy.
# Solo consola. Contiene datos comerciales por pedido para revisión interna.
local({
  if (!requireNamespace("racafeBD", quietly=TRUE)) stop("Se requiere racafeBD")
  zona <- "America/Bogota"
  hoy <- as.Date(Sys.time(), tz=zona)
  entero <- function(nombre, defecto, maximo) {
    x <- getOption(nombre, defecto)
    if (!is.numeric(x) || length(x)!=1L || !is.finite(x) || x<1 || x>maximo || x!=floor(x))
      stop(nombre, " debe ser entero entre 1 y ", maximo)
    as.integer(x)
  }
  meses <- entero("ciclo.meses", 12, 120)
  cantidad <- entero("ciclo.por_estrato", 1, 10)
  tipo <- getOption("ciclo.tipo","cafe")
  stopifnot(is.character(tipo),length(tipo)==1L,tipo %in% c("cafe","contrato"))
  campo <- if (tipo=="cafe") "PdcTipCaf" else "PdcTipCnt"
  if (!is.null(getOption("ciclo.por_mes"))) message("Se reemplazó ciclo.por_mes por ciclo.por_estrato.")
  semilla <- entero("ciclo.semilla", 17, 999999)
  hasta <- getOption("ciclo.hasta", format(hoy, "%Y-%m"))
  stopifnot(is.character(hasta), length(hasta)==1, grepl("^[0-9]{4}-(0[1-9]|1[012])$", hasta))
  fin <- as.Date(paste0(hasta,"-01"))
  stopifnot(fin <= hoy, fin >= as.Date("1900-01-01"))
  periodo <- rev(seq(fin, by="-1 month", length.out=meses))
  limite <- min(seq(fin, by="month", length.out=2)[2], hoy+1)
  fecha <- function(x) format(x,"%Y%m%d")
  sql <- function(q) {
    d <- racafeBD::ConsultaSistema("syscafe", q)
    stopifnot(is.data.frame(d))
    names(d) <- tolower(names(d))
    d
  }
  mostrar <- function(d) {
    if (nrow(d)) print(as.data.frame(d), row.names=FALSE, max=length(d)*nrow(d)+1L)
    else cat("  Sin registros vinculados\n")
  }
  id <- function(x) {
    y <- if (is.numeric(x)) format(x, scientific=FALSE, trim=TRUE) else as.character(x)
    y <- sub("[.]0+$","",trimws(y))
    y <- sub("^0+(?=[0-9]+$)", "", y, perl=TRUE)
    y[is.na(x) | y==""] <- NA_character_
    y
  }
  # El DISTINCT da una participación por pedido en cada estrato, incluso sin línea o tipo.
  seleccion <- sql(sprintf("
    WITH base AS (
      SELECT DISTINCT p.PdcCod pedido, CONVERT(char(7),p.PdcFecCre,23) mes,l.LinNegCod negocio,
        NULLIF(LTRIM(RTRIM(CONVERT(varchar(100),p.%s))),'') tipo
      FROM EXPPEDID p LEFT JOIN EXPPEDI1 l ON p.CiaCod=l.CiaCod AND p.PdcCod=l.PdcCod
      WHERE p.CiaCod=10 AND p.PdcFecCre>='%s' AND p.PdcFecCre<'%s'
    ), muestra AS (
      SELECT *,COUNT(*) OVER(PARTITION BY mes,negocio,tipo) disponibles,
        ROW_NUMBER() OVER(PARTITION BY mes,negocio,tipo
          ORDER BY CHECKSUM(CONCAT(%d,'/',mes,'/',negocio,'/',tipo,'/',pedido)),pedido) posicion
      FROM base
    )
    SELECT m.mes,m.negocio,m.tipo,m.disponibles,m.posicion,m.pedido,p.CliNit cliente,p.PdcEst estado,p.PdcCerrado cierre_manual,
      CONVERT(char(10),p.PdcFecCre,23) creado,p.UMeCod empaque,p.ForPagCod forma,f.ForPagNom condicion,
      f.ForPagFrf referencia,f.ForPagPlz plazo,f.ForPagAnt anticipo,p.PdcAsgCaf asigna_cafe,
      p.PdcAsgDol asigna_usd,p.PdcCafCmp comprado,CONVERT(char(10),p.PdcFecCmp,23) compra
    FROM muestra m JOIN EXPPEDID p ON p.CiaCod=10 AND p.PdcCod=m.pedido
    LEFT JOIN NFORPAG f ON p.ForPagCod=f.ForPagCod WHERE m.posicion<=%d ORDER BY m.mes,m.negocio,m.tipo,m.posicion",
    campo,fecha(periodo[1]),fecha(limite),semilla,cantidad))
  cat("Compañía 10 | mes de creación | Bogotá",as.character(hoy),"| semilla",semilla,"\n")
  if (!nrow(seleccion)) stop("Sin pedidos para este período")
  cat("Hasta",cantidad,"por mes, LinNegCod y",campo,"| NA indica dato faltante.\n")
  mostrar(seleccion[c("mes","negocio","tipo","disponibles","posicion","pedido")])
  etiquetas <- paste(ifelse(is.na(seleccion$negocio),"sin línea",seleccion$negocio),
                     ifelse(is.na(seleccion$tipo),"sin tipo",seleccion$tipo),sep="/")
  grupos <- split(etiquetas,id(seleccion$pedido))
  p <- seleccion[!duplicated(seleccion$pedido),
                 setdiff(names(seleccion),c("negocio","tipo","disponibles","posicion")),drop=FALSE]
  p$estratos <- vapply(grupos[id(p$pedido)],paste,character(1),collapse=", ",USE.NAMES=FALSE)
  cat("Pedidos únicos por mes (una ficha por pedido)\n")
  print(table(factor(p$mes, levels=format(periodo,"%Y-%m"))))
  codigos <- id(p$pedido)
  stopifnot(!anyNA(codigos), all(grepl("^[0-9]+$",codigos)), !anyDuplicated(codigos))
  # Una factura compartida puede aparecer en varios lotes de consulta.
  lotes_sql <- split(codigos,ceiling(seq_along(codigos)/400))
  leer <- function(q) do.call(rbind,unname(lapply(lotes_sql,function(ids) {
    sql(gsub("@ids",paste(ids,collapse=","),q,fixed=TRUE))
  })))
  lineas <- leer("
    SELECT PdcCod pedido,PdcLin linea,LinNegCod negocio,PdcCan cantidad,
      CONVERT(char(10),PdcFecEst,23) pactada,CONVERT(char(10),PdcFecEmb,23) embarque,
      CONVERT(char(10),PdcFecMP,23) llenado FROM EXPPEDI1
    WHERE CiaCod=10 AND PdcCod IN (@ids) ORDER BY pedido,linea")
  lotes <- leer("
    SELECT CLPdcCod pedido,CLPdcLin linea,CLLotCod lote,CLSucCod suc,CLLotEst estado,
      CONVERT(char(10),CLLotFec,23) asignado,CLLotCan cantidad,
      CONVERT(char(10),CLLotFecPr,23) produccion,CLLotSacPr producidos,
      CONVERT(char(10),CLLotFchDe,23) despacho,CLLotSacDe despachados
    FROM EXPCUALO WHERE CiaCod=10 AND CLPdcCod IN (@ids) ORDER BY pedido,linea,lote")
  embarques <- leer("
    SELECT CEPdcCod pedido,CEPdcLin linea,CEPdcResNr reserva,CEPdcEstEm estado,CECnfEmb confirmado,
      CONVERT(char(10),CEPdcFecEm,23) zarpe,CONVERT(nvarchar(60),CEFecEnvFa,126) envio,
      CONVERT(nvarchar(60),CEFecEntFa,126) recepcion,CONVERT(nvarchar(60),CEFecPago,126) pago_informado,
      CEFacPag referencia_pago FROM EXPCUAEM WHERE CiaCod=10 AND CEPdcCod IN (@ids) ORDER BY pedido,linea")
  # Una fila por detalle. Saldo y valor de cabecera se imprimen una sola vez por documento y pedido.
  fact <- leer("
    SELECT h.PdcCod pedido,h.PdcLin linea,'EXT' mercado,h.FctPrf prefijo,h.FctNum factura,
      CONVERT(char(10),h.FctFec,23) emision,CONVERT(char(10),h.FctFecVto,23) vence,
      CONVERT(char(10),h.FctFecAnu,23) anulacion,h.FctEtd estado,h.FctVal total,h.FctSal saldo,
      d.FctLot lote,d.FctLotAnu anula_lote,d.FctKilLot kg,d.FctValLot valor_lote,
      CAST(NULL AS int) pedidos_doc
    FROM FCTFACCA h LEFT JOIN FCTFACC2 d ON h.CiaCod=d.CiaCod AND h.FctNum=d.FctNum
    WHERE h.CiaCod=10 AND h.PdcCod IN (@ids)
    UNION ALL
    SELECT d.PdcCod,d.PdcLin,'NAL',d.FcnPrf,d.FcnNum,CONVERT(char(10),h.FcnFec,23),
      CONVERT(char(10),h.FcnFecVto,23),CONVERT(char(10),h.FcnFecAnu,23),h.FcnEtd,h.FcnVal,h.FcnSal,
      d.FcnLot,d.FcnLotAnu,d.FcnKilLot,d.FcnValLot,
      (SELECT COUNT(DISTINCT t.PdcCod) FROM FCTFACN1 t WHERE t.CiaCod=d.CiaCod AND t.FcnPrf=d.FcnPrf
       AND t.FcnNum=d.FcnNum)
    FROM FCTFACN1 d LEFT JOIN FCTFACNA h ON d.CiaCod=h.CiaCod AND d.FcnPrf=h.FcnPrf AND d.FcnNum=h.FcnNum
    WHERE d.CiaCod=10 AND d.PdcCod IN (@ids) ORDER BY pedido,emision,factura,lote")
  # Conservar también referencias directas sin factura y candidatos de facturas compartidas.
  cortes <- sql(sprintf("SELECT DISTINCT CONVERT(char(10),TCEFch,23) corte FROM TESHCARE
    WHERE CiaCod=10 AND TCEFch<'%s' ORDER BY corte",fecha(hoy)))$corte
  cartera <- leer(sprintf("
    SELECT TCEPdcRef pedido,TCEFctPrf prefijo,TCEFctNum factura,PerCod cliente,
      SucCod suc,TCETip tipo,CONVERT(char(10),TCEFch,23) corte,TCEEst estado,TCESgl sigla,
      TCETot total,TCESal saldo,CONVERT(char(10),TCEFchVto,23) vence,TCEFchRef referencia
    FROM TESHCARE WHERE CiaCod=10 AND TCEFch<'%s' AND (TCEPdcRef IN (@ids)
      OR TCEFctNum IN (SELECT FcnNum FROM FCTFACN1 WHERE CiaCod=10 AND PdcCod IN (@ids))
      OR TCEFctNum IN (SELECT FctNum FROM FCTFACCA WHERE CiaCod=10 AND PdcCod IN (@ids)))
    ORDER BY suc,tipo,prefijo,factura,corte",fecha(hoy)))
  if (length(lotes_sql)>1L) {
    llave <- c("suc","tipo","corte","prefijo","factura")
    cartera <- unique(cartera)
    if (anyDuplicated(cartera[llave])) stop("Cartera cambió entre consultas. Repetir diagnóstico.")
    cartera <- cartera[do.call(order,cartera[c("suc","tipo","prefijo","factura","corte")]),,drop=FALSE]
  }
  if (!all(cartera$corte %in% cortes)) stop("Cortes cambiaron durante la lectura. Repetir diagnóstico.")
  ultimo <- if (length(cortes)) tail(cortes,1) else NA_character_
  cat("Último corte de cartera:",ultimo,"| cambios de saldo observados, sin inferir recaudos.\n")
  cat("Zarpe puede ser estimado. Condición del maestro actual. Importes originales sin convertir moneda.\n")

  pyg <- function(nombre, datos) tryCatch({
    d <- as.data.frame(datos)
    names(d) <- toupper(trimws(names(d)))
    stopifnot(!anyDuplicated(names(d)))
    alias <- c(LINNEG="LIN_NEG",MNFCC="MARGEN",FECFACTURA="FEC_FACTURA")
    for (k in setdiff(names(alias),names(d))) d[[k]] <- d[[alias[[k]]]]
    campos <- c("PED_SISTEMA","CLIENTE","LINNEG","FACTURA","LOTE","SUCURSAL")
    if (!all(campos %in% names(d))) stop("Faltan ",paste(setdiff(campos,names(d)),collapse=", "))
    d <- d[id(d$PED_SISTEMA) %in% codigos,,drop=FALSE]
    for (k in campos) d[[k]] <- id(d[[k]])
    d$repetida <- duplicated(d[campos]) | duplicated(d[campos],fromLast=TRUE)
    d
  }, error=function(e) {
    cat(nombre,"no disponible:",conditionMessage(e),"\n")
    NULL
  })
  ruta <- Sys.getenv("CRM_PYG_LOTE_RDS")
  if (!nzchar(ruta)) ruta <- "/home/compartido/data/PyGLote/pyglote_historico.rds"
  fuentes <- list(Bruto=pyg("RDS",readRDS(ruta)),
                  Nacional=pyg("CRMNALMARLOT",racafeBD::CargarDatos("CRMNALMARLOT")))
  presente <- function(x) {
    y <- trimws(as.character(x))
    !is.na(x) & !y %in% c("","0","NA","NULL","00/00/0000") & !grepl("^(1753|1900)-01-01",y)
  }
  documento <- function(d) paste(trimws(d$prefijo),id(d$factura),sep="/")
  seguir <- function(codigo, cliente, f) {
    directo <- id(cartera$pedido) %in% codigo & id(cartera$cliente) %in% cliente & !is.na(cliente)
    candidato <- documento(cartera) %in% documento(f) & id(cartera$cliente) %in% cliente &
      !is.na(cliente) & !is.na(cartera$prefijo) & !is.na(cartera$factura)
    cta <- cartera[directo | candidato,,drop=FALSE]
    faltan <- setdiff(unique(documento(f)),unique(documento(cta)))
    if (length(faltan)) cat("Documentos sin coincidencia exacta en cartera:",faltan,"\n")
    if (!nrow(cta)) {
      cat("Sin historia vinculada. Verificar cobertura y referencias.\n")
      return("sin historia")
    }
    cta$vinculo <- ifelse(id(cta$pedido) %in% codigo,"pedido","solo documento y cliente")
    # La variación se mide entre observaciones. Puede incluir ajustes y no demuestra un pago.
    grupos <- split(seq_len(nrow(cta)),interaction(cta$suc,cta$tipo,documento(cta),drop=TRUE))
    for (g in grupos) {
      h <- cta[g,,drop=FALSE]
      n <- nrow(h)
      pos <- match(h$corte,cortes)
      h$delta_saldo <- c(NA_real_,diff(as.numeric(as.character(h$saldo))))
      h$delta_saldo[c(FALSE,diff(pos)>1)] <- NA_real_
      h$ultimo_corte <- h$corte==ultimo
      salto <- c(diff(pos)>1, FALSE)
      cambia <- c(TRUE, diff(pos)>1 | as.character(head(h$saldo,-1))!=as.character(tail(h$saldo,-1)) |
                    head(h$estado,-1)!=tail(h$estado,-1) | head(h$vinculo,-1)!=tail(h$vinculo,-1))
      h$ausente_desde <- cortes[pos+1L]
      h$ausente_desde[!salto & seq_len(n)<n] <- NA
      h$mostrar <- cambia | salto | seq_len(n)==n
      mostrar(h[which(is.na(h$mostrar) | h$mostrar),setdiff(names(h),c("cliente","pedido","mostrar"))])
    }
    actual <- cta[cta$corte==ultimo,,drop=FALSE]
    if (!nrow(actual)) return("ausente del último corte")
    if (any(actual$saldo>0 & actual$vinculo=="pedido",na.rm=TRUE)) return("saldo positivo vinculado")
    if (any(actual$vinculo!="pedido")) return("conciliar documento compartido")
    "revisar saldo sin positivo confirmado"
  }
  revisar_pyg <- function(codigo, cliente, l, f) {
    par <- function(factura,lote) paste(id(factura),id(lote),sep="/")
    pares <- par(f$factura,f$lote)
    candidatos <- unique(pares[presente(f$lote) & presente(f$factura) & !presente(f$anulacion)])
    evidencia <- character()
    for (nombre in names(fuentes)) {
      cat(nombre,"\n")
      d <- fuentes[[nombre]]
      if (is.null(d)) { cat("Fuente no disponible\n"); next }
      x <- d[which(d$PED_SISTEMA==codigo & d$CLIENTE==cliente & d$LINNEG %in% id(l$negocio)),,drop=FALSE]
      if (!nrow(x)) { cat("Sin filas por pedido, cliente y negocio\n"); next }
      pares_x <- par(x$FACTURA,x$LOTE)
      x$coincidencias <- vapply(pares_x,function(k) sum(pares==k),integer(1))
      x$coincidencias[!presente(x$FACTURA) | !presente(x$LOTE)] <- 0L
      if ("MNFCC" %in% names(x)) {
        ok <- !x$repetida & x$coincidencias==1 & !is.na(x$MNFCC) & nzchar(trimws(as.character(x$MNFCC)))
        evidencia <- union(evidencia,intersect(candidatos,pares_x[ok]))
      }
      columnas <- c("LINNEG","FACTURA","LOTE","SUCURSAL","FECFACTURA","FECHA_CORTE_ARCHIVO",
                    "KILOS","VR_FACTURA_COMER","COSTO_VENTAS_COMER","MNFCC","repetida","coincidencias")
      mostrar(x[intersect(columnas,names(x))])
    }
    if (all(vapply(fuentes,is.null,logical(1)))) return("fuentes no disponibles")
    if (!length(candidatos)) return("sin pares evaluables")
    paste0(length(evidencia),"/",length(candidatos)," pares con margen candidato")
  }
  ficha <- function(i) {
    codigo <- codigos[i]
    cliente <- id(p$cliente[i])
    tomar <- function(d) d[id(d$pedido) %in% codigo, setdiff(names(d),"pedido"),drop=FALSE]
    l <- tomar(lineas)
    t <- tomar(lotes)
    e <- tomar(embarques)
    f <- tomar(fact)
    cat("\n==========",p$mes[i],"| PEDIDO",codigo,"==========\n")
    mostrar(p[i,setdiff(names(p),c("cliente","mes","pedido")),drop=FALSE])
    cat("Líneas contratadas\n")
    mostrar(l)
    cat("Lotes | cantidades en empaque comercial\n")
    mostrar(t)
    cat("Embarques y documentos | pago informado por logística\n")
    mostrar(e)
    cat("Facturas | total y saldo del documento completo, incluso si se comparte\n")
    mostrar(unique(f[c("mercado","prefijo","factura","emision","vence","estado","anulacion","total","saldo","pedidos_doc")]))
    if (nrow(f)) mostrar(f[c("mercado","prefijo","factura","linea","lote","anula_lote","kg","valor_lote")])
    cat("Cartera | primer corte, cambios y último registro por obligación\n")
    situacion <- seguir(codigo,cliente,f)
    cat("Liquidación | valores originales por fuente, sin sumar. MNFCC = margen. Revisar repetidas y coincidencias.\n")
    margen <- revisar_pyg(codigo,cliente,l,f)
    activos <- t[which(trimws(t$estado)=="A"),,drop=FALSE]
    vencidas <- !presente(f$anulacion) & f$saldo>0 & presente(f$vence) & f$vence<as.character(hoy)
    revisar <- c(if (p$estado[i] %in% "I") "inactivo",
                 if (!nrow(l)) "sin líneas",
                 if (any(!l$linea %in% activos$linea)) "línea sin lote A",
                 if (any(!presente(activos$produccion))) "producción sin fecha",
                 if (any(!presente(activos$despacho))) "despacho sin fecha",
                 if (!nrow(e) || any(!l$linea %in% e$linea) || any(!presente(e$envio))) "verificar envío",
                 if (!nrow(f) || all(presente(f$anulacion))) "sin factura o anulada",
                 if (any(f$pedidos_doc>1,na.rm=TRUE)) "factura compartida",
                 if (any(vencidas,na.rm=TRUE)) "verificar saldo vencido",
                 if (any(!presente(f$anulacion) & f$saldo>0,na.rm=TRUE)) "saldo en cabecera")
    data.frame(mes=p$mes[i],pedido=codigo,estratos=p$estratos[i],cartera=situacion,pyg=margen,
               revisar=if (length(revisar)) paste(revisar,collapse=", ") else "sin alertas adicionales")
  }
  resumen <- do.call(rbind,lapply(seq_along(codigos),ficha))
  cat("\nRESUMEN | indicios para revisar según el ciclo aplicable a cada pedido\n")
  cat("PyG cuenta pares factura-lote sin fecha de anulación, sin validar moneda, prefijo ni cierre definitivo.\n")
  mostrar(resumen)
  invisible(NULL)
})
