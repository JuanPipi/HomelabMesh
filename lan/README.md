# F.9 · Piloto LAN para tres servidores

Solo para pruebas temporales en mundos nuevos sin datos de producción. Java 1.21.1 con Fabric en el servidor y cliente vanilla 1.21.1. Un jugador en creativo, con autenticación de Microsoft y lista de acceso. No permite saltar entre servidores. El servidor principal mantiene la simulación.

## Antes de iniciar

Usar Windows PowerShell con OpenSSH, tres cuentas normales de Linux x86-64 y direcciones IPv4 privadas distintas. Verificar previamente la identidad SSH de cada host. El piloto exige claves de host ya conocidas, acceso saliente HTTPS y reenvío TCP sobre SSH. No cambia políticas de SSH, firewall, DNS, contenedores ni servicios de arranque. No requiere root. Reservar 4 GiB de disco por equipo. Los datos permanecen en ~/.homelabmesh-f8/ después de apagar. Cada ejecución crea un directorio nuevo.

El principal necesita Python 3.12 y los otros nodos Python 3.12 o superior. Todos necesitan curl. El lanzador comprueba SHA-256 de los archivos del manifiesto, usa Java 21 existente o descarga un JRE local y extrae dos ruedas de Python en el principal. Las bibliotecas de la aplicación no se instalan globalmente.

Revisar https://aka.ms/MinecraftEULA antes de proporcionar -AcceptEula. Abrir PowerShell en la carpeta extraída que contiene lan y live. Reemplazar los valores del ejemplo:

```powershell
.\lan\pilot.ps1 -Primary usuario@192.168.1.10 -Atlas usuario@192.168.1.11 -Nexus usuario@192.168.1.12 -Player MiNombre -AcceptEula -Compare
```

- El lanzador valida la identidad Java por las API de Minecraft, genera un secreto efímero y abre tres ventanas. Ingresar las contraseñas únicamente en las solicitudes de OpenSSH. Mantener el PC y las tres ventanas activos. Windows reenvía las conexiones del coordinador por loopback en el puerto 29555. Esto añade latencia y dependencia del PC.
- LAN OK confirma que el servidor Java responde en el puerto 25665 con protocolo 767 y el identificador correcto. No garantiza que Microsoft autentique la sesión del jugador. Los dos trabajadores solo escuchan en loopback.
- Con -Compare esperar los eventos comparison_complete y play_mode en el principal. Verificar que aparezcan las tres métricas. Si se supera el plazo o se conecta alguien antes de tiempo, play_mode puede aparecer sin comparison_complete. Eso no acredita una prueba con tres nodos.
- `-Compare` cronometra 27 chunks en tres zonas de 3 × 3. Para el control, usar `-Compare -Solo` en otra sesión nueva. Arrancan las tres JVM pero solo el principal recibe tareas durante el control. Se conservan la semilla, las coordenadas y el orden dentro de cada zona. Comparar varias ejecuciones alternadas con los mismos perfiles y sin jugadores. Las tandas de nueve de F.8 no son una referencia equivalente.
- El evento `result` incluye tiempo de asignación, generación, transporte, validación NBT y escritura en caché. No mide la persistencia del mundo. `counts` indica los aportes aceptados y `concurrent_seconds_1_2_3` lista los segundos con exactamente una, dos y tres tareas aceptadas en curso. Se excluyen los intentos fallidos. Las tareas pueden estar esperando red, disco o ticks.
- `avg_jvm_cores` estima CPU acumulada del proceso Java dividida por el tiempo de la tanda usando las últimas muestras recibidas. Incluye GC y simulación. Los extremos pueden diferir del intervalo exacto por el tiempo entre mensajes. `JVMcores` es la muestra del último intervalo de 20 ticks, donde 1 equivale a un procesador lógico ocupado. Las muestras pueden repetirse durante una pausa. Ninguno de estos valores garantiza seis hilos activos en todo momento.
- El planificador mantiene afinidad por zona cuando el nodo está disponible. En exploración anticipa grupos de 5 × 5 a 12, 18 y 24 chunks, con una sola solicitud en vuelo por JVM. Los nodos generan en mundos independientes. Un nodo con jugadores deja de recibir nuevas tareas si baja de 19 TPS o alcanza 32 MSPT. La pausa no cancela trabajo ya iniciado. La primera carga en frío puede producir retrasos.
- Por defecto el tráfico de exploración alimenta la caché experimental sin inyectarla. Agregar -ImportCache para habilitar lecturas experimentales de grupos publicados en el Overworld. Solo usar en mundos descartables. Puede alterar terreno y criaturas. No se ha demostrado una mejora de TPS. La predicción de dirección se basa en cambios de posición, hasta 256 coordenadas únicas por sesión incluyendo las de comparación. No manda nombres de jugadores al coordinador.
- Los límites de heap por defecto son 4096, 2304 y 1400 MiB. Se exige una reserva inicial de 900 MiB por encima del límite en cada equipo. Vigilar memoria y carga, especialmente en el tercero. El piloto no pausa proyectos existentes.

## Prueba y cierre

Entrar a la dirección que indique LAN OK mediante multijugador, volar recto un minuto y girar hacia terreno nuevo. Revisar TPS y MSPT en el principal. Para diagnosticar, conservar las líneas result, published, excluded, requeue y las advertencias de latencia. No compartir secretos o archivos de entorno.

Para cerrar, salir del juego y ejecutar las tres líneas ssh que imprime la ventana original. Esperar Stopped en cada nodo. El piloto intenta guardar y salir también al vencer dos horas de ejecución. Si se cierra una terminal accidentalmente, verificar el estado en el servidor. La comparación se guarda en ~/.homelabmesh-f8/ID/metrics.jsonl en el principal y los registros de cada instancia en launch.log. No reiniciar sobre el mismo directorio.

## Prueba opcional Boost95

Agregar `-Boost95` al lanzamiento de una sesión nueva después de cerrar la anterior. Omitirlo recupera el perfil original. No se modifican servicios ni configuraciones permanentes. El piloto toma el menor valor de MemAvailable antes y después de preparar los archivos. Calcula Xmx con el 95 % de ese valor menos 1536, 1024 o 768 MiB para uso fuera del heap en el principal, ATLAS y NEXUS respectivamente. Conserva al menos 900 MiB fuera del heap y redondea hacia abajo a múltiplos de 64 MiB. El presupuesto es estimativo. Xms sigue en 512 MiB. Vigilar swap y MemAvailable si crece la carga de otros servicios.

Solicita CPUWeight=1900 para Java en un scope temporal del gestor systemd del usuario. Frente a un único hermano de peso 100 bajo contención equivale al 95 % del reparto entre ambos. El reparto real depende de los demás grupos y de los controladores delegados. No reserva CPU del host ni impone un techo. Si falla la prueba de systemd se conserva la prioridad normal. Ambas CPU lógicas siguen disponibles. Comparar la misma semilla y las mismas tandas entre sesiones, registrar TPS y tiempos. Un heap mayor puede alargar las pausas.

### Recuperar un arranque parcial

Desde PowerShell agregar `-StopRuns '0123456789abcdef','abcdef0123456789'` con los identificadores reales de las sesiones a cerrar. Salir del juego antes. El lanzador solicita el cierre mediante STOP en los directorios indicados existentes de los tres nodos, espera hasta 120 segundos por nodo a que se libere el bloqueo y comprueba el puerto local antes de crear otra sesión. Puede pedir autenticación SSH para el cierre y otra vez para arrancar. Si falla el cierre, revisar las ventanas y volver a intentar. No borrar pilot.lock. El nuevo piloto usa otro directorio y conserva los mundos anteriores.
