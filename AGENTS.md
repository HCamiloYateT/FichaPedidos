# FichaPedidos

- La ficha está validada. Preservar íntegramente su UI, orden, estilos, IDs, lógica, descargas e interacciones. Solo adaptar datos, dependencias y rutas. Documentar defectos aparte.
- Trabajar exclusivamente aquí, en rama y PR nuevos hacia main por etapa solicitada. Sin merge automático. Referencias corporativas de solo lectura. Registrar SHA.
- R, UTF-8, America/Bogota, estilo Racafé, preferir líneas de hasta 120 caracteres. Sin instalaciones al arrancar.
- ETL autónomo en DataPrep.R. Fuentes autorizadas de solo lectura, todas las líneas presentes y futuras sin lista cerrada. Publicar Pedidos.rds bajo bloqueo con validación, respaldo y reemplazo atómico. Shiny solo lee el corte y aplica autorización en servidor.
- Sin secretos, datos operacionales, capturas sensibles ni logs en Git. No desplegar, cambiar permisos, activar servicios ni ampliar cobertura sin autorización.
- Separar pruebas ejecutadas de pendientes. Verificar paridad con CRM al mismo corte y permisos, incremental contra full, recuperación, denegación y concurrencia.
