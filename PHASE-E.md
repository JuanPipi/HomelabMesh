# Fase E · Ensamblado experimental de 16 chunks

El coordinador asigna cuatro regiones parciales a tres procesos Fabric aislados. Cada proceso usa su propio mundo. Tras el apagado, cada trabajador exporta los archivos Anvil completos de sus regiones asignadas, incluidos los vecinos generados dentro de ellas. El ensamblador prepara una copia nueva del mundo base, sin modificar ningún original. El JAR sigue siendo [0.4.0-alpha.1](dist/homelabmesh-0.4.0-alpha.1.jar). Esta fase cambia el coordinador y añade herramientas externas.

## Requisitos y límites

- Java 21, Minecraft 1.21.1, Fabric Loader 0.16.14, Fabric API 0.116.1+1.21.1. Python 3.11 o 3.12 con `nbtlib==2.0.4` en un entorno virtual.
- Solo mundos experimentales nuevos, sin jugadores, de confianza y con la misma semilla, configuración, versiones y mods. La comprobación de WorldGenSettings no identifica todos los mods. No usar con mundos productivos, ZIP de terceros, enlaces simbólicos ni formatos distintos de Anvil zlib.
- Trabajar siempre con el servidor detenido al leer archivos. Los directorios region, entities y poi del mundo base deben estar libres de las regiones destino (31,31), (32,31), (31,32) y (32,32). No eliminar regiones para hacer espacio en un mundo existente.
- No se mezclan datos globales, mapas, estadísticas, jugadores, estados de mods ni otras dimensiones. El ensamblado no reconstruye referencias a estructuras externas. No se ha demostrado equivalencia de simulación.

## Repetir el piloto local

Preparar tres directorios de servidor independientes como en la fase D, con el mismo `level-seed=20261213`, mundos desechables separados, `server-ip=127.0.0.1` y puertos de juego distintos. Cada operador debe aceptar la EULA antes de arrancar. Desde la raíz:

```bash
javac *.java
export MESH_TOKEN="$(openssl rand -hex 32)"
java PhaseE 29500 &
```

Cuando aparezca Listening, ejecutar cada instancia desde su propio directorio, con el secreto heredado. En tres terminales con el mismo MESH_TOKEN, ejecutar una vez por nodo cambiando i a 0, 1 o 2. El ejemplo supone que se llama fabric-server-launch.jar.

```bash
i=0
MESH_PORT=$((29500+i)) MESH_PILOT=DISPOSABLE_WORLD java -jar fabric-server-launch.jar nogui --world "pilotE$i"
```

Los puertos 29500–29502 identifican las asignaciones 0–2. Solo usar loopback o túneles SSH. El servidor TCP no cifra. Tras recibir 8, 4 y 4 confirmaciones, respectivamente, ejecutar `save-all flush` y `stop` en cada consola y esperar el cierre. El coordinador espera hasta diez minutos por tarea de coordinación. Si se pierde un trabajador hay que reanudar en su mismo puerto y mundo.

Desde la raíz, exportar y anotar cada SHA-256 en origen. Transportar los ZIP mediante un canal de confianza, por ejemplo SCP. El piloto no automatiza el transporte entre máquinas físicas.

```bash
for i in 0 1 2; do
  python fabric/assemble.py export "/ruta/nodo$i/pilotE$i" "$i" "part$i.zip"
done
# Asignar H0, H1 y H2 con los hashes originales recibidos por un canal confiable.
python fabric/assemble.py merge base resultado part0.zip "$H0" part1.zip "$H1" part2.zip "$H2"
python fabric/check_e.py resultado --workers /ruta/nodo0/pilotE0 /ruta/nodo1/pilotE1 /ruta/nodo2/pilotE2 \
  --negative base part0.zip part1.zip part2.zip
python fabric/test_records.py
```

Reabrir resultado como mundo de una sola instancia y repetir el piloto de la fase D con el coordinador `java Mesh fabric-d 29489 32` y el mod con `MESH_PORT=29489`. Guardar, apagar y repetir la comprobación. Para contrastar con un mundo generado de forma independiente ejecutar `python fabric/check_e.py resultado referencia`. Las diferencias provocan un error intencional. El verificador compara estados de bloques y biomas, estructuras, entidades de bloque y registros auxiliares. Excluye iluminación, temporizadores y otros datos de simulación.

## Resultados y límites de la prueba

Se usaron tres JVM simultáneas en una sola máquina, con Java 21, semilla 20261213 y sin mods de contenido. Cada proceso recibió un máximo de 1400 MiB de heap. Los ZIP se transfirieron por TCP local. Los tres SHA-256 coincidieron. Se rechazaron cuatro fallos provocados sin publicar un mundo parcial: trabajador ausente, propietario duplicado, transferencia dañada y archivo ausente del ZIP.

| Trabajador | Regiones (X,Z) | Chunks solicitados |
|---|---|---:|
| 0 | (31,31) y (32,32) | 8 |
| 1 | (32,31) | 4 |
| 2 | (31,32) | 4 |

El primer ensayo recortó el mundo a 16 chunks. Tras cargarlos de nuevo cambiaron 147 bloques frente a los originales. Se descartó ese método. El ensamblador conserva ahora cada archivo de región completo de un único propietario, incluidos los registros parciales de chunks vecinos. No se garantiza continuidad al ampliar el área.

El terreno de los trabajadores ya difería en 32 bloques de la referencia D antes de ensamblar. Otro control con un solo proceso también difirió de D en 4 bloques. Se desconoce la causa exacta. La prueba de referencia estricta sigue fallando. La prueba de fidelidad a los trabajadores es independiente y debe pasar.

En estos 16 chunks no se encontraron registros de entidades, puntos de interés ni inicios de estructuras. Los controles sintéticos de entidades y POI prueban la lectura y las coordenadas. Falta probar aldeas y estructuras reales en cruces de región, datos globales, mods y equipos físicos. El entorno tampoco obtuvo la clave de Yggdrasil y no se probaron jugadores.

En el ensayo final los 16 chunks completos coincidieron con sus propietarios antes y después de recargar el mundo ensamblado en Fabric. La huella de estados de bloques se mantuvo en `19552bec4b99c7a9d0823df01c9baed4b1173e1f19a62684d9b1cc35e683e4d7`. Solo se validaron las 16 coordenadas solicitadas, no todos los vecinos.
