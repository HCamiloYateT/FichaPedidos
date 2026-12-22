#!/usr/bin/env Rscript
# Rscript ExtraerPyG.R [--verificar]     TZ del servidor de cron: America/Bogota
# Configuración de PyG. La autenticación se gestiona mediante racafeDrive.
.pyg_config <- list(
  usuario = "wmunozs",
  carpeta = "014N3L2U2EH7DJE5B6V5AK6USIEW5IJH2N",
  directorio = "/home/compartido/data/PyGLoteAuto"
)

# Los libros son acumulados anuales. Cada RDS conserva su manifiesto como atributo.
.pyg_graph <- function(usuario) {
  drive <- racafeDrive::ObtenerIdDrive(usuario)
  function(id) {
    url <- sprintf("https://graph.microsoft.com/v1.0/drives/%s/items/%s/children",drive,id)
    items <- list()
    while (length(url)) {
      stopifnot(startsWith(url,"https://graph.microsoft.com/"))
      resp <- httr2::request(url) |>
        httr2::req_headers(!!!racafeDrive::CabecerasGraph()) |>
        httr2::req_timeout(90) |>
        httr2::req_retry(max_tries=3) |>
        httr2::req_perform() |>
        httr2::resp_body_json(simplifyVector=FALSE)
      if (is.null(resp$value)) stop("Respuesta incompleta de OneDrive")
      items <- c(items,resp$value)
      url <- resp[["@odata.nextLink"]]
    }
    if (!length(items)) return(data.frame(nombre=character(),id=character(),dir=logical(),
                                          version=character(),bytes=numeric()))
    do.call(rbind,lapply(items,function(x) data.frame(nombre=x$name,id=x$id,dir=!is.null(x$folder),
      version=if (is.null(x$eTag)) NA_character_ else x$eTag,
      bytes=if (is.null(x$size)) NA_real_ else x$size)))
  }
}

.pyg_buscar <- function(listar,raiz,hoy) {
  anos <- listar(raiz)
  nombre_ano <- iconv(toupper(trimws(anos$nombre)), from = "", to = "ASCII//TRANSLIT")
  anos <- anos[anos$dir & grepl("^ANO +[0-9]{4}$", nombre_ano), , drop = FALSE]
  nombre_ano <- iconv(toupper(trimws(anos$nombre)), from = "", to = "ASCII//TRANSLIT")
  anos$anio <- as.integer(sub("^ANO +", "", nombre_ano))
  anos <- anos[anos$anio<=as.integer(format(hoy,"%Y")),]
  if (!nrow(anos) || anyDuplicated(anos$anio)) stop("Revisar carpetas anuales de PyG")
  plan <- list(general=list(),nacional=list())
  for (a in seq_len(nrow(anos))) {
    y <- as.character(anos$anio[a])
    meses <- listar(anos$id[a])
    meses <- meses[meses$dir & grepl("^(0[1-9]|1[0-2])[.]",meses$nombre),]
    meses$mes <- substr(meses$nombre,1,2)
    meses <- meses[paste0(y,meses$mes)<=format(hoy,"%Y%m"),]
    if (anyDuplicated(meses$mes)) stop("Carpetas mensuales ambiguas en ",y)
    pendientes <- names(plan)
    for (i in order(meses$mes,decreasing=TRUE)) {
      if (!length(pendientes)) break
      d <- listar(meses$id[i])
      base <- paste0("^[0-9]{2}[.] PYG POR LOTE( AÑO)? ",y)
      nombres <- toupper(trimws(d$nombre))
      d$clase <- rep(NA_character_,nrow(d))
      d$clase[grepl(paste0(base,"[.]XLSX$"),nombres)] <- "General"
      for (tipo in c("Coproductos","A la Medida")) {
        k <- grepl(paste0(base,".*",toupper(tipo),".*[.]XLSX$"),nombres)
        if (any(k & !is.na(d$clase))) stop("Libro con clasificación ambigua")
        d$clase[k] <- tipo
      }
      for (grupo in pendientes) {
        clases <- if (grupo=="general") "General" else c("Coproductos","A la Medida")
        f <- d[!d$dir & d$clase %in% clases,]
        if (!nrow(f)) next
        if (anyDuplicated(f$clase)) stop("Más de un libro de la misma clase en ",y,"-",meses$mes[i])
        if (nrow(f)!=length(clases)) {
          message("Par nacional incompleto en ",y,"-",meses$mes[i])
          next
        }
        f <- f[match(clases,f$clase),]
        if (anyNA(f) || any(!nzchar(f$version)) || any(f$bytes<=0)) stop("Metadatos incompletos en ",y)
        f$corte <- paste(y,meses$mes[i],sep="-")
        f$carpeta <- meses$id[i]
        rownames(f) <- NULL
        plan[[grupo]][[y]] <- f
        pendientes <- setdiff(pendientes,grupo)
      }
    }
    if (length(pendientes)) message("Sin cierre completo en ",y," para ",paste(pendientes,collapse=", "))
  }
  plan
}

.pyg_fecha <- function(v) {
  s <- trimws(as.character(v))
  n <- suppressWarnings(as.numeric(s))
  out <- as.Date(rep(NA_character_,length(v)))
  i <- which(is.finite(n) & n>0 & n<100000)
  out[i] <- as.Date(floor(n[i]),origin="1899-12-30")
  for (fmt in c("%Y-%m-%d","%d/%m/%Y","%Y%m%d")) {
    j <- which(is.na(out) & !seq_along(v) %in% i & nzchar(s))
    out[j] <- as.Date(s[j],format=fmt)
  }
  out[out %in% as.Date("1753-01-01")] <- NA
  out
}

.pyg_normalizar <- function(d) {
  limpiar <- function(x) {
    x <- gsub("US[$]","USD",toupper(trimws(x)))
    x <- iconv(x,to="ASCII//TRANSLIT")
    gsub("^_|_$","",gsub("[^A-Z0-9]+","_",x))
  }
  names(d) <- limpiar(names(d))
  d <- d[,nzchar(names(d)),drop=FALSE]
  alias <- c(LIN_NEG="LINNEG", FEC_FACTURA="FECFACTURA", PRODUCTO_SEGUN_MARCA="PRODUCTO",
             SS_70_KLS="SACOS70", ANO_MES_FACT="ANOMES_FACT", GASTOS_DE_PUERTO="GASTOS_PUERTO",
             "4_1000"="CUATRO_MIL", IMPTO_DE_RENTA="IMPTO_RENTA", TIPO_DE_NEGOCIO="TIPO_NEGOCIO")
  for (k in names(alias)) names(d)[names(d)==k] <- alias[[k]]
  if (!"MNFCC" %in% names(d)) names(d)[names(d)=="MARGEN"] <- "MNFCC"
  if (anyDuplicated(names(d))) stop("Encabezados duplicados tras normalizar")
  requeridas <- c("FECFACTURA","FACTURA","LOTE","PED_SISTEMA","CLIENTE","LINNEG","SUCURSAL",
                  "KILOS","VR_FACTURA_COMER","MNFCC")
  faltan <- setdiff(requeridas,names(d))
  if (length(faltan)) stop("Faltan columnas: ",paste(faltan,collapse=", "))
  for (k in intersect(c("FECFACTURA","FEC_PEDIDO"),names(d))) {
    original <- d[[k]]
    d[[k]] <- .pyg_fecha(original)
    malos <- !is.na(original) & nzchar(trimws(original)) & is.na(d[[k]]) &
      !grepl("^(1753-01-01|0+([.]0+)?$)",original)
    if (k=="FECFACTURA" && any(malos)) stop("Fechas de factura ilegibles")
  }
  for (k in intersect(c("KILOS","SACOS","SACOS70","MNFCC","MATERIA_PRIMA_COMER","COSTO_VENTAS_COMER",
                        "VR_FACTURA_COMER","AJUSTE_COSTO_VENTAS","USD_VR_FACTURA","VR_FACTURA_TRM"),names(d))) {
    v <- trimws(as.character(d[[k]]))
    v[v==""] <- NA
    d[[k]] <- suppressWarnings(as.numeric(v))
    if (any(!is.na(v) & !is.finite(d[[k]]))) stop("Valor ilegible en ",k)
  }
  d
}

.pyg_excel <- function(f,usuario) {
  ruta <- racafeDrive::DescargarArchivoId(archivo_id=f$id,usuario=usuario)
  on.exit(unlink(ruta))
  if (file.size(ruta)!=f$bytes) stop("Descarga incompleta")
  hojas <- readxl::excel_sheets(ruta)
  nombres <- toupper(trimws(hojas))
  i <- match(paste("BASE",substr(f$corte,1,4)),nombres)
  if (is.na(i)) i <- match("BASE",nombres)
  if (is.na(i)) stop("Sin hoja BASE para ",f$corte)
  d <- readxl::read_excel(ruta,sheet=hojas[i],col_types="text",.name_repair="minimal")
  .pyg_normalizar(as.data.frame(d,check.names=FALSE))
}

.pyg_unir <- function(partes) {
  columnas <- unique(unlist(lapply(partes,names),use.names=FALSE))
  d <- do.call(rbind,unname(lapply(partes,function(x) {
    for (k in setdiff(columnas,names(x))) x[[k]] <- NA
    x[columnas]
  })))
  rownames(d) <- NULL
  d
}

.pyg_actualizar <- function(plan,ruta,lector,listar,verificar=FALSE) {
  previo <- NULL
  historial <- list()
  if (file.exists(ruta)) {
    previo <- readRDS(ruta)
    historial <- attr(previo,"manifiesto_pyg")
    if (!is.data.frame(previo) || !length(historial) ||
        !setequal(as.character(previo$ANHO_ARCHIVO),names(historial)))
      stop("Destino sin manifiesto compatible. Usar un directorio nuevo.")
  }
  if (length(setdiff(names(historial),names(plan))))
    message("Se conservan años sin libro disponible: ",paste(setdiff(names(historial),names(plan)),collapse=", "))
  if (!length(plan)) stop("No se encontró ningún cierre completo")
  cambios <- list()
  for (y in sort(names(plan))) {
    f <- plan[[y]]
    viejo <- historial[[y]]
    if (identical(viejo,f)) next
    if (length(viejo) && f$corte[1]<viejo$corte[1]) stop("Retroceso de corte en ",y)
    message(basename(ruta)," | ",f$corte[1]," | ",paste(f$clase,collapse=" + "))
    partes <- lapply(seq_len(nrow(f)),function(i) {
      d <- lector(f[i,])
      if (!nrow(d) || !any(complete.cases(d[c("FECFACTURA","KILOS","VR_FACTURA_COMER","MNFCC")])))
        stop("Libro vacío o sin valores financieros completos")
      if (f$clase[i]=="General" && !"TIP" %in% names(d)) stop("Falta TIP en PyG general")
      d$ANHO_ARCHIVO <- as.integer(y)
      d$CLASE <- f$clase[i]
      d$FECHA_CORTE_ARCHIVO <- as.Date(paste0(f$corte[i],"-01"))
      periodos <- function(x) unique(na.omit(format(x$FECFACTURA,"%Y-%m")))
      if (!any(startsWith(periodos(d),y))) stop("Sin facturas del año esperado")
      if (length(viejo)) {
        antes <- previo[previo$ANHO_ARCHIVO==as.integer(y) & previo$CLASE==f$clase[i],]
        if (length(setdiff(periodos(antes),periodos(d)))) stop("Desaparecen meses del acumulado ",y)
      }
      message("  ",f$clase[i]," | ",nrow(d)," filas")
      d
    })
    cambios[[y]] <- .pyg_unir(partes)
    historial[[y]] <- f
  }
  if (!length(cambios)) {
    message(basename(ruta)," sin cambios")
    return(invisible(FALSE))
  }
  if (length(previo)) {
    resto <- previo[!previo$ANHO_ARCHIVO %in% as.integer(names(cambios)),,drop=FALSE]
    if (nrow(resto)) cambios$historico <- resto
  }
  nuevo <- .pyg_unir(cambios)
  nuevo <- nuevo[order(nuevo$ANHO_ARCHIVO),,drop=FALSE]
  rownames(nuevo) <- NULL
  attr(nuevo,"manifiesto_pyg") <- historial
  tmp <- tempfile(tmpdir=dirname(ruta))
  on.exit(unlink(tmp))
  saveRDS(nuevo,tmp)
  if (!identical(nuevo,readRDS(tmp))) stop("Falló validación del RDS temporal")
  for (y in intersect(names(cambios),names(plan))) {
    f <- plan[[y]]
    actual <- listar(f$carpeta[1])
    if (!isTRUE(all(actual$version[match(f$id,actual$id)]==f$version))) stop("Excel cambió durante la carga")
  }
  if (verificar) message("Verificado sin publicar ",basename(ruta)) else {
    if (file.exists(ruta)) {
      copia <- tempfile(tmpdir=dirname(ruta))
      on.exit(unlink(copia),add=TRUE)
      if (!file.copy(ruta,copia) || !identical(previo,readRDS(copia)) ||
          !file.rename(copia,paste0(ruta,".bak"))) stop("No se pudo respaldar el corte anterior")
    }
    if (!file.rename(tmp,ruta)) stop("No se pudo publicar ",basename(ruta))
    message("Publicado ",basename(ruta)," | ",nrow(nuevo)," filas")
  }
  invisible(TRUE)
}

extraer_pyg <- function(verificar=FALSE) {
  usuario <- .pyg_config$usuario
  raiz <- .pyg_config$carpeta
  dir <- .pyg_config$directorio
  if (!all(nzchar(c(usuario,raiz,dir)))) stop("Revisar .pyg_config al inicio de ExtraerPyG.R")
  for (p in c("httr2","racafeDrive","readxl","filelock"))
    if (!requireNamespace(p,quietly=TRUE)) stop("Falta instalar ",p)
  if (!dir.exists(dir)) dir.create(dir,recursive=TRUE)
  bloqueo <- filelock::lock(file.path(dir,".pyg.lock"),timeout=0)
  if (is.null(bloqueo)) stop("Extracción ya en curso")
  on.exit(filelock::unlock(bloqueo))
  listar <- .pyg_graph(usuario)
  hoy <- as.Date(Sys.time(),tz="America/Bogota")
  message("Revisión PyG ",hoy)
  plan <- .pyg_buscar(listar,raiz,hoy)
  destinos <- c(general="pyglote_historico.rds",nacional="pyglote_industria_nacional.rds")
  errores <- character()
  for (k in names(destinos)) {
    tryCatch(.pyg_actualizar(plan[[k]],file.path(dir,destinos[[k]]),
                             function(f) .pyg_excel(f,usuario),listar,verificar),
             error=function(e) {
               message(k," | ",conditionMessage(e))
               errores <<- c(errores,k)
             })
  }
  if (length(errores)) stop("Falló la extracción de ",paste(errores,collapse=", "))
  invisible(TRUE)
}

if (sys.nframe()==0L && !interactive()) {
  args <- commandArgs(trailingOnly=TRUE)
  if (length(setdiff(args,"--verificar"))) stop("Opción desconocida")
  extraer_pyg("--verificar" %in% args)
}
