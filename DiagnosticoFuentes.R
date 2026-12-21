# Desde la raíz de FichaPedidos: source("DiagnosticoFuentes.R", encoding = "UTF-8")
# Solo lectura. Las dos capturas de embarques viven únicamente durante esta ejecución.
local({
  if (!requireNamespace("racafeBD", quietly = TRUE)) stop("Se requiere racafeBD")
  zona <- "America/Bogota"
  hoy <- format(Sys.time(), "%Y%m%d", tz = zona)
  fallos <- character()
  bloque <- function(titulo, expr) {
    cat("\n---", titulo, "---\n")
    tryCatch(expr, error = function(e) {
      fallos <<- c(fallos, titulo)
      cat("No se completó:", conditionMessage(e), "\n")
      NULL
    })
  }
  ver <- function(x) {
    if (!nrow(x)) cat("Sin filas\n") else print(as.data.frame(x), row.names = FALSE)
  }
  sql <- function(q) {
    x <- racafeBD::ConsultaSistema("syscafe", gsub("@hoy", paste0("'", hoy, "'"), q, fixed = TRUE))
    stopifnot(is.data.frame(x))
    x
  }
  informe <- function(titulo, q) bloque(titulo, ver(sql(q)))
  cat("Compañía 10 | Bogotá", hoy, "| Cartera hasta ayer. Conteos históricos incluyen anulaciones.\n")
  captura <- function() sql("
    SELECT CEAnoEmb, CECns, CEPdcCod, CEPdcLin, CEPdcResNr, CEPdcEstEm, CECnfEmb,
      CONVERT(varchar(23),CEFecPro,121) corte, CONVERT(varchar(23),CEPdcFecEm,121) zarpe,
      CESacDes, CESacTri, CEFecEnvFa, CEFecEntFa
    FROM EXPCUAEM WHERE CiaCod=10")
  a <- bloque("Embarques | primera lectura", captura())

  clave <- c("LINNEG","SUCURSAL","LOTE","FACTURA","CLIENTE","PED_SISTEMA")
  perfil <- function(d) {
    stopifnot(is.data.frame(d))
    names(d) <- toupper(trimws(names(d)))
    stopifnot(!anyDuplicated(names(d)))
    cat(nrow(d), "filas,", ncol(d), "columnas\n")
    cat(paste(names(d), vapply(d, function(x) class(x)[1], ""), sep = "="), fill = 105)
    alias <- c(LINNEG="LIN_NEG", MNFCC="MARGEN", FECFACTURA="FEC_FACTURA", SACOS70="SS_70_KLS")
    for (k in setdiff(names(alias), names(d))) d[[k]] <- d[[alias[[k]]]]
    for (campos in list("LOTE","FACTURA",c("FACTURA","LOTE"),c("PED_SISTEMA","FACTURA","LOTE"),clave)) {
      if (!all(campos %in% names(d))) next
      x <- as.data.frame(lapply(d[campos], function(z) trimws(as.character(z))))
      ok <- complete.cases(x) & rowSums(x == "", na.rm = TRUE) == 0
      y <- x[ok,,drop=FALSE]
      cat(paste(campos, collapse="+"), "| incompletas", sum(!ok), "| únicas", nrow(unique(y)),
          "| filas en grupos repetidos", sum(duplicated(y) | duplicated(y, fromLast=TRUE)), "\n")
    }
    d
  }
  bruto <- bloque("PyG bruto", {
    ruta <- Sys.getenv("CRM_PYG_LOTE_RDS")
    if (!nzchar(ruta)) ruta <- "/home/compartido/data/PyGLote/pyglote_historico.rds"
    if (!file.exists(ruta)) stop("Define CRM_PYG_LOTE_RDS con la ruta al RDS histórico")
    perfil(readRDS(ruta))
  })
  nal <- bloque("PyG nacional", perfil(racafeBD::CargarDatos("CRMNALMARLOT")))
  if (!is.null(bruto) && !is.null(nal)) bloque("PyG | comparación exploratoria entre claves comunes", {
    comunes <- intersect(names(bruto), names(nal))
    cat("Solo bruto:", setdiff(names(bruto), comunes), "\nSolo nacional:", setdiff(names(nal), comunes), "\n")
    if (!all(clave %in% comunes)) stop(paste("Faltan", paste(setdiff(clave, comunes), collapse=", ")))
    medidas <- intersect(c("MNFCC","KILOS","SACOS70","VR_FACTURA_COMER","COSTO_VENTAS_COMER"), comunes)
    for (m in medidas) {
      agrupar <- function(d) {
        if (!is.numeric(d[[m]])) return(NULL)
        k <- as.data.frame(lapply(d[clave], function(x) trimws(as.character(x))))
        ok <- complete.cases(k) & rowSums(k == "", na.rm=TRUE) == 0
        if (!any(ok)) return(NULL)
        aggregate(list(valor=d[[m]][ok]), k[ok,,drop=FALSE], sum)
      }
      x <- agrupar(bruto)
      y <- agrupar(nal)
      if (is.null(x) || is.null(y)) next
      z <- merge(x,y,by=clave)
      validos <- is.finite(z$valor.x) & is.finite(z$valor.y)
      delta <- (z$valor.y - z$valor.x)[validos]
      cat(m, "| grupos bruto/nacional/comunes", nrow(x), nrow(y), nrow(z),
          "| sin importe comparable", sum(!validos), "| diferencias > 0.01", sum(abs(delta)>0.01),
          "| diferencia neta nacional menos bruto", if (length(delta)) sum(delta) else NA, "\n")
    }
    cat("Verificar períodos, moneda y unidad antes de interpretar diferencias. No se combinan fuentes.\n")
  })

  informe("Cartera | historia", "
    SELECT YEAR(TCEFch) Anio, COUNT(DISTINCT TCEFch) Dias, COUNT(*) Filas,
      COUNT(DISTINCT TCEPdcRef) Pedidos, MAX(TCEFch) Ultimo
    FROM TESHCARE WHERE CiaCod=10 AND TCEFch<@hoy GROUP BY YEAR(TCEFch) ORDER BY 1")
  informe("Cartera | últimos cortes y momentos de creación", "
    SELECT TOP 30 TCEFch Corte, COUNT(*) Filas, COUNT(DISTINCT TCEFchCre) Momentos,
      CONVERT(varchar(23),MIN(TCEFchCre),121) Inicio, CONVERT(varchar(23),MAX(TCEFchCre),121) Fin,
      COUNT(CASE WHEN TCESal=0 THEN 1 END) Ceros, COUNT(CASE WHEN TCESal<0 THEN 1 END) Negativos
    FROM TESHCARE WHERE CiaCod=10 AND TCEFch<@hoy GROUP BY TCEFch ORDER BY 1 DESC")
  informe("Cartera | códigos observados, moneda por confirmar", "
    SELECT TCETip, TCETipCar, TCEEst, TCESgl, TCECupMda, COUNT(*) Filas
    FROM TESHCARE WHERE CiaCod=10 AND TCEFch<@hoy
    GROUP BY TCETip, TCETipCar, TCEEst, TCESgl, TCECupMda ORDER BY 6 DESC")
  informe("Dos últimos cortes | desaparecer o quedar en cero no acredita recaudo", "
    WITH dias AS (SELECT DISTINCT TOP 2 TCEFch FROM TESHCARE WHERE CiaCod=10 AND TCEFch<@hoy ORDER BY 1 DESC),
    cortes AS (SELECT MIN(TCEFch) previo, MAX(TCEFch) ultimo FROM dias HAVING COUNT(*)=2),
    a AS (SELECT t.* FROM TESHCARE t CROSS JOIN cortes WHERE CiaCod=10 AND TCEFch=previo),
    b AS (SELECT t.* FROM TESHCARE t CROSS JOIN cortes WHERE CiaCod=10 AND TCEFch=ultimo),
    cambios AS (SELECT COALESCE(a.TCETip,b.TCETip) Tipo,
      CASE WHEN a.TCEFch IS NULL THEN 'Nueva' WHEN b.TCEFch IS NULL THEN 'Ausente'
      WHEN a.TCESal IS NULL OR b.TCESal IS NULL THEN 'Sin saldo informado'
      WHEN a.TCESal>0 AND b.TCESal=0 THEN 'Pasa a cero'
      WHEN a.TCESal>b.TCESal THEN 'Disminuye' WHEN a.TCESal<b.TCESal THEN 'Aumenta'
      ELSE 'Igual' END Movimiento FROM a FULL JOIN b ON a.SucCod=b.SucCod AND a.TCETip=b.TCETip
      AND a.TCEFctPrf=b.TCEFctPrf AND a.TCEFctNum=b.TCEFctNum)
    SELECT Tipo, Movimiento, COUNT(*) Filas FROM cambios GROUP BY Tipo, Movimiento ORDER BY 1,2")
  informe("Facturas | cancelación frente al saldo", "
    WITH f AS (SELECT 'Exterior' Mercado,FctFec dia,FctFecCan canc,FctFecAnu anu,FctSal saldo
      FROM FCTFACCA WHERE CiaCod=10 UNION ALL SELECT 'Nacional',FcnFec,FcnFecCan,FcnFecAnu,FcnSal
      FROM FCTFACNA WHERE CiaCod=10)
    SELECT Mercado,YEAR(dia) Anio,COUNT(*) Filas,COUNT(CASE WHEN anu>'19000101' THEN 1 END) Anuladas,
      COUNT(CASE WHEN saldo=0 THEN 1 END) Ceros,
      COUNT(CASE WHEN saldo=0 AND canc>'19000101' THEN 1 END) CeroConCancelacion,
      COUNT(CASE WHEN saldo>0 AND canc>'19000101' THEN 1 END) PositivoConCancelacion
    FROM f GROUP BY Mercado,YEAR(dia) ORDER BY 2 DESC,1")
  informe("Formas de pago por línea", "
    SELECT l.LinNegCod,p.ForPagCod,f.ForPagNom,f.ForPagTip,f.ForPagFrf,f.ForPagPlz,f.ForPagAnt,
      COUNT(DISTINCT p.PdcCod) Pedidos FROM EXPPEDID p JOIN EXPPEDI1 l
      ON p.CiaCod=l.CiaCod AND p.PdcCod=l.PdcCod LEFT JOIN NFORPAG f ON p.ForPagCod=f.ForPagCod
    WHERE p.CiaCod=10 GROUP BY l.LinNegCod,p.ForPagCod,f.ForPagNom,f.ForPagTip,f.ForPagFrf,f.ForPagPlz,f.ForPagAnt
    ORDER BY 1,2")
  bloque("Plazos | EM usa confirmación como aproximación, lunes a viernes sin festivos", {
    p <- sql("
      SELECT c.ForPagCod codigo,f.ForPagFrf ref,c.TCEFchRef ref_cartera,f.ForPagPlz plazo,
        CONVERT(char(10),c.TCEFchVto,23) fin,
        CONVERT(char(10),CASE f.ForPagFrf WHEN 'FA' THEN c.TCEFchDoc WHEN 'BL' THEN c.TCEFchBL
          WHEN 'EM' THEN c.TCEFchCE WHEN 'RD' THEN c.TCEFchRDoc END,23) inicio
      FROM TESHCARE c JOIN NFORPAG f ON c.ForPagCod=f.ForPagCod WHERE c.CiaCod=10
        AND c.TCEFch=(SELECT MAX(TCEFch) FROM TESHCARE WHERE CiaCod=10 AND TCEFch<@hoy)")
    inicio <- as.Date(p$inicio, "%Y-%m-%d")
    dias <- as.integer(as.Date(p$fin, "%Y-%m-%d") - inicio)
    ok <- which(inicio > as.Date("1900-01-01") & dias >= 0 & !is.na(p$plazo))
    cat("Sin base válida o plazo comparable:", nrow(p)-length(ok), "\n")
    if (length(ok)) {
      lv <- vapply(ok, function(i) {
        dia <- as.integer(format(inicio[i], "%u"))
        5 * (dias[i] %/% 7) + sum((dia + seq_len(dias[i] %% 7) - 1) %% 7 < 5)
      }, numeric(1))
      grupos <- lapply(p[ok,c("codigo","ref","ref_cartera","plazo")], function(x) addNA(factor(x)))
      ver(aggregate(data.frame(filas=rep(1,length(ok)), calendario=dias[ok]==p$plazo[ok],
                               lunes_viernes=lv==p$plazo[ok]), grupos, sum))
    }
  })
  informe("Cobertura anual y empaque de cabecera | un pedido puede tener varias líneas", "
    SELECT YEAR(p.PdcFecCre) Anio,l.LinNegCod,p.UMeCod,u.UMeCla,u.UMeTipCaf,
      COUNT(DISTINCT p.PdcCod) Pedidos,COUNT(*) Lineas FROM EXPPEDID p JOIN EXPPEDI1 l
      ON p.CiaCod=l.CiaCod AND p.PdcCod=l.PdcCod LEFT JOIN NUNIMEDI u ON p.UMeCod=u.UMeCod
    WHERE p.CiaCod=10 GROUP BY YEAR(p.PdcFecCre),l.LinNegCod,p.UMeCod,u.UMeCla,u.UMeTipCaf ORDER BY 1 DESC,2")
  informe("Kilos por saco facturado | tolerancia exploratoria de 1 kg por detalle", "
    WITH d AS (SELECT 'Exterior' Mercado,h.PdcCod,l.FctKilLot kg,l.FctSacEmb sacos
      FROM FCTFACCA h JOIN FCTFACC2 l ON h.CiaCod=l.CiaCod AND h.FctNum=l.FctNum WHERE h.CiaCod=10
      UNION ALL SELECT 'Nacional',PdcCod,FcnKilLot,FcnSacLot FROM FCTFACN1 WHERE CiaCod=10)
    SELECT d.Mercado,p.UMeCod,u.UMeNom,u.UMeFac,COUNT(*) Filas,MIN(1.0*kg/NULLIF(sacos,0)) Minimo,
      AVG(1.0*kg/NULLIF(sacos,0)) Promedio,MAX(1.0*kg/NULLIF(sacos,0)) Maximo,
      COUNT(CASE WHEN ABS(kg-sacos*u.UMeFac)<=1 THEN 1 END) Coinciden
    FROM d JOIN EXPPEDID p ON p.CiaCod=10 AND p.PdcCod=d.PdcCod LEFT JOIN NUNIMEDI u ON u.UMeCod=p.UMeCod
    WHERE kg>0 AND sacos>0 GROUP BY d.Mercado,p.UMeCod,u.UMeNom,u.UMeFac ORDER BY 1,2")
  informe("Lotes compartidos", "
    SELECT pedidos,sucursales,anios,COUNT(*) lotes FROM
    (SELECT COUNT(DISTINCT CLPdcCod) pedidos,COUNT(DISTINCT CLSucCod) sucursales,
      COUNT(DISTINCT CLPdcAnoEm) anios FROM EXPCUALO WHERE CiaCod=10 AND CLLotCod>0 GROUP BY CLLotCod) t
    GROUP BY pedidos,sucursales,anios ORDER BY 1 DESC,2 DESC")
  informe("Asignación por línea y estado", "
    SELECT CLLotEst,lotes,sucursales,COUNT(*) lineas FROM
    (SELECT CLLotEst,COUNT(DISTINCT CLLotCod) lotes,COUNT(DISTINCT CLSucCod) sucursales FROM EXPCUALO
      WHERE CiaCod=10 AND CLLotCod>0 GROUP BY CLPdcCod,CLPdcLin,CLLotEst) t
    GROUP BY CLLotEst,lotes,sucursales ORDER BY 2 DESC,3 DESC")
  informe("Facturas nacionales por cantidad de pedidos y lotes", "
    SELECT pedidos,lotes,COUNT(*) facturas FROM (SELECT COUNT(DISTINCT PdcCod) pedidos,
      COUNT(DISTINCT FcnLot) lotes FROM FCTFACN1 WHERE CiaCod=10 GROUP BY FcnPrf,FcnNum) t
    GROUP BY pedidos,lotes ORDER BY 1 DESC,2 DESC")
  informe("Exterior | candidatos por lote y sucursal, vínculo sin confirmar", "
    SELECT candidatos,coincide,COUNT(*) facturas FROM (
      SELECT COUNT(DISTINCT l.CLPdcCod) candidatos,MAX(CASE WHEN l.CLPdcCod=h.PdcCod THEN 1 ELSE 0 END) coincide
      FROM FCTFACCA h JOIN FCTFACC2 d ON h.CiaCod=d.CiaCod AND h.FctNum=d.FctNum
      LEFT JOIN EXPCUALO l ON l.CiaCod=d.CiaCod AND l.CLLotCod=d.FctLot AND l.CLSucCod=d.FctSucCod
      WHERE h.CiaCod=10 AND d.FctLot>0 GROUP BY h.FctNum) t GROUP BY candidatos,coincide ORDER BY 1 DESC")
  informe("Fechas de actualización de lotes", "
    SELECT YEAR(CLLotFec) Anio,COUNT(*) Filas,COUNT(DISTINCT CLFecPro) Momentos,
      MIN(CLFecPro) Primera,MAX(CLFecPro) Ultima,
      COUNT(CASE WHEN CLFecPro IS NULL OR CLFecPro<='19000101' THEN 1 END) SinFecha,
      COUNT(CASE WHEN CLFecPro<CLLotFec THEN 1 END) Anteriores
    FROM EXPCUALO WHERE CiaCod=10 GROUP BY YEAR(CLLotFec) ORDER BY 1 DESC")
  informe("Embarques | últimos momentos de actualización", "
    SELECT TOP 30 CONVERT(varchar(23),CEFecPro,121) Corte,COUNT(*) Filas,
      COUNT(DISTINCT CEPdcCod) Pedidos,MIN(CEAnoEmb) Desde,MAX(CEAnoEmb) Hasta
    FROM EXPCUAEM WHERE CiaCod=10 GROUP BY CEFecPro ORDER BY CEFecPro DESC")
  informe("Embarques | estados", "
    SELECT CEPdcEstEm,CECnfEmb,COUNT(*) Filas,COUNT(DISTINCT CEPdcCod) Pedidos
    FROM EXPCUAEM WHERE CiaCod=10 GROUP BY CEPdcEstEm,CECnfEmb ORDER BY 3 DESC")
  informe("Metadatos de ofertas, pagos y unidades", "
    SELECT TABLE_SCHEMA,TABLE_NAME,COLUMN_NAME,DATA_TYPE,IS_NULLABLE FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_NAME IN ('EXPOFFLL','FCTFACC1','FCTPAGPC','NFORPAG','NUNIMEDI')
    ORDER BY TABLE_NAME,ORDINAL_POSITION")
  informe("Ofertas históricas", "
    SELECT YEAR(OffLisFec) Anio,COUNT(*) Filas,MIN(OffLisFec) Desde,MAX(OffLisFec) Hasta,
      COUNT(DISTINCT OffLisSec) Consecutivos FROM EXPOFFLL WHERE CiaCod=10 GROUP BY YEAR(OffLisFec) ORDER BY 1 DESC")
  bloque("Mercado | cobertura sin imputar precios", {
    d <- racafeBD::CargarDatos("CRMINDICADORES")
    t <- as.POSIXct(d$FechaActualizacion, format="%Y-%m-%d %H:%M:%S", tz=zona)
    dia <- as.Date(t,tz=zona)
    n <- table(dia)
    cat("Filas", nrow(d), "días", length(n), "fechas inválidas", sum(is.na(t)),
        "días con varias cargas", sum(n>1), "momentos repetidos", sum(duplicated(t[!is.na(t)])), "\n")
    campos <- names(d)[vapply(d,is.numeric,logical(1))]
    if (length(campos)) ver(do.call(rbind,lapply(campos,function(k) {
      x <- d[[k]]
      fechas <- dia[!is.na(x) & !is.na(dia)]
      rango <- if (length(fechas)) as.character(range(fechas)) else c(NA,NA)
      data.frame(indicador=k,disponibles=sum(!is.na(x)),faltan=sum(is.na(x)),ceros=sum(x==0,na.rm=TRUE),
                 desde=rango[1],hasta=rango[2])
    })))
  })
  if (!is.null(a)) bloque("Embarques | comparación en memoria entre inicio y fin", {
    llave <- c("CEPdcCod","CEPdcLin","CEPdcResNr")
    unicos <- function(x) {
      x$CEPdcResNr <- trimws(as.character(x$CEPdcResNr))
      ok <- complete.cases(x[llave]) & nzchar(x$CEPdcResNr)
      dup <- duplicated(x[llave]) | duplicated(x[llave],fromLast=TRUE)
      cat("Filas",nrow(x),"sin llave completa",sum(!ok),"filas con llave repetida completa",sum(ok & dup),"\n")
      x[ok & !dup,,drop=FALSE]
    }
    x <- unicos(a)
    y <- unicos(captura())
    z <- merge(x,y,by=llave)
    cat("Comparables",nrow(z),"solo en conjunto único A",nrow(x)-nrow(z),"solo en B",nrow(y)-nrow(z),"\n")
    if (nrow(z)) {
      cambios <- lapply(setdiff(names(x),llave),function(k) {
        i <- z[[paste0(k,".x")]]
        j <- z[[paste0(k,".y")]]
        xor(is.na(i),is.na(j)) | (!is.na(i) & !is.na(j) & i!=j)
      })
      names(cambios) <- setdiff(names(x),llave)
      print(vapply(cambios,sum,numeric(1)))
      otros <- Reduce("|",cambios[setdiff(names(cambios),c("CECns","corte"))])
      cat("Cambio de consecutivo sin otros cambios medidos salvo corte:",sum(cambios$CECns & !otros),"\n")
      if (!any(cambios$corte)) cat("Sin cambio de corte observado. Estabilidad entre actualizaciones sin verificar.\n")
    }
  })
  cat("\nFin del diagnóstico. Bloques con error:", length(fallos), "\n")
  if (length(fallos)) cat(fallos,sep="\n")
  invisible(NULL)
})
