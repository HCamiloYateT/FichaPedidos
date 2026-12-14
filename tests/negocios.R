source("tests/historico.R")
dia <- as.Date("2026-02-01")
f <- datos(dia)
f$catalogos$negocios$LinNegNom <- "Diferenciados"
f$pedidos <- rbind(f$pedidos, transform(f$pedidos[1, ], PdcCod = "03"))
f$lineas$LinNegCod[2] <- "10000"
f$lineas <- rbind(f$lineas, transform(f$lineas[1, ], PdcLin = "2", LinNegCod = "21000"),
                  transform(f$lineas[2, ], PdcLin = "2", LinNegCod = "99999"))
f$pyg <- rbind(f$pyg, transform(f$pyg, LINNEG = "21000"), transform(f$pyg, LINNEG = "10000"))
leer <- function(corte) f
ruta <- tempfile()
ejecutar("initial", ruta, leer, dia)
x <- readRDS(ruta)
stopifnot(nrow(x$pedidos) == 3L, nrow(x$pedidos_negocios) == 4L, nrow(x$lineas_pedido) == 4L,
          is.na(x$pedidos$kg[x$pedidos$PdcCod == "03"]), !any(x$lineas_pedido$LinNegCod == "11000"),
          setequal(x$margenes$LinNegCod, c("20000", "21000")), nrow(x$margenes) == 2L,
          "99999" %in% x$lineas_pedido$LinNegCod, x$pedidos$kg[x$pedidos$PdcCod == "01"] == 280)
verificar <- function() {
  m <- ejecutar("incremental", ruta, leer, dia)
  completa <- ejecutar("full", tempfile(), leer, dia)
  stopifnot(identical(m$firma, completa$firma), m$reconstruidos == 1L)
  readRDS(ruta)
}
f$lineas <- rbind(f$lineas, transform(f$lineas[1, ], PdcCod = "03", LinNegCod = "11000"))
y <- verificar()
stopifnot(y$lineas_pedido$LinNegNom[y$lineas_pedido$LinNegCod == "11000"] == "Coproductos")
f$lineas <- head(f$lineas, -1)
z <- verificar()
stopifnot(identical(x$pedidos, z$pedidos))
f$lineas$LinNegCod[3] <- "10000"
z <- verificar()
stopifnot(setequal(z$margenes$LinNegCod, c("10000", "20000")))
cat("Pedidos mixtos, sin detalle y negocios futuros OK\n")
f$pedidos$CliNit[3] <- NA_character_
z <- verificar()
stopifnot(nrow(z$pedidos) == 3L, sum(is.na(z$pedidos$PerCod)) == 1L)
f$lineas$LinNegCod[3] <- NA_character_
z <- verificar()
stopifnot(anyNA(z$lineas_pedido$LinNegCod), nrow(z$margenes) == 1L)
f$pedidos <- rbind(f$pedidos, transform(f$pedidos[1, ], CiaCod = "20"))
f$lineas <- rbind(f$lineas, transform(f$lineas[1, ], CiaCod = "20"))
z <- verificar()
stopifnot(nrow(z$margenes) == 0L, nrow(z$pedidos) == 4L)
cat("Datos faltantes y ambigüedad entre compañías OK\n")
anterior <- z
anterior$metadata$version <- 2L
saveRDS(anterior, ruta)
consultado <- FALSE
falla(ejecutar("incremental", ruta, function(corte) {
  consultado <<- TRUE
  f
}, dia))
stopifnot(!consultado, identical(readRDS(ruta), anterior))
