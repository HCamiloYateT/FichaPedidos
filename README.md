# FichaPedidos · ETL histórico y reconstrucción selectiva

El ETL v3 incluye todos los pedidos al corte, sin lista cerrada de negocios. Para sustituir un corte v2 usar --mode=full en la ruta de pruebas.
[Ejecución y pruebas del ETL](docs/ETL.md)

**Diagnóstico original.** La ficha se puede aislar conservando su módulo. El principal cambio de datos es llevar el histórico de mercado al ETL. No hay evidencia de una marca de modificación fiable en las consultas revisadas. Primero hay que demostrar la equivalencia de una carga histórica y medir su coste.

|Documento|Qué permite revisar|
|---|---|
|[Inventario](docs/Inventario.md)|Cinco revisiones de referencia, funciones, componentes, reactivos, recursos y eventos|
|[Fuentes](docs/Fuentes.md)|Consultas, grano, filtros, riesgos y cómo detectar cambios|
|[Contrato preliminar](docs/Contrato.md)|Relaciones, tipos, reglas, adaptador y recuperación|

## Validaciones antes de operar

1. Verificar con acceso de lectura los esquemas reales, claves, marcas, bajas, volúmenes y alcance histórico. Validar PyG y mercado contra un corte de referencia.
2. Obtener la matriz de acceso comercial y financiero y comprobar la identidad que entrega el servidor. No habilitar acceso por defecto.
3. Medir consulta, transformación, publicación, memoria, CPU y latencia en OEAPP. Los 60 segundos son una hipótesis de prueba. No activar servicios.
4. El ETL está implementado y probado con datos sintéticos. Quedan pendientes la validación corporativa, la aplicación y el despliegue.

## Antecedentes del diagnóstico

El remoto estaba vacío, sin referencias. Se inicializó main con un commit vacío 64285dad5fa34f665f1e650809cff13b4108e36e y se creó la rama diagnostico/ficha-pedidos. Los cambios de esta entrega son documentales y de exclusión de archivos. En esa etapa no había aplicación ni ETL ejecutables.

Análisis estático del código y comparación de objetos Git. No se consultaron bases, archivos productivos ni OEAPP. No se ejecutaron R, Shiny, pruebas de equivalencia o rendimiento. Las versiones de los repositorios no prueban las versiones instaladas.
