#!/usr/bin/env Rscript
# Hallazgos de negocio del corte publicado, para los pedidos creados en los últimos MESES_ANALISIS.
# Solo lee Pedidos.rds. Imprime el resumen y, si se define PEDIDOS_DIR_REPORTE, escribe el detalle
# en un Excel en esa carpeta. Los controles que impiden publicar están en 01_etl.R.

# Global ----
invisible(Sys.setlocale("LC_CTYPE", "C.UTF-8"))
source(file.path(Sys.getenv("PEDIDOS_DIR_BASE", unset = "/home/compartido/data/Pedidos"),
                 "scripts", "00_config.R"), encoding = "UTF-8")
suppressPackageStartupMessages(library(dplyr))

# Hallazgos ----
# Una tabla por hallazgo, siempre con las llaves del negocio para poder buscar el registro
buscar_hallazgos <- function(x) {
  corte <- x$metadata$corte
  desde <- seq(corte, by = paste0("-", MESES_ANALISIS, " months"), length.out = 2L)[2L]
  recientes <- x$pedidos %>%
    filter(fecha_creacion >= desde) %>%
    select(pedido_id, fecha_creacion, estado_pedido = estado)
  periodo <- function(d) inner_join(recientes, d, by = "pedido_id")
  activos <- filter(recientes, estado_pedido == "A")
  documento <- c("pedido_id", "linea", "prefijo", "factura")
  asignacion <- c("pedido_id", "linea", "sucursal", "lote")

  ## Facturas anuladas que conservan saldo, exteriores y nacionales ----
  anuladas <- function(d) {
    periodo(d) %>%
      filter(!is.na(fecha_anulacion), saldo > 0) %>%
      select(all_of(documento), estado, fecha_factura, fecha_anulacion, valor, saldo)
  }
  ## Lotes facturados sin una asignación equivalente en la línea ----
  sin_asignar <- function(d) {
    periodo(d) %>%
      filter(!is.na(lote), lote != "0") %>%
      anti_join(x$lotes, by = asignacion) %>%
      select(all_of(c(documento, "sucursal", "lote")), lote_anulado, kg_facturados, valor)
  }
  list(
    activos_sin_lineas = anti_join(activos, x$lineas, by = "pedido_id"),
    exterior_sin_lotes = periodo(x$facturas_exterior) %>%
      anti_join(x$facturas_exterior_lotes, by = documento) %>%
      select(all_of(documento), estado, fecha_factura, fecha_anulacion, valor),
    lote_ext_sin_asignar = sin_asignar(x$facturas_exterior_lotes),
    lote_nal_sin_asignar = sin_asignar(x$facturas_nacionales_lotes),
    anuladas_ext_con_saldo = anuladas(x$facturas_exterior),
    anuladas_nal_con_saldo = anuladas(x$facturas_nacionales),
    ## La reserva es la llave funcional del embarque: CECns se renumera y no identifica ----
    reserva_repetida = periodo(x$embarques) %>%
      filter(!is.na(reserva)) %>%
      count(pedido_id, linea, reserva, name = "embarques") %>%
      filter(embarques > 1L)
  )
}

# Casos de control ----
# Filas por tabla de cada pedido de control. Un cambio inesperado se nota al comparar cortes
revisar_controles <- function(x) {
  ids <- paste0("10-", CASOS_CONTROL)
  tablas <- c("pedidos", "lineas", "lotes", "embarques", "facturas_exterior",
              "facturas_exterior_lotes", "facturas_nacionales", "facturas_nacionales_lotes",
              "cartera")
  filas <- lapply(x[tablas], function(d) tabulate(match(d$pedido_id, ids), nbins = length(ids)))
  data.frame(pedido_id = ids, filas)
}

# Ejecución ----
validar_corte <- function(ruta = RUTA_OBJETO, dir_reporte = Sys.getenv("PEDIDOS_DIR_REPORTE")) {
  x <- readRDS(ruta)
  hallazgos <- buscar_hallazgos(x)
  controles <- revisar_controles(x)
  resumen <- data.frame(hallazgo = names(hallazgos), casos = vapply(hallazgos, nrow, integer(1)))
  cat("Corte", format(x$metadata$corte), "| proceso", x$metadata$id, "\n")
  print(resumen, row.names = FALSE)
  ausentes <- controles$pedido_id[controles$pedidos == 0L]
  if (length(ausentes)) cat("Pedidos de control ausentes:", ausentes, "\n")
  if (nzchar(dir_reporte)) {
    archivo <- file.path(dir_reporte, paste0("Hallazgos_Pedidos_", x$metadata$corte, ".xlsx"))
    openxlsx::write.xlsx(c(list(resumen = resumen, controles = controles), hallazgos), archivo,
                         overwrite = TRUE)
    cat("Detalle en", archivo, "\n")
  }
  invisible(c(hallazgos, list(controles = controles)))
}

if (sys.nframe() == 0L) validar_corte()
