source("ExtraerPyG.R",encoding="UTF-8")
local({
  carpeta <- tempfile()
  dir.create(carpeta)
  on.exit(unlink(carpeta,recursive=TRUE))
  entrada <- function(n,id,dir=TRUE) data.frame(nombre=n,id=id,dir=dir,version="v1",bytes=100)
  libro <- function(tipo,id,y=2025) entrada(paste0("01. PYG POR LOTE AÑO ",y,tipo,".xlsx"),id,FALSE)
  datos <- list(raiz=entrada(c("AÑO 2024","AÑO 2025"),c("a","b")),
    a=entrada("12. Último","m0"),b=entrada(c("01. Enero","02. Febrero"),c("m1","m2")),
    m0=libro("","hist",2024),
    m1=rbind(libro(" COPRODUCTOS","c"),libro(" A LA MEDIDA","a")),
    m2=rbind(libro("","g"),libro(" COPRODUCTOS","c2")))
  listar <- function(id) datos[[id]]
  plan <- function() .pyg_buscar(listar,"raiz",as.Date("2025-03-10"))
  p <- plan()
  stopifnot(p$nacional[["2025"]]$corte=="2025-01",length(p$general)==2)
  leer <- function(f) .pyg_normalizar(data.frame("FEC FACTURA"=paste0(f$corte,"-01"),
    FACTURA="1",LOTE="2","PED.SISTEMA"="3",CLIENTE="4","LIN.NEG"="5",SUCURSAL="6",
    KILOS=c("1","-1"),"VR FACTURA COMER"="3","MNFCC$"="1",TIP="NAL",check.names=FALSE))
  g <- file.path(carpeta,"g.rds")
  n <- file.path(carpeta,"n.rds")
  .pyg_actualizar(p$general,g,leer,listar,TRUE)
  stopifnot(!file.exists(g))
  .pyg_actualizar(p$general,g,leer,listar)
  .pyg_actualizar(p$nacional,n,leer,listar)
  stopifnot(!.pyg_actualizar(plan()$general,g,function(f) stop("descarga inesperada"),listar))
  datos$m2$version[1] <- "v2"
  stopifnot(.pyg_actualizar(plan()$general,g,leer,listar),nrow(readRDS(g))==4)
  antes <- readRDS(n)
  datos$m2 <- rbind(datos$m2,libro(" A LA MEDIDA","a2"))
  falla <- function(f) if (f$id=="a2") stop("incompleto") else leer(f)
  falla_carga <- function(fn) inherits(try(.pyg_actualizar(plan()$nacional,n,fn,listar),silent=TRUE),"try-error")
  stopifnot(falla_carga(falla),falla_carga(leer),identical(antes,readRDS(n)))
  acumulado <- function(f) rbind(leer(f),leer(datos_mes(f)))
  datos_mes <- function(f) {f$corte <- "2025-01"; f}
  .pyg_actualizar(plan()$nacional,n,acumulado,listar)
  stopifnot(nrow(readRDS(n))==8)
  message("Pruebas de extracción correctas")
})
