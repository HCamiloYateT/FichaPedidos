# Tablas sintéticas de SysCafe. Los nombres y tipos imitan la fuente; los valores son inventados.
# Pedido 1: exportación con un lote dividido entre dos facturas. Pedido 2: nacional con dos líneas.
# Pedido 3: sin detalle.
datos_syscafe <- function() {
  fecha <- function(x) as.POSIXct(x, tz = "UTC")
  vacia <- fecha("1753-01-01")
  list(
    EXPPEDID = data.frame(
      CiaCod = 10, PdcCod = c(1, 2, 100000), CliNit = c(900, 901, 900),
      PdcEst = c("A", "I", "A"), PdcFecCre = fecha("2026-01-05"),
      PdcCerrado = c("S", "N", "N"), PdcCerrFec = c(fecha("2026-02-01"), vacia, vacia),
      UMeCod = 1, PdcSig = c("-", "", "+"), PdcPtos = 5, PdcObs = c("ñandú", "  ", "NULL")),
    EXPPEDI1 = data.frame(
      CiaCod = 10, PdcCod = c(1, 2, 2), PdcLin = c(1, 1, 2), LinNegCod = c(20000, 10000, 10000),
      LinProCod = 7, PdcCan = c(2, 3, 4.5), UMeCod = c(1, NA, 2),
      PdcFecEst = fecha("2027-03-01"), PdcFecEmb = vacia, PdcEmbCan = 1),
    EXPCUALO = data.frame(
      CiaCod = 10, CLPdcCod = c(1, 2, 2), CLPdcLin = c(1, 1, 2), CLSucCod = c(15, 20, 20),
      CLLotCod = c(500, 501, 500), CLLotEst = c("A", "A", "I"), CLLotCan = c(2, 3, 4),
      CLLotFec = fecha("2026-01-10"), CLLotFecPr = c(fecha("2026-01-15"), vacia, vacia),
      CLLotSacPr = 2, CLLotFchDe = vacia, CLLotTKilD = 140, CLLotSacDe = 2, CLFecEnvFa = vacia,
      CLNueva = "x"),
    EXPCUAEM = data.frame(
      CiaCod = 10, CEPdcCod = c(1, 1), CEPdcLin = 1, CEAnoEmb = 2026, CECns = c(8, 9),
      CEPdcResNr = c("R1", "R2"), CEPdcEstEm = "E", CECnfEmb = "S",
      CEPdcFecEm = fecha("2026-02-10"), CEPdcFecBu = fecha("2027-02-09"), CEPdcFecCi = vacia,
      CEFecEnvCe = c("2026-02-11", "pendiente|"), CEFecEnvFa = c("2026-02-20", "  /  /  "),
      CEFecEntFa = "", CEFecPago = NA_character_, CEPdcMPFec = "", CENumFac = "70"),
    FCTFACCA = data.frame(
      CiaCod = 10, PdcCod = 1, PdcLin = 1, FctPrf = "E", FctNum = c(70, 71), FctEtd = c("C", "A"),
      FctEtdCtb = "S", FctFec = fecha("2026-02-12"), FctFecVto = fecha("2026-12-12"),
      FctFecAnu = c(vacia, fecha("2026-02-13")), FctFecCan = vacia, FctFecCtbS = vacia,
      FctFecEnv = vacia, FctFecEntD = vacia, FctKil = 70, FctVal = 1000.1, FctSal = c(0, 1000.1)),
    FCTFACC2 = data.frame(
      CiaCod = 10, FctNum = c(70, 71), FctSucCod = 15, FctLot = 500, FctLotAnu = c("N", "S"),
      FctKilLot = 70, FctValLot = 1000.1, DXNumCie = 0, DxAno = 0),
    FCTFACNA = data.frame(
      CiaCod = 10, FcnPrf = "N", FcnNum = 80, FcnEtd = "C", FcnFec = fecha("2026-02-01"),
      FcnFecVto = fecha("2026-03-01"), FcnFecAnu = vacia, FcnFecCan = vacia, FcnVal = 50,
      FcnSal = 0),
    FCTFACN1 = data.frame(
      CiaCod = 10, FcnPrf = "N", FcnNum = 80, PdcCod = 2, PdcLin = c(1, 2), FcnSucCod = 20,
      FcnLot = c(501, 777), FcnLotAnu = "N", FcnKilLot = 35, FcnValLot = 25),
    TESHCARE = data.frame(
      CiaCod = 10, TCEPdcRef = 1, TCEPdcLin = 1, LinNegCod = 20000, PerCod = 900, TCETip = "FE",
      TCEFctPrf = "E", TCEFctNum = 70, TCEEst = "A",
      TCEFch = fecha(c("2026-05-30", "2026-05-31", "2026-06-01")),
      TCEFchDoc = fecha("2026-02-12"), TCEFchVto = fecha("2026-12-12"), TCESgl = "USD",
      TCETot = 1000.1, TCESal = c(1000.1, 0, 0)),
    NUNIMEDI = data.frame(UMeCod = 1:2, UMeNom = c("SACO 70", "KILO"), UMeSgl = c("SAC", "KG"),
                          UMeFac = c(70, 1)),
    NFORPAG = data.frame(ForPagCod = 1, ForPagNom = "Contado"),
    NLINEANE = data.frame(CiaCod = 10, LinNegCod = c(10000, 20000), LinNegNom = c("Conv", "Dif")),
    NPAISES = data.frame(PaiCod = 1, PaiNom = "Colombia"),
    NPUERTOS = data.frame(PaiCod = 1, PueCod = 1, PueNom = "Cartagena")
  )
}

# Imita la conversión de fechas de racafeBD: por nombre y según el contenido de todo el lote
postprocesar <- function(d) {
  for (campo in grep("fec", names(d), ignore.case = TRUE, value = TRUE)) {
    fechas <- tryCatch(as.Date(d[[campo]]), error = function(e) NULL)
    if (is.null(fechas) || any(is.na(fechas) & !is.na(d[[campo]]))) next
    d[[campo]] <- fechas
  }
  d
}

unir <- function(a, b, por) merge(a, b, by = por, sort = FALSE)

# Equivalente en R de las consultas. La sintaxis SQL se prueba aparte
fuentes_de <- function(s, corte, ids = NULL) {
  exterior <- unir(s$FCTFACC2, setNames(s$FCTFACCA[c("FctNum", "PdcCod", "PdcLin", "FctPrf")],
                   c("FctNum", "pedido_ref", "linea_ref", "prefijo_ref")), "FctNum")
  nacional <- unir(s$FCTFACNA, setNames(unique(s$FCTFACN1[c("FcnNum", "PdcCod", "PdcLin")]),
                   c("FcnNum", "pedido_ref", "linea_ref")), "FcnNum")
  hechos <- list(
    pedidos = s$EXPPEDID, lineas = s$EXPPEDI1, lotes = s$EXPCUALO, embarques = s$EXPCUAEM,
    facturas_exterior = s$FCTFACCA, facturas_exterior_lotes = exterior,
    facturas_nacionales = nacional, facturas_nacionales_lotes = s$FCTFACN1,
    cartera = s$TESHCARE[as.Date(s$TESHCARE$TCEFch) < corte, ])
  hechos <- Map(function(d, nombre) {
    d <- .con_llaves(.estabilizar(d), nombre)
    if (!is.null(ids)) d <- d[d$pedido_id %in% ids, , drop = FALSE]
    # La conversión de racafeBD depende de las filas que trae cada consulta
    textos <- d[intersect(.FECHAS_TEXTO, names(d))]
    d <- .estabilizar(postprocesar(d))
    d[names(textos)] <- textos
    d
  }, hechos, names(hechos))
  if (!is.null(ids)) return(hechos)
  f <- list(hechos = hechos, catalogos = setNames(lapply(s[.CATALOGOS], .estabilizar),
                                                  names(.CATALOGOS)))
  .revisar_relaciones(f$hechos)
  f
}
