# Pedidos

Objeto de datos global del pedido de SysCafe: `/home/compartido/data/Pedidos/datos/Pedidos.rds`.
Conserva la trazabilidad completa `pedido → línea → lote / embarque → factura → cartera`.

Personas, clientes, productos, calidades, mercado y PyG por lote son otros modelos de datos. Aquí
quedan sus códigos (`CliNit`, `LinProCod`, `MrcCod`, lote, factura) para poder unirlos.

## Estructura

```
Pedidos/                       /home/compartido/data/Pedidos
├── README.md
├── ConsultaPedido.R           consulta individual en vivo, para revisar un pedido
├── cron.log                   lo crea el cron
├── scripts/
│   ├── 00_config.R            rutas y parámetros
│   ├── 01_etl.R               lee SysCafe, confirma y publica
│   ├── 02_validate.R          hallazgos de negocio y pedidos de control
│   └── 04_main.R              punto de entrada: bloquea, ejecuta y valida
├── tests/                     pruebas con datos sintéticos
└── datos/                     no se versiona
    ├── Pedidos.rds
    └── respaldos/             cortes anteriores, 30 días
```

No hay `03_mail.R` porque el objeto no envía correo. Los demás scripts conservan su número.

## Contenido de Pedidos.rds

Lista con una tabla por entidad. `pedido_id` es `compañía-pedido` (`10-44645`) y `linea` es texto.

| Tabla | Una fila por | Fuente |
| --- | --- | --- |
| `pedidos` | pedido | EXPPEDID |
| `lineas` | pedido y línea | EXPPEDI1 |
| `lotes` | asignación de un lote a una línea | EXPCUALO |
| `embarques` | embarque de una línea | EXPCUAEM |
| `facturas_exterior` | factura y línea | FCTFACCA |
| `facturas_exterior_lotes` | factura, línea y lote | FCTFACC2 |
| `facturas_nacionales` | factura, pedido y línea | FCTFACNA |
| `facturas_nacionales_lotes` | factura, línea y lote | FCTFACN1 |
| `cartera` | documento, línea y día de corte | TESHCARE |
| `eventos` | fecha de un pedido, con su ciclo y etapa | derivada |
| `unidades`, `formas_pago`, `lineas_negocio`, `paises`, `puertos` | código | catálogos |
| `metadata` | | proceso, modo, corte, tiempos, filas e índice |

Cada tabla trae **todas** las columnas de SysCafe con su nombre original y, delante, las derivadas en
`snake_case` con tipo definido: las `fecha_*` son `Date` y las cantidades y valores son número.

```r
pedidos <- readRDS("/home/compartido/data/Pedidos/datos/Pedidos.rds")
```

### Cuidados al usarlo

- **No sumar `valor` ni `saldo` de facturas por pedido sin revisar.** Una factura nacional aparece una
  vez por cada pedido y línea que cubre. Para repartir valores usar las tablas `_lotes`.
- **Un lote no identifica una venta.** Puede estar en varios pedidos y facturas: unir por pedido,
  línea, factura, sucursal y lote.
- **`CECns` (`consecutivo`) se renumera.** No usarlo como identificador histórico del embarque.
- **La cartera son cortes diarios**, no movimientos. Se excluye el día en curso porque puede estar
  incompleto. Para el saldo vigente filtrar el último `fecha_corte_cartera`.
- **La fecha de pago efectivo no se deriva.** `fecha_pago_logistica` viene de embarques y no es el pago
  de cartera. Falta definir la regla.
- `fecha_embarque`, `fecha_buque` y las demás programables pueden ser futuras. Otra fecha posterior al
  corte queda ausente en la columna derivada y se conserva en la original.
- `kg` y `sacos` quedan ausentes si alguna línea no tiene factor de unidad.

## Flujo del ETL

1. Lee todas las fuentes y contrasta cada consulta contra un conteo independiente.
2. Compara una firma por pedido y tabla con el corte publicado. Si nada cambió, termina.
3. Hace un segundo barrido completo.
4. Los pedidos modificados que cambiaron entre barridos se consultan de nuevo hasta tener dos lecturas
   seguidas iguales. Los que solo cambiaron en el segundo barrido quedan para la próxima ejecución.
5. Transforma, valida, respalda el corte anterior y reemplaza el archivo de forma atómica.

Si algo falla o el conflicto persiste, **se conserva el corte anterior** y la causa queda en `cron.log`
con la tabla y las columnas, sin valores.

La primera ejecución, o una con otra versión del objeto, hace la carga completa automáticamente.

### Cambio de esquema

Una columna nueva, ausente o con otro tipo detiene el incremental y muestra el detalle. El orden de las
columnas no cuenta. Si el cambio es válido, aceptarlo con `--completo`.

## Ejecución

```bash
Rscript /home/compartido/data/Pedidos/scripts/04_main.R
```

| Opción | Efecto |
| --- | --- |
| `--completo` | reconstruye sin comparar con el corte anterior |
| `--sin-etl` | solo valida el corte publicado |
| `--validar` | valida aunque no haya cambios |

Con `PEDIDOS_DIR_REPORTE=/ruta` el detalle de los hallazgos se escribe en un Excel en esa carpeta. Con
`PEDIDOS_DIR_BASE=/otra/copia` se prueba una copia del proyecto sin tocar producción.

### Consulta individual

```r
options(consulta.pedido = 44645)
source("ConsultaPedido.R", encoding = "UTF-8")
```

## Qué valida

- **Antes de publicar** (detiene): llaves vacías o repetidas, filas sin línea de pedido, pedidos creados
  después del corte, factores de unidad inválidos y relectura idéntica del archivo.
- **Después de publicar** (informa, pedidos de los últimos 12 meses): activos sin líneas, facturas
  exteriores sin detalle de lote, lotes facturados sin asignación, facturas anuladas con saldo, reservas
  repetidas y pedidos de control ausentes.

## Programación

```
0 7 * * * /usr/lib64/R/bin/Rscript /home/compartido/data/Pedidos/scripts/04_main.R >> /home/compartido/data/Pedidos/cron.log 2>&1
```

## Requisitos

- R ≥ 4.3 con `racafeBD`, `racafeCore` (con `IdentificadorTexto` y `SumaEstricta`), `dplyr`, `digest`,
  `filelock` y `openxlsx` para el Excel.
- `SYS_UID` y `SYS_PWD` en el `.Renviron` del usuario del cron.

## Notas

- **Restaurar un corte:** sin procesos en curso, copiar el archivo de `datos/respaldos/` sobre
  `datos/Pedidos.rds`. La próxima ejecución lo actualiza.
- **Bloqueo:** lo libera el sistema operativo al terminar el proceso. Los archivos `.lock` pueden quedar
  en `datos/` sin que haya un bloqueo activo.
