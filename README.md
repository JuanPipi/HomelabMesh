# HomelabMesh

Experimento de generación distribuida para Minecraft Java 1.21.1 con Fabric y Java 21. Incluye un planificador CSV y un coordinador TCP que distribuye regiones a procesos independientes. Los trabajadores recorren coordenadas y calculan una suma de comprobación de prueba. La integración Fabric y la generación de terreno siguen pendientes.

## Probar el transporte con tres procesos locales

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

Nunca ejecutar varios servidores escribiendo en el mismo directorio de mundo. Los generadores pueden producir chunks vecinos fuera de su asignación. El futuro ensamblador deberá rechazar resultados incompletos, duplicados o ajenos a la tarea.

## Referencias

[MultiPaper](https://github.com/MultiPaper/MultiPaper) para estudiar simulación distribuida y [ChunkDMesh](https://github.com/YoannDev90/ChunkDMesh) para pregeneración. Este prototipo es independiente y no incorpora código de esos proyectos.
