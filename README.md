# HomelabMesh

Proyecto experimental de generación distribuida para Minecraft Java 1.21.1 con Fabric y Java 21. Incluye un planificador CSV, un simulador TCP y un mod piloto para servidores dedicados.

**[Fase H · Traspaso de entidades](phase_h/README.md)** — Laboratorio con tres JVM Fabric, mundos desechables y pausas coordinadas. [Resultados](phase_h/result.json).

**[Fase F.9 · Generación simultánea](lan/README.md)** — [Lanzador para Windows y tres hosts Ubuntu](dist/HomelabMesh-F9.zip) · [JAR 0.5.0-alpha.2](dist/homelabmesh-0.5.0-alpha.2.jar). Solo para mundos de prueba.

[Archivo de F.8](dist/HomelabMesh-F8-Boost95.zip)

**[Fase F · Generación bajo demanda y transferencias en frío](PHASE-F.md)** — [JAR 0.5.0-alpha.1](dist/homelabmesh-0.5.0-alpha.1.jar). Laboratorio local, sin sincronización de jugadores en vivo.

**[Fase E · Tres trabajadores y ensamblado](PHASE-E.md)** — Piloto local con el JAR 0.4.0-alpha.1. Uso exclusivo en mundos desechables.

## Piloto Fabric 0.4.0-alpha.1

El mod está desactivado por defecto. En modo piloto solicita hasta 16 chunks del Overworld en las coordenadas de chunk 1022 a 1025 en ambos ejes, uno por tick, mediante la API síncrona del servidor. Puede provocar pausas, cargar vecinos y modificar el mundo. Usar exclusivamente una instancia de prueba con un mundo descartable. El coordinador recibe una confirmación de coordenadas, sin archivos de terreno. Los chunks pueden existir de antemano. La fase E realiza el ensamblado y la verificación por separado.

[Descargar el JAR probado](dist/homelabmesh-0.4.0-alpha.1.jar) · SHA-256 `f4a732014a0f88c2f0257658a3a221b4190741a8ebd719752c34d5697f1a72b3`

### Resultado de la fase D

Prueba aislada con un trabajador dedicado, semilla 20261213, Fabric API y sin mods de contenido. Tras un arranque de control con el piloto inactivo faltaban las cuatro regiones de destino. El primer pase creó los 16 chunks solicitados. Tras guardar, detener, volver a cargar con el piloto y detener de nuevo, ambos pases registraron 4 regiones, 16 chunks y 0 reintentos. La lectura de los archivos Anvil confirmó coordenadas, versión 3955 y estado `minecraft:full` en los 16 casos. La huella de estados de bloques fue idéntica en ambas lecturas:

```text
80fada464ee8a100fd67951a06d3a61a5bde5a9e48f7ad4b9b14ba4a813fe074
```

El entorno no pudo obtener la clave pública de Yggdrasil. No se probaron conexiones de jugadores. La huella excluye entidades y puntos de interés. Falta validar el ensamblado entre equipos y el modpack. La versión 0.3 sigue usando el comando anterior `fabric-pilot`. Instalá solo una versión del mod a la vez.

### Compilar y probar

En Linux con JDK 21, Bash, curl, unzip, OpenSSL y coreutils, desde la raíz:

```bash
bash fabric/build.sh
```

El script descarga dependencias oficiales en un directorio temporal, verifica SHA-256 y compila con nombres Intermediary. Ejecuta una prueba TCP con el JAR y respuestas simuladas del mundo. El código actual genera `fabric/homelabmesh-0.5.0-alpha.1.jar` y conserva el modo piloto. Solo se empaqueta el código del mod y su descriptor.

### Prueba en servidor dedicado

1. Preparar un servidor Fabric 1.21.1 aislado con Loader 0.16.14, Fabric API 0.116.1+1.21.1 y Java 21. Colocar el JAR del piloto junto a Fabric API en mods. Revisar la EULA de Minecraft antes de iniciar el servidor.
2. Desde la raíz del proyecto, iniciar el coordinador en una terminal de prueba:

```bash
javac Mesh.java RegionPlanner.java
export MESH_TOKEN="$(openssl rand -hex 32)"
java Mesh fabric-d 29489 32 &
```

3. Esperar el mensaje Listening. Desde esa misma terminal, entrar al directorio del servidor desechable y ejecutar el lanzador con el secreto heredado:

```bash
MESH_PILOT=DISPOSABLE_WORLD MESH_PORT=29489 java -jar fabric-server-launch.jar nogui
```

4. Con un único trabajador esperar `[HomelabMesh] loaded chunks=16` y `regions=4 chunks=16 retries=0`. Detener Minecraft con `stop` y ejecutar `unset MESH_TOKEN` en la terminal. Si el piloto falla, detener también el coordinador antes de repetir. Nunca mezclar este protocolo con el simulador.

### Verificar la persistencia

Usar Python 3.11 con `nbtlib==2.0.4` en un entorno virtual. Ejecutar siempre con el servidor detenido. Para establecer el control, iniciar primero sin MESH_PILOT, detener y ejecutar desde la raíz:

```bash
python fabric/verify.py /ruta/al/world --before
```

Si detecta chunks existentes, usar otro mundo temporal. Ejecutar el piloto, guardar con `save-all flush`, detener y verificar:

```bash
python fabric/verify.py /ruta/al/world
```

Repetir con el mismo mundo y un coordinador nuevo. Comparar ambas huellas. El verificador de solo lectura admite compresión zlib estándar. El informe TCP confirma la carga en memoria, la persistencia se valida aparte.

## Simulador TCP
### Probar el transporte con tres procesos locales

Desde la raíz con Bash, OpenSSL y JDK 21, ejecutá primero el coordinador. Cuando aparezca Listening, ejecutá las últimas líneas en la misma terminal.

```bash
javac *.java
export MESH_TOKEN="$(openssl rand -hex 32)"
java Mesh coordinator 29489 10000 &
coordinator=$!

for i in 1 2 3; do java Mesh worker 29489 & done
wait "$coordinator"
wait
unset MESH_TOKEN
```

Resultado esperado del coordinador en una ejecución sin fallos: `regions=1600 chunks=1562500 retries=0`. El número de regiones por trabajador varía. Para probar también la recuperación ejecutá `java MeshTest`. La prueba provoca cuatro cierres de sesión deliberados y comprueba el rechazo de una credencial inválida.

### Diseño y límites

- El radio del coordinador se mide en bloques y admite de 1 a 65 536. Usa la geometría del planificador con una cola común. Cada sesión recibe una región por vez al quedar disponible. Los pesos del CSV solo aplican al modo offline.
- Cada intento tiene un identificador distinto. Si se corta la sesión, vence la espera de lectura de 15 segundos o el resultado es inválido, la región vuelve a la cola. El coordinador valida el resultado antes de contabilizarlo. La suma comprueba el recorrido y carece de garantías criptográficas.
- El estado vive en memoria. Al cerrar el coordinador se pierde el progreso. Si se van todos los trabajadores, espera nuevas conexiones. Volvé a iniciar los trabajadores que fallen. El coordinador termina al completar la cola.
- El protocolo usa TCP sin cifrado limitado a 127.0.0.1. Para ensayar desde otra máquina de confianza, usá un túnel privado como `ssh -NT -L 127.0.0.1:29489:127.0.0.1:29489 usuario@coordinador` desde cada equipo remoto. En otra terminal de ese equipo compilá los mismos archivos, cargá el mismo secreto mediante un canal seguro y ejecutá `java Mesh worker 29489`. No publiques el puerto ni el secreto. Usá un secreto nuevo por ensayo.

## Planificador offline con JDK 21
```sh
java RegionPlanner.java 10000 1 1 1 > plan.csv
javac RegionPlanner.java RegionPlannerTest.java
java RegionPlannerTest
```

El primer argumento es el radio en bloques. Cada peso entero positivo representa un trabajador, en orden desde 1. Usá pesos iguales hasta medir chunks por segundo con la misma semilla y los mismos mods. Con velocidades relativas de 3, 2 y 1, usá `java RegionPlanner.java 10000 3 2 1`. El resumen va a stderr.

## Qué garantiza el plan

El cuadrado está centrado en (0, 0) y cubre desde −radio inclusive hasta +radio exclusivo en cada eje. Se redondea hacia afuera a chunks completos. Una región de 32 × 32 chunks se asigna a un único trabajador, recortando los bordes del área solicitada. El CSV usa coordenadas de chunk con límites superiores exclusivos. La asignación es determinista y prioriza al trabajador con menos chunks asignados por unidad de peso.

Con radio 10 000 hay 1 600 regiones y 1 562 500 chunks. Con tres pesos iguales se asignan 520 836, 520 832 y 520 832 chunks. La prueba recorre cada coordenada para detectar huecos y duplicados. Esto verifica las asignaciones, no la integridad del terreno generado.

## Próximos experimentos

1. Comparar uno, dos y tres trabajadores con radio 512 (4 096 chunks). Repetir con un área mayor para reducir el efecto de tener solo cuatro regiones.
2. Probar un adaptador de generación Fabric con mundos temporales aislados, semilla fija y verificación de versiones, mods y configuración.
3. Validar regiones, estructuras compartidas, entidades y puntos de interés frente a una generación local de referencia. Medir tiempo total incluyendo transferencia y ensamblado.
4. Investigar generación bajo demanda y, por separado, transferencia de autoridad sobre regiones durante la partida.

Nunca ejecutar varios servidores escribiendo en el mismo directorio de mundo. Los generadores pueden producir chunks vecinos fuera de su asignación. El piloto de fase E valida la propiedad de las regiones antes de publicar una copia nueva.

## Referencias

[MultiPaper](https://github.com/MultiPaper/MultiPaper) para estudiar simulación distribuida y [ChunkDMesh](https://github.com/YoannDev90/ChunkDMesh) para pregeneración. Este prototipo es independiente y no incorpora código de esos proyectos.
