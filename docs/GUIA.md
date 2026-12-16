# Guia extendida - Francotirador

Este documento amplia el README. El comportamiento real se define en `src/ReplicatedStorage/Config.luau` y los scripts de `src/`.

## 1) Vision y reglas del prototipo
- Objetivo corredor: recorrer la pista y llegar al puesto del francotirador.
- Objetivo francotirador: impedir que lleguen.
- Relevo: con el puesto vacio, el primero que pisa la plataforma recibe el rifle; si ya hay francotirador, hay que tocarlo. El relevado vuelve a la salida.
- Restriccion de francotirador: mientras tiene la franco queda en mira y confinado a la torre/plataforma (no puede pisar la pista principal). Puede disparar y recargar.
- Servidor autoritativo: el cliente solo envia intencion (disparar/apuntar/arrastrar); el servidor valida y aplica.

## 2) Controles
| Accion | Entrada |
|---|---|
| Disparar | Clic izquierdo |
| Mirar/zoom (alternar) | Clic derecho o Q (bloqueado para salir cuando SniperLock esta activo) |
| Cambiar mira (4x/8x/12x) | T, o 1/2/3 |
| Recargar | R |
| Agarrar/arrastrar cobertura | Mantener E (cerca) y mover raton |
| Ver las instrucciones | H o boton "?" |

En movil: joystick y boton de saltar de Roblox; botones DISPARAR, MIRA y RECARGAR en la torre; AGARRAR/SOLTAR junto a una cobertura, que va por delante al caminar. Tocar la pantalla apunta, no dispara.

## 3) Configuracion clave (`Config.luau`)
> Cambiar aqui, no en scripts.

### Arma / francotirador
- `Config.Combat`: `MagazineSize=8`, `ReloadTime=5`, `FireRate`, `OneShotKill`.
- `Config.Weapon.Scopes`: zoom y alcance por mira.
- `Config.Weapon.Testing.GiveOnSpawn`: `false` normal (franco al final). `true` solo para pruebas rapidas.
- `Config.Weapon.SniperLock` (modo francotirador):
  - `ForceScope`/`BlockUnscopeInput`: mantiene en mira.
  - `KeepRifleVisible`: rifle/recarga visibles.
  - `WalkSpeed`/`JumpPower`/`AnchorRoot`/`DisableRunningState`: movilidad y animacion.
  - `ConfineToTower`, `TowerPadding`, `TowerMinYDrop`, `ReapplyInterval`: limite a la torre.
  - `InitialAimToTrack`/`Aim*`: apunta inicialmente a la pista.
- `Config.Weapon.Laser`: laser replicado visible para todos.
- `Config.Weapon.Sound`: sonido de disparo 3D.

### Captura / rol
- `Config.Capture.ClaimOnTouch`: tomar el puesto vacio al pisar la plataforma.
- `Config.Capture.AllowReliefTouch`: permitir relevo tocando al francotirador.
- `Config.Capture.ZoneMargin`/`ClaimVerticalTolerance`/`ClaimCheckInterval`: tolerancias de deteccion.
- `Config.Role.TouchDistance`: distancia que cuenta como tocar. `ReliefGrace`: segundos sin relevo para el nuevo; `GracePerPlayer` suma por cada persona a partir de `GraceFreePlayers`. `RepairInterval`: minimo entre reparaciones de la pista.
- `Config.Server.MaxPlayers`: personas por servidor. El generador lo escribe en el place; tras publicar, confirmarlo en la configuracion del juego en Roblox.
- `Config.Role.AfkTimeout`/`AfkWarning`: perder el puesto por no disparar (0 = desactivado).
- `Config.Combat.RespawnInvulnerability`: escudo al aparecer (`SpawnProtection.luau`).

### Puntos
- `Config.Score.MinPlayers`: jugadores necesarios para sumar (2).
- `StepLength`/`StepPoints`: tramo de pista y sus puntos, una vez por vida. El ultimo tramo no paga: su premio es el puesto.
- `ReliefPoints`/`EmptyPostPoints`: relevar al francotirador / ocupar el puesto vacio.
- `KillPoints`/`KillPointsPerStep`/`MineKillBonus`/`Streaks`: eliminaciones; valen mas cuanto mas avanzo la victima.
- `NoticeDuration`/`MaxNotices`: avisos en pantalla.
- `Config.Score.Save`: guardado del total. `StoreName` (cambiarlo empieza un ranking nuevo), `AutosaveInterval`, `RankingInterval`, `BoardRows`.
- `Config.Map.Boards`: tamano y posicion de los tableros de la salida.

### Explosiones (`Config.Mine`)
- `FuseTime`, `LethalRadius`, `BlastRadius`, `CoverDamageScale`: cuanto castigan.
- `Push`, `Chain`, `Hole`: empuje, reaccion en cadena y huecos. Cada uno se apaga con `Enabled=false`.
- `Explosion`, `Shake`, `Crater`, `Sound`: solo aspecto.

### Movil e instrucciones
- `Config.Mobile.AimSensitivity`: velocidad al apuntar con el dedo. `EffectsScale`: parte de los efectos que se dibuja. `TabletScale`: tamano de los botones en tableta.
- `Config.Instructions`: tiempo maximo de lectura (`MaxTime`) y distancia que cierra el panel (`CloseDistance`).

### Mapa / coberturas / minas
- `Config.Map`: tamano pista, torre/plataforma (`Sniper`), coberturas (`Cover`).
- `Config.Destruction`: dano por celda, etapas, colapso, escombros, presupuesto de particulas.
- `Config.Mine`: dano/radio/mecha, distribucion, reaparicion aleatoria segura.
- `Config.Restore`: restauracion FIFO global (`CoverDelay=120s`).

## 4) Arquitectura (resumen)
- `MapBuilder.luau`: construye mapa (pista, torre, zona captura, coberturas, etc.). `BuildMapOnStart.server.luau` lo invoca.
- `RoleService.luau`: asigna/releva francotirador; llama API de `WeaponService` (`give/remove/resetWeapon/setPostVisible`). En cada relevo repara coberturas, minas, crateres y huecos.
- `SpawnProtection.luau`: escudo al aparecer; rifle y minas lo consultan antes de danar.
- `ScoreService.luau`: puntos, relevos y rachas en el servidor (`leaderstats`). `RoleService`, `WeaponService` y `MineService` le avisan. `ScoreClient.client.luau` solo los dibuja.
- `ScoreStore.luau`: total historico en un OrderedDataStore; siempre suma (IncrementAsync), nunca sobrescribe. Guarda al salir, cada 2 min y al cerrar el servidor. En Studio usa otro almacen (`..._Studio`).
- `MatchStats.luau`: mide la partida y escribe el informe `[Informe]` cada 5 min y al cerrar. No cambia el juego ni guarda datos de jugadores.
- `TouchControls.luau`: detecta si se juega con el dedo, crea los botones tactiles y quita el salto automatico de Roblox en movil (saltaba la barandilla y caia al vacio).
- `InstructionsClient.client.luau`: panel central al entrar. Avisa al servidor al cerrarse y `SpawnProtection` deja entonces 5 s de escudo.
- `PlayerCollisions.server.luau`: grupo de colision para que los personajes no se estorben.
- `ScoreboardClient.client.luau`: escribe los dos tableros en cada cliente y resalta la fila propia.
- `WeaponService.server.luau`: crea Tool rifle, entrega/retira, valida disparos (raycast), aplica dano/destruccion, maneja laser/sonido y confinamiento/lock del francotirador.
- `SniperClient.client.luau`: input, camara/mira, HUD, animacion de recarga, solicitud de disparo/laser al servidor.
- `CoverDestructionService.luau` + `CoverDestructionClient.luau`: dano por celdas y efectos.
- `CoverGrabService.server.luau` + `CoverGrabClient.client.luau`: arrastre autoritativo.
- `MineService.server.luau`: minas, detonacion, dano, empuje, cadena, huecos y restauracion. Manda un evento `MineExploded` por explosion y `MinesRepaired` al reparar la pista.
- `ExplosionClient.client.luau`: dibuja parpadeo, explosiones (piezas reutilizadas), crateres y sacudida; aplica el empuje a su propio personaje.
- `RestoreQueue.luau`: cola FIFO compartida de restauracion.

## 5) Flujo de trabajo
1. Editar `src/` (y `Config.luau` para valores).
2. `tools/check_luau.ps1` (heuristico).
3. `tools/generar_place.ps1` -> genera `build/Francotirador.rbxlx`.
4. `tools/validar_place.ps1` -> confirma que el place embebe los scripts de `src/`.
5. Play-test en Roblox Studio.

## 6) Troubleshooting rapido
- **No recibo la franco al final:** confirmar `Capture.ClaimOnTouch=true`, estar sobre la plataforma/zona de captura, y ver Output `[RoleService] Activo...`. El place debe ser el regenerado (`build/Francotirador.rbxlx`).
- **No dispara:** revisar Output/HUD (rechazos: sin-rifle, recargando, sin-balas, cadencia). Confirmar que el rifle esta equipado.
- **Se sale de la torre / o no se puede mover:** revisar `Weapon.SniperLock.ConfineToTower/WalkSpeed/AnchorRoot` y que la plataforma coincida con `Config.Map.Sniper`.
- **Cambie codigo pero no pasa nada en Studio:** regenerar+validar el place y abrir el `.rbxlx` nuevo (Studio cachea scripts).
- **No suben los puntos:** hacen falta 2 jugadores (`Config.Score.MinPlayers`); en Studio, usar el modo Server & Clients.
- **El tablero dice "Se activa al publicar el juego en Roblox":** es normal en un archivo local. Para probar el guardado en Studio, publicar el juego y activar "Enable Studio Access to API Services" en Game Settings > Security.
- **Check Luau falla:** suele ser forward-ref de `local function` o sintaxis; corregir antes de generar.

## 7) Convenciones
- Nombres/valores de gameplay en `Config`.
- Sin dependencias externas; scripts Lua/Luau planos en `src/`.
- Mantener ASCII en docs/scripts de herramientas cuando sea posible (evita mojibake en tooling Windows).
- El proyecto usa git (rama `main`). `build/` no se versiona: se regenera con `tools/generar_place.ps1`.
