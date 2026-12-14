# ETL histórico

R 4.5.0 y digest 0.6.37 probados localmente. En el servidor se requiere racafeBD con sus dependencias de acceso SQL Server y MySQL, y readxl para Excel. Usar credenciales corporativas de lectura en el entorno del servicio. No instalar al iniciar. No requiere Shiny ni el CRM. Las reglas provienen del SHA registrado en ETL/reglas.R.

Desde la raíz del proyecto, con fuentes autorizadas y directorio privado existente, ejecutar en una ruta de prueba.

~~~bash
export FICHA_PEDIDOS_RDS="$(mktemp -d)/Pedidos.rds"
Rscript DataPrep.R --mode=initial
Rscript DataPrep.R --mode=full
~~~

initial rechaza un destino existente. full reconstruye explícitamente. Sin variable de ruta se usa /home/compartido/data/Pedidos.rds. No ejecutar allí sin aprobación de despliegue. Usar una ruta absoluta al script desde otro directorio.

Se leen todas las líneas 20000 hasta el día local, sin límite inferior. Cada SELECT de SysCafe se contrasta con COUNT_BIG de la misma consulta. Esto aumenta la carga y puede rechazar un corte bajo actividad concurrente. No hay transacción entre consultas. Si NNOMCOM no existe, fijar FICHA_NOMCOM=NMARCOM tras verificar el catálogo. Un error de conexión detiene la ejecución.

PyG usa CRM_PYG_LOTE_RDS o CRM_PYG_LOTE_XLSX, histórico compartido o CRMNALMARLOT según el orden documentado en Fuentes.md. La variante Excel conserva la selección de la hoja BASE más reciente del CRM. Usar el RDS consolidado para cubrir todo el histórico. Se exigen PyG y mercado no vacíos. El producto contiene tablas normalizadas, calidad en lineas_pedido y los campos de respaldo en pedidos y unidades, sin duplicar raw_* ni publicar datos de contacto.

El directorio debe admitir hard links y rename atómico en Linux. El grupo de lectura debe heredarse del directorio. El ETL escribe con máscara 0077, relee y valida antes del reemplazo, con archivo final 0640. No editar el RDS en sitio. Ante un bloqueo residual .lock comprobar primero que no haya proceso activo. Logs diarios .log y respaldos .bak-* al lado del RDS. FICHA_RETENCION_DIAS controla la rotación por antigüedad, por defecto 30 días, conservando el respaldo más reciente. La fecha de modificación de un enlace físico puede preceder al respaldo.

Para recuperación, detener el programador y comprobar el respaldo en un proceso R desde la raíz. Cargar los archivos ETL igual que en tests/historico.R, ejecutar validar(readRDS(respaldo)), copiar a un temporal privado en el directorio de destino, verificar igualdad y permisos y reemplazar mediante file.rename bajo bloqueo exclusivo. Mantener aparte la generación dañada.

Pruebas sin bases ni datos de producción con Rscript tests/historico.R. Incluyen transformaciones, conteos por pedido, fallos, bloqueo, conservación del corte y relectura del respaldo. El simulador recorre las consultas sin validar su sintaxis frente al motor. Antes de operar, validar esquemas y cobertura, conciliación contra el CRM, recursos y acceso efectivo. No se configuró un servicio.
