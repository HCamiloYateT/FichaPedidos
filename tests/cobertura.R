source("DataPrep.R")
p <- data.frame(pedido_id = letters[1:4], fecha_creacion = as.Date(c("2001-12-31", "2026-01-01", NA, "2026-01-02")))
l <- data.frame(pedido_id = c("a", "a", "b", "b", "c"), LinNegCod = c("10000", "10000", "10000", "21000", "0"),
                LinNegNom = c("EXCELSO", "EXCELSO", "CONVENCIONALES", "A LA MEDIDA", NA))
r <- cobertura_anual(list(pedidos = p, lineas_pedido = l))
stopifnot(identical(r$negocios$Anio, c("2001", "2026", "2026", "Sin fecha")),
          r$negocios$Pedidos[1] == 1, r$negocios$Lineas[1] == 2, r$totales$SinDetalle[2] == 1,
          sum(r$totales$Pedidos) == 4, sum(r$totales$Lineas) == 5)
cat("Cobertura anual OK\n")
