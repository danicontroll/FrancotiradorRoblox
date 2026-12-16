# Francotirador (Roblox) - Contexto rapido

Prototipo jugable de Roblox (Luau). Fuente de verdad del gameplay: `src/ReplicatedStorage/Config.luau`. 
**Regla:** no hardcodear numeros de gameplay; cambiar valores en `Config`.

## Estado actual (v0.29.0)
- Pensado para mas de 20 personas por servidor (`Config.Server.MaxPlayers = 30`). Los personajes no chocan entre si (`Config.Runner.CollideWithPlayers`).
- Informe de partida para el equilibrio (`Config.Stats`): en Output o, publicado, en F9 > Log > Server.
- Mapa 500 studs con puesto elevado (`Config.Map`).
- Rifle de francotirador: 8 balas, recarga 5s, 3 miras (4x/8x/12x), laser replicado, sonido 3D.
- La franco **no** aparece al reaparecer (`Weapon.Testing.GiveOnSpawn=false`).
- Con el puesto vacio, la obtiene el primero que pisa la **plataforma** de la torre (`Capture.ClaimOnTouch=true`).
- Al tener la franco: queda en mira (no puede salir), puede **moverse solo dentro de la torre/plataforma** y **no puede pisar la pista principal** (`Weapon.SniperLock`, confinado por servidor). Puede disparar y recargar (animacion/modelo visibles).
- Relevo: solo tocando al francotirador (`Role.TouchDistance`). El anterior vuelve a la salida, el nuevo recibe 8/8 balas y al menos 3 s sin poder ser relevado (mas con mucha gente: 9.6 s con 30), y la pista se repara (como mucho cada 20 s).
- El puesto queda libre si el francotirador muere, se va o pasa 45 s sin disparar habiendo rivales (`Role.AfkTimeout`).
- Escudo de 5 s al aparecer contra disparos y minas (`Combat.RespawnInvulnerability`).
- Puntos (`Config.Score`): por avanzar, tomar el puesto, relevar y eliminar (con extra por mina y rachas). Se ven en la lista de jugadores y en pantalla. Hacen falta 2 jugadores para sumar.
- Dos tableros en la salida (`Config.Map.Boards`): puntos de la partida y mejores de siempre. El total se guarda solo con el juego publicado en Roblox (`Config.Score.Save`).
- Minas (`Config.Mine`): mecha de 0.8 s, empujan a quien sobrevive, una cobertura en medio reduce el dano un 70 %, estallan en cadena (maximo 5) y dos explosiones en la misma zona abren un hueco.
- Coberturas destructibles por celdas + escombros; arrastre con E; restauracion FIFO global a 2 min (`Config.Restore`).
- Servidor autoritativo (disparo, dano, destruccion, captura, arrastre, minas, laser). Cliente solo input/visual.

## Estructura
- `src/` codigo fuente (Rojo/project layout).
  - `src/ReplicatedStorage/Config.luau` **configuracion unica**.
  - `src/ServerScriptService/` logica servidor (`WeaponService`, `RoleService`, `MapBuilder`, `CoverDestructionService`, `MineService`, `CoverGrabService`, `RestoreQueue`, `SpawnProtection`, `ScoreService`, `ScoreStore`, `MatchStats`, `PlayerCollisions`, `BuildMapOnStart`).
  - `src/StarterPlayer/StarterPlayerScripts/` cliente (`SniperClient`, `CoverDestructionClient`, `CoverGrabClient`, `ScoreClient`, `ScoreboardClient`, `ExplosionClient`).
- `build/Francotirador.rbxlx` place generado (abrir en Roblox Studio). El nombre del archivo es estable.
- `tools/` scripts PowerShell: generar/validar place y check Luau.
- `docs/` documentacion extendida.
- `default.project.json` mapeo de `src/` al DataModel.

## Flujo de trabajo (obligatorio al cambiar codigo)
1. Editar `src/` (y valores en `Config`).
2. Check sintaxis/heuristicas: `powershell -NoProfile -ExecutionPolicy Bypass -File tools/check_luau.ps1`
3. Regenerar place: `powershell -NoProfile -ExecutionPolicy Bypass -File tools/generar_place.ps1`
4. Validar place: `powershell -NoProfile -ExecutionPolicy Bypass -File tools/validar_place.ps1`
5. Probar en Roblox Studio (Play). No hay tests automatizados de runtime; la validacion final es Play-test.

## Como probar rapido
- Abrir `build/Francotirador.rbxlx` en Roblox Studio > Play.
- Recorrido normal: corre 500 studs, sube a la torre, entra a la zona de captura y recibes la franco.
- Prueba rapida de disparo (sin recorrer): en `Config.Weapon.Testing.GiveOnSpawn = true`, Play; volver a `false` al terminar.
- Controles: click izq disparar, click der/Q mira (bloqueada como francotirador), T o 1/2/3 mira, R recargar, E agarrar cobertura.

## Donde tocar que
- Balance/tiempos/alcances/minas/laser/limites torre: `Config.luau`.
- Disparo/entrega rifle/bloqueo torre/laser/sonido: `WeaponService.server.luau` + `SniperClient.client.luau`.
- Captura/relevo de rol: `RoleService.luau` (+ `Config.Capture/Role`).
- Puntos: `ScoreService.luau` + `ScoreClient.client.luau` (+ `Config.Score`). Guardado y ranking: `ScoreStore.luau`. Tableros: `MapBuilder.luau` (panel) + `ScoreboardClient.client.luau` (texto).
- Minas: reglas en `MineService.server.luau`; efectos, crateres, parpadeo y sacudida en `ExplosionClient.client.luau` (+ `Config.Mine`).
- Mapa/coberturas/zona captura: `MapBuilder.luau` (+ `Config.Map`).
- Destruccion/restauracion: `CoverDestructionService.luau`, `RestoreQueue.luau`, `MineService.server.luau`.

## Notas importantes
- `SniperLock.ConfineToTower` limita al area de `Config.Map.Sniper` (plataforma); si cambias la plataforma, revisa limites.
- El place embebe scripts; tras cambiar `src/` siempre regenerar/validar.
- `tools/check_luau.ps1` es heuristico (no compilador Luau real).
- Mas detalle: `docs/GUIA.md` (controles, config, arquitectura, troubleshooting).
