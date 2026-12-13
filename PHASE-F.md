# Fase F · Laboratorio de generación bajo demanda

[HomelabMesh 0.5.0-alpha.1](dist/homelabmesh-0.5.0-alpha.1.jar) para servidor dedicado Fabric 1.21.1, Loader 0.16.14, Fabric API 0.116.1+1.21.1 y Java 21. SHA-256 del binario probado `19887e96eaabb3e3b55bee2b8ba3ceb75ed2b3c82f149e2c49288b1a56aec94f`.

**Usar solo en copias desechables sin jugadores reales ni mods de contenido.** La precarga puede cambiar el terreno y la población de criaturas. No hay sincronización de entidades, jugadores, inventarios ni máquinas en vivo. Los datos NBT y los directorios deben proceder de operadores de confianza. No publicar el puerto del coordinador. No usar carpetas compartidas para escribir mundos.

## Evidencia y alcance

| Fase | Resultado local | Límite |
|---|---|---|
| F.1 | Tres JVM en un host procesaron nueve solicitudes de chunks completos, tres cada una. En otro ensayo se generó un área de 5 × 5 y se leyeron nueve registros desde caché en otro mundo. | Se comparó el centro después del guardado. Falta verificar los bordes y medir con jugadores. |
| F.2 | TPS observado en ventanas de 20 ticks, MSPT promedio de Minecraft y fracción de heap usado. | Las métricas viajan con cada sondeo. Durante una petición lenta pueden quedar desactualizadas. |
| F.3 | Asignación dinámica de una petición por nodo, con pausa bajo presión, afinidad de región, reintentos y rechazo de respuestas vencidas. | En un host limitado a dos CPU las tres JVM registraron retrasos de 6–10 s durante generación. No se ha demostrado una mejora de TPS. |
| F.4 | Se reserva un trabajador a la vez por región para generar. | Las regiones activas continúan simuladas localmente. |
| F.5 | Traspaso en frío con versión de propietario y comprobación de SHA-256. | Solo coordinadores cooperativos en el mismo host Linux. No impide que alguien arranque manualmente la copia antigua. |
| F.6 | Un cerdo mantuvo el UUID y su edad avanzó de -19880 a -19609 y -19336 ticks tras dos traslados con apagado. | Sin simulación compartida ni combate remoto. |
| F.7 | Un cofre conservó 13 diamantes. En una segunda prueba el horno pasó de 32 minerales a 31 y un lingote tras el traslado. | Sin clientes conectados, inventarios de jugadores ni máquinas de mods. El entorno no pudo consultar las claves de Yggdrasil. |

El primer intento de importar terreno incompleto cambió 71 bloques del chunk central. La publicación exige ahora los 25 registros del área y filtra estructuras, referencias y entidades de bloque en los nueve interiores. El centro (2200,2200) coincidió en estados de bloques y biomas tras guardar. Esto no garantiza continuidad en otras semillas. La semilla común no prueba que los mods, datapacks o generadores sean idénticos. El mod solo consulta registros ausentes del Overworld. Nunca debe recibir cachés de partidas jugadas.

## Repetir en un host Linux

Desde la raíz, con Python 3.11 o 3.12, preparar un entorno virtual con `nbtlib==2.0.4`. Ejecutar `python live/test_hub.py` y, para recompilar, `bash fabric/build.sh`. Instalar solo la versión 0.5 del mod en cada directorio aislado. Aceptar la EULA de Minecraft antes de arrancar. Configurar la misma semilla 20261213, server-ip=127.0.0.1 y puertos de juego distintos. No activar MESH_PILOT simultáneamente.

```bash
export MESH_TOKEN="$(openssl rand -hex 32)"
python live/hub.py --seed 20261213 --output /ruta/privada/prueba --limit 64
```

Conservar el mismo token en cada proceso sin incluirlo en archivos públicos. En cada servidor, desde su propio directorio, usar un MESH_NODE distinto y el nombre correcto del lanzador:

```bash
MESH_LIVE=DISPOSABLE_WORLD MESH_NODE=worker0 MESH_PORT=29555 java -jar fabric-server-launch.jar nogui
```

El protocolo JSON usa loopback y un secreto por ejecución. Para otros hosts se requieren túneles SSH privados y distribución separada de caché. El coordinador escucha por defecto en 127.0.0.1:29555. Ingresar en su consola coordenadas de **chunk**, una solicitud por línea:

```text
2016 2016
2048 2016
2080 2016
group 2200 2200
```

El evento ready indica el directorio único de esta sesión. staged indica un NBT comprobado, published un grupo disponible y excluded un grupo descartado. Se pueden publicar manualmente grupos desde datos de confianza con `python live/publish.py DIRECTORIO_SESION SALIDA_NUEVA 2200 2200`. El límite controla el número de coordenadas únicas de la sesión. Cada petición tiene un plazo de 55 s. Si falla repetidamente, parar el ensayo y revisar el registro. La cola está en memoria.

Para probar una lectura en una copia independiente, establecer antes del arranque:

```bash
export MESH_IMPORT=DISPOSABLE_WORLD
export MESH_CACHE=/ruta/absoluta/al/directorio/de/sesion
```

La ruta debe contener los grupos publicados o ser el directorio de un grupo validado. Para activar solo la lectura, omitir MESH_LIVE. Cargar el centro en la consola del juego con `forceload add 35200 35200`, esperar el registro de aciertos, retirar la carga con `forceload remove 35200 35200`, ejecutar `save-all flush` y `stop`. No usar el mismo mundo en dos procesos. Desactivar las variables al finalizar.

La opción experimental `--follow` del coordinador estima dirección desde las posiciones recientes de hasta diez jugadores por nodo. Solicita grupos 12 chunks por delante. Solo se probó con movimientos sintéticos. Con varios jugadores cercanos la asociación por proximidad puede equivocarse. No redirige la simulación del juego.

## Traslado de una región de prueba con apagado

En un mundo de prueba aislado, usar en consola:

```text
forceload add 25856 25856
setblock 25858 200 25858 minecraft:stone
summon minecraft:pig 25858.5 201 25858.5 {Age:-20000,PersistenceRequired:1b,Tags:["meshprobe"],NoGravity:1b}
setblock 25860 200 25860 minecraft:furnace{CookTimeTotal:200s,Items:[{Slot:0b,id:"minecraft:iron_ore",count:32},{Slot:1b,id:"minecraft:coal",count:8}]}
setblock 25862 200 25862 minecraft:chest{Items:[{Slot:0b,id:"minecraft:diamond",count:13}]}
```

Esperar unos seis segundos, guardar y apagar. Con una base de la misma configuración que nunca haya cargado la región (50,50), sin enlaces simbólicos y con todos los mundos detenidos:

```bash
python live/transfer.py registro.json origen base destino 0 50 50
```

Usar un registro nuevo por ensayo y región. El comando crea una copia nueva de base y copia archivos Anvil de región, entidades y POI. No se transfieren datos globales, ticks externos a la región, datos de jugadores o dimensiones. Se requieren archivos session.lock y bloqueos POSIX locales. Solo abrir la copia indicada por el registro. Repetir el forceload en destino, permitir que transcurran varios segundos y volver a guardar y apagar. Verificar con:

```bash
python live/check_transfer.py origen destino
```

El registro controla versiones del comando, no constituye un bloqueo distribuido. Un fallo antes de publicar el registro puede dejar una copia que debe permanecer apagada. No se ha probado la recuperación tras pérdida de alimentación.
