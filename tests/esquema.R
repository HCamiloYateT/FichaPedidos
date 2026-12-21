source("DataPrep.R")
source("tests/datos.R")
dia <- as.Date("2026-12-16")
ruta <- tempfile()
ejecutar("initial", ruta, datos, dia)
anterior <- readRDS(ruta)
f <- datos(dia)
f$pedidos <- rev(f$pedidos)
f$ciclo$embarques <- rev(f$ciclo$embarques)
ejecutar("incremental", ruta, function(corte) f, dia)
stopifnot(identical(readRDS(ruta), anterior))
f$pedidos$Nuevo <- "privado"
f$lineas$PdcCan <- NULL
f$ciclo$embarques$consecutivo <- 1L
error <- tryCatch(ejecutar("incremental", ruta, function(corte) f, dia), error = conditionMessage)
stopifnot(grepl("pedidos agregada Nuevo", error), grepl("lineas ausente PdcCan", error),
          grepl("embarques tipo consecutivo character integer", error), !grepl("privado", error),
          identical(readRDS(ruta), anterior))
tablas <- c(f[c("pedidos", "lineas")], f$ciclo)
i <- 0L
d <- diagnosticar_esquema(ruta, function(bd, sql) {
  stopifnot(startsWith(sql, "SELECT TOP (0) "))
  i <<- i + 1L
  x <- tablas[[i]][0, ]
  if (names(tablas)[i] == "lineas") x$PdcEmbCan <- x$UMeEmbCod <- x$PdcEmbKAdi <- character()
  if (names(tablas)[i] == "embarques") {
    for (k in c("CEFecEnvCe", "CEFecEnvFa", "CEPdcMPFec", "CEFecEntFa", "CEFecPago",
                "fecha_entrega_documentos", "fecha_pago_registrada", "fecha_envio_confirmacion",
                "fecha_envio_documentos", "fp_env_ce", "fp_env_fa", "fp_ent_fa", "fp_pago", "fp_mp")) x[[k]] <- character()
  }
  x
})
stopifnot(i == 8L, all(c("Nuevo", "PdcCan") %in% d$columna), identical(readRDS(ruta), anterior))
stopifnot(!any(d$columna %in% c("PdcEmbCan", "UMeEmbCod", "PdcEmbKAdi")))
message("Esquema OK")
