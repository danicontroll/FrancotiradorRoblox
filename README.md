# Francotirador (Roblox)

Version actual: **v0.42.0** (2026-12-20). Este es el unico documento vivo del proyecto: contexto, guia, hoja de ruta, biblioteca de sistemas e historial.

Carrera de 800 studs contra un francotirador: los corredores avanzan cubriendose y quien lo toca se queda con su puesto. Pensado para mas de 20 personas por servidor.

1. [Estado actual](#1-estado-actual)
2. [Sin comprobar y siguiente paso](#2-sin-comprobar-y-siguiente-paso)
3. [Reglas de trabajo](#3-reglas-de-trabajo)
4. [Como probar](#4-como-probar)
5. [Controles](#5-controles)
6. [Configuracion](#6-configuracion)
7. [Estructura y scripts](#7-estructura-y-scripts)
8. [Problemas frecuentes](#8-problemas-frecuentes)
9. [Decisiones de diseno](#9-decisiones-de-diseno)
10. [Biblioteca de sistemas reutilizables](#10-biblioteca-de-sistemas-reutilizables)
11. [Historial de versiones](#11-historial-de-versiones)

## 1. Estado actual

**Partida y puesto**
- Con el puesto vacio, lo toma el primero que pisa la plataforma. Con francotirador, solo se releva tocandolo (6 studs).
- Al relevarlo, el anterior vuelve a la salida. El nuevo recibe 8/8 balas y al menos 3 s sin poder ser relevado (9.6 s con 30 personas). La pista se repara, como mucho cada 20 s.
- El francotirador queda en mira y no puede salir de la torre. Pierde el puesto si muere, se va o pasa 45 s sin disparar habiendo rivales.
- Escudo de 5 s al aparecer; al entrar en la partida dura mientras se leen las instrucciones (maximo 45 s + 5 s).

**Rifle**
- 8 balas, recarga de 5 s, miras 4x/8x/12x con alcance distinto, laser visible para todos, sonido 3D.
- La recarga se ve: el francotirador ve su rifle y sus manos cambiar el cargador y mover el cerrojo, por encima de la mira. Los demas ven al personaje bajar el rifle y recargar.
- Se juega con mando (Xbox y PlayStation): los textos dicen el boton del mando conectado. En un televisor los textos crecen y se separan de los bordes.
- El apuntado con raton es continuo y la bala va al punto exacto del centro de la mira.

**Coberturas y minas**
- Cajas, muros, barriles, sacos, contenedores y columnas se rompen por celdas: impacto, grietas, piezas sueltas y derrumbe. Lo que se queda sin apoyo cae.
- Se arrastran con E (boton AGARRAR en movil).
- Minas con base metalica, garras amarillas, jaula y luz roja que pasa a amarilla con la mecha encendida.
- Minas: mecha de 0.8 s (0.12 s si se les dispara), empuje, reaccion en cadena, y hueco en el suelo con dos explosiones en la misma zona. Una cobertura en medio reduce el dano un 70 %.
- Coberturas destruidas y minas usadas vuelven a los 30 s, a su sitio original y en el orden en que cayeron. Si alguien ocupa el sitio, esperan. Si se destruye todo a la vez, la ultima tarda unos 47 s.

**Puntos**
- Por avanzar, tomar el puesto, relevar y eliminar (extra por mina y rachas). Hacen falta 2 jugadores para sumar.
- Dos tableros en la salida: puntos de la partida y mejores de siempre. El total solo se guarda con el juego publicado.

**Aspecto**
- Noche dark fantasy: puente de piedra, ruinas, antorchas y niebla. Los jugadores, las minas y las coberturas quedan claros sobre la pista.
- Patio de prision: seis carteles gigantes y uno enorme tras la torre, con focos desde abajo; muros con alambre, torres de vigilancia con reflectores, porticos de sector, jaulas y farolas.
- Capa VHS con tres niveles (completo, suave, apagado): boton VHS o tecla V. En movil empieza en suave.

- Tipografia Montserrat Black, papel crema, tinta negra y un acento verde neon; botones en pildora y estallido de picos en el principal.

**Bordes del mapa**
- Muros invisibles sobre barandillas, rampa y torre: solo paran a los personajes, no a las balas.
- Rejas que salen de la barandilla cada 54 studs o mas: ya no se puede ir de punta a punta pegado al borde.

**Sonido y musica**
- Pasos distintos en piedra, madera, metal y arena; golpe y rotura segun la cobertura; recarga, gatillo vacio, mira, acierto, bala cercana, arrastre, minas, avisos, botones, viento y antorchas.
- Musica en tres capas: calma, tension (hay francotirador) y peligro (laser, bala o explosion cerca, o tramo final). Si el laser te apunta se oye un latido. Se quita con el boton MUSICA o la tecla M.

**Movil y tableta**
- Botones tactiles, giro rebajado con el zoom, efectos a la mitad y pantalla en horizontal.

## 2. Sin comprobar y siguiente paso

Studio no permite comprobar esto:
- Partida real con 20 o mas personas (lo maximo probado son 8 clientes en un PC, en v0.29.0).
- Telefono o tableta de verdad: solo se ha usado el simulador. Faltan fps, calor y comodidad.
- Consola y mando de verdad: se probo con el mando virtual de Studio y forzando el tamano de televisor. Faltan fps en consola, comodidad al apuntar y que Roblox detecte el televisor.
- Guardado real de puntos: necesita el juego publicado.
- Que Roblox respete el maximo de 30 personas: mirarlo en la configuracion del juego al publicar.

Tambien falta:
- Que una persona apunte con su raton (v0.31.0): la suavidad se midio con un raton simulado.
- Que varias personas disparen a la vez a la misma cobertura: se probo con un script.
- Escuchar el sonido y la musica: se comprobo que los 53 audios cargan y que las capas cambian, pero nadie ha juzgado como suenan ni el volumen entre ellos (`Config.Audio`).
- El latido y la musica de peligro con un rival real apuntando: se simulo el laser.

**Musica y directos:** las pistas son de APM, incluidas en la biblioteca gratuita de Roblox y validas dentro de Roblox. No se encontro nada oficial que garantice que no haya reclamaciones en directos o videos (Twitch, YouTube, Kick, TikTok). Para emitir, quitar la musica con M.

**Carteles:** se dibujan con el personaje de Roblox del dueno (`PosterArt`), sin subir imagenes. Falta verlos en el juego publicado y medir su coste en un movil real; si pesan, `Config.Posters.Enabled = false`. Las imagenes originales siguen en `assets/carteles/`, pero el juego ya no las usa.

**Nombre publico y portada:** el juego se llama "La Dictadura del Calvo". Banner e icono para subir a Roblox en `assets/publicacion/`.

**Siguiente paso:** publicar, jugar al menos 15 minutos con 20 o mas personas y copiar las lineas `[Informe]` (F9 > Log > Server). Objetivo: que cada francotirador dure de 1 a 3 minutos y que los dos roles ganen puntos parecidos. Si domina, tocar en este orden: `FireRate`, coberturas del tramo medio, recarga.

**A vigilar en esa partida:**
- Una cadena de minas puede ser larga: los escombros tambien activan minas (`Mine.TriggerDebris`). En las pruebas, una mina llego a detonar 5.
- El mapa grande subio la escena a unas 3 800 piezas y hasta 132 000 triangulos (antes 1 200 y 61 000). Va a 60 fps en PC y en el simulador. Si un movil real sufre: `Prison.Enabled`, `Look.Scenery.Enabled` o `CoverLook.Enabled` a `false`.
- La carrera es un 60 % mas larga: unos 50 s sin parar (antes 31) y mas puntos por avanzar (7 tramos de 100 studs; antes 4). Ver si el equilibrio con el francotirador aguanta.

**Ideas pendientes (no aprobadas):**
- Aviso "RECARGANDO" para los corredores.
- Barra con la posicion de cada corredor.
- Que los puntos compren solo apariencia, nunca ventaja.
- Limite de permanencia en la torre, solo si alguien la acapara: contradice la regla de "solo sale si lo tocan".

## 3. Reglas de trabajo

**Al cambiar codigo**
1. Identificar los archivos y dependencias leyendo el codigo, no solo este documento.
2. Editar `src/`. Los numeros de gameplay van solo en `src/ReplicatedStorage/Config.luau`.
3. Comprobar: `powershell -NoProfile -ExecutionPolicy Bypass -File tools/check_luau.ps1`
4. Generar: `powershell -NoProfile -ExecutionPolicy Bypass -File tools/generar_place.ps1`
5. Validar: `powershell -NoProfile -ExecutionPolicy Bypass -File tools/validar_place.ps1`
6. Probar en Studio. No hay pruebas automaticas de ejecucion; `check_luau.ps1` es heuristico, no un compilador.

**En cada entrega**
- Una fase a la vez: se cierra y se prueba antes de empezar la siguiente.
- No quitar controles, funciones ni compatibilidad movil sin una decision explicita.
- Lo que no se pueda probar se apunta como pendiente en la seccion 2; nunca como verificado.
- Anotar en la seccion 11 que cambio, por que, archivos, pruebas y pendientes. Si cambia un sistema de la seccion 10, actualizar su ficha.
- Conservar un punto de vuelta: cada version es un commit.
- No usar modelos externos, Toolbox ni dependencias desconocidas sin revisarlos.

**Convenciones**
- El servidor decide (disparo, dano, destruccion, puesto, arrastre, minas, puntos). El cliente pide y dibuja.
- Un archivo nuevo de `src/` se anade tambien a `default.project.json`, `tools/generar_place.ps1` y `tools/validar_place.ps1`.
- Documentos y herramientas en ASCII, para evitar textos rotos en Windows.
- `build/` no se versiona: se regenera.

## 4. Como probar

- Abrir `build/Francotirador.rbxlx` en Roblox Studio y pulsar Play.
- Recorrido normal: correr 800 studs, subir a la torre y pisar la plataforma.
- Probar el rifle sin recorrer la pista: `Config.Weapon.Testing.GiveOnSpawn = true`; volver a `false` al terminar.
- Varios jugadores (puntos, relevo): modo Server & Clients.
- Mando: menu Test > Controller Emulator y Play. Se maneja con el teclado: WASD e IJKL palancas, 9/0/8/7 = A/B/X/Y, E/P = LT/RT, R/O = LB/RB, 1-4 cruceta. Si O no responde, pulsar RB en el dibujo.
- Movil: menu Test > Device Simulator, elegir dispositivo y Play. Caminar con el joystick dibujado: pulsar teclas cambia a modo teclado.

## 5. Controles

| Accion | PC | Movil | Mando (Xbox / PlayStation) |
|---|---|---|---|
| Moverse / saltar | WASD / Espacio | Joystick / flecha | Palanca izquierda / A o Cruz |
| Apuntar | Raton | Deslizar el dedo | Palanca derecha |
| Disparar | Clic izquierdo | DISPARAR | RT / R2 |
| Cambiar mira | Rueda, T o 1/2/3 | MIRA | LB y RB, o LT / L1 y R1, o L2 |
| Recargar | R | RECARGAR | X / Cuadrado |
| Arrastrar cobertura | Mantener E | AGARRAR / SOLTAR | X / Cuadrado: una vez coge, otra suelta |
| Instrucciones | H o boton "?" | Boton "?" | Cruceta arriba; se cierran con A o B |
| Efecto VHS | V o boton VHS | Boton VHS | Cruceta izquierda |
| Musica si / no | M o boton MUSICA | Boton MUSICA | Cruceta derecha |

Clic derecho o Q ponen y quitan la mira, salvo para el francotirador, que no puede quitarla. En movil, tocar la pantalla apunta, no dispara.

## 6. Configuracion

Todo en `src/ReplicatedStorage/Config.luau`.

| Seccion | Que controla |
|---|---|
| `Combat` | `MagazineSize`, `ReloadTime`, `FireRate`, `OneShotKill`, `RespawnInvulnerability` |
| `Weapon.Aim` | `MouseSensitivity` (sin mira), `ScopeSensitivity` (con mira), `Smoothing` (0 = sin suavizado; mas de 0.05 se siente pesado) |
| `Weapon.Scopes` | Zoom y alcance de cada mira |
| `Weapon.SniperLock` | Francotirador en mira y dentro de la torre. El limite sale de `Map.Sniper`: si cambia la plataforma, revisarlo |
| `Gamepad` | Botones del mando, velocidad de apuntado, freno de la mira sobre un corredor visible (`AimSlowdown`, 1 = sin ayuda) y tamano en televisor |
| `Weapon.ReloadView` | Animacion de recarga: momentos (`Times`, tambien marcan el sonido), colores del rifle y postura que ven los demas |
| `Weapon.Laser`, `Weapon.Sound` | Laser visible para todos y sonido |
| `Capture`, `Role` | `ClaimOnTouch`, `TouchDistance`, `ReliefGrace`, `GracePerPlayer`, `RepairInterval`, `AfkTimeout`, `AfkWarning` |
| `Server.MaxPlayers` | Personas por servidor; el generador lo escribe en el place |
| `Score` | Puntos, rachas y avisos. `Score.Save`: cambiar `StoreName` empieza un ranking nuevo |
| `Stats` | Informe de partida |
| `Map` | Pista, torre, salida, tableros, coberturas y sus colores |
| `Destruction.Cells` | Por tipo: celdas, salud, material, trozos que suelta (`Pieces`) y peso |
| `Destruction.Marks` | Grietas por etapa y agujeros de bala |
| `Destruction.Debris` | `MaxActive` (80), `HardLimit` (120, tope total), `Lifetime` (20 s) |
| `Destruction.Collapse` | Cuando y como se derrumba |
| `Grab` | Arrastre: distancias, velocidad y limites |
| `Restore` | `Delay` (30 s), `Interval` (pausa entre dos), `Retry` (sitio ocupado) |
| `Mine` | `FuseTime`, `LethalRadius`, `BlastRadius`, `CoverDamageScale`; `Push`, `Chain` y `Hole` se apagan con `Enabled=false`; `Explosion`, `Shake`, `Crater` y `Sound` son solo aspecto |
| `Look` | Luz, cielo, niebla, color y ruinas (`Look.Scenery`) |
| `Map.LimitHeight`, `Map.SideGates` | Muro invisible del borde; rejas laterales: separacion, largo y alto |
| `Audio` | ID y volumen de cada sonido, pasos por material, musica por capas y que sube la tension |
| `Prison` | Muros, torres de vigilancia, porticos, farolas y detalles del suelo |
| `Posters` | Carteles: personaje, usuario, lema, colores, tamano, sitio y focos |
| `CoverLook` | Detalle de las coberturas en cada cliente |
| `Vhs` | Niveles y fuerza del efecto; `CleanBelowFov` quita el ruido con zoom |
| `Mobile` | `AimSensitivity`, `EffectsScale`, `TabletScale` |
| `Instructions` | `MaxTime`, `CloseDistance` |

## 7. Estructura y scripts

- `src/`: codigo fuente. `default.project.json`: su lugar en Roblox.
- `tools/`: comprobar, generar y validar.
- `build/Francotirador.rbxlx`: place generado, con los scripts dentro.
- `docs/HISTORIAL_MAESTRO.txt`: archivo historico con el diseno original y el detalle tecnico hasta v0.30.0. No se actualiza.

**Compartido** (`src/ReplicatedStorage/`): `Config` (numeros) y `Style` (letra, colores y botones).

**Servidor** (`src/ServerScriptService/`)

| Script | Funcion |
|---|---|
| `BuildMapOnStart` | Construye el mapa al arrancar y pone la luz |
| `MapBuilder` | Pista, torre, limites, rejas, tableros, coberturas y su restauracion |
| `Scenery` | Luz, niebla y ruinas; nada de esto choca ni frena balas |
| `Prison` | Carteles, focos, muros, torres y detalles; lo llama `Scenery` |
| `RoleService` | Quien es el francotirador, relevo e inactividad |
| `WeaponService` | Rifle, disparos, dano, laser, sonido y limite de la torre |
| `CoverDestructionService` | Dano por celdas, apoyo, derrumbe y escombros |
| `CoverGrabService` | Arrastre de coberturas |
| `MineService` | Minas, explosiones, cadena y huecos |
| `RestoreQueue` | Cola de reaparicion |
| `SpawnProtection` | Escudo de salida |
| `ScoreService`, `ScoreStore` | Puntos de la partida; total guardado y ranking |
| `MatchStats` | Informe `[Informe]` cada 5 min y al cerrar |
| `PlayerCollisions` | Los personajes no chocan entre si ni con los escombros; solo ellos chocan con los limites |

**Cliente** (`src/StarterPlayer/StarterPlayerScripts/`)

| Script | Funcion |
|---|---|
| `SniperClient` | Apuntado, mira, HUD y peticiones de disparo |
| `ReloadClient` | Animacion de recarga, en primera persona y vista por los demas |
| `CoverDestructionClient` | Astillas y polvo |
| `PrisonClient` | Pone los carteles y mueve los reflectores |
| `PosterArt` | Dibuja los carteles: personaje de Roblox del dueno, uniforme y letras |
| `CoverLookClient` | Detalle de coberturas, grietas, piezas sueltas y agujeros |
| `CoverGrabClient` | Arrastre |
| `ExplosionClient` | Explosiones, crateres, parpadeo, sacudida y empuje propio |
| `VhsClient` | Capa VHS |
| `SoundClient` | Todos los sonidos salvo disparo y explosion, ambiente y musica |
| `ScoreClient`, `ScoreboardClient` | Puntos en pantalla y tableros |
| `InstructionsClient` | Instrucciones |
| `TouchControls` | Con que se juega, botones tactiles, efectos rebajados, nombres de botones del mando y tamano de televisor |
| `PadIcons` | Dibuja los botones de Xbox y PlayStation con sus colores |
| `VoiceClient` | Voz del dictador al ganar puntos |
| `ShieldClient` | Boton para comprar el escudo y cuenta atras |
| `ShopService` (servidor) | Entrega lo comprado con Robux |
| `ShieldService` (servidor) | Escudo comprado: tiempo, proteccion y rescate de caidas |

## 8. Problemas frecuentes

- **No recibo la franco:** pisar la plataforma con el puesto vacio; comprobar `Capture.ClaimOnTouch=true` y que Output diga `[RoleService] Activo...`.
- **No dispara:** Output y HUD dicen el motivo (sin rifle, recargando, sin balas, cadencia).
- **Se sale de la torre o no se mueve:** revisar `Weapon.SniperLock` y `Map.Sniper`.
- **Cambie codigo y no pasa nada:** regenerar, validar y volver a abrir el `.rbxlx`.
- **No suben los puntos:** hacen falta 2 jugadores.
- **El tablero dice "Se activa al publicar el juego en Roblox":** es normal en un archivo local. Para probar el guardado en Studio: publicar y activar "Enable Studio Access to API Services" en Game Settings > Security.
- **Falla `check_luau.ps1`:** suele ser una `local function` usada antes de declararla, o sintaxis.

## 9. Decisiones de diseno

Tomadas por el director del proyecto; no cambiarlas sin preguntar:
- Mas de 20 personas por servidor.
- El francotirador no sale de la torre hasta que lo tocan; entonces empieza de nuevo desde la salida.
- Un impacto elimina. Cargador de 8 y recarga de 5 s.
- Coberturas y minas vuelven a los 30 s, en orden.
- Estetica VHS + dark fantasy, sin tapar jugadores, mira, minas ni avisos.

Reglas de puntos y su motivo:

| Rol | Accion | Puntos |
|---|---|---|
| Corredor | Cada 100 studs (100 a 400), una vez por vida | 10 |
| Corredor | Quitar el puesto al francotirador | 100 |
| Corredor | Ocupar el puesto vacio | 25 |
| Francotirador | Eliminar | 5 + 5 por cada 100 studs que llevaba la victima (5 a 30) |
| Francotirador | Extra si fue con una mina | 10 |
| Francotirador | Racha de 3 / 5 / 10 sin perder el puesto | 15 / 30 / 75 |

- Que valga mas quien mas avanzo quita interes a disparar a la salida. Morir no resta.
- El autor del primer disparo se lleva los puntos de toda la cadena de minas. Las minas pisadas no dan puntos a nadie.

## 10. Biblioteca de sistemas reutilizables

Catalogo de sistemas que se pueden llevar a otros juegos. Consultarlo antes de programar algo equivalente.

**Estados:** `IDEA` (sin codigo), `EN DESARROLLO`, `IMPLEMENTADO` (funciona, con pruebas incompletas), `VALIDADO` (probado en Studio con resultado anotado), `DEPRECADO`.

| ID | Sistema | Estado | Para llevarlo a otro juego |
|---|---|---|---|
| QUEUE-001 | Cola de reaparicion | VALIDADO | Copiar tal cual |
| VHS-001 | Capa de cinta VHS | VALIDADO | Copiar con su `Config` |
| TOUCH-001 | Botones tactiles | IMPLEMENTADO | Copiar con su `Config` |
| COLLIDE-001 | Personajes que no chocan | VALIDADO | Copiar con su `Config` |
| SHIELD-001 | Escudo al aparecer | VALIDADO | Quitar las instrucciones |
| BREAK-001 | Destruccion por celdas | VALIDADO | Separar de `MapBuilder` |
| MINE-001 | Minas en cadena | VALIDADO | Separar de cuatro servicios |
| SCORE-001 | Puntos y rachas | VALIDADO | Cambiar las reglas |
| STORE-001 | Total guardado y ranking | IMPLEMENTADO | Copiar con su `Config` |
| STATS-001 | Informe de partida | IMPLEMENTADO | Cambiar lo que mide |
| ZONE-001 | Modificadores por zonas | IDEA | No existe codigo |

Solo QUEUE-001 no depende de nada. Los demas leen `Config`, asi que hay que copiar tambien su seccion. Todos van por v1.0.0 y vienen de este proyecto.

### QUEUE-001 - Cola de reaparicion
- **Proposito:** devolver objetos destruidos pasado un tiempo, uno a uno y en orden de llegada.
- **Ruta:** `src/ServerScriptService/RestoreQueue.luau`. **Dependencias:** ninguna.
- **Configuracion:** `RestoreQueue.new({ Interval = 0.1, Retry = 1 })`, en segundos.
- **API:** `schedule(clave, espera, funcion)` devuelve `false` si la clave ya estaba; `cancel(clave)`, `count()`, `destroy()`. La funcion devuelve `false` si el sitio esta ocupado y se reintenta.
- **Seguridad:** solo servidor. Una clave no se puede repetir ni reiniciar su tiempo. Un error en un objeto no para a los demas.
- **Rendimiento:** una revision cada 0.1 s y un objeto restaurado cada vez. Probada con 63 pendientes.
- **Compatibilidad:** no depende del dispositivo.
- **Pruebas:** 5 objetos vuelven en orden entre 29.8 y 31.0 s; el ocupado espera sin frenar al resto; rafaga de 63 sin duplicar (v0.32.0 y v0.34.0).
- **Limitaciones:** vive en memoria; se pierde al cerrar el servidor. Un objeto ocupado vuelve despues que otros mas recientes.
- **Como adaptarlo:** copiar el archivo y escribir la funcion que recrea el objeto.

### VHS-001 - Capa de cinta VHS
- **Proposito:** lineas, bordes de color, ruido y banda de cinta, por debajo de la interfaz.
- **Ruta:** `VhsClient.client.luau`. **Dependencias:** `Config.Vhs`; `TouchControls.isTouch` para el nivel inicial.
- **Configuracion:** niveles iniciales (`StartLevel`, `TouchLevel`) y fuerza de cada efecto.
- **API:** ninguna; se controla con el boton y la tecla V.
- **Seguridad:** solo aspecto, en el cliente.
- **Rendimiento:** lineas fijas (maximo 270) y 14 marcas de ruido. 60 fps en PC y simulador.
- **Compatibilidad:** PC, movil y tableta. Con "reducir movimiento" de Roblox no se mueve. Sin boton para mando.
- **Pruebas:** tres niveles en PC; nivel suave en Galaxy S22 Ultra simulado. Con mira no hay ruido.
- **Limitaciones:** Roblox no permite deformar la imagen; el color corrido esta solo en los bordes. El nivel elegido no se guarda entre partidas.
- **Como adaptarlo:** copiar el script y `Config.Vhs`; sin `TouchControls`, usar `UserInputService.TouchEnabled`.

### TOUCH-001 - Botones tactiles
- **Proposito:** saber si se juega con el dedo, crear botones y rebajar efectos.
- **Ruta:** `TouchControls.luau`. **Dependencias:** `Config.Mobile`.
- **Configuracion:** `AimSensitivity`, `EffectsScale`, `TabletScale`.
- **API:** `isTouch()`, `effectCount(n)`, `onChanged(funcion)`, `addButton(nombre, texto, tamano, derecha, abajo, color, alPulsar)`.
- **Seguridad:** solo entrada; el servidor valida cada accion.
- **Rendimiento:** minimo. **Compatibilidad:** cambia solo al pasar de teclado a dedo.
- **Pruebas:** iPhone XR, Galaxy S22 Ultra y iPad Air en el simulador (v0.30.0); Galaxy otra vez en v0.35.0.
- **Limitaciones:** sin telefono real. Quita el salto automatico de Roblox y fija la pantalla en horizontal: revisar si el otro juego lo quiere.
- **Como adaptarlo:** copiar con `Config.Mobile`; cada script crea su boton.

### COLLIDE-001 - Personajes que no chocan
- **Proposito:** que una multitud no cierre el paso y que los escombros no estorben.
- **Ruta:** `PlayerCollisions.server.luau`. **Dependencias:** `Config.Runner.CollideWithPlayers`, `Config.Destruction.Debris.CollisionGroup`.
- **API:** ninguna; funciona solo. **Seguridad:** servidor.
- **Rendimiento:** solo trabaja al aparecer un personaje. **Compatibilidad:** cualquier dispositivo.
- **Pruebas:** 8 clientes (v0.29.0); escombros sin choque con personajes (v0.34.0).
- **Limitaciones:** usa dos de los 32 grupos de colision de Roblox.
- **Como adaptarlo:** quitar el grupo de escombros si no hay destruccion.

### SHIELD-001 - Escudo al aparecer
- **Proposito:** unos segundos de proteccion visible.
- **Ruta:** `SpawnProtection.luau`. **Dependencias:** `Config.Combat.RespawnInvulnerability`, `Config.Instructions`, `Config.Map.Spawn`.
- **API:** `isProtected(personaje)`. Consultarla antes de danar: el ForceField no frena `Health = 0`.
- **Seguridad:** lo decide el servidor. El cliente solo puede acortar el escudo de lectura, y este se acaba al salir a la pista.
- **Rendimiento:** minimo. **Compatibilidad:** cualquier dispositivo.
- **Pruebas:** frena bala y mina (v0.25.1, v0.26.0).
- **Limitaciones:** ligado al panel de instrucciones.
- **Como adaptarlo:** quitar `reading` y `waitForReader` si no hay instrucciones.

### BREAK-001 - Destruccion por celdas
- **Proposito:** objetos que se rompen por zonas, con etapas, apoyo, derrumbe y escombros.
- **Ruta:** `CoverDestructionService.luau` (servidor), `CoverDestructionClient.luau` y `CoverLookClient.client.luau` (cliente).
- **Dependencias:** `Config.Destruction`, `Config.CoverLook`, `TouchControls`, y `MapBuilder`, que crea las celdas y programa la reaparicion.
- **Configuracion:** por tipo en `Destruction.Cells`.
- **API:** `ApplyHit(parte, posicion, normal, direccion, dano)`, `ApplyBlast(centro, radio, dano, opciones)`, `PushDebris(centro, radio, fuerza, arriba, giro)`, `ClearDebris()`.
- **Seguridad:** solo el servidor rompe. Grietas, agujeros y astillas son de cada cliente.
- **Rendimiento:** 120 escombros como maximo y 20 s de vida. Destruir todo el mapa a la vez: 60 fps, peor fotograma 41 ms.
- **Compatibilidad:** efectos a la mitad en movil.
- **Pruebas (v0.34.0):** cada tipo con disparos repetidos; tres disparos en el mismo instante hacen el triple de dano; una onda de dano por mina; nada queda flotando.
- **Limitaciones:** las celdas no se mueven por fisica: o estan fijas o se convierten en escombro.
- **Como adaptarlo:** copiar `buildCellGrid` de `MapBuilder` y sustituir la llamada a `scheduleCoverRestore`.

### MINE-001 - Minas en cadena
- **Proposito:** minas visibles con mecha, empuje, cadena, huecos y autor.
- **Ruta:** `MineService.server.luau` y `ExplosionClient.client.luau`.
- **Dependencias:** `Config.Mine`, `CoverDestructionService`, `MapBuilder`, `SpawnProtection`, `ScoreService`.
- **API:** `MineHit:Invoke(mina, tirador)` y `MineReset:Invoke()`, ambas solo del servidor.
- **Seguridad:** el cliente no puede activar minas. Su empuje lo aplica el propio cliente: un tramposo podria evitarlo, pero no el dano.
- **Rendimiento:** un evento por explosion; los efectos los dibuja cada cliente.
- **Compatibilidad:** efectos a la mitad en movil.
- **Pruebas:** 41 minas a la vez, una onda cada una y ninguna repetida (v0.36.0); 90 s de explosiones seguidas con piezas estables (v0.28.0).
- **Limitaciones:** la colocacion supone una pista recta; es el sistema mas acoplado.
- **Como adaptarlo:** cambiar la colocacion y quitar las llamadas a puntos y a coberturas.

### SCORE-001 - Puntos y rachas
- **Proposito:** sumar puntos por acciones y mostrarlos.
- **Ruta:** `ScoreService.luau`, `ScoreClient.client.luau`, `ScoreboardClient.client.luau`.
- **Dependencias:** `Config.Score`, `ScoreStore`, `MatchStats`.
- **API:** `setSniper(jugador)`, `addPostTaken(jugador, fueRelevo)`, `noteDeathCause(victima, causa)`, `addElimination(atacante, victima, conMina)`.
- **Seguridad:** ningun evento del cliente puede pedir puntos.
- **Rendimiento:** mide el avance cada 0.2 s. **Compatibilidad:** cualquier dispositivo.
- **Pruebas:** 34 comprobaciones con 2 jugadores (v0.26.0).
- **Limitaciones:** las reglas son de este juego.
- **Como adaptarlo:** conservar la estructura y cambiar las acciones.

### STORE-001 - Total guardado y ranking
- **Proposito:** total de puntos de siempre y los mejores.
- **Ruta:** `ScoreStore.luau`. **Dependencias:** `Config.Score.Save`, DataStore de Roblox.
- **API:** `add(jugador, cantidad)`. Publica `PuntosTotales` y `PuestoHistorico` en el jugador, y `RankingDatos` en `SniperRemotes`.
- **Seguridad:** siempre suma (`IncrementAsync`): una carga fallida no pisa el total.
- **Rendimiento:** guarda al salir, cada 2 min y al cerrar, con 3 intentos. **Compatibilidad:** cualquier dispositivo.
- **Pruebas:** almacen simulado, con fallos de carga y de guardado (v0.27.0).
- **Limitaciones:** falta probarlo con el juego publicado.
- **Como adaptarlo:** copiar con `Config.Score.Save` y usar otro `StoreName`.

### STATS-001 - Informe de partida
- **Proposito:** medir el equilibrio sin cambiar el juego.
- **Ruta:** `MatchStats.luau`. **Dependencias:** `Config.Stats`, `Config.Score.MinPlayers`.
- **API:** `postChanged`, `addArrival`, `addPoints`, `addDeath`, `getReport()`.
- **Seguridad:** no guarda datos de jugadores; solo lo lee el dueno del juego.
- **Rendimiento:** minimo. **Compatibilidad:** cualquier dispositivo.
- **Pruebas:** 8 clientes (v0.29.0). **Limitaciones:** sin datos de una partida real.
- **Como adaptarlo:** cambiar lo que se mide; sirve la estructura del informe.

### ZONE-001 - Modificadores por zonas y volumenes
- **Estado:** IDEA. Es un ejemplo para otros juegos; no esta pedido para este mapa y no hay codigo.
- **Proposito:** aplicar un efecto al entrar en una zona y quitarlo al salir. Por ejemplo, ir mas lento dentro del agua.
- **Regla importante:** no guardar una velocidad fija y restaurarla a ciegas. Conservar la velocidad base y combinar los modificadores activos, para no borrar otros efectos.
- **Seguridad prevista:** el servidor valida la entrada y la salida y aplica el cambio; el cliente solo lo muestra.
- **Pendiente:** API, prioridades, apilamiento, zonas superpuestas, limpieza al morir o desconectarse y pruebas contra trampas.

### Reglas de la biblioteca
- **Versiones:** MAJOR, cambio incompatible; MINOR, capacidad nueva compatible; PATCH, correccion.
- No marcar `VALIDADO` sin prueba en Studio anotada.
- Cada ficha nueva lleva: estado, version, proposito, ruta, dependencias, configuracion, API, seguridad, rendimiento, compatibilidad, pruebas, limitaciones y como adaptarlo.
- Para la IA, en otro juego: buscar aqui primero; decir que sistema existe, su estado y que hay que adaptar; no importarlo a ciegas; no presentar una `IDEA` como codigo listo; registrar lo nuevo que resulte generico.

## 11. Historial de versiones

Para volver a una version: `git log` y despues `git checkout <commit>`. La `v0.30.0` tiene ademas una etiqueta.

### v0.42.0 - 2026-12-20 - Escudo con Robux
- **Cambios:** en la salida hay un boton para comprar un escudo de 2 minutos (200 Robux; tecla B, cruceta abajo o tocar). Ni el rifle ni las minas hacen dano, y quien cae por un hueco vuelve al ultimo suelo firme. Para ser francotirador hay que cruzar y, si el puesto esta ocupado, tocar a quien lo tiene, como siempre.
- **Por que:** pedido del dueno.
- **Decision:** el tiempo solo corre con el personaje vivo y fuera del puesto; se conserva al morir o al volver al mismo servidor, y dos compras se suman. El precio lo fija el producto en Roblox (`Config.Shield.ProductId`).
- **Archivos:** nuevos `ShieldService`, `ShopService` y `ShieldClient`; `Config.Shield`, `tools/`, `default.project.json`.
- **Pruebas:** en Studio, caducidad, 3 minas, disparo con y sin escudo, caida, muerte y pausa en el puesto.
- **Publicada** en Roblox el 2026-12-20. Producto "Escudo 2 minutos", ID 3748934270, 200 Robux, sin precios administrados (cobraria distinto por pais). Compra de prueba en la copia en linea desde Studio: ventana, entrega y cuenta atras bien.
- **Pendiente:** probarlo en una partida real con otra persona.

### v0.41.0 - 2026-12-20 - Carteles con el personaje de Roblox
- **Cambios:** los carteles muestran al personaje de Roblox de danicontroll con uniforme, mano en el pecho, cabeza alta y lengua fuera, mas el lema y @danicontroll. Los logos de Kick, TikTok y Twitch pasan a ser estrellas. Focos mas suaves para que se lea el lema.
- **Por que:** pedido del dueno; en el juego publicado salia solo el texto, porque las imagenes no tenian ID de Roblox.
- **Decision:** dibujo 3D dentro del juego (`ViewportFrame`), sin imagenes que subir ni revisar. El cartel cuelga de `PlayerGui` con `Adornee`: dentro de `Workspace`, Roblox no dibuja el 3D. Sin logos: segun avisos del foro de desarrolladores, Roblox no permite promocionar redes externas dentro del juego.
- **Archivos:** nuevo `PosterArt`; `PrisonClient`, `Config.Posters`, `tools/`, `default.project.json`. Se quita `tools/carteles.ps1`.
- **Pruebas:** en Studio, las 13 caras con personaje, vistas desde la salida, de cerca y desde la torre. En PC, de 1 a 3 ms mas de CPU por fotograma (Studio en segundo plano: medida aproximada).
- **Pendiente:** verlos en el juego publicado y en un movil real.

### v0.40.0 - 2026-12-20 - Voz del dictador
- **Cambios:** al ganar puntos, una voz grave de megafono dice "Has ganado 10 puntos" (o la cantidad que sea). Solo la oye quien los gana. Los puntos que llegan juntos se suman en una frase.
- **Por que:** pedido del dueno.
- **Decision:** la voz la genera Roblox (`AudioTextToSpeech`, voz 101), sin subir audios. Limite de Roblox: 1 + 6 por jugador frases nuevas al minuto; cada cantidad se genera una vez por jugador y se guarda. Si falla, queda el sonido de puntos.
- **Archivos:** nuevo `VoiceClient`; `Config` (`Audio.Voice`), `tools/`, `default.project.json`.
- **Pruebas:** en Studio con avisos de 10, 100, 25 + 15 y seguidos: frases generadas, con sonido y sin pisarse.
- **Publicada** en Roblox el 2026-12-20 sobre "La dictadura del calvo" (Studio: File > Publish As > elegir el juego > Overwrite). El juego esta en privado.
- **Pendiente:** ajustar el tono de oido (`Pitch`, `Speed`, `Volume`).

### v0.39.1 - 2026-12-20 - Botones del mando dibujados en las instrucciones
- **Cambios:** las instrucciones muestran los botones del mando conectado con sus colores: letras de Xbox o simbolos de PlayStation, gatillos, palancas y cruceta. Se dibujan con marcos de interfaz: no hay que subir imagenes.
- **Por que:** pedido del dueno.
- **Archivos:** nuevo `PadIcons`; `InstructionsClient`, `TouchControls`, `Config` (version), `tools/`, `default.project.json`.
- **Pruebas:** panel con teclado, con mando generico y con PS5 (mando virtual).
- **Pendiente:** los avisos durante la partida siguen nombrando el boton con texto.

### v0.39.0 - 2026-12-20 - Mando y consola
- **Cambios:** todo se maneja con mando; textos segun el mando (Xbox o PlayStation); tamano y margenes de televisor; al apuntar con palanca la mira va a la mitad de velocidad sobre un corredor a la vista. No apunta sola y no frena si el corredor esta a cubierto, para no delatarlo.
- **Por que:** pedido del dueno. Antes, con mando no se podia recargar, cambiar de mira, arrastrar coberturas ni cerrar las instrucciones.
- **Archivos:** `Config` (`Gamepad`), `TouchControls`, `SniperClient`, `CoverGrabClient`, `InstructionsClient`, `ScoreClient`, `SoundClient`, `VhsClient`, `ReloadClient`. El servidor no cambia.
- **Fallos encontrados al probar y corregidos:** nombres de Xbox con mando de PlayStation al arrancar; textos descentrados en televisor; el freno de la mira no actuaba (se media con la camara ya girada por Roblox y lo tapaban los muros invisibles de la torre).
- **Pruebas:** cada boton con el mando virtual generico y de PS5 (RB solo se vio llegar al juego; su accion se probo asignada a otro boton); giro con mira 8x de 28 grados/s, 14 sobre un corredor visible y 28 si esta tapado; PC a 60 fps con un tiron de 179 ms al destruir todo el mapa, que vuelve en 46.7 s sin duplicados; 3 jugadores: subir, relevo, eliminar, reaparecer y puntos; Galaxy S22 Ultra simulado.
- **Pendiente:** consola y mando reales.

### v0.38.0 - 2026-12-20 - Minas nuevas y recarga animada
- **Cambios:** mina redisenada; recarga en primera persona encima de la mira, con sonido a tiempo; recarga visible para los demas.
- **Por que:** pedido del dueno. Ya habia una animacion, pero no se veia: el francotirador siempre esta con zoom, y en los demas no se reproducia. Ademas buscaba `Motor6D`, y los avatares actuales usan `AnimationConstraint`. Se retiro y se rehizo en `ReloadClient`.
- **Archivos:** nuevo `ReloadClient`; `Config`, `MineService`, `WeaponService`, `SniperClient`, `ExplosionClient`, `SoundClient`, `tools/`, `default.project.json`.
- **Pruebas:** recarga a camara lenta y a tiempo real, en PC y Galaxy S22 Ultra simulado (60 fps, peor fotograma 21 ms); el personaje vuelve a su postura; dos minas disparadas a 216 y 323 studs explotan con su cadena; todo destruido vuelve en 46.8 s sin duplicados, a 60 fps con un tiron de 140 ms. El tamano, el alcance y el blanco de la mina no cambian.
- **Pendiente:** la recarga vista por otros se probo con un muneco, no con un segundo jugador.

### v0.37.0 - 2026-12-19 - Sonido, musica, bordes y tipografia
- **Cambios:** sonidos y pasos por material; musica segun la tension; limites invisibles y reja sobre la barandilla; rejas laterales; tipografia y botones nuevos en HUD, tableros y porticos.
- **Por que:** pedido del dueno: se podia cruzar el mapa saltando al muro del borde. Las rejas laterales se anadieron porque ademas quedaba un carril sin coberturas pegado a la barandilla.
- **Archivos:** nuevos `Style`, `SoundClient`; `Config`, `MapBuilder`, `PlayerCollisions`, `Prison`, `Scenery`, todos los clientes con interfaz, `tools/`, `default.project.json`.
- **Pruebas:** 800 studs saltando contra cada borde sin pasar la barandilla; pista, salida, rampa y torre cerradas; las rejas solo se cruzan por la punta (a 16, 50 y 100 de velocidad) y ninguna mina queda pegada; impactos de 117 a 874 studs; todo destruido vuelve en 46.8 s sin duplicados; 53 de 53 audios cargan. PC a 60 fps, peor tiron 130 ms al destruir todo. Galaxy S22 Ultra simulado: 60 fps y textos sin solaparse.
- **Nota:** saltar contra cualquier pared da unos 2 studs mas de altura; es de Roblox, no de los limites.
- **Pendiente:** oir la mezcla, partida real y movil real.

### v0.36.0 - 2026-12-19 - Prision, carteles y mapa grande
- **Cambios:** pista de 800 x 84 studs (antes 500 x 60), 107 coberturas (antes 39) y 41 minas (antes 24); sacos, contenedores y columnas; carteles gigantes con focos desde abajo; muros, torres, porticos, jaulas, farolas y detalles del suelo. Miras con mas alcance (480 / 830 / 1250) para llegar a la salida. La cola de reaparicion va al doble de ritmo (0.1 s).
- **Por que:** pedido del dueno. La cola se acelero porque con 148 objetos la ultima cobertura tardaba alrededor de un minuto en volver.
- **Archivos:** nuevos `Prison`, `PrisonClient`, `tools/carteles.ps1` y `assets/carteles/`; `Config`, `MapBuilder`, `Scenery`, `CoverLookClient`, `tools/`, `default.project.json`.
- **Pruebas:** 0 coberturas solapadas y 0 piezas de decorado solidas; tipos nuevos se rompen sin quedar flotando; 41 minas = 41 ondas; todo destruido vuelve en 47 s sin duplicados; impactos de 117 a 874 studs con la 12x. PC a 60 fps, con un tiron de 139 ms al destruir todo el mapa a la vez. Galaxy S22 Ultra simulado: 60 fps, peor tiron 97 ms con todas las minas a la vez.
- **Pendiente:** subir las imagenes a Roblox; equilibrio con personas reales; movil real.

### v0.35.0 - 2026-12-17 - Biblioteca y documento unico
- **Cambios:** fichas de 10 sistemas y una idea; todos los `.md` reunidos en este README; aviso del efecto VHS en las instrucciones.
- **Archivos:** `README.md`, `InstructionsClient`, `CoverDestructionService` (comentarios), `Config`. Retirados: `README_actualizado.md`, `CHANGELOG.md`, `BIBLIOTECA_SISTEMAS_REUTILIZABLES.md`, `docs/GUIA.md`, `docs/PLAN_v0.25.md` (siguen en git).
- **Pruebas:** PC y Galaxy S22 Ultra simulado: instrucciones, torre, botones y VHS, a 60 fps.
- **Pendiente:** no se movio ningun modulo a una carpeta compartida; se hara cuando otro juego lo necesite.

### v0.34.0 - 2026-12-17 - Destruccion progresiva
- **Cambios:** grietas por etapa, agujeros de bala y piezas que se sueltan; escombros segun el material (tablas, duelas, piedra); lo que pierde el apoyo cae; los escombros ya no chocan con los personajes; tope total de 120.
- **Por que:** las coberturas desaparecian sin avisar y la mitad superior podia quedar flotando.
- **Archivos:** `CoverDestructionService`, `CoverLookClient`, `CoverDestructionClient`, `PlayerCollisions`, `Config`.
- **Pruebas:** las de BREAK-001 y MINE-001. Una prueba llego a 401 escombros con un limite de 80; corregido con `HardLimit` y repetida: 120.

### v0.33.0 - 2026-12-17 - VHS y dark fantasy
- **Cambios:** noche con luna, niebla, puente, ruinas y antorchas; coberturas con marcos, aros y piedras; barriles redondos de madera; capa VHS con tres niveles.
- **Archivos:** nuevos `Scenery`, `CoverLookClient` y `VhsClient`; `MapBuilder`, `BuildMapOnStart`, `Config`, `tools/`.
- **Pruebas:** salida, pista y torre con 4x, 8x y 12x, con maniquies claros y oscuros de 40 a 470 studs; cinco ajustes de luz comparados. 60 fps.
- **Riesgo:** la escena pesa mas (seccion 2).

### v0.32.0 - 2026-12-17 - Reaparicion a los 30 s
- **Cambios:** coberturas y minas vuelven a los 30 s, en orden y a su sitio original (antes: 2 minutos, y las minas en otro lugar); el hueco del suelo se repara con ellas.
- **Archivos:** `RestoreQueue` (reescrito), `MapBuilder`, `CoverDestructionService`, `MineService`, `ExplosionClient`, `Config`.
- **Pruebas:** 12 de 12 comprobaciones.

### v0.31.0 - 2026-12-17 - Apuntado con raton
- **Cambios:** movimiento repartido entre fotogramas y proporcional al zoom; la bala va al centro exacto de la mira; laser propio sin retraso.
- **Por que:** cada paso del raton saltaba hasta 40 pixeles con la mira 12x.
- **Archivos:** `SniperClient`, `Config`, `tools/check_luau.ps1`.
- **Pruebas:** con raton simulado, salto maximo de 1.5 pixeles en las tres miras (antes 9 / 18 / 40); diferencia entre mira e impacto, 0 a 215 studs.
- **Pendiente:** probarlo una persona con su raton.

### Anteriores
El detalle tecnico esta en `docs/HISTORIAL_MAESTRO.txt`.
- **v0.30.0** (2026-12-16): controles de movil y tableta; instrucciones al empezar.
- **v0.29.0**: hasta 30 personas por servidor; informe de partida.
- **v0.28.0**: explosiones nuevas, empuje, cadena y huecos.
- **v0.27.0**: tableros en la salida y guardado del total.
- **v0.26.0**: puntos, rachas y marcador.
- **v0.25.0**: relevo por contacto, torre cerrada y escudo de salida; corregido un error que impedia recibir la franco.
