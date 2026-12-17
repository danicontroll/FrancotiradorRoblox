# Biblioteca de sistemas reutilizables - Roblox

## Proposito

Este documento es el catalogo de mecanicas y sistemas genericos que se pueden adaptar a futuros juegos Roblox. La IA debe consultarlo antes de volver a desarrollar una funcion equivalente.

**Regla:** esta biblioteca documenta sistemas reutilizables, no significa que todos esten implementados. Cada entrada debe indicar claramente su estado: `IDEA`, `EN DESARROLLO`, `IMPLEMENTADO`, `VALIDADO` o `DEPRECADO`.

## Como registrar un sistema

Crear una entrada con esta plantilla:

### [ID] Nombre del sistema

- **Estado:** IDEA / EN DESARROLLO / IMPLEMENTADO / VALIDADO / DEPRECADO
- **Version del sistema:** v1.0.0
- **Proyecto de origen:** nombre del juego
- **Proposito:** que problema resuelve.
- **Ruta del codigo:** archivos o modulos concretos.
- **Dependencias:** servicios, modulos, objetos y eventos que necesita.
- **Configuracion:** opciones editables y valores por defecto; evitar numeros hardcodeados.
- **API/integracion:** como inicializarlo, que datos recibe y que devuelve o eventos emite.
- **Autoridad y seguridad:** que valida el servidor, que hace el cliente y como se evitan exploits.
- **Rendimiento:** limites de frecuencia, memoria, fisica, replicacion y numero esperado de jugadores/objetos.
- **Compatibilidad:** PC, movil, tableta, mando y versiones de otros sistemas.
- **Pruebas:** pasos reproducibles y resultados conocidos.
- **Limitaciones:** casos no cubiertos o problemas conocidos.
- **Como adaptarlo:** pasos para integrarlo en otro juego sin arrastrar dependencias innecesarias.
- **Historial:** cambios de version y razones.

## Catalogo

### ZONE-001 - Modificadores por zonas y volumenes

- **Estado:** IDEA (ejemplo para futuros proyectos; no implementado en Francotirador).
- **Version del sistema:** aun sin version.
- **Proyecto de origen:** ejemplo conceptual.
- **Proposito:** aplicar efectos temporales a un personaje cuando entra en una zona y retirarlos cuando sale.
- **Ejemplo de comportamiento:** al entrar en agua, reducir la velocidad de movimiento; al salir, quitar solo el modificador del agua.
- **Regla tecnica importante:** no guardar una velocidad reducida fija y luego restaurar una velocidad por defecto a ciegas. El sistema debe conservar la velocidad base y combinar los modificadores activos para no borrar mejoras, penalizaciones u otros efectos simultaneos.
- **Seguridad prevista:** el servidor debe validar la entrada/salida de zonas y aplicar los cambios que afecten al gameplay. El cliente puede mostrar efectos visuales/sonoros, pero no decidir la velocidad real.
- **Pendiente:** definir API, prioridades entre modificadores, apilamiento, zonas superpuestas, limpieza al morir/desconectarse y pruebas de exploit antes de implementarlo.

## Sistemas del proyecto Francotirador que se pueden evaluar para reutilizar

Estas entradas son candidatos a documentar despues de auditar el codigo y comprobar que estan suficientemente desacoplados. No asumir que ya son modulos genericos:

- Cola FIFO de restauracion de objetos (`RestoreQueue`).
- Destruccion progresiva de objetos (`CoverDestructionService`).
- Sistema de minas y explosiones en cadena (`MineService`).
- Proteccion temporal al reaparecer (`SpawnProtection`).
- Sistema de puntuacion y rachas (`ScoreService`).
- Colisiones entre jugadores (`PlayerCollisions`).
- Estadisticas de partida (`MatchStats`).

## Politica de versiones

- `MAJOR` (por ejemplo, v2.0.0): cambio incompatible de API o comportamiento que obliga a adaptar los juegos que lo usan.
- `MINOR` (por ejemplo, v1.1.0): nueva capacidad compatible.
- `PATCH` (por ejemplo, v1.0.1): correccion compatible sin cambiar la API publica.
- No marcar como `VALIDADO` hasta probarlo en Roblox Studio y documentar los resultados.
- Antes de copiar a otro juego, revisar dependencias, seguridad, rendimiento y compatibilidad; adaptar primero y probar despues.
- Si se modifica un sistema dentro de un proyecto, actualizar esta biblioteca y `docs/CHANGELOG.md` en el mismo cambio.

## Regla para la IA en proyectos futuros

1. Leer esta biblioteca y buscar sistemas relacionados con el requisito nuevo.
2. Informar que entrada existe, su estado, version, dependencias y adaptaciones necesarias.
3. Reutilizar un sistema `VALIDADO` solo despues de verificar que encaja con el nuevo proyecto.
4. Si solo existe una `IDEA`, no presentarla como codigo listo para usar: disenar e implementar primero.
5. Registrar todo sistema nuevo que demuestre ser generico y util, incluyendo sus pruebas y limitaciones.
