datos <- function(corte) {
  p <- data.frame(CiaCod = "10", PdcCod = c("01", "02"), CliNit = c("A", "B"), PdcFecCre = "2020-01-01",
                  PdcEst = "A", PdcAnoEmb = "2020", PdcMesEmb = "3")
  l <- data.frame(p[1:2], PdcLin = "1", LinNegCod = "20000", UMeCod = "S", PdcCan = "2",
                  ValorLinea = "10", MonedaLinea = "USD")
  cat <- list(clientes = data.frame(CliNit = p$CliNit, CiuExtCod = "1"),
              personas = data.frame(PerCod = p$CliNit, PerRazSoc = c("Uno", "Dos")),
              ciudades = data.frame(CiuExtCod = "1", PaiExtCod = "C", CiuExtNom = "Ciudad"),
              paises = data.frame(PaiCod = "C", PaiNom = "Colombia", PaiSglDian = "CO"),
              unidades = data.frame(UMeCod = "S", UMeSgl = "SAC", UMeNom = "Saco", UMeFac = "70"),
              productos = data.frame(CiaCod = "10", LinProCod = "1", LinProNom = "P"),
              negocios = data.frame(CiaCod = "10", LinNegCod = "20000", LinNegNom = "N"),
              puertos = data.frame(PaiCod = "C", PueCod = "1", PueNom = "Puerto"),
              pagos = data.frame(ForPagCod = "1", ForPagNom = "P"), marcas = data.frame(MrcCod = "1", MrcNom = "M"),
              preparaciones = data.frame(CodPre = "1", NomPre = "N"), nombres = data.frame(MCCod = "1", MCNom = "N"))
  ciclo <- lapply(ciclo_obligatorio, function(campos) {
    d <- l[1, 1:3]
    for (campo in campos) d[[campo]] <- if (startsWith(campo, "fecha")) "2020-01-02" else "1"
    d
  })
  mercado <- data.frame(FechaActualizacion = "2020-01-01")
  for (k in .IND_CLAVES_CANON) mercado[[k]] <- 1
  pyg <- data.frame(LINNEG = "20000", CLIENTE = "A", PED_SISTEMA = "01", SUCURSAL = "1", LOTE = "1",
                    FACTURA = "1", FECFACTURA = "2020-01-01", MNFCC = 10)
  list(pedidos = p, lineas = l, catalogos = cat, ciclo = ciclo, mercado = mercado, pyg = pyg,
       origen = "prueba", nombres = "NNOMCOM", ofertas = data.frame(CiaCod = "10", fecha = corte, secuencia = "1",
         sacos = 10, calidad = "A", embarque = "E", precio = "P", notas = "N"))
}
