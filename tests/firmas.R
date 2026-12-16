source("DataPrep.R")
source("tests/datos.R")
dia <- as.Date("2026-12-14")
a <- normalizar(datos(dia))
indice <- indexar(a)
silencio <- function(...) NULL
probar <- function(b) {
  stopifnot(identical(indexar_confirmacion(a, b, indice, silencio), indexar(b)))
}
probar(a)
b <- a
b$lineas$PdcCan[1] <- NA_character_
probar(b)
b$lineas$PdcCan[2] <- "café"
probar(b)
b$lineas <- b$lineas[2:1, ]
probar(b)
b$ciclo$lotes <- b$ciclo$lotes[0, ]
probar(b)
b$pedidos$PdcCod <- c("01", "03")
probar(b)
b$pedidos$nuevo <- 1
probar(b)
n <- 5000L
d <- a$lineas[rep(1, n), ]
d$PdcCod <- as.character(seq_len(n))
d <- rbind(d, d)
i <- por_pedido(d)
d2 <- d
d2$PdcCan[n + 1] <- "20"
t1 <- system.time(completo <- por_pedido(d2))
t2 <- system.time(parcial <- firmas_confirmacion(d, d2, i, "lineas", silencio))
stopifnot(identical(completo, parcial))
cat("5000 grupos, segundos completo y reutilizando", t1[3], t2[3], "\n")
