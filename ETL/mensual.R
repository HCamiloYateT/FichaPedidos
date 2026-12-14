origen_pyg <- function() {
  ruta <- Sys.getenv("CRM_PYG_LOTE_RDS")
  excel <- Sys.getenv("CRM_PYG_LOTE_XLSX")
  local <- "/home/compartido/data/PyGLote/pyglote_historico.rds"
  if (!nzchar(ruta) && !nzchar(excel) && file.exists(local)) ruta <- local
  origen <- if (nzchar(ruta)) "RDS" else if (nzchar(excel)) "Excel" else "CRMNALMARLOT"
  archivo <- switch(origen, RDS = ruta, Excel = excel, NULL)
  list(origen = origen, archivo = archivo)
}

leer_pyg <- function(cargar, fuente = origen_pyg()) {
  origen <- fuente$origen
  archivo <- fuente$archivo
  ruta <- excel <- archivo
  if (!is.null(archivo)) inicial <- digest::digest(file = archivo, algo = "sha256")
  pyg <- switch(origen, RDS = readRDS(ruta), Excel = .dp_excel_pyg(excel),
                cargar("CRMNALMARLOT"))
  if (!is.null(archivo) && !identical(inicial, digest::digest(file = archivo, algo = "sha256"))) {
    stop("El archivo PyG cambió durante la lectura.")
  }
  list(pyg = pyg, origen = origen)
}

# El archivo auxiliar nunca sustituye al índice publicado. Se regenera si falta o cambia la fuente.
mensual_pyg <- function(ruta, corte, modo, registrar, refrescar = FALSE, fuente = origen_pyg()) {
  cache <- paste0(ruta, ".pyg.rds")
  clave <- function() {
    archivo <- fuente$archivo
    if (!is.null(archivo) && !file.exists(archivo)) stop("Falta la fuente configurada de PyG.")
    atributos <- if (!is.null(archivo)) file.info(archivo)[c("size", "mtime", "ctime")]
    firma(list(fuente, atributos, format(corte, "%Y-%m"), Sys.getenv("FICHA_PYG_VERSION"), Sys.getenv("DB_NAME")))
  }
  sello <- clave()
  datos <- NULL
  nueva <- FALSE
  obtener <- function(cargar) {
    if (!identical(sello, clave())) stop("Cambió la fuente mensual durante el proceso.")
    if (!is.null(datos)) return(datos)
    if (modo == "incremental" && !refrescar && file.exists(cache)) {
      guardado <- tryCatch(readRDS(cache), error = function(e) NULL)
      if (is.list(guardado) && identical(guardado$clave, sello) &&
          identical(guardado$firma, firma(list(sello, guardado$datos)))) {
        registrar("PyG reutilizado", fuente$origen)
        datos <<- guardado$datos
        return(datos)
      }
    }
    registrar("PyG lectura mensual", fuente$origen)
    datos <<- leer_pyg(cargar, fuente)
    if (!identical(sello, clave())) stop("Cambió la fuente de PyG durante la lectura.")
    nueva <<- TRUE
    datos
  }
  guardar <- function() {
    if (!nueva) return(invisible(NULL))
    tmp <- tempfile(".pyg-", dirname(ruta))
    on.exit(if (file.exists(tmp)) unlink(tmp))
    copia <- list(clave = sello, datos = datos, firma = firma(list(sello, datos)))
    saveRDS(copia, tmp)
    stopifnot(Sys.chmod(tmp, "0600"), identical(readRDS(tmp), copia), file.rename(tmp, cache))
  }
  list(obtener = obtener, guardar = guardar)
}
