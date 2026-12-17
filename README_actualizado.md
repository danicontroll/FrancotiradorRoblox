# Francotirador (Roblox) - Contexto rapido

Prototipo jugable de Roblox (Luau). Fuente de verdad del gameplay: `src/ReplicatedStorage/Config.luau`. 
**Regla:** no hardcodear numeros de gameplay; cambiar valores en `Config`.

## Estado actual (v0.30.0)
- Instrucciones en el centro al entrar en la partida (`Config.Instructions`), con los controles del dispositivo de cada uno. Se reabren con "?" o H. El escudo de salida dura mientras se leen (maximo 45 s).
- Se juega en movil y tableta (`Config.Mobile`): botones DISPARAR, MIRA, RECARGAR y AGARRAR, giro de camara rebajado con el zoom, sin salto automatico, efectos a la mitad y pantalla en horizontal.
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
- Estado actual v0.30.0: coberturas destructibles por celdas + escombros; arrastre con E; restauracion FIFO global a 2 min (`Config.Restore`). La meta pendiente de la Fase 2 es cambiar la restauracion de coberturas y minas a 30 s.
- Servidor autoritativo (disparo, dano, destruccion, captura, arrastre, minas, laser). Cliente solo input/visual.

## Avance y proximos pasos (2026-12-16)
Hecho, por orden (detalle en `docs/HISTORIAL_MAESTRO.txt` y en el plan `docs/PLAN_v0.25.md`):
1. Fases 0 y 1 (v0.25): corregida la carga de RoleService, relevo por contacto, torre cerrada, escudo de salida.
2. Fase 2 (v0.26): puntos, rachas y marcador.
3. Fase 3 (v0.27): tableros en la salida y guardado del total.
4. Fase 4 (v0.28): explosiones nuevas.
5. Fase 5, preparacion (v0.29): hasta 30 personas por servidor e informe de partida.
6. Movil e instrucciones (v0.30).

Decisiones del usuario: mas de 20 personas por servidor; el francotirador no sale de la torre hasta que lo tocan, y entonces vuelve a empezar desde la salida.

Sin comprobar todavia (Studio no lo permite):
- Partida real con 20 o mas personas (probado con 8 clientes en un PC).
- Movil de verdad: solo se ha usado el simulador de Studio (iPhone XR, Galaxy S22 Ultra, iPad Air). Falta medir fps, calor y comodidad de los botones.
- Guardado real de puntos: necesita el juego publicado.
- Que Roblox respete el maximo de 30 al publicar: mirarlo en la configuracion del juego.

Siguiente paso: publicar, jugar al menos 15 minutos con 20 o mas personas, copiar las lineas `[Informe]` (F9 > Log > Server) y ajustar el equilibrio (fase 5). Objetivo: que cada francotirador dure de 1 a 3 minutos y que los dos roles ganen puntos parecidos. Si domina, tocar por este orden: `FireRate`, coberturas del tramo medio, recarga.

Ideas pendientes: aviso "RECARGANDO" para los corredores, barra con la posicion de cada uno en la pista.


## Nuevas modificaciones solicitadas (pendientes de implementar)

**Importante para la IA:** esta seccion es la hoja de ruta aprobada para el siguiente ciclo de trabajo. Los puntos que aparecen aqui NO estan implementados todavia. No describirlos como funciones existentes hasta que el codigo se haya modificado, validado y probado en Roblox Studio. Trabajar por fases, en orden, y cerrar cada fase antes de empezar la siguiente.

### Fase 0 - Respaldo, auditoria y versionado

Objetivo: proteger lo que ya funciona y dejar una base que permita reutilizar sistemas en futuros juegos.

1. Tomar `v0.30.0` como punto de partida y conservar una copia recuperable antes de cambiar codigo.
2. Revisar los scripts y configuraciones reales antes de editar. No asumir que la descripcion del README sustituye al codigo.
3. Mantener `src/` como fuente de verdad y `Config.luau` como fuente unica de los valores de gameplay. No duplicar configuraciones ni introducir numeros de balance directamente en los scripts.
4. Crear/actualizar `docs/CHANGELOG.md` con la version, fecha, cambios, archivos afectados, pruebas realizadas y problemas conocidos de cada entrega.
5. Crear y mantener `docs/BIBLIOTECA_SISTEMAS_REUTILIZABLES.md` para registrar sistemas genericos que puedan trasladarse a otros proyectos Roblox. Ver las reglas de esa biblioteca mas abajo.
6. No borrar ni reemplazar sistemas existentes sin explicar por que, revisar sus dependencias y conservar una forma de volver a la version anterior.

**Criterio de cierre:** el proyecto puede volver a `v0.30.0`; el historial esta actualizado; y la IA ha identificado los scripts implicados y sus dependencias antes de tocar gameplay.

### Fase 1 - Apuntado suave y preciso con el raton

Problema observado: al mover el raton, la mira parece avanzar por bloques o saltos. Eso impide apuntar con precision.

Resultado esperado:
- El movimiento de la mira/camara debe ser continuo y proporcional al movimiento real del raton, sin cuantizacion, pasos discretos ni saltos visibles.
- Revisar como se obtiene y aplica el movimiento del raton en el cliente, especialmente en `SniperClient.client.luau`. Corregir la causa real; no ocultarla aumentando simplemente la sensibilidad.
- Mantener alineados el centro de la mira, la direccion del disparo y el raycast validado por el servidor. No debe ocurrir que el jugador vea una cosa y el servidor registre otra.
- La sensibilidad debe poder ajustarse desde `Config` (con valores separados cuando haga falta para apuntado normal y zoom), sin introducir numeros de gameplay dispersos por los scripts.
- Evitar suavizados excesivos que generen retraso entre el movimiento del raton y la mira. Si se incorpora interpolacion, debe ser ligera, configurable y no perder precision.
- No romper los controles tactiles ni el comportamiento de camara en movil/tableta. Los cambios especificos de PC deben mantenerse separados de los controles moviles.

**Pruebas obligatorias:** apuntar a objetivos pequenos con movimientos lentos y rapidos; probar los tres aumentos (4x/8x/12x); comprobar que no haya saltos, aceleracion inesperada ni diferencia entre mira e impacto; y volver a probar movil/tableta.

**Criterio de cierre:** apuntado continuo y preciso, disparos alineados con la mira y controles anteriores funcionando.

### Fase 2 - Reaparicion FIFO de coberturas y minas cada 30 segundos

Objetivo solicitado: que cada cobertura completamente destruida y cada mina consumida por una explosion vuelva a aparecer 30 segundos despues, respetando el orden en que fueron destruidas/consumidas.

Reglas de implementacion:
- El valor de 30 segundos debe configurarse desde `Config.Restore` (o la seccion de configuracion que corresponda tras auditar el codigo). No dejar el tiempo escrito directamente en varios scripts.
- Usar una cola FIFO controlada por el servidor y una secuencia de destruccion/consumo. Si se destruyen varios objetos, deben restaurarse en el mismo orden en que entraron a la cola, incluyendo coberturas y minas si comparten el sistema.
- El contador de cada objeto comienza cuando queda completamente destruido o cuando la mina se consume/detona, no cuando recibe el primer dano.
- Restaurar cada objeto en su posicion, orientacion, tipo e identificador/slot original. Para las minas, reactivar o recrear la mina correspondiente en su punto original, sin duplicarla.
- Una cobertura parcialmente danada no debe reaparecer antes de ser destruida por completo. Su progreso de dano debe continuar de forma coherente.
- Evitar duplicados, restauraciones repetidas, entradas obsoletas en la cola, referencias a objetos eliminados y carreras entre explosiones simultaneas. Cada objeto solo puede tener una restauracion pendiente.
- La cola, el tiempo y el estado de restauracion deben ser autoritativos del servidor. El cliente no puede solicitar una restauracion ni alterar sus tiempos.
- Comprobar que la reaparicion no cree coberturas dentro de jugadores, sobre otros objetos, ni minas activadas debajo de un jugador. Si la posicion esta ocupada, aplicar una politica segura y determinista sin perder el orden FIFO.
- Considerar rendimiento con 30 jugadores, destrucciones en cadena y muchas restauraciones pendientes.

**Criterio de cierre:** cada objeto vuelve una sola vez, tras 30 segundos, en orden FIFO; no se pueden duplicar ni explotar los tiempos mediante spam, reinicio de personaje, desconexion o eventos simultaneos.

### Fase 3 - Direccion artistica VHS + dark fantasy

Objetivo: renovar el aspecto del mapa sin sacrificar la lectura del combate ni el rendimiento.

Direccion visual:
- Combinar una atmosfera **dark fantasy** en el entorno (oscuro, misterioso, ruinas, materiales envejecidos, iluminacion dramatica y niebla moderada) con una capa visual **VHS** (grano, scanlines, pequenas aberraciones cromaticas o distorsiones sutiles).
- El efecto VHS debe reforzar la identidad del juego, no tapar enemigos, mira, minas, indicadores, instrucciones ni avisos importantes. Evitar parpadeos fuertes y efectos que dificulten jugar.
- Redisenar las coberturas para que se lean como barriles, paredes y cajas creibles, con proporciones, volumen, materiales y desgaste coherentes. Deben seguir siendo faciles de reconocer como proteccion durante la partida.
- Mantener contraste suficiente entre jugadores, coberturas, minas, pista y fondo. La estetica oscura no debe convertir el mapa en una masa negra ni ocultar amenazas.
- Priorizar una implementacion ligera y escalable. Revisar especialmente el impacto en movil/tableta y en servidores con hasta 30 jugadores.
- Antes de sustituir modelos o materiales, revisar los recursos ya disponibles en el proyecto. No incorporar modelos externos, scripts del Toolbox ni dependencias desconocidas sin inspeccion.

**Pruebas obligatorias:** revisar el mapa con diferentes niveles de luz, distancia y zoom; comprobar la visibilidad de jugadores/minas/coberturas; comparar rendimiento en PC y simulador movil; y ofrecer una forma de reducir o desactivar efectos visuales intensos cuando sea necesario.

**Criterio de cierre:** identidad visual VHS + dark fantasy consistente, coberturas mas creibles, combate legible y rendimiento aceptable.

### Fase 4 - Destruccion fisica progresiva de las coberturas

Objetivo: que barriles, paredes y cajas reciban dano de forma visible y progresiva hasta quedar destruidos, en lugar de desaparecer de golpe o romperse de manera artificial.

Reglas de implementacion:
- Cada tipo de cobertura debe tener etapas de dano coherentes con su estructura. El dano visual debe corresponder al dano real registrado por el servidor.
- Mostrar una progresion legible: impactos, grietas/deformacion o piezas que se desprenden, perdida gradual de integridad y destruccion final. Adaptar el efecto al material y al tipo de objeto; no usar el mismo efecto generico para todo.
- La destruccion final debe integrarse con el sistema de restauracion FIFO de la Fase 2 y conservar el identificador y la posicion original del objeto.
- Mantener la autoridad del servidor sobre dano, vida, destruccion y recompensa/efectos de gameplay. Los efectos visuales locales pueden ejecutarse en cliente, pero nunca decidir el resultado del combate.
- Limitar cantidad, duracion y complejidad de escombros/fragmentos. Evitar dejar piezas fisicas sueltas indefinidamente o replicar cientos de partes por cada impacto.
- Las piezas desprendidas deben tener colisiones y fisica solo cuando aporten algo al gameplay. Los escombros decorativos pueden ser locales, temporales o no colisionables.
- Evitar que fragmentos bloqueen permanentemente la pista, creen zonas explotables, provoquen lag o permitan obtener ventaja mediante colisiones inesperadas.
- La destruccion debe funcionar con disparos y explosiones, incluidas explosiones en cadena, sin aplicar el mismo dano varias veces por un solo evento.

**Pruebas obligatorias:** probar cada tipo de cobertura con disparos repetidos, disparos simultaneos y minas; verificar etapas de dano, colisiones, destruccion final y restauracion; y medir el rendimiento con varios objetos destruyendose a la vez.

**Criterio de cierre:** destruccion progresiva y visualmente convincente, dano consistente, sin duplicacion de eventos, bloqueos abusables ni caidas graves de rendimiento.

### Fase 5 - Biblioteca de sistemas reutilizables para futuros juegos

Objetivo: convertir las soluciones genericas desarrolladas en este proyecto en sistemas documentados que puedan recuperarse y adaptarse en otros juegos Roblox.

- Registrar cada sistema reutilizable en `docs/BIBLIOTECA_SISTEMAS_REUTILIZABLES.md` con nombre, version, proposito, ruta, dependencias, configuracion, forma de integracion, autoridad cliente/servidor, medidas anti-exploit, rendimiento, pruebas y limitaciones.
- Separar la logica generica de las reglas exclusivas de Francotirador. No copiar un sistema si depende de nombres, objetos o reglas especificas de este juego sin antes desacoplarlo.
- Cuando sea razonable, colocar los modulos compartidos en una carpeta clara como `src/ReplicatedStorage/Shared/` o el servicio apropiado, sin mover codigo existente hasta comprobar dependencias.
- Documentar los cambios de compatibilidad y aumentar la version del sistema cuando cambie su API o comportamiento.
- Para un futuro juego, la IA debe consultar esta biblioteca antes de crear desde cero una funcion que ya exista. Debe explicar que sistema puede reutilizarse y que adaptaciones necesita; no debe importarlo a ciegas.

**Ejemplo para registrar a futuro, NO implementado en este juego:** un sistema generico de zonas/volumenes que aplique modificadores al personaje. Por ejemplo, al entrar en agua, la velocidad del personaje disminuye; al salir, recupera su velocidad anterior sin borrar mejoras, penalizaciones ni efectos de otros sistemas. Este ejemplo sirve para disenar la biblioteca, no es una nueva mecanica solicitada para el mapa actual.

**Criterio de cierre:** existe una biblioteca consultable, cada sistema reutilizable tiene instrucciones suficientes para integrarlo en otro proyecto y se distingue claramente entre funciones implementadas, ejemplos y propuestas.

## Orden de trabajo y politica de versiones

Orden propuesto de entregas, partiendo de `v0.30.0`:

| Entrega | Version objetivo | Alcance |
|---|---|---|
| Fase 0 | Preparacion de `v0.30.0` | Respaldo, auditoria, changelog y biblioteca inicial |
| Fase 1 | `v0.31.0` | Apuntado de raton suave y preciso |
| Fase 2 | `v0.32.0` | Restauracion FIFO de coberturas y minas a 30 s |
| Fase 3 | `v0.33.0` | Renovacion visual VHS + dark fantasy |
| Fase 4 | `v0.34.0` | Destruccion progresiva de coberturas |
| Fase 5 | `v0.35.0` | Biblioteca y componentes reutilizables documentados |

Las versiones son objetivos de planificacion, no versiones ya publicadas. Ajustar el numero si una fase requiere dividirse, pero nunca marcar una version como terminada sin completar sus pruebas.

Reglas obligatorias para cada entrega:
1. Antes de editar, identificar el estado actual, los archivos implicados y las dependencias.
2. Trabajar en una sola fase a la vez. No mezclar cambios de fases posteriores para evitar depuracion confusa.
3. No eliminar controles, funciones ni compatibilidad movil que ya funcionen, salvo decision explicita y documentada.
4. Registrar en el changelog que cambio, por que, que archivos se tocaron, como se probo y que falta comprobar en un servidor publicado.
5. Ejecutar el flujo de validacion indicado abajo y probar en Roblox Studio. Una comprobacion de sintaxis no sustituye una prueba real.
6. Si una prueba falla, corregirla antes de avanzar. Si no se puede probar una condicion, dejarla marcada como pendiente; no afirmar que esta verificada.
7. Al terminar cada fase, entregar un resumen con: cambios realizados, archivos modificados, version, pruebas superadas/fallidas, riesgos y siguiente fase. Conservar un punto de restauracion de la version anterior.


## Estructura
- `src/` codigo fuente (Rojo/project layout).
  - `src/ReplicatedStorage/Config.luau` **configuracion unica**.
  - `src/ServerScriptService/` logica servidor (`WeaponService`, `RoleService`, `MapBuilder`, `CoverDestructionService`, `MineService`, `CoverGrabService`, `RestoreQueue`, `SpawnProtection`, `ScoreService`, `ScoreStore`, `MatchStats`, `PlayerCollisions`, `BuildMapOnStart`).
  - `src/StarterPlayer/StarterPlayerScripts/` cliente (`SniperClient`, `CoverDestructionClient`, `CoverGrabClient`, `ScoreClient`, `ScoreboardClient`, `ExplosionClient`, `TouchControls`, `InstructionsClient`).
- `build/Francotirador.rbxlx` place generado (abrir en Roblox Studio). El nombre del archivo es estable.
- `tools/` scripts PowerShell: generar/validar place y check Luau.
- `docs/` documentacion extendida, historial, `CHANGELOG.md` y `BIBLIOTECA_SISTEMAS_REUTILIZABLES.md`.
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
- Movil: menu Test > Device Simulator, elegir dispositivo y Play. Caminar con el joystick dibujado: pulsar teclas cambia el juego a modo teclado.
- Controles PC: click izq disparar, click der/Q mira (bloqueada como francotirador), T o 1/2/3 mira, R recargar, E agarrar cobertura, H instrucciones.

## Donde tocar que
- Balance/tiempos/alcances/minas/laser/limites torre: `Config.luau`.
- Disparo/entrega rifle/bloqueo torre/laser/sonido: `WeaponService.server.luau` + `SniperClient.client.luau`.
- Captura/relevo de rol: `RoleService.luau` (+ `Config.Capture/Role`).
- Puntos: `ScoreService.luau` + `ScoreClient.client.luau` (+ `Config.Score`). Guardado y ranking: `ScoreStore.luau`. Tableros: `MapBuilder.luau` (panel) + `ScoreboardClient.client.luau` (texto).
- Minas: reglas en `MineService.server.luau`; efectos, crateres, parpadeo y sacudida en `ExplosionClient.client.luau` (+ `Config.Mine`).
- Botones tactiles y ajustes de movil: `TouchControls.luau` (+ `Config.Mobile`); cada boton se crea en el script que lo usa.
- Texto de las instrucciones: `InstructionsClient.client.luau`; el escudo mientras se leen, en `SpawnProtection.luau`.
- Mapa/coberturas/zona captura: `MapBuilder.luau` (+ `Config.Map`).
- Destruccion/restauracion: `CoverDestructionService.luau`, `RestoreQueue.luau`, `MineService.server.luau`. Para el nuevo ciclo, revisar tambien los efectos visuales y las etapas de dano en cliente.

## Notas importantes
- `SniperLock.ConfineToTower` limita al area de `Config.Map.Sniper` (plataforma); si cambias la plataforma, revisa limites.
- El place embebe scripts; tras cambiar `src/` siempre regenerar/validar.
- `tools/check_luau.ps1` es heuristico (no compilador Luau real).
- Mas detalle: `docs/GUIA.md` (controles, config, arquitectura, troubleshooting).
