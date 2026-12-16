# Plan v0.25 - Torre, puntos, marcador y explosiones

Estado: fases 0 y 1 implementadas en v0.25.0 y probadas en Studio con 1 y 2 jugadores en v0.25.1 (personajes movidos por script; falta partida real: tactil y varios jugadores). Fase 2 implementada y probada en v0.26.0. Fase 3 implementada en v0.27.0 y probada con un almacen simulado; falta comprobar el guardado real con el juego publicado. Fase 4 implementada y probada en v0.28.0. Fase 5 preparada en v0.29.0 (informe de partida y hasta 30 personas por servidor); falta la partida real. Movil e instrucciones al empezar: v0.30.0, probado en el simulador de Studio; falta un telefono real.
Base revisada: v0.24.2. Revision hecha leyendo el codigo, sin Play-test en Studio.
Las referencias archivo:linea de la seccion 1 son de v0.24.2.
Todos los numeros van a `Config.luau` y son puntos de partida para probar.

## 1) Problemas encontrados en el codigo actual

| # | Gravedad | Problema | Donde |
|---|---|---|---|
| 1 | Critico | Comillas dobladas (`""Model""`, `""Humanoid""`): error de sintaxis. RoleService no carga y nadie recibe la franco. `check_luau.ps1` lo da por OK. | `RoleService.luau:102` y `:107` |
| 2 | Critico | El relevo no mueve al francotirador anterior. Como sigue en la zona, recupera el puesto en la siguiente revision (0.25 s) y los dos se lo quitan en bucle. | `RoleService.luau:158` y `:259` |
| 3 | Alto | El relevo no exige tocar al francotirador: basta con entrar en la zona, que con `ClaimRadius = 22` empieza 8 studs antes de acabar la rampa. | `RoleService.luau:240`, `:311` |
| 4 | Alto | Los 5 s de proteccion al reaparecer (D-05) estan en Config pero ningun script los usa. | `Config.luau:33` |
| 5 | Alto | Crateres y huecos no se limpian nunca: `MineReset` existe pero nadie lo llama. Cada explosion deja 58 piezas fijas. | `MineService.server.luau:726`, `:1289` |
| 6 | Medio | Las explosiones matan a traves de coberturas: solo se mide distancia. | `MineService.server.luau:1125` |
| 7 | Medio | Quien sigue corriendo casi nunca muere por una mina: en 1.2 s de mecha avanza 19 studs y recibe unos 42 de dano. | `Config.Mine.FuseTime` |
| 8 | Medio | El hueco en el piso casi no ocurre: pide 4 explosiones en el mismo punto, las minas reaparecen al azar y cada tramo admite un solo hueco. | `MineService.server.luau:487`, `:1171` |
| 9 | Medio | Todos los efectos de explosion se crean y animan en el servidor: 26 piezas temporales mas las 58 del crater. Se ven a tirones y cargan la red. | `MineService.server.luau:968` |
| 10 | Medio | Nadie queda registrado como autor de una explosion: no se podrian dar puntos por matar con una mina. | `MineService.server.luau:1229` |
| 11 | Bajo | Al cambiar de francotirador no se rellena el cargador. | `WeaponService.server.luau:815` |
| 12 | Bajo | `CoverDestructionClient` se genera como LocalScript pero `SniperClient` hace `require`: aviso en Output en cada entrada. | `generar_place.ps1:89` |

## 2) Reglas propuestas

### Torre y relevo
1. Puesto vacio: el primero que pisa la plataforma recibe la franco con 8/8 balas.
2. El francotirador se mueve por la plataforma, pero no puede salir de ella.
3. Solo pierde el puesto si otro corredor lo toca (distancia entre ambos <= 6 studs, los dos sobre la plataforma, decidido por el servidor).
4. Al tocarlo: el nuevo recibe la franco y el anterior reaparece en la salida, sin franco y con 5 s de proteccion.
5. El nuevo francotirador tiene 3 s en los que no se le puede relevar (evita cambios dobles si llegan varios juntos).
6. Si se desconecta, reinicia su personaje o pasa 45 s sin disparar habiendo corredores, el puesto queda libre. En los dos ultimos casos vuelve a la salida.
7. En cada relevo se reparan minas, crateres, huecos y coberturas. Los demas corredores conservan su posicion.

### Puntos
| Rol | Accion | Puntos |
|---|---|---|
| Corredor | Cada 100 studs alcanzados (100, 200, 300 y 400), una vez por vida | 10 |
| Corredor | Tocar al francotirador y quitarle el puesto | 100 |
| Corredor | Ocupar el puesto vacio | 25 |
| Francotirador | Eliminar a un corredor | 5 + 5 por cada 100 studs que llevaba avanzados (5 a 30) |
| Francotirador | Extra si lo elimina detonando una mina | 10 |
| Francotirador | Racha de 3 / 5 / 10 eliminaciones sin perder el puesto | 15 / 30 / 75 |

- Ejemplo: una carrera completa con relevo vale 140. Eliminar a 8 corredores a media pista vale 120, mas rachas.
- Que la eliminacion valga mas cuanto mas avanzo la victima quita interes a disparar a la salida.
- Morir no resta puntos.
- Con un solo jugador en el servidor no se ganan puntos.
- Solo el servidor suma puntos; ningun RemoteEvent del cliente puede pedirlos.

### Marcador
- `leaderstats` (lista de jugadores de Roblox): `Puntos` de la partida y `Relevos`.
- Dos tableros grandes en la salida, uno a cada lado de la pista y girados hacia el punto de aparicion, para verlos nada mas entrar:
  - izquierda: top 10 de la partida y quien es el francotirador;
  - derecha: top 10 historico.
- Cada jugador ve ademas su propia fila resaltada ("TU: puesto 4 - 250 pts"), aunque no este en el top.
- En pantalla: puntos actuales y aviso corto al ganar ("+100 RELEVO").
- El total historico se guarda con DataStore. Solo funciona con el juego publicado en Roblox; sin eso se juega igual, pero no se guarda.

### Explosiones
1. El servidor solo decide: dano, coberturas, huecos y autor. Envia un unico evento con la posicion.
2. Cada cliente dibuja: destello, bola de fuego, onda expansiva a ras de suelo, humo, chispas y trozos de concreto, reutilizando piezas.
3. Sacudida de camara y volumen segun distancia; la sacudida se reduce con la mira puesta.
4. Empuje a los jugadores que sobreviven.
5. Cubrirse funciona: una cobertura en medio reduce el dano un 70 %.
6. Reaccion en cadena: una mina detona a otras a menos de 24 studs, con 0.15 s de retraso.
7. Mecha de 0.8 s: seguir corriendo deja de ser casi gratis, pero se puede escapar.
8. Maximo 12 crateres; los mas viejos se desvanecen.
9. Hueco a partir de 2 explosiones en la misma zona de 12 studs, con varios huecos posibles por tramo.

## 3) Ejecucion paso a paso

Cada fase termina en un commit y se puede jugar por separado. En todas: check, generar, validar y Play-test.

### Fase 0 - Reparar la base
1. Corregir `RoleService.luau` y quitar la copia duplicada de `getPlayerFromHit`.
2. Hacer que `check_luau.ps1` detecte dos textos o nombres seguidos sin operador.
3. Corregir el tipo de `CoverDestructionClient` en `generar_place.ps1` y `validar_place.ps1`.

Listo cuando: con 1 jugador, llegar arriba entrega la franco y Output no muestra avisos.

### Fase 1 - Torre y relevo
1. `Config.Role`: `TouchDistance`, `ReliefGrace`, `AfkTimeout`.
2. `RoleService`: una sola revision por posicion cada 0.1 s para tomar el puesto y relevar (sin `Touched`).
3. Al relevar: quitar franco, `LoadCharacterAsync` del anterior (lo lleva a la salida y limpia camara y mira) y cargador lleno para el nuevo.
4. Si el francotirador muere o esta AFK: liberar el puesto en vez de devolverlo a la torre.
5. Muros invisibles en el borde de la plataforma, creados solo en el cliente del francotirador, para que no haya tirones. El limite del servidor se mantiene como seguridad.
6. Proteccion de 5 s: escudo visible, y comprobarla antes de aplicar dano en `WeaponService` y `MineService`.
7. Reparar el mapa en cada relevo con `ClearDebris`, `resetCovers` y `MineReset`. Saltar las coberturas que aparecerian encima de un jugador.

Listo cuando: con 2 y 3 clientes el relevo ocurre una sola vez, el anterior aparece en la salida y nadie sale de la torre.

### Fase 2 - Puntos
1. `Config.Score` con la tabla de arriba.
2. Nuevo `ScoreService.luau`: `leaderstats`, `award(player, motivo, cantidad)`, rachas y progreso por vida.
3. Conectar eliminaciones (`WeaponService`), minas con autor (`MineService`) y relevos (`RoleService`).
4. Nuevo `ScoreClient.client.luau`: puntos y avisos en pantalla.
5. Anadir los archivos nuevos a `default.project.json`, `generar_place.ps1` y `validar_place.ps1`.

Listo cuando: cada accion de la tabla suma lo indicado, una sola vez.

### Fase 3 - Marcador y guardado
1. Construir los dos tableros en `MapBuilder` con posicion y tamano en `Config`.
2. Actualizarlos al cambiar puntos, como maximo una vez por segundo.
3. Guardado con `IncrementAsync` (suma, no sobrescribe) al salir, cada 2 minutos y al cerrar el servidor, con reintentos. Una carga fallida no puede pisar el total.
4. Ranking historico con `OrderedDataStore`, refrescado cada minuto.

Listo cuando: un jugador nuevo ve ambos tableros al aparecer y su total sigue ahi al volver a entrar.

### Fase 4 - Explosiones
1. (Hecho en la fase 2) Autor en `armMine`; falta pasarlo a las minas que detonen en cadena.
2. Evento unico `MineExploded` y nuevo `ExplosionClient`; quitar los efectos del servidor.
3. Empuje, proteccion por cobertura y reaccion en cadena.
4. Limite de crateres y nueva regla de huecos.
5. Pasar el parpadeo de las minas al cliente.

Listo cuando: 5 minas en cadena no producen tirones y tras 10 minutos el numero de piezas se mantiene estable.

### Fase 5 - Balance
Objetivo del juego: mas de 20 personas por servidor (decision del usuario, 2026-12-16). Jugar con 20 a 30 personas y leer en el informe de MatchStats tiempo hasta el relevo, puntos por minuto de cada rol y muertes antes de llegar.
Objetivo: un relevo cada 1 a 3 minutos y puntos por minuto parecidos en ambos roles.
Si el francotirador domina, ajustar en este orden: `FireRate`, separacion de coberturas en el tramo medio, recarga.

## 4) Sugerencias adicionales
- Aviso grande "RECARGANDO" para todos los corredores: es su ventana para avanzar y hoy solo la ve el francotirador.
- Barra lateral con la posicion de cada corredor en la pista.
- (Hecho en v0.30.0) Controles tactiles: arrastrar coberturas dependia de la tecla E.
- Que los puntos compren solo apariencia (rifle, estela, efecto de explosion), nunca ventaja.
- Limite opcional de permanencia (por ejemplo 3 minutos) si en las pruebas alguien acapara la torre. No esta en el plan base porque contradice la regla de "solo sale si lo tocan".
