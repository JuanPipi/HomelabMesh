# Homelab Adventures · N

Actualización para G1 con J–M, Java 21 y Fabric 1.21.1. Homelab-N.ps1 contiene N.ps1 y las fuentes Python y TOML codificadas en base64 para usar una sola descarga. No incluye JAR. El servidor descarga Distant Horizons 3.4.1 desde Modrinth y verifica su SHA-256. El cliente identifica el mod por fabric.mod.json, conserva una copia verificada o descarga la versión fijada. Guarda los duplicados y las versiones anteriores en Homelab-N-backups dentro del perfil. Si falta el TOML o no tiene las claves esperadas, prepara una configuración nueva y conserva el archivo anterior si existía.

Cerrá el juego y dejá el servidor encendido y vacío. Usá Windows PowerShell 5.1 con una identidad SSH ya verificada. Reemplazá el ejemplo por tu usuario y la IP LAN. Si no detecta una única instancia, elegí la carpeta que contiene mods y config.

```powershell
.\Homelab-N.ps1 -Primary usuario@192.168.1.10 -Measure
```

El instalador revisa los archivos de G1, detiene progresión y juego, verifica una copia local sin comprimir en backups/N-*/offline.tar y reinicia. Al fallar la validación intenta recuperar el mod y los ajustes previos si no entró nadie. Conserva mundo, autenticación, whitelist, permisos y puertos. El lanzador G1 original rechaza el JAR adicional. El servicio systemd existente sigue siendo el encargado de arrancar el juego.

El perfil de servidor usa PRE_EXISTING_ONLY, CHUNKS_ONLY, un hilo DH con proporción de trabajo 0,30 y límites de 192 KB/s por jugador y 768 KB/s en conjunto. Son límites específicos de DH. El perfil de cliente usa tres hilos DH y radio de 256 chunks, con niebla de DH y vanilla desactivadas y actualizador de DH deshabilitado para fijar versión. Los shaders y efectos del juego pueden seguir aplicando niebla. La distancia real depende de los datos disponibles, caché y GPU. El servidor conserva vista 8 y simulación 4, Lithium y C2ME. La difusión de entidades baja de 100 a 85 por ciento. Esto reduce el alcance de seguimiento y puede hacer que algunas criaturas aparezcan más cerca. La IA y los límites de criaturas se mantienen.

En cuanto aparezca “Listo para entrar”, abrí tu instancia. La segunda sesión SSH espera hasta diez minutos al primer jugador. Recorré el mapa durante dos minutos. Las doce consultas espaciadas diez segundos miden ventanas de ticks, no FPS. El informe queda en phase-n-sample-*.json del servidor. El cliente busca la recepción de la clave de dimensión en latest.log. Para ver la actividad de DH usá F3. La caché se llena progresivamente.

El servicio J–M mantiene 120 segundos sin jugadores, pausa automática y reserva de 25 GiB. La cuenta de chunks se corrige a (2 × techo(radio / 16) + 1)². Etapas de 4225, 16129, 142129 y 393129 chunks. No se habilitan 10000 bloques. El programa respeta una pausa manual y un servicio previamente inactivo.

## Operaciones independientes

```powershell
.\Homelab-N.ps1 -Primary usuario@192.168.1.10 -Action Status
.\Homelab-N.ps1 -Primary usuario@192.168.1.10 -Action Sample
.\Homelab-N.ps1 -Primary usuario@192.168.1.10 -Action Client -Radius 128 -Instance 'C:\ruta\al\juego'
.\Homelab-N.ps1 -Primary usuario@192.168.1.10 -Action Undo
```

Undo requiere el servidor vacío y activo. Retira el mod y su TOML, devuelve la difusión al 100 % y restaura el cálculo J–M anterior. Conserva las bases de datos DH y el progreso del mundo. Para deshacer el cambio local cerrá Minecraft y restaurá el TOML anterior de la carpeta de respaldo indicada. Si cambió el JAR, apartá el nuevo antes de restaurar una única versión compatible desde ese respaldo.
