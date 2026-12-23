# Rutas y parámetros del objeto de datos Pedidos. Es el único lugar donde se definen.

# Rutas ----
# PEDIDOS_DIR_BASE permite probar una copia del proyecto sin tocar la carpeta de producción.
DIR_BASE    <- Sys.getenv("PEDIDOS_DIR_BASE", unset = "/home/compartido/data/Pedidos")
DIR_SCRIPTS <- file.path(DIR_BASE, "scripts")
DIR_DATOS   <- file.path(DIR_BASE, "datos")

RUTA_OBJETO      <- file.path(DIR_DATOS, "Pedidos.rds")
RUTA_ORQUESTADOR <- file.path(DIR_DATOS, ".orquestador.lock")

# Zona horaria del negocio: define el día de corte
Sys.setenv(TZ = "America/Bogota")

# ETL ----
# Cambia cuando cambia la forma del objeto. Obliga a una reconstrucción completa
VERSION_OBJETO <- 4L
# Máximo de pedidos que se consultan de nuevo en la verificación puntual
LIMITE_PUNTUAL <- 2000L
# Días que se conservan los cortes anteriores. El más reciente nunca se borra
DIAS_RESPALDO  <- 30L

# Validación ----
MESES_ANALISIS <- 12L
# Pedidos de control de la compañía 10. El 44645 tiene un lote dividido entre dos facturas
CASOS_CONTROL  <- c("44645", "45091", "42624", "43858", "44777", "41398",
                    "42939", "44448", "41396", "41399", "42428", "44483")
