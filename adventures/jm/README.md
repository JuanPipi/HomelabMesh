# Homelab Adventures • J–M

PowerShell 5.1, OpenSSH, tres hosts previamente verificados y G1 con Game Mode. Ejecutar desde el ZIP extraído, en una ventana sin jugadores. El mundo debe tener una tarea cuadrada del Overworld centrada en 0,0 de radio 512, 1000, 3000 o 5000. Conservar un respaldo verificado antes de generar. Usar -AcceptEula solo tras aceptar https://aka.ms/MinecraftEULA para las tres pruebas.

```powershell
.\Start.ps1 -Primary usuario@192.168.1.10 -Atlas usuario@192.168.1.11 -Nexus usuario@192.168.1.12 -Tunnel dominio.publico -AcceptEula
```

Sustituí los parámetros. No hace falta sudo. Dejá abiertas las tres sesiones de K hasta Stopped. Si una falla, usá las instrucciones STOP impresas. Las instancias de laboratorio se cierran al terminar o tras 30 minutos de ejecución. No borres el directorio de G1. Los datos de prueba quedan en ~/.homelabmesh-f8/ID y los resultados en metrics.jsonl de la instancia principal. Para repetir solo K, usá lan/pilot.ps1 con los tres destinos, -Player Lab -Compare -AcceptEula. K escucha exclusivamente en loopback y necesita el puerto local 29555 libre. Se compara la generación de 27 chunks, sin importar caché ni distribuir la simulación.

## Mundo permanente

Install.ps1 -Primary usuario@192.168.1.10 -ReportOnly copia utilidades de medición y muestra el informe sin activar la generación. Sin -ReportOnly instala el servicio de usuario adventures-progress en PHYTRI. Sustituye el programador anterior homelab-idle-chunky si existe. El inicio autoriza continuar la tarea pendiente. Espera 120 segundos sin jugadores y sin piloto local. La pausa se solicita al entrar alguien, al perder la consulta de estado o con menos de 25 GiB libres. Un tick bloqueado puede retrasarla. Cada etapa requiere una terminación confirmada. Nunca confirma el reemplazo forzado de una tarea. Si no hay historial reciente del final de etapa, revisá los logs antes de actuar.

```bash
systemctl --user status adventures-progress --no-pager
journalctl --user -u adventures-progress -n 25 --no-pager
cd ~/homelab-adventures-g
python3 control.py status
sleep 5
tail -12 logs/latest.log
python3 -I ~/.local/share/adventures-jm/terrain.py
```

Para mantener la pausa incluso después de reiniciar usá `systemctl --user disable --now adventures-progress` y verificá con `python3 control.py status`. Para volver usá `systemctl --user enable --now adventures-progress`. Si el operador pausó desde la consola del juego y el registro local dice hold, revisá la tarea y archivá progress-j.json antes de reactivar. No habilites ambos programadores.

## Tamaño y pruebas

Se cuentan las entradas de los archivos Anvil y se muestrean hasta 1024 registros del Overworld. La mediana de sectores para registros con marcador minecraft:full excluye entidades y POI separados. El presupuesto usa todo el mundo, un margen de 60 % y un mínimo de 128 KiB por chunk. Es una previsión conservadora. La columna allowed indica suficiencia estimada de espacio y muestra. El radio 10000 solo se evalúa, nunca se ejecuta. Preservá el margen para respaldos, otras dimensiones y CasaOS. No hay borde artificial.

En el laboratorio con 2 CPU lógicas compartidas, Fabric 1.21.1, 64 archivos de mods y bibliotecas de G1 más el piloto, una JVM tardó 28,38 s y tres tardaron 30,90 s para las mismas 27 coordenadas. En una segunda corrida con los heaps del instalador se midieron 37,24 s. Las tres JVM sí se solaparon. Al decodificar los estados de bloques de las primeras dos corridas se encontraron 16.284 posiciones diferentes en 17 chunks. No se identificó la causa. No mezclar archivos de región. Hubo advertencias de migración de datos, trueque y acceso al servicio de claves de Mojang en el laboratorio. Estas mediciones no representan los TPS del homelab.

## Cliente y conexión

En Modrinth o Prism, importar uno de los dos mrpack como instancia nueva, primero 128 y después 256 si el equipo lo permite. Se conservan los 57 archivos del cliente G1. Para cambiar el perfil actual, con Minecraft cerrado, usar `./Set-DH.ps1 -Instance 'C:\ruta\a\la\carpeta-del-juego' -Radius 128` o 256. Requiere config/DistantHorizons.toml y conserva copia. El cliente crea detalle lejano de zonas conocidas. No se distribuyen LOD desde el servidor.

Connect.ps1 -Server dominio.publico comprueba SRV y el MOTD por TCP. Se puede agregar -Port con el puerto público asignado. Sample.ps1 -Primary usuario@192.168.1.10 toma seis muestras en un minuto. Compará estar quieto, explorar terreno conocido y viajar a terreno nuevo. Medí después con 2, 4, 6 y 10 cuentas autorizadas si decidís agregarlas. El instalador no modifica la lista privada, Playit, la autenticación ni la red. El tiempo de consulta de estado incluye el establecimiento de conexión.
