# ETL histórico

R 4.5.0 y digest 0.6.37 probados localmente. En el servidor se requiere racafeBD con sus dependencias de acceso SQL Server y MySQL, y readxl para Excel. Usar credenciales corporativas de lectura en el entorno del servicio. No instalar al iniciar. No requiere Shiny ni el CRM. Las reglas provienen del SHA registrado en ETL/reglas.R.

Desde la raíz del proyecto, con fuentes autorizadas y directorio privado existente, ejecutar en una ruta de prueba.

~~~bash
export FICHA_PEDIDOS_RDS="$(mktemp -d)/Pedidos.rds"
Rscript DataPrep.R --mode=initial
Rscript DataPrep.R --mode=full
~~~

initial rechaza un destino existente. full reconstruye explícitamente. Sin variable de ruta se usa /home/compartido/data/Pedidos.rds. No ejecutar allí sin aprobación de despliegue. Usar una ruta absoluta al script desde otro directorio.

Se leen todas las cabeceras y sus líneas de cualquier negocio hasta el día local, sin límite inferior. Cada SELECT de SysCafe se contrasta con COUNT_BIG de la misma consulta. Esto aumenta la carga y puede rechazar un corte bajo actividad concurrente. No hay transacción entre consultas. Se comprueban MCCod y MCNom con COL_LENGTH en NNOMCOM y NMARCOM, en ese orden. FICHA_NOMCOM permite indicar explícitamente uno de esos dos catálogos. Un error de conexión detiene la ejecución.

PyG usa CRM_PYG_LOTE_RDS o CRM_PYG_LOTE_XLSX, histórico compartido o CRMNALMARLOT según el orden documentado en Fuentes.md. La variante Excel conserva la selección de la hoja BASE más reciente del CRM. Usar el RDS consolidado para cubrir todo el histórico. Se exigen PyG y mercado no vacíos. El producto contiene tablas normalizadas, calidad en lineas_pedido y los campos de respaldo en pedidos y unidades, sin duplicar raw_* ni publicar datos de contacto.

El directorio debe admitir hard links y rename atómico en Linux. El grupo de lectura debe heredarse del directorio. El ETL escribe con máscara 0077, relee y valida antes del reemplazo, con archivo final 0640. No editar el RDS en sitio. Ante un bloqueo residual .lock comprobar primero que no haya proceso activo. Logs diarios .log y respaldos .bak-* al lado del RDS. FICHA_RETENCION_DIAS controla la rotación por antigüedad, por defecto 30 días, conservando el respaldo más reciente. La fecha de modificación de un enlace físico puede preceder al respaldo.

Para recuperación, detener el programador y comprobar el respaldo en un proceso R desde la raíz. Cargar los archivos ETL igual que en tests/historico.R, ejecutar validar(readRDS(respaldo)), copiar a un temporal privado en el directorio de destino, verificar igualdad y permisos y reemplazar mediante file.rename bajo bloqueo exclusivo. Mantener aparte la generación dañada.

Pruebas sin bases ni datos de producción con Rscript tests/historico.R. Incluyen transformaciones, conteos por pedido, fallos, bloqueo, conservación del corte y relectura del respaldo. El simulador recorre las consultas sin validar su sintaxis frente al motor. Antes de operar, validar esquemas y cobertura, conciliación contra el CRM, recursos y acceso efectivo. No se configuró un servicio.

## Reconstrucción selectiva · contrato físico v3

Esta rama incluye el histórico del PR 2. Revisar primero ese PR. El nuevo corte incorpora metadata$indice y protege su contenido junto con las tablas y la fecha mediante SHA-256. Un corte de la etapa anterior sin índice requiere full explícito. El nombre v3 identifica la versión física de este ETL. Contrato.md describe el diseño preliminar del diagnóstico.

~~~bash
Rscript DataPrep.R --mode=incremental
Rscript tests/incremental.R
Rscript tests/volumen.R
~~~

- incremental exige un RDS válido. Lee todo el universo autorizado y ordena por columnas sin eliminar repeticiones de los hechos. Compara firmas SHA-256 por pedido en cabeceras, líneas y cada fuente de ciclo. La marca de comparación es el contenido, sin depender de la fecha de creación ni inventar cursores.
- Si nada cambió en el mismo día, solo queda constancia en el log. Ante cambios se confirman los pedidos modificados y las fuentes comunes según el alcance descrito abajo. Un resultado inestable, advertencia de lectura, esquema de hechos diferente, retroceso del día o inconsistencia detiene la actualización. SysCafe y las tablas MySQL se contrastan contra conteos separados. Para archivos PyG se comprueba la firma antes y después. Estos controles no detectan una fuente sistemáticamente incompleta con conteos internos coherentes.
- Se reconstruyen las cabeceras afectadas con todas sus líneas y ciclo. Se retiran las ausencias confirmadas, incluidos los clientes sin pedidos. Un cambio en catálogos (excepto NPERSONA), origen de PyG o día fuerza la transformación completa. Esto evita dejar fechas enmascaradas o factores obsoletos. Al cambiar las reglas de transformación ejecutar full.
- Se recalculan globalmente PyG, referencias de cierre, eventos, ofertas, mercado y ordinales al publicar. Cambios solo de mercado, ofertas o contenido PyG no obligan a transformar líneas. La escritura sigue siendo de archivo completo. No hay CDC, extracción diferencial ni instantánea distribuida.
- Los logs cuentan grupos de pedido por fuente, no filas individuales de alta o baja dentro del grupo. metadata incluye las filas por fuente, la ventana de lectura conjunta, el número de pedidos reconstruidos y retirados. No se han certificado tiempos efectivos por motor. Usar los logs y el identificador de generación para auditar. Las ejecuciones estables no cambian la fecha de publicación.

En R 4.5.0 se contrastaron once actualizaciones con full usando igualdad exacta de tablas, además de ausencia de cambios, recuperación y fallos. Con 1.000 pedidos sintéticos de una línea y ciclo disperso, la prueba local tardó 1,41 s en initial y 1,02 s al cambiar un pedido. Sin red ni bases. No extrapolar estos tiempos a OEAPP. Un proceso con actividad constante puede requerir una instantánea de lectura por motor antes de admitir la segunda comprobación.

## Migración a todas las líneas

Un archivo anterior, aunque contenga índices, necesita una reconstrucción explícita con Rscript DataPrep.R --mode=full. incremental rechaza versiones anteriores antes de consultar fuentes. Para un destino nuevo usar initial. El alcance ampliado depende de la cobertura de cada fuente. Un archivo PyG limitado a Diferenciados no aporta márgenes de otros negocios. Verificar la cobertura del archivo antes de operar. EXPOFFLL mantiene su alcance original de compañía 10, independiente de la selección de pedidos.

Rscript tests/negocios.R comprueba pedidos mixtos, líneas sin clasificar, códigos nuevos, incorporación y retiro de Coproductos, ausencia de cliente y ambigüedad entre compañías. Contrasta las transformaciones incrementales con full.

## Consola de R y RStudio

Con el proyecto abierto, cargar el script y elegir explícitamente el modo. Desde otra carpeta usar la ruta completa en source(). La carga del script define las funciones sin consultar bases ni publicar.

~~~r
source("DataPrep.R")
ruta_prueba <- file.path(tempdir(), "Pedidos.rds")
ejecutar("initial", ruta = ruta_prueba)
~~~

Esta llamada requiere acceso a las fuentes y escribe en la carpeta temporal de la sesión. Para actualizar ese mismo corte usar ejecutar("incremental", ruta = ruta_prueba). La ejecución directa con Rscript conserva el argumento --mode. Para probar el arranque con datos sintéticos ejecutar Rscript tests/arranque.R desde la raíz.

## Diagnóstico de SysCafe

En consola cada operación muestra la tabla y el paso, por ejemplo `[SysCafe | EXPPEDID | conteo]`. La lectura de SQL Server y su comprobación de filas son consultas separadas. Ante un fallo, conservar la etiqueta y el mensaje devuelto por racafeBD. El estado ODBC 00000 aislado no permite determinar la causa. No compartir credenciales ni filas comerciales.

Para comprobar la conexión y el catálogo sin ejecutar la carga histórica, usar en R desde la raíz del proyecto

~~~r
source("DataPrep.R")
racafeBD::ConsultaSistema("syscafe", "SELECT 1 AS prueba")
catalogo_comercial(function(sql) consultar("syscafe", sql))
~~~

## Optimización del incremental v3

Se mantiene la lectura histórica inicial de todos los pedidos. En el mismo día, con 1 a 2.000 pedidos afectados,
claves aptas para SQL, sin bajas de cabecera y con cambios comunes limitados a NPERSONA, la segunda lectura consulta únicamente esos
pedidos completos y vuelve a comprobar catálogos, ofertas y mercado. Si la consulta selectiva devuelve
un número de filas diferente al del primer barrido, se intenta una sola recuperación. En cartera se repite la consulta
histórica de TESHCARE con su conteo, se validan los vínculos y se recalcula el índice de esa fuente.
El resto de la información proviene del primer barrido y las fuentes comunes ya verificadas.
Para diferencias de filas en otras fuentes se repite la extracción completa.
En ambos casos se aplican las reglas de conflicto entre lecturas. Si pasan, se vuelven a verificar todos los
pedidos seleccionados contra el segundo barrido, incluso si ambos barridos coinciden. Una discrepancia
persistente conserva el corte anterior. Errores de lectura, conteos SQL incompletos y diferencias de contenido
con igual número de filas en la verificación selectiva interrumpen la ejecución sin este reintento.
Para usar dos barridos ante cambios se puede ejecutar
`ejecutar("incremental", ruta = "Pedidos.rds", selectiva = FALSE)`.
La ruta completa se usa automáticamente fuera de esas condiciones. El log registra la estrategia y los segundos
por etapa. Comparar ejecuciones con cantidades similares de cambios y el mismo día de corte.

### PyG mensual

El proceso externo sigue siendo responsable del cierre. El ETL guarda una copia auxiliar privada de la fuente
junto al destino en `Pedidos.rds.pyg.rds` (0600). Usar la misma cuenta para cada ejecución. La copia se guarda
después de publicar o confirmar que nada cambió. Si falta o falla su verificación, se vuelve a leer la fuente.
El primer incremental con esta versión llena la caché sin requerir un full. El mes del corte, el origen, los
atributos del archivo (tamaño y tiempos de modificación y cambio) y FICHA_PYG_VERSION invalidan la copia.
Cada ejecución usa una sola versión de PyG. Los márgenes se vuelven a vincular al reconstruir el producto.

Para MySQL, si el cierre llega después de la primera ejecución del mes, el cambio queda pendiente hasta el próximo
mes salvo que se cambie FICHA_PYG_VERSION de forma persistente o se ejecute tras el cierre
`ejecutar("incremental", ruta = "Pedidos.rds", refrescar_pyg = TRUE)`.
La misma opción sirve para correcciones. initial y full siempre leen el origen.

## Cambios durante la confirmación

La primera lectura define el corte candidato. La segunda comprueba todas las fuentes de cada pedido que cambió frente al RDS vigente, incluidas las bajas. También deben coincidir los catálogos, PyG, mercado, ofertas, orígenes y esquema. Si un pedido ajeno a ese conjunto cambia solo durante la segunda lectura, permanece como estaba en la primera. El próximo incremental lo detectará si el cambio persiste. Solo se sustituyen los pedidos completos confirmados de forma puntual. El log indica por fuente cuántos pedidos difieren y cuántos están en conflicto.

El índice v3 se mantiene. Reintentar con incremental sobre el mismo archivo. La prueba Rscript tests/concurrencia.R compara ambos ciclos contra full y simula conflictos. Sigue habiendo dos barridos si hay cambios, sin instantánea entre motores. Medir la duración antes de programar el servicio.

Si hay entre 1 y 25 pedidos en conflicto presentes en ambas lecturas y las fuentes comunes permanecen estables, se vuelven a consultar conjuntamente por compañía y número. El límite de 25 se aplica a la resolución de conflictos entre barridos. Se verifican cabeceras, líneas y las seis fuentes del ciclo, incluidos embarques. Solo si todas coinciden con el segundo barrido se sustituyen los pedidos completos, se actualizan las firmas y conteos y se recalcula el plan. Los pedidos ajenos a la confirmación conservan su primera versión. Una baja de cabecera en disputa, más de 25 conflictos o una nueva discrepancia interrumpen la publicación. Este tratamiento de conflictos corresponde a la ruta de dos barridos completos. No existe una transacción global entre fuentes.

## Cobertura anual

~~~r
source("DataPrep.R")
cobertura <- cobertura_anual(readRDS("Pedidos.rds"))
print(cobertura$negocios, row.names = FALSE)
cobertura$totales
~~~

Se usa el año de creación de la cabecera y el código y nombre que figuran en el RDS. No se reasignan categorías actuales a años anteriores. Se conservan variantes, faltantes y fechas desconocidas. Si el nombre procede de un catálogo actual o de un valor auxiliar, el año no certifica la denominación histórica. Los pedidos mixtos cuentan una vez por grupo. Usar totales para contar cabeceras únicas por año, incluidas aquellas sin detalle. No se necesita actualizar el RDS para consultar la cobertura.

### Diferencias de formato en la verificación puntual

La comparación convierte a double únicamente las columnas numéricas nativas identificadas por el adaptador SQL, con igualdad exacta y sin tolerancia. El formato decimal de una columna completa puede contener más dígitos que el de un subconjunto para el mismo valor binario. En campos POSIXt se admite la medianoche implícita. Los códigos de texto conservan los ceros iniciales. El ajuste solo afecta a las copias comparadas y mantiene el índice v3.

Si persiste la discrepancia, revisar el mensaje de consola o el log diario. Indica la tabla y los conteos o las columnas distintas tras ordenar. En tablas con varias filas, un cambio de orden puede hacer que aparezcan varias columnas. El diagnóstico no registra valores de las filas. Ejecutar Rscript tests/precision.R para reproducir la diferencia de precisión sin conexión a SysCafe.

### Fechas de EXPCUAEM

Las consultas completa y puntual incluyen representaciones auxiliares en texto de CEFecEnvCe, CEFecEnvFa, CEFecEntFa, CEFecPago y CEPdcMPFec con estilo SQL Server 126. Los alias auxiliares evitan la detección automática de fechas por nombre de racafeBD. Se restauran las cinco columnas y sus cuatro alias de presentación antes de calcular firmas y se eliminan las proyecciones auxiliares. Se conserva el texto de campos que ya son cadenas, sujeto a la limpieza corporativa. Los campos de presentación siguen pasando por .dp_fecha_ciclo.

El primer incremental puede detectar cambios de representación en embarques antiguos y reconstruir más pedidos. Se mantiene el contrato v3. Rscript tests/fechas_embarques.R prueba el adaptador con respuestas simuladas, incluyendo contenido mixto, nulos y una diferencia real de milisegundos.

## Renumeración de embarques

CECns alimenta consecutivo y participa en la detección de claves repetidas por pedido, línea y año.
Se incluyen ambos campos en las firmas. registro_id se vuelve a asignar tras ordenar el resultado.
Cuando cambian entre 26 y 2.000 pedidos elegibles, la confirmación usa listas IN separadas por compañía
para cabeceras, líneas y las seis fuentes del ciclo. Se conservan las verificaciones de conteos y contenido.
El umbral de 2.000 es inicial y debe contrastarse con los tiempos y planes de ejecución de SysCafe.
Para comparar, revisar en el log la estrategia y los segundos de confirmación.

## Diferencia aislada de FctSalXObl

FctSalXObl proviene de la cabecera de factura exterior. El alias saldo corresponde a FctSal.
Si únicamente difiere FctSalXObl al verificar pedidos, la ruta selectiva pasa a confirmación completa.
Si la diferencia aparece al contrastar el segundo barrido con los pedidos, se permite una relectura
de la consulta histórica de facturas exteriores para preservar el formato del lote. Solo se incorporan
las filas de los pedidos en conflicto, tras comprobar que el resto de sus columnas permanece idéntico.
Se vuelven a verificar los pedidos completos y se actualizan las firmas antes de publicar.
Una diferencia persistente detiene el proceso. No se redondean saldos ni se registran importes en el log.

## Firmas en la confirmación completa

El primer barrido conserva el índice histórico completo. En el segundo se comparan todas las filas de
cada fuente de pedidos con las del primero. Si coinciden columnas, cantidad y secuencia de pedidos,
y los campos son texto sin atributos, se comprueban bytes, codificación y valores ausentes por columna.
Solo se recalculan las firmas de los pedidos con alguna diferencia, incluyendo todas sus filas.
Si las filas pierden la alineación o cambia la estructura, se recalcula la fuente completa.
Las firmas reutilizadas proceden exclusivamente del primer barrido de esa misma ejecución.
Se siguen detectando cambios posteriores en pedidos ajenos al conjunto confirmado.

El log separa segunda extracción y segundo índice. Ambos tiempos forman parte de segundos confirmación.
La publicación y el formato v3 permanecen iguales.

## Tiempos del incremental

Cada etapa medida registra segundos transcurridos y cpu (usuario más sistema del proceso R).
Las consultas de SysCafe y MySQL distinguen lectura, conteo y, cuando aplica, metadatos.
Incluyen conexión, transferencia y trabajo del cliente en la llamada corporativa. No equivalen
al tiempo del motor SQL. Las consultas están incluidas en sus respectivas etapas y la segunda
extracción y el segundo índice están incluidos en confirmación. Evitar sumar tiempos anidados.

Para comparar ejecuciones, comprobar el día del corte anterior, los catálogos modificados,
la estrategia de confirmación y la cantidad de pedidos reconstruidos. Un cambio de día exige
reconstruir todo por las fechas que pueden pasar a ser visibles.


## Actualización de razones sociales

NPERSONA solo aporta PerRazSoc a la tabla de clientes. Cuando cambia, el incremental vuelve a resolver
los nombres de los clientes publicados usando el mismo criterio de unicidad que full. Si también cambian
pedidos, se actualizan los nombres antes de incorporar los clientes de esos pedidos.
Al cambiar únicamente NPERSONA, la confirmación selectiva verifica las fuentes comunes y omite la consulta
puntual de pedidos. Si NPERSONA cambia durante esa verificación, se conserva el corte anterior.
Los cambios de día y de otros catálogos siguen requiriendo la reconstrucción global.

## Momento de selección de PyG

La versión mensual se fija al primer acceso a PyG, después de las consultas iniciales de SysCafe.
Si el proceso externo reemplaza el archivo antes de ese acceso, el ETL usa la nueva versión.
DB_NAME solo participa en la clave para MySQL. El primer incremental tras este cambio puede renovar
la caché de archivo una vez. No se necesita borrar la caché ni regenerar Pedidos.rds.

Se comprueban el origen y la clave al reutilizar PyG y antes de sustituir el corte. Una modificación
posterior al primer acceso interrumpe la publicación. Para MySQL la clave identifica la configuración
y la versión declarada, sin detectar cambios de filas en vivo.

## Diagnóstico de cambio de esquema

Desde la carpeta del proyecto, ejecutar en R:

```r
source("DataPrep.R")
diagnosticar_esquema("Pedidos.rds")
```

Lee el esquema publicado y solicita a SysCafe las ocho proyecciones de hechos mediante SELECT TOP (0).
No consulta catálogos, MySQL o PyG. No publica ni modifica archivos. El resultado compara nombres,
orden y clases de R tras la conversión del ETL. No identifica cambios de tipo SQL que terminan
en la misma clase de R. Un resultado vacío indica que las proyecciones actuales coinciden.

El incremental restaura el orden publicado cuando coinciden exactamente los nombres y son únicos.
Las altas, ausencias y cambios de clase detienen el proceso antes del índice. Revisar el detalle
en consola o log antes de decidir una migración. Evitar usar full para saltarse esta comprobación.

## Compatibilidad de EXPPEDI1

La proyección p1.* incluye PdcEmbCan, UMeEmbCod y PdcEmbKAdi. La ficha v3 no usa esos
campos para calcular cantidades, unidades, kilos ni sacos. El diagnóstico y las lecturas
histórica y puntual los excluyen antes de comparar el esquema y calcular firmas, salvo que
el índice anterior ya los contenga. Por tanto, en cortes que los excluyen, cambios limitados
a esos campos no disparan reconstrucciones. Cualquier otra columna nueva se sigue reportando.
Si la ficha incorpora estos datos en el futuro, revisar la proyección y la migración del índice.

## Reconfirmación de cabeceras

Si la diferencia puntual en pedidos se limita a PdcAsgCaf, PdcAsgDol, PdcFecCmp o PdcCafCmp,
una discrepancia en la fase selectiva pasa a confirmación completa. Si se detecta al comprobar
el segundo barrido, el ETL permite una relectura histórica de EXPPEDID con conteo y el mismo corte.
Solo se sustituyen las cabeceras en conflicto y se exige que las claves, las clases y todos los
campos ajenos a la diferencia permanezcan iguales para esos pedidos. Se recalculan las firmas y
se vuelven a verificar los pedidos completos, sus líneas y las seis fuentes del ciclo.
Si persiste la diferencia, se conserva el archivo publicado. El intento añade tiempo de lectura
y no constituye una transacción distribuida.
