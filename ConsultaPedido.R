# Consulta individual: todas las filas y columnas de SysCafe relacionadas con un pedido.
#   options(consulta.pedido = 44645)
#   source("ConsultaPedido.R", encoding = "UTF-8")
# Uso interno y de solo lectura, compañía 10. No usa Pedidos.rds ni escribe archivos.
# El resultado completo queda en memoria, en la lista consulta_pedido.

consulta_pedido <- local({
  # Global ----
  pedido <- getOption("consulta.pedido", Sys.getenv("CONSULTA_PEDIDO"))
  if (identical(pedido, "") && interactive()) pedido <- readline("Número de pedido: ")
  pedido <- racafeCore::IdentificadorTexto(pedido)
  # El número se inserta en el SQL: solo se admiten dígitos
  if (length(pedido) != 1L || !grepl("^[1-9][0-9]{0,9}$", pedido)) stop("Número de pedido inválido")
  cat("Pedido", pedido, "|", format(Sys.time(), tz = "America/Bogota"), "Bogotá\n")
  cat("Datos de origen: 1753-01-01 y los textos con solo separadores son valores ausentes.\n")

  ## Tablas por forma de vincularse con el pedido ----
  separar <- function(x) strsplit(trimws(x), "\\s+")[[1]]
  por_pedido <- separar("
    CobPdcCr CobPxAsC CobPxAsD EmpCmp EXPACFW1 EXPFIJAC EXPCCLF EXPCEMBA EXPCREC EXPDLLOT EXPEXTCT
    TEXPPNDC TEXPPSAN EXPVEPED FCTFNAL FCTPYGPR FCTTEMVA PrefXCon CobPdcIn CobPdcMd CobAsgDo
    CobAsgCa COPASGPE AUDEXPPE EXPPEDTY CopPPxA EXPLOT1 EXPVPEDT EXPCERTI EXPFNCR1 EXPLCAM EXPPCEXC
    FCTPREFA TEXPPNDE EXCPPXA PnaCrc1 EXPPENGE AreAsgPe")
  por_nacional <- separar("FCTFACNA FCTFACN3 FCTFACN2 FCNFACNA FCNBNAC1 FCTFAFNA FCNCTBCA")
  por_exterior <- separar("
    FCTFACC2 FCTFACC3 FCTFACC4 FCTFACC1 FCTPAGPC FCTFACSA FCTCTBCA FCTCTBV1 FCTCTBA1 PrfTotIA
    FCTFACNO FCTVENTA FCTCTBV2 CCOMOVC1 FCTCTBVT FCTCTBAN FCTRESP2 FrwFct EXPCTRD1 FCTCTBC3")
  tablas <- c("EXPPEDID", "EXPPEDI1", "EXPCUALO", "EXPCUAEM", "FCTFACN1", "FCTFACCA", "TESHCARE",
              "NFORPAG", "NUNIMEDI", "NLINEANE", por_pedido, por_nacional, por_exterior)

  # Utilidades ----
  datos <- list()
  estado <- character()
  sql <- function(q) as.data.frame(racafeBD::ConsultaSistema("syscafe", q))

  # Imprimir por bloques para que R no recorte filas ni columnas
  imprimir <- function(d) {
    for (i in split(seq_len(nrow(d)), (seq_len(nrow(d)) - 1L) %/% 25L)) {
      print(d[i, , drop = FALSE], max = length(i) * ncol(d) + 1L, row.names = FALSE)
    }
  }

  # Un error en una tabla se registra y no impide consultar las demás
  bloque <- function(nombre, expr) {
    cat("\n==", nombre, "==\n")
    tryCatch({
      d <- expr
      estado[nombre] <<- paste(nrow(d), "filas,", ncol(d), "campos")
      datos[[nombre]] <<- d
      cat(estado[[nombre]], "\n")
      imprimir(d)
    }, error = function(e) {
      estado[nombre] <<- "ERROR"
      cat("Error en", nombre, conditionMessage(e), "\n")
    })
    invisible(datos[[nombre]])
  }

  ## Columnas vigentes, incluidas las agregadas recientemente ----
  campos <- sql(paste0(
    "SELECT TABLE_NAME AS tabla, COLUMN_NAME AS campo, DATA_TYPE AS tipo ",
    "FROM INFORMATION_SCHEMA.COLUMNS ",
    "WHERE TABLE_SCHEMA = OBJECT_SCHEMA_NAME(OBJECT_ID(TABLE_NAME)) AND TABLE_NAME IN ('",
    paste(tablas, collapse = "','"), "') ORDER BY TABLE_NAME, ORDINAL_POSITION"
  ))

  # Los alias neutros evitan que racafeBD convierta las columnas cuyo nombre contiene "fec"
  consultar <- function(tabla, filtro, orden = NULL) {
    m <- campos[toupper(campos$tabla) == toupper(tabla), ]
    if (!nrow(m)) {
      estado[tabla] <<- "sin metadatos visibles"
      return(invisible(NULL))
    }
    ref <- paste0("x.[", gsub("]", "]]", m$campo, fixed = TRUE), "]")
    temporal <- grepl("date|^time$", m$tipo)
    ref[temporal] <- paste0("CONVERT(varchar(48), ", ref[temporal], ", 126)")
    bloque(tabla, {
      d <- sql(paste("SELECT", paste0(ref, " AS v", seq_along(ref), collapse = ", "), "FROM", tabla,
                     "x WHERE", filtro, if (!is.null(orden)) paste("ORDER BY", orden)))
      stats::setNames(d, m$campo)
    })
  }

  ## Filtros ----
  del_pedido <- function(campo) sprintf("x.CiaCod = 10 AND x.%s = %s", campo, pedido)
  en_nacional <- function(prefijo, numero) {
    sprintf(paste("EXISTS (SELECT 1 FROM FCTFACN1 n WHERE n.CiaCod = x.CiaCod AND n.PdcCod = %s",
                  "AND n.FcnPrf = x.%s AND n.FcnNum = x.%s)"), pedido, prefijo, numero)
  }
  en_exterior <- function(numero, extra = "") {
    sprintf(paste("EXISTS (SELECT 1 FROM FCTFACCA e WHERE e.CiaCod = x.CiaCod AND e.PdcCod = %s",
                  "AND e.FctNum = x.%s %s)"), pedido, numero, extra)
  }

  # Pedido, líneas, lotes y embarques ----
  cabecera <- consultar("EXPPEDID", del_pedido("PdcCod"))
  if (NROW(cabecera) != 1L) stop("No hay una cabecera única para el pedido ", pedido)
  consultar("EXPPEDI1", del_pedido("PdcCod"), "x.PdcLin")
  consultar("EXPCUALO", del_pedido("CLPdcCod"), "x.CLPdcLin, x.CLLotCod")
  consultar("EXPCUAEM", del_pedido("CEPdcCod"), "x.CEPdcLin, x.CECns")

  ## Catálogos que usa el pedido ----
  usado <- function(tabla, campo) {
    sprintf("EXISTS (SELECT 1 FROM %s p WHERE p.CiaCod = 10 AND p.PdcCod = %s AND p.%s = x.%s)",
            tabla, pedido, campo, campo)
  }
  consultar("NFORPAG", usado("EXPPEDID", "ForPagCod"))
  consultar("NUNIMEDI", paste(usado("EXPPEDID", "UMeCod"), "OR", usado("EXPPEDI1", "UMeCod")))
  consultar("NLINEANE", paste("x.CiaCod = 10 AND", usado("EXPPEDI1", "LinNegCod")))

  # Facturación ----
  # Sin filtros de estado, anulación ni fecha. Una factura puede incluir otros pedidos.
  consultar("FCTFACN1", del_pedido("PdcCod"))
  consultar("FCTFACCA", del_pedido("PdcCod"))
  cat("\nFacturas completas: los importes compartidos no pertenecen íntegros a este pedido.\n")
  for (t in por_nacional) consultar(t, paste("x.CiaCod = 10 AND", en_nacional("FcnPrf", "FcnNum")))
  for (t in por_exterior) consultar(t, paste("x.CiaCod = 10 AND", en_exterior("FctNum")))
  bloque("Participación por pedido en facturas nacionales", sql(paste(
    "SELECT x.FcnPrf, x.FcnNum, x.PdcCod, x.FcnLotAnu, COUNT(*) AS detalles,",
    "SUM(x.FcnKilLot) AS kg, SUM(x.FcnValLot) AS valor FROM FCTFACN1 x WHERE x.CiaCod = 10 AND",
    en_nacional("FcnPrf", "FcnNum"),
    "GROUP BY x.FcnPrf, x.FcnNum, x.PdcCod, x.FcnLotAnu ORDER BY 1, 2, 3")))

  # Cartera ----
  cat("\nCartera histórica. El corte del día en curso puede estar incompleto.\n")
  consultar("TESHCARE", paste0(
    "x.CiaCod = 10 AND (x.TCEPdcRef = ", pedido, " OR ", en_nacional("TCEFctPrf", "TCEFctNum"),
    " OR ", en_exterior("TCEFctNum", "AND e.FctPrf = x.TCEFctPrf"), ")"
  ), "x.TCEFctPrf, x.TCEFctNum, x.SucCod, x.TCETip, x.TCEFch")

  # Otras tablas con el número del pedido ----
  for (t in por_pedido) consultar(t, del_pedido("PdcCod"))

  # Resumen ----
  cat("\nResumen. ERROR o metadatos ausentes no equivalen a cero filas.\n")
  resumen <- data.frame(fuente = names(estado), resultado = unname(estado))
  imprimir(resumen)
  c(datos, list(resumen = resumen))
})
