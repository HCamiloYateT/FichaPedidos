source("tests/historico.R")
dia <- as.Date("2026-01-01")
f <- datos(dia)
leer <- function(corte) f
ruta <- tempfile()
falla(ejecutar("incremental", ruta, leer, dia))
saveRDS(list(), ruta)
falla(ejecutar("incremental", ruta, leer, dia))
ejecutar("full", ruta, leer, dia)

equivalencia <- function(caso, cantidad) {
  m <- ejecutar("incremental", ruta, leer, dia)
  nuevo <- tempfile()
  ejecutar("full", nuevo, leer, dia)
  a <- readRDS(ruta)
  b <- readRDS(nuevo)
  a$metadata <- b$metadata <- NULL
  if (!identical(a, b)) {
    print(all.equal(a, b))
    stop(caso, " difiere en ", paste(names(a)[!unlist(Map(identical, a, b))], collapse = ", "))
  }
  stopifnot(m$reconstruidos == cantidad)
  cat(caso, "OK\n")
}

antes <- readRDS(ruta)
f$lineas <- f$lineas[2:1, ]
ejecutar("incremental", ruta, leer, dia)
stopifnot(identical(antes, readRDS(ruta)))
f$lineas$PdcCan[1] <- "7"
equivalencia("Cambio histórico", 1)
f$lineas <- rbind(f$lineas, transform(f$lineas[1, ], PdcLin = "2", MonedaLinea = "COP"))
equivalencia("Nueva línea y moneda mixta", 1)
f$lineas <- head(f$lineas, 2)
equivalencia("Baja de línea", 1)
f$pedidos <- rbind(f$pedidos, transform(f$pedidos[1, ], PdcCod = "03"))
f$lineas <- rbind(f$lineas, transform(f$lineas[1, ], PdcCod = "03"))
equivalencia("Alta de pedido", 1)
f$ciclo$facturas_exterior <- rbind(f$ciclo$facturas_exterior, transform(f$ciclo$facturas_exterior,
                                  PdcCod = "03", factura = "9", fecha_anulacion = NA_character_))
equivalencia("Factura tardía", 1)
f$ciclo$facturas_exterior$fecha_anulacion[2] <- "2024-03-01"
equivalencia("Anulación", 1)
f$ciclo$lotes$kg_despacho <- "250"
f$ciclo$embarques$consecutivo <- "2"
equivalencia("Lote y logística", 1)
f$catalogos$unidades$UMeFac <- "60"
equivalencia("Factor de unidad", 3)
f$mercado$TRM <- 10
f$pyg$MNFCC <- 12
equivalencia("Mercado y PyG", 0)
f$pedidos <- head(f$pedidos, 2)
f$lineas <- head(f$lineas, 2)
f$ciclo$facturas_exterior <- head(f$ciclo$facturas_exterior, 1)
equivalencia("Baja de pedido", 0)
dia <- dia + 1L
equivalencia("Cambio de día", 2)
antes <- readRDS(ruta)
falla(ejecutar("incremental", ruta, function(corte) stop("fuente"), dia))
i <- 0
inestable <- function(corte) {
  i <<- i + 1
  if (i == 1) f$lineas$PdcCan[1] <- "100"
  f
}
falla(ejecutar("incremental", ruta, inestable, dia))
f$lineas <- rbind(f$lineas, f$lineas[1, ])
falla(ejecutar("incremental", ruta, leer, dia))
stopifnot(identical(antes, readRDS(ruta)), !dir.exists(paste0(ruta, ".lock")))
cat("Fallos sin publicación OK\n")

# Recuperación en directorio temporal sin otros escritores.
respaldo <- paste0(ruta, ".bak-", antes$metadata$id)
recuperado <- readRDS(respaldo)
validar(recuperado)
temporal <- tempfile(tmpdir = dirname(ruta))
stopifnot(file.copy(respaldo, temporal), identical(readRDS(temporal), recuperado))
saveRDS(NULL, ruta)
stopifnot(file.rename(temporal, ruta), identical(readRDS(ruta), recuperado))
cat("Restauración OK\n")
