# Homelab Adventures · G.1

Minecraft Java 1.21.1, Java 21, Fabric Loader 0.20.1. La edición de prueba usa 64 JAR de mods y bibliotecas en el servidor y 57 en el cliente. Los archivos se descargan desde sus fuentes originales. Ver mods.csv para versiones y lados. El paquete no incluye Minecraft ni los JAR de terceros.

## Antes de abrir

Windows PowerShell con ssh.exe y scp.exe, tres direcciones LAN 192.168.x.x con identidades SSH verificadas, Ubuntu x86-64 con Python 3.12, curl y systemd de usuario en el principal. Reservar 10 GiB de disco y 9 GiB de memoria disponible antes del arranque. Verificar por separado la autenticación del juego. Cerrar Minecraft antes de detener la prueba. Ejecutar Launch.ps1 desde la carpeta extraída, sin elevar permisos en Windows. Usar -AcceptEula solo tras aceptar https://aka.ms/MinecraftEULA y sustituir los datos del ejemplo.

```powershell
.\Launch.ps1 -Primary user@192.168.1.10 -Atlas worker@192.168.1.11 -Nexus worker@192.168.1.12 -Player MiUsuario -AcceptEula -StopRun 0123456789abcdef
```

Omitir -StopRun si no hay prueba F.9 activa. Esa opción solicita el cierre de ese ID en los tres nodos y espera el bloqueo. El script valida el perfil en Mojang, sube el paquete por SCP, instala en ~/homelab-adventures-g y habilita homelab-adventures.service. Si falla la consulta de perfil no se toca el piloto. Los servicios ajenos se conservan. La única elevación prevista es loginctl enable-linger si el usuario aún no tiene permanencia tras cerrar SSH. Tras arrancar, solicita un cuadrado de radio 512 alrededor de 0,0. Revisar el log para comprobar que terminó. Es un mundo nuevo de supervivencia difícil, semilla 20261213, PvP, 10 plazas, lista privada de un jugador, sin RCON, puerto LAN 25666, vista 8, simulación 4. Java tiene 7 GiB de heap máximo. La unidad usa la cuenta SSH existente y no se ejecuta como root. Conservar el directorio de instalación para diagnosticar errores.

En Modrinth App o Prism Launcher importar Homelab-Adventures.mrpack como instancia nueva con Java 21. Iniciar sesión con Microsoft, asignar 6–8 GiB si la PC lo permite y probar con Distant Horizons a 128 primero. Los datos lejanos se construyen en el cliente a medida que conoce el terreno. El servidor no distribuye LOD. Usar la IPv4 del principal y el puerto 25666. No mezclar con el cliente vanilla de F.9. No actualizar mods sueltos en un mundo existente.

## Operación en el principal

```bash
cd ~/homelab-adventures-g
systemctl --user status homelab-adventures --no-pager
python3 control.py status
tail -30 logs/latest.log
```

Si falló el arranque, usar journalctl --user -u homelab-adventures -n 60 --no-pager. Si un comando SSH pierde conexión, consultar el estado antes de reinstalar. Para parar y deshabilitar el arranque usar systemctl --user disable --now homelab-adventures. Para reactivar usar systemctl --user enable --now homelab-adventures. Si se habilitó linger solo para esta aplicación y ningún otro servicio lo necesita, se puede revertir con sudo loginctl disable-linger "$USER". Estas acciones conservan el mundo.

Con el servidor vacío, tras finalizar la primera tanda y confirmar una copia, usar python3 control.py pregen 1000. Los demás radios permitidos son 256, 512, 3000, 5000 y 10000. El comando solo solicita la generación. Esperar Task finished antes de ampliar. Para pausar, python3 control.py pause. Repetir el radio tras una pausa recorriendo el área ya generada. Sin borde artificial. El cálculo preventivo usa 128 KiB por chunk más 8 GiB de margen. El lanzador solicita una pausa por debajo de 7 GiB y guarda y se detiene por debajo de 5 GiB. Verificar df -h . antes de cada ampliación. No cambiar LVM ni forzar la ejecución con poco espacio.

Antes de jugar, esperar a que termine Chunky. Probar 10 minutos caminando, vuelos o viajes en grupo, y medir con python3 control.py status. Revisar logs/latest.log. Objetivo de 20 TPS y P95 inferior a 50 ms con margen durante la exploración. Bajar la vista a 6 si hay retrasos repetidos. Repetir con varios jugadores antes de anunciar capacidad. No iniciar F.9 a la vez. La prueba distribuida usa una caché experimental sin validar en este conjunto de mods. El servidor permanente genera con Chunky en el principal.

## Copia y recuperación

En Windows, durante una ventana sin jugadores, ejecutar .\Backup-Nexus.ps1 -Primary user@192.168.1.10 -Nexus worker@192.168.1.12. El script detiene brevemente el juego, hace una copia local y reinicia si estaba activo. Transfiere el archivo mediante el PC y verifica SHA-256 en NEXUS. Requiere espacio para la copia completa en las tres máquinas. Las copias contienen datos privados y no se eliminan automáticamente de los servidores. Para restaurar, detener la unidad, verificar el hash, extraer la copia propia en una carpeta vacía, comprobar server.lock contra la instalación y conservar aparte los directorios actuales antes de reemplazar world, config, whitelist.json y server.properties. Reiniciar y probar en LAN.

## Validación y pendientes

El servidor aislado llegó a Done, completó 81 chunks y 1089 adicionales en zonas separadas. Se verificaron coordenadas y estado minecraft:full en los 1170 registros Anvil tras guardar y cerrar. La recarga sin jugadores dio 2,8 ms por tick de promedio y P95 de 4,7 ms en 100 ticks. El cliente arrancó con pantalla virtual. Quedan sin probar autenticación Microsoft y juego en red. Se observaron avisos de animaciones de Moonknight, intercambio de objetos y registros sin migración de datos. El entorno de prueba no tenía dispositivo de audio ni acceso Java al servicio de claves de Mojang. El instalador se ensayó con el sistema de servicios simulado. Las pruebas de disco del laboratorio usaron umbrales reducidos en copias de prueba.

Se mantiene BetterEnd 21.0.11. Sodium 0.8.15 y 0.6.13 declaran incompatibilidad con esa versión. Se excluye Sodium. Se eligió Deeper and Darker estable y se genera un datapack local para corregir avances de Tom's Storage y When Dungeons Arise. C2ME es experimental. No se garantizan 20 TPS con 10 jugadores.

No se abre un túnel automáticamente. Playit publica Chile y São Paulo en https://playit.gg/network. Verificar que se pueda fijar Santiago o Buenos Aires y que exista una ruta TCP al principal en 25666 antes de compartir el dominio. Un relé localizado no traslada el servidor físico. Mantener autenticación y lista privada.
