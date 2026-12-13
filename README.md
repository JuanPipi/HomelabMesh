# HomelabMesh

Experimento de generación distribuida para Minecraft Java 1.21.1 con Fabric y Java 21. El primer componente es un planificador local de regiones. Produce un CSV para repartir trabajo entre equipos de distinta capacidad. Todavía no ejecuta Minecraft, abre conexiones ni modifica mundos.

## Probar con un JDK 21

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
