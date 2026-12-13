# Fase H · Traspaso de entidades entre instancias Fabric

Prototipo 0.6.0-alpha.1 para mundos descartables de Minecraft Java 1.21.1, Java 21 y Fabric Loader 0.16.14. Se ejecuta en tres JVM locales con mundos separados y sin jugadores. No instalar en el servidor permanente. El laboratorio usa el registro SQLite de un coordinador y buzones de archivos privados. Cada JVM escucha solo en loopback con puerto dinámico y lista de acceso vacía.

## Reproducción

En Linux con Python 3.12, JDK 21 y curl, desde phase_h en un checkout del repositorio. Reservar unos 7 GiB de RAM disponible. El lanzador descarga a assets solo las dependencias necesarias de ../lan/assets.json y verifica SHA-256. Los directorios de salida deben ser nuevos. Leer https://aka.ms/MinecraftEULA y usar --accept-eula solo si se acepta para las tres instancias.

```bash
python3 -m unittest -v test_authority
curl -fL https://raw.githubusercontent.com/JuanPipi/HomelabMesh/main/dist/mesh-h-0.6.0-alpha.1.jar -o lab.jar
echo 'e1984e8e9f8dfd94721f8061caf2d78b2b538d7e623c9e30fbc082a711c85749  lab.jar' | sha256sum -c -
python3 demo.py --accept-eula --assets assets --jar lab.jar --output out-h
python3 -m venv .venv
.venv/bin/python -m pip install nbtlib==2.0.4
.venv/bin/python verify.py out-h
```

Para compilar desde fuentes usar `bash build.sh` con unzip, JDK 21 y curl. El resultado es mesh-h-lab.jar. El comprobador de persistencia se ejecuta con las tres JVM detenidas y admite los registros zlib internos de este escenario. Los archivos del laboratorio incluyen datos del mundo y no se deben subir al repositorio.

## Protocolo probado

1. El coordinador congela tres instancias. Usa 30 ticks de preparación para cargar las zonas. Hay tres celdas de 64 × 64 bloques a lo largo del eje X, incluida una con coordenadas negativas. Cada una contiene una instalación de prueba con un cerdo joven, un cofre, un horno, una fuente de redstone y una lámpara. El resto de la celda permanece independiente en cada mundo.
2. Las instancias avanzan en paralelo por tandas exactas de ticks. Cada operación se realiza al final de un tick. El coordinador exige que terminen las tres antes de seguir. Solo el propietario acepta operaciones sobre la instalación con la generación de propiedad actual.
3. Entre tandas el coordinador guarda una instantánea NBT y su SHA-256. Comprueba que el destino esté vacío, retira el original y comprueba la ausencia antes de instalar. Verifica UUID, edad, posición, estados de los cuatro bloques e inventarios. Si el resultado es ambiguo, se bloquea el avance.
4. La demo cierra y reabre el registro después de retirar el original y después de instalar el destino sin confirmar. En el segundo caso lee el destino sin repetir la instalación. Las JVM conservan su estado y las secuencias de los buzones. No se simula una caída de máquina. La pérdida de un nodo, el estado releasing ambiguo o una interrupción en plena tanda exigen parar el experimento y generar mundos de prueba nuevos.
5. Tras tres rondas se impulsa un cuarto cerdo con IA activa, sin gravedad y con velocidad inicial en X. La frontera está en X 64. El coordinador detecta el cruce tras dos ticks y transfiere el NBT al dueño vecino mientras las simulaciones están detenidas. Comprueba UUID, velocidad, posición, edad y exclusión de duplicados. Después avanza cinco ticks adicionales.
6. Tras el cierre, el verificador inspecciona archivos Anvil de entidades y bloques en los tres Overworld. Exige la distribución y las edades finales de los cuatro UUID, cero objetos sueltos y el inventario total esperado.

## Evidencia y alcance

[Registro del ensayo](result.json). En una máquina de dos CPU virtuales se completaron 275 ticks de simulación tras la preparación, nueve traspasos de instalaciones y un cruce. Los tres primeros ciclos de comprobación y traspaso duraron 0,513, 0,600 y 0,633 segundos, incluyendo controles de rechazo. Es una pausa global apreciable. Estas medidas no predicen los TPS en LAN.

| Área | Cobertura |
|---|---|
| H.1–H.2 | Celdas fijas y propiedad exclusiva del conjunto de prueba. Sin partición automática del terreno ni bloqueo global de todos los ticks de cada chunk. |
| H.3 | Cuatro bloques seleccionados por instalación. Sin réplica general de chunks. |
| H.4–H.5 | Cerdos con IA activa y cruce controlado. El NBT preserva el estado serializable. No se valida continuidad de rutas, objetivos ni de todas las especies. |
| H.6 | Se bloquean operaciones con jugadores conectados. No existe migración de jugadores. |
| H.7 | Apagado retardado y encendido de una lámpara después del traspaso. Sin transferencia de ticks programados ni circuitos que crucen fronteras. |
| H.8 | Cofre y horno vanilla. Persistencia de objetos, combustible y cocción. Falta probar máquinas y redes de energía de mods. |
| H.9 | Propuesta por MSPT con margen y exclusión por cercanía de jugadores en pruebas unitarias. La rotación de la demo está prefijada. |
| H.10 | Reapertura del diario con procesos vivos y rechazo de estados ambiguos. Sin recuperación automática de una JVM caída. |

La prueba requiere un coordinador único y nodos de confianza. La exclusión del archivo se aplica en la misma carpeta local. Cada mundo mantiene su propio reloj, entidades y guardado. El intercambio requiere pausa global. No hay proxy, canal de red entre servidores físicos, migración de sesiones de Microsoft ni garantía de aceleración. El siguiente criterio de avance es aislar la pausa por región y demostrar que el resto del mundo sigue avanzando al perder un nodo.
