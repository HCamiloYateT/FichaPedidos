# Pedidos

- Objeto de datos global del pedido. Estructura de la skill `racafe-objeto-datos`, código según
  `racafe-code-style`, líneas de máximo 100 caracteres, UTF-8 y America/Bogota.
- Alcance: solo el pedido y sus relaciones (líneas, lotes, embarques, facturas y cartera). Personas,
  clientes, productos, calidades, mercado y PyG por lote son otros modelos: aquí solo quedan sus códigos.
- Las fuentes son de solo lectura. Se leen todas las columnas de cada tabla, sin listas cerradas.
- No publicar ante conflictos, lecturas incompletas ni cambios de esquema sin revisar.
- Usar las funciones de `racafeCore` y `racafeBD` (repositorio Libreria-Racafe) antes de escribir otras.
- Sin secretos, datos operativos ni bitácoras en Git.
- Trabajar en rama y PR nuevos hacia main. Sin merge automático.
- Antes de cada PR: `Rscript tests/prueba_etl.R` y `Rscript tests/prueba_sql.R` desde la raíz, con
  `LC_ALL=C.UTF-8`.
