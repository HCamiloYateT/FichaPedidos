# PyG diario desde OneDrive

Desde la raíz del repositorio, usar R 4.1 o superior en Linux con racafeDrive
(ObtenerIdDrive, CabecerasGraph y DescargarArchivoId exportadas), httr2, readxl
y filelock. La cuenta de cron necesita las mismas credenciales Graph de lectura
que la extracción actual.

El bloque `.pyg_config` al inicio de `ExtraerPyG.R` contiene el usuario y la carpeta
de OneDrive de las extracciones originales. Los dos RDS se guardan en
`/home/compartido/data/PyGLoteAuto`. La cuenta de cron debe poder escribir allí.
Para cambiar estos tres parámetros basta con editar ese bloque.
Evitar compartir destinos con el proceso anterior.

    Rscript ExtraerPyG.R --verificar
    Rscript ExtraerPyG.R

La verificación descarga y valida los cambios en temporales sin publicar.
Desde R se puede usar source("ExtraerPyG.R", encoding="UTF-8") y extraer_pyg(verificar=TRUE).
Probar localmente con Rscript tests/extraccion_pyg.R.

## Programación

Con el reloj del planificador en America/Bogota, sustituir la ruta del repositorio,
verificar la ruta de Rscript y asegurar que el directorio del registro exista.
En un servidor UTC usar 0 12. Con cron compatible se puede fijar CRON_TZ=America/Bogota.

    0 7 * * * cd /ruta/FichaPedidos && /usr/bin/Rscript ExtraerPyG.R >> "$HOME/pyg-diario.log" 2>&1

Revisar los mensajes y el código de salida desde el monitor del servidor.
Un error de lectura o validación de un producto permite procesar el otro y devuelve
estado de error. Si falla el inventario común se detiene toda la ejecución.

## Contrato y controles

- pyglote_historico.rds contiene el general. pyglote_industria_nacional.rds
  contiene ambas clases, identificadas con CLASE. No sumar los dos productos.
  Cada uno tiene corte independiente y atributo manifiesto_pyg con el origen por año.
- Se recorre AÑO YYYY y sus carpetas MM. en orden descendente. Se esperan archivos
  NN. PYG POR LOTE AÑO YYYY.xlsx y los especializados con COPRODUCTOS o A LA MEDIDA
  en el nombre. Se admite omitir AÑO. Se prefiere BASE YYYY y después BASE.
  Se supone que los libros son acumulados anuales y que su disponibilidad autoriza la carga.
- La primera ejecución reconstruye los años detectables desde Excel. Comparar años,
  períodos, filas, ventas y margen contra los históricos anteriores antes de cambiar consumidores.
  Los años fuera de esta estructura requieren conciliación aparte. No se importa la tabla SQL.
- En adelante se comparan ID y eTag por cierre seleccionado. Si cambia cualquiera de los
  libros nacionales se releen ambos. Una corrección en una carpeta mensual anterior debe
  incorporarse al último acumulado del año. Un par incompleto deja vigente el último par completo.
- Se conservan los movimientos con su signo. Los identificadores se leen como texto,
  las fechas como Date y las principales medidas como números. MNFCC es el margen de ambos RDS.
  FECHA_CORTE_ARCHIVO es el primer día del mes de carpeta. No acredita aprobación contable.
- Se comprueban campos esenciales, presencia de datos, conservación de meses del acumulado
  anterior, versión tras descargar y relectura del temporal. Estos controles no detectan
  todas las omisiones dentro de un mes. Se publica por renombrado en el mismo directorio
  y se conserva una copia .bak por producto. Para recuperar, detener cron, verificar la copia
  con readRDS y restaurarla mediante un temporal en el mismo directorio.
- El archivo oculto .pyg.lock coordina las ejecuciones. El sistema libera el bloqueo al salir.
  No se modifica CRMNALMARLOT, Pedidos.rds ni la programación del servidor.
