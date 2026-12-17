--[[
	Config.luau
	ModuleScript que debe vivir en ReplicatedStorage con el nombre exacto "Config".

	FUENTE UNICA DE VERDAD (Documento Maestro, seccion 6).
	Ningun sistema debe escribir numeros a mano: todo se lee de aqui.

	Los valores marcados APROBADO vienen de D-01 a D-09.
	Los marcados PROPUESTA son puntos de partida para probar, no verdades.
]]

local Config = {}

Config.Version = "0.31.0"


----------------------------------------------------------------------
-- SERVIDOR
----------------------------------------------------------------------
Config.Server = {
	-- Personas por servidor. generar_place.ps1 lo escribe en el place.
	MaxPlayers = 30,
	MinPlayers = 1, -- D-10 (a confirmar): con 1 jugador ya se juega
}


----------------------------------------------------------------------
-- COMBATE Y RONDAS
----------------------------------------------------------------------
Config.Combat = {
	MagazineSize = 8, -- D-07  APROBADO
	ReloadTime = 5, -- CAMBIO DEL USUARIO (sustituye los 4 s de D-08)
	OneShotKill = true, -- D-09  APROBADO (un impacto elimina)
	RespawnInvulnerability = 5, -- D-05  APROBADO (segundos)
	FireRate = 1.2, -- P-02  PROPUESTA (segundos entre disparos)
	RoundDuration = 120, -- P-01  PROPUESTA (segundos maximos de ronda)
}


----------------------------------------------------------------------
-- DESTRUCCION PROGRESIVA DE COBERTURAS (v2)
----------------------------------------------------------------------
-- Cada cobertura se divide en celdas. Cada impacto dana las celdas
-- cercanas al punto real de impacto; las celdas destruidas desaparecen
-- y dejan huecos acumulativos. El servidor decide la estructura y envia
-- un evento compacto; los clientes generan arena y polvo con presupuesto.
Config.Destruction = {
	Enabled = true,

	RemoteName = "CoverImpact",

	-- Celdas por tipo de cobertura.
	Cells = {
		Crate = {
			-- 2x2x2: los disparos abren primero la cara delantera y luego
			-- el interior de la caja.
			Divisions = Vector3.new(2, 2, 2),
			CellHealth = 100,
			Color = Color3.fromRGB(142, 100, 62),
			Material = Enum.Material.WoodPlanks,
			DamageTint = Color3.fromRGB(100, 72, 46),
			DustColor = Color3.fromRGB(190, 160, 120),
			GrainsPerHit = 10,
			DustPerHit = 5,
		},
		LowWall = {
			-- 5x2x1: cinco columnas. El centro se desmorona primero y
			-- los laterales siguen en pie hasta recibir fuego.
			Divisions = Vector3.new(5, 2, 1),
			CellHealth = 150,
			Color = Color3.fromRGB(108, 112, 122),
			Material = Enum.Material.Concrete,
			DamageTint = Color3.fromRGB(84, 86, 92),
			DustColor = Color3.fromRGB(205, 203, 196),
			GrainsPerHit = 12,
			DustPerHit = 6,
		},
		Barrel = {
			-- 1x2x2: cuatro segmentos verticales, como un barril cortado
			-- en cuartos. Un par de disparos lo deshacen.
			Divisions = Vector3.new(1, 2, 2),
			CellHealth = 70,
			Color = Color3.fromRGB(64, 84, 112),
			Material = Enum.Material.CorrodedMetal,
			DamageTint = Color3.fromRGB(56, 52, 48),
			DustColor = Color3.fromRGB(190, 158, 122),
			GrainsPerHit = 9,
			DustPerHit = 5,
		},
	},

	-- Dano localizado alrededor del impacto.
	-- DirectHitFactor: la celda que el rayo toca recibe el 100% aunque su
	-- centro este algo lejos del punto de impacto; las vecinas caen por
	-- distancia. Sin esto, disparar a una esquina repartia el dano entre
	-- cuatro celdas y la cobertura se rompia "por bloques" poco creibles.
	DamageRadius = 4.2,
	DamageFalloff = 0.6,
	DirectHitFactor = 1,

	-- Tres etapas visuales ANTES de destruir la celda. Se elige la etapa
	-- por fraccion de vida restante (de mayor a menor). Tint mezcla el
	-- color base con DamageTint; Shrink encoge la celda unos milimetros
	-- para que se vean fisuras sin abrir huecos grandes.
	Stages = {
		{ MinRemaining = 0.67, Tint = 0.28, Shrink = 1, DustBoost = 0 },
		{ MinRemaining = 0.34, Tint = 0.62, Shrink = 0.985, DustBoost = 1 },
		{ MinRemaining = 0, Tint = 1, Shrink = 0.95, DustBoost = 2 },
	},

	-- Colapso progresivo: cuando queda poca integridad, las celdas se
	-- desprenden por pasos pequenos en vez de desaparecer todas a la vez.
	Collapse = {
		AtRemainingFraction = 0.22,
		CellsPerStep = 2,
		StepInterval = 0.16,
		-- Velocidad inicial de la celda al desprenderse (studs/s).
		FallVelocity = 5,
		Spin = 7,
	},

	-- Escombros fisicos del servidor. Se conservan hasta el final de la
	-- ronda (Lifetime = 0), pero nunca por encima de MaxActive: si se
	-- supera el presupuesto, las piezas mas viejas se desvanecen.
	--
	-- SizeFactor reduce la pieza respecto a la celda original: asi los
	-- escombros se leen como trozos y no como bloques gigantes. Density
	-- baja (0.35) los hace ligeros para que no se sientan como piedras.
	Debris = {
		Enabled = true,
		FolderName = "EscombrosServidor",
		MaxActive = 80,
		Lifetime = 0,
		FadeTime = 0.6,
		SizeFactor = 0.55,
		MinSize = 0.3,
		MaxSize = 2.2,
		Density = 0.35,
		Friction = 0.85,
		Elasticity = 0.05,
		VelocityMin = 2.5,
		VelocityMax = 6.5,
		UpVelocity = 2.5,
		AngularMin = 2,
		AngularMax = 6,
		CanCollide = true,
	},

	-- Presupuesto de efectos por cliente (astillas finas y polvo).
	MaxActiveGrains = 180,
	MaxActiveDust = 56,
	GrainLifetime = 1.4,
	GrainFadeTime = 0.35,
	DustLifetime = 1.1,
	GrainMinSize = 0.06,
	GrainMaxSize = 0.2,
	GrainSpeedMin = 3,
	GrainSpeedMax = 11,
	GrainCollideRatio = 0.15,
	-- Astillas por celda destruida, repartidas por su volumen. Se limita
	-- para que un colapso completo no sature el cliente.
	ShardsPerCell = 6,
	ShardMaxPerCell = 10,
	-- Tamano de las astillas: se parte del lado mas pequeno de la celda,
	-- se multiplica por ShardBaseSizeFactor y luego por ShardScale. Los
	-- topes evitan astillas gigantes en celdas grandes o invisibles en
	-- celdas pequenas.
	ShardBaseSizeFactor = 0.075,
	ShardMinBase = 0.05,
	ShardMaxBase = 0.3,
	ShardScale = 0.7,
	DustSize = 0.9,
	DustSpeed = 4,
	DustTransparency = 0.5,
	DustTexture = "rbxasset://textures/particles/smoke_main.dds",

	-- Compatibilidad con coberturas antiguas de una sola pieza.
	LegacyShotsToBreak = {
		Crate = 4,
		LowWall = 6,
		Barrel = 2,
	},
}


----------------------------------------------------------------------
-- RESTAURACION DE COBERTURAS Y MINAS
----------------------------------------------------------------------
-- Coberturas y minas comparten una cola global FIFO: cada objeto vuelve
-- a aparecer en el mismo orden en que fue destruido. Una cobertura que
-- recibe dano vuelve a su estado inicial pasado CoverDelay desde el
-- PRIMER golpe. Si llega a destruirse, el contador se reinicia en ese
-- momento y se mueve al final de la cola, para que este ausente los 2
-- minutos completos. Las minas usan Mine.RespawnTime y tambien respetan
-- el orden de destruccion.
Config.Restore = {
	Enabled = true,
	CoverDelay = 120, -- segundos (2 minutos)
	Interval = 0.4, -- pausa entre dos reapariciones (orden visible)
	Retry = 2, -- reintento si el objeto no se puede restaurar aun
}


----------------------------------------------------------------------
-- CORREDOR
----------------------------------------------------------------------
Config.Runner = {
	WalkSpeed = 16, -- PROPUESTA (valor base de Roblox)
	CameraDistance = 12, -- distancia de la camara al aparecer en la salida
	CollideWithPlayers = false, -- true = los personajes se estorban entre si
}


----------------------------------------------------------------------
-- CAPTURA (P-04)
----------------------------------------------------------------------
-- La zona es la huella de la plataforma. Pisarla solo da el puesto si esta
-- vacio; si hay francotirador, hay que tocarlo (Config.Role.TouchDistance).
Config.Capture = {
	ClaimOnTouch = true, -- D-10: pisar la plataforma toma el puesto vacio
	AllowReliefTouch = true, -- D-02: tocar al francotirador le quita el puesto
	ClaimCheckInterval = 0.1, -- cada cuanto comprueba el servidor (segundos)
	ZoneMargin = 0, -- studs extra alrededor de la plataforma
	ClaimVerticalTolerance = 4, -- studs extra por encima y por debajo
}


----------------------------------------------------------------------
-- PUESTO DEL FRANCOTIRADOR (D-10) Y RELEVO (D-02)
----------------------------------------------------------------------
Config.Role = {
	-- Distancia entre los dos personajes que cuenta como "tocar". Se mide
	-- entre sus centros: 6 studs equivale a estar a un paso.
	TouchDistance = 6,
	-- Segundos en los que el nuevo francotirador no puede ser relevado.
	-- Evita cambios dobles si llegan varios corredores juntos.
	ReliefGrace = 3,
	-- Con mucha gente arriba, 3 s harian que el puesto cambiara sin parar:
	-- se suma GracePerPlayer por cada persona a partir de GraceFreePlayers.
	-- Con 30 personas son 9.6 s.
	GraceFreePlayers = 8,
	GracePerPlayer = 0.3,
	-- Minimo de segundos entre dos reparaciones completas de la pista.
	-- Rehacerla en cada cambio seria caro y cambiaria el suelo a todos.
	RepairInterval = 20,
	-- Segundos sin disparar (habiendo rivales) para perder el puesto, y con
	-- cuanta antelacion se avisa. AfkTimeout = 0 lo desactiva.
	AfkTimeout = 45,
	AfkWarning = 10,

	-- Segundos que se muestra el aviso "FRANCOTIRADOR: [nombre]".
	AnnounceDuration = 4,
}


----------------------------------------------------------------------
-- PUNTOS
----------------------------------------------------------------------
-- Los suma solo el servidor (ScoreService). Morir no resta.
Config.Score = {
	MinPlayers = 2, -- con menos jugadores no se ganan puntos
	CheckInterval = 0.2, -- cada cuanto se mide el avance (segundos)

	-- Corredor
	StepLength = 100, -- studs de cada tramo
	StepPoints = 10, -- por tramo alcanzado, una vez por vida
	ReliefPoints = 100, -- tocar al francotirador y quitarle el puesto
	EmptyPostPoints = 25, -- ocupar el puesto vacio

	-- Francotirador: KillPoints + KillPointsPerStep por cada tramo que
	-- llevaba avanzado la victima (de 5 a 30).
	KillPoints = 5,
	KillPointsPerStep = 5,
	MineKillBonus = 10, -- extra si la elimino detonando una mina
	-- Eliminaciones seguidas sin perder el puesto.
	Streaks = {
		{ Kills = 3, Points = 15 },
		{ Kills = 5, Points = 30 },
		{ Kills = 10, Points = 75 },
	},

	-- Aviso en pantalla
	NoticeDuration = 2.5, -- segundos que dura cada "+10 ..."
	MaxNotices = 4, -- avisos a la vez; el mas viejo deja sitio

	-- Total historico (ScoreStore). Solo funciona con el juego publicado.
	Save = {
		Enabled = true,
		-- Cambiar el nombre empieza un ranking nuevo desde cero.
		StoreName = "PuntosTotales_v1",
		AutosaveInterval = 120, -- segundos; tambien se guarda al salir
		Retries = 3, -- intentos por llamada
		RetryDelay = 2, -- segundos entre intentos
		CloseTimeout = 25, -- espera maxima al cerrarse el servidor
		RankingInterval = 60, -- cada cuanto se relee el ranking (segundos)
		RankingSize = 100, -- puestos que se leen (maximo de Roblox: 100)
		BoardRows = 10, -- filas de cada tablero
	},
}


----------------------------------------------------------------------
-- INFORME DE PARTIDA (MatchStats)
----------------------------------------------------------------------
-- Datos para ajustar el equilibrio. Se leen en Output o, con el juego
-- publicado, en F9 > Log > Server.
Config.Stats = {
	Enabled = true,
	ReportInterval = 300, -- segundos entre informes
	ZoneLength = 50, -- studs de cada tramo al contar muertes
	TargetTenureMin = 60, -- objetivo: un francotirador dura de 1 a 3 min
	TargetTenureMax = 180,
}


----------------------------------------------------------------------
-- ARMA DEL FRANCOTIRADOR
----------------------------------------------------------------------
-- El rifle lo asigna RoleService al primero que toma el puesto.
--
-- MIRAS: cada una cambia el zoom y el ALCANCE MAXIMO del disparo.
-- El alcance importa: desde el puesto (z ~ 590) hasta la salida (z = 10)
-- hay ~580 studs. Con la mira 4x no se llega; con la 12x si.
Config.Weapon = {
	ToolName = "RifleFrancotirador",
	Damage = 100, -- dano a humanoides si OneShotKill esta desactivado
	CoverDamage = 55, -- dano por disparo a las celdas de cobertura
	AutoReload = true, -- al vaciar el cargador, recarga sola
	DefaultScope = 2, -- mira con la que aparece el rifle

	Scopes = {
		{
			Name = "Mira 4x",
			Zoom = 42, -- FieldOfView de la camara (menos = mas zoom)
			Range = 300, -- studs maximos del raycast
			Reticle = "Duplex",
		},
		{
			Name = "Mira 8x",
			Zoom = 22,
			Range = 520,
			Reticle = "MilDot",
		},
		{
			Name = "Mira 12x",
			Zoom = 10,
			Range = 800,
			Reticle = "Cross",
		},
	},

	-- Apuntado con raton. La sensibilidad de los ajustes de Roblox de cada
	-- jugador se sigue aplicando; esto la multiplica. En movil manda
	-- Config.Mobile.AimSensitivity.
	Aim = {
		MouseSensitivity = 1, -- con el rifle y sin la mira (1 = la de Roblox)
		-- Con la mira. 1 = la imagen se mueve en pantalla lo mismo que sin
		-- zoom, en las tres miras. Mas bajo = mas preciso y mas lento.
		ScopeSensitivity = 0.5,
		-- Segundos en los que se reparte cada paso del raton. 0 = sin
		-- suavizado; por encima de 0.05 la mira ya se siente pesada.
		Smoothing = 0.02,
		MaxPitch = 80, -- grados hacia arriba o hacia abajo
		ShotKick = 0.08, -- parte del zoom que se abre un instante al disparar
		MinTargetDistance = 8, -- studs: mas cerca no se usa como objetivo
	},

	-- El rifle del puesto es un objeto unico: lo asigna RoleService
	-- (D-10) al primero que llega. No hay recogida con reaparicion.

	-- Efectos (solo cosmeticos)
	-- Trazadora en dos capas: un nucleo brillante y fino y un halo mas
	-- ancho y semitransparente. Hace visible el recorrido de la bala sin
	-- crear muchas piezas.
	Tracer = {
		Lifetime = 0.18,
		Width = 0.16,
		Color = Color3.fromRGB(255, 236, 160),
		GlowWidth = 0.6,
		GlowColor = Color3.fromRGB(255, 208, 110),
		GlowTransparency = 0.6,
		-- Destello breve en el objeto golpeado: hace que el impacto se
		-- note aunque la celda no llegue a romperse.
		ImpactSize = 1.3,
		ImpactLifetime = 0.16,
		ImpactColor = Color3.fromRGB(255, 214, 128),
		-- El destello crece y se desvanece durante su vida.
		FlashExpand = 1.8,
	},
	MuzzleFlash = {
		Lifetime = 0.08,
		Size = 1.1,
		Color = Color3.fromRGB(255, 220, 120),
	},

	-- Punto de salida del canon respecto al Handle (studs). Lo usan la
	-- trazadora del disparo y el laser de apuntado.
	MuzzleOffset = 4.2,

	-- Segundos que se recuerdan las teclas al tomar el puesto (PC).
	ControlsHintTime = 8,

	-- Puesto de francotirador: al recibir el rifle queda en mira, puede
	-- moverse SOLO dentro del espacio de la torre/plataforma y no puede
	-- bajar a la pista principal. El rifle y su animacion siguen visibles.
	SniperLock = {
		Enabled = true,
		ForceScope = true, -- el cliente no puede salir de la vista de mira
		BlockUnscopeInput = true, -- ignora clic derecho / Q para desapuntar
		KeepRifleVisible = true, -- el modelo y la recarga se ven en la mira
		-- Por defecto la mira ARRANCA hacia la pista, pero el jugador puede
		-- mover el raton libremente. Pon LockAimToTrack = true para dejarla
		-- congelada apuntando siempre al campo.
		InitialAimToTrack = true,
		LockAimToTrack = false,
		AimX = 0, -- punto al que mira dentro de la pista
		AimY = 2, -- altura sobre el suelo del punto mirado
		AimZFraction = 0.5, -- mitad de Map.TrackLength (0 = salida, 1 = puesto)
		HeadFallbackHeight = 3.5, -- si no hay Head, altura sobre el root
		CameraPriorityOffset = 100, -- se aplica despues del script de camara
		FaceTrack = false, -- no forzar giro: el jugador apunta con el raton
		WalkSpeed = 16,
		JumpPower = 0,
		AutoRotate = false,
		AnchorRoot = false, -- puede moverse dentro de la torre
		DisableRunningState = false, -- conserva animaciones normales
		-- Limite de movimiento: solo la plataforma de la torre.
		ConfineToTower = true,
		TowerPadding = 1.2, -- margen interior para no quedar clavado en borde
		TowerMinYDrop = 10, -- si cae por debajo de la plataforma, se repone
		-- Muros invisibles que solo existen en el cliente del francotirador:
		-- lo frenan en el borde sin tirones. El servidor sigue limitando la
		-- posicion como seguridad.
		WallHeight = 24,
		WallThickness = 2,
		ReapplyInterval = 0.1, -- revision frecuente para que no se escape
	},

	-- Laser de apuntado visible para TODOS los jugadores. El cliente solo
	-- envia hacia donde mira; el servidor hace el raycast y mueve una pieza
	-- Neon replicada, asi el haz se detiene en paredes y coberturas.
	Laser = {
		Enabled = true,
		OnlyWhenScoped = false, -- true = solo con la mira puesta
		-- 0 = enviar un paquete por frame (tiempo real, el haz sigue al
		-- raton/mira sin saltos). Mayor que 0 = segundos entre envios.
		UpdateRate = 0,
		-- Techo de seguridad del servidor aunque el cliente envie cada
		-- frame. 120 = como maximo 120 paquetes por segundo.
		MaxPacketsPerSecond = 120,
		Timeout = 0.35, -- sin paquetes, el laser se oculta solo
		Color = Color3.fromRGB(255, 64, 64),
		Transparency = 0.35,
		Thickness = 0.08,
		DotEnabled = true, -- punto brillante en el impacto
		DotColor = Color3.fromRGB(255, 90, 90),
		DotTransparency = 0.15,
		DotSize = 0.45,
		-- Tope para el francotirador: parte del alto de la pantalla.
		DotScreenSize = 0.008,
	},

	-- Sonido del disparo. Se reproduce en el servidor desde el Handle del
	-- rifle, asi todos los jugadores lo oyen en 3D y en el mismo momento.
	-- ShotId es un audio publico del Creator Store (verificado accesible).
	-- Si algun dia falla, basta con cambiar este ID por otro publico.
	Sound = {
		Enabled = true,
		ShotId = "rbxassetid://9114727096",
		Volume = 1,
		PlaybackSpeed = 0.85,
		RollOffMinDistance = 25,
		RollOffMaxDistance = 1000,
		RollOffMode = Enum.RollOffMode.InverseTapered,
	},

	-- Animacion de recarga (solo cliente, no requiere assets subidos).
	-- El rifle baja y se inclina, el cargador sale y vuelve a entrar, y el
	-- HUD muestra una barra de progreso. Las fracciones son 0-1 dentro del
	-- tiempo total de recarga (Combat.ReloadTime).
	ReloadAnimation = {
		Enabled = true,
		-- Al recargar se sale de la mira para que se vea el arma; al
		-- terminar se vuelve a la mira si el jugador estaba apuntando.
		UnscopeOnReload = true,
		LowerEnd = 0.16,
		MagOutStart = 0.18,
		MagOutEnd = 0.36,
		MagInStart = 0.55,
		MagInEnd = 0.72,
		RaiseStart = 0.78,
		RaiseEnd = 0.96,
		-- Pose maxima respecto al agarre original: desplazamiento en studs
		-- y rotacion en grados (X, Y, Z).
		Offset = Vector3.new(0.12, -0.55, 0.35),
		Rotation = Vector3.new(-20, 18, 45),
		-- Vibracion breve al meter el cargador.
		ShakeIntensity = 0.035,
		ShakeSpeed = 14,
		-- Pieza del rifle que se separa visualmente del arma.
		MagazinePart = "Cargador",
		MagazineDrop = 1.15,
		MagazineTilt = 18,
		-- Interaccion del cuerpo en tercera persona. Los angulos van en
		-- grados y se aplican respecto al personaje (no al hueso): X inclina
		-- adelante/atras, Y gira y Z abre/cierra el brazo. La mano izquierda
		-- va al cargador y vuelve con LeftReach/LeftReturn.
		Body = {
			Enabled = true,
			RightShoulder = Vector3.new(-8, 0, -6),
			RightElbow = Vector3.new(10, 0, 0),
			LeftShoulder = Vector3.new(52, 0, 34),
			LeftElbow = Vector3.new(72, 0, 12),
			Waist = Vector3.new(-5, 4, 0),
			Neck = Vector3.new(-10, 0, 0),
			LeftReachStart = 0.10,
			LeftReachEnd = 0.38,
			LeftReturnStart = 0.62,
			LeftReturnEnd = 0.90,
		},
	},

	-- Si el rifle se ve mal en la mano, gira aqui (grados): X, Y, Z.
	GripRotation = Vector3.new(0, 0, 0),
	GripOffset = Vector3.new(0, 0, 0),

	Colors = {
		Body = Color3.fromRGB(34, 36, 40),
		Metal = Color3.fromRGB(58, 62, 70),
		Accent = Color3.fromRGB(198, 158, 72),
		Reticle = Color3.fromRGB(240, 240, 240),
	},

	Testing = {
		-- true = el rifle aparece equipado al reaparecer (para probar
		-- rapido sin correr los 500 studs). false = no se entrega al
		-- aparecer; se obtiene llegando a la zona de captura del puesto.
		GiveOnSpawn = false,
	},
}


----------------------------------------------------------------------
-- MAPA (P-03, P-06)
----------------------------------------------------------------------
Config.Map = {
	Seed = 2026, -- semilla del generador de coberturas (mismo mapa siempre)
	RemoveDefaultBaseplate = true, -- borra Baseplate y SpawnLocation por defecto

	TrackLength = 500, -- P-03  PROPUESTA (studs)
	TrackWidth = 60, -- ancho total; 3 carriles visuales de 20
	FloorThickness = 2,
	RailHeight = 4,
	RailColor = Color3.fromRGB(72, 76, 84),
	RampColor = Color3.fromRGB(96, 100, 110),
	PlatformColor = Color3.fromRGB(78, 82, 92),

	-- Plataforma de salida: casi todo el ancho, para que 30 personas
	-- aparezcan repartidas. La primera cobertura esta en z = 24.
	Spawn = {
		Size = Vector3.new(50, 1, 14),
		Z = 10,
	},

	-- Carriles donde se colocan las coberturas (x en studs, 0 = centro)
	CoverLanes = { -22, -11, 0, 11, 22 },
	FirstRowOffset = 24, -- primera fila de coberturas empieza aqui

	-- Tres tramos (P-06)
	Sections = {
		{
			Name = "Salida",
			ZStart = 0,
			ZEnd = 120,
			RowSpacing = 18, -- muchas coberturas, para entrar en ritmo
			MinCovers = 2,
			MaxCovers = 3,
			CoverTypes = { "Crate", "LowWall", "Barrel" },
			Color = Color3.fromRGB(188, 190, 196),
		},
		{
			Name = "TramoMedio",
			ZStart = 120,
			ZEnd = 380,
			RowSpacing = 42, -- mas abierto: decide quien arriesga
			MinCovers = 1,
			MaxCovers = 2,
			CoverTypes = { "Crate", "LowWall", "Barrel" },
			Color = Color3.fromRGB(168, 170, 176),
		},
		{
			Name = "ZonaFinal",
			ZStart = 380,
			ZEnd = 500,
			RowSpacing = 26, -- densidad media + rampa de captura
			MinCovers = 2,
			MaxCovers = 2,
			CoverTypes = { "LowWall", "Crate", "Barrel" },
			Color = Color3.fromRGB(150, 152, 160),
		},
	},

	-- Tableros de puntos, uno a cada lado de la pista y girados hacia la
	-- salida para verlos nada mas aparecer.
	Boards = {
		Size = Vector3.new(44, 34, 1), -- ancho, alto, grosor (studs)
		OffsetX = 52, -- distancia al centro de la pista
		Z = 110, -- distancia desde el inicio
		BaseHeight = 4, -- altura del borde inferior
		FaceZ = 10, -- punto de la pista al que miran (la salida)
		PixelsPerStud = 25, -- nitidez del texto
		UpdateInterval = 1, -- segundos entre actualizaciones
	},

	-- Puesto del francotirador al final de la pista
	Sniper = {
		PlatformHeight = 36, -- altura de la superficie del puesto
		PlatformThickness = 3,
		PlatformSize = 28, -- lado del cuadrado del puesto
		RampLength = 80, -- recorrido horizontal de la rampa
		RampWidth = 16,
		BeaconHeight = 220, -- haz de luz que se ve desde la salida
	},
}


----------------------------------------------------------------------
-- MINAS EXPLOSIVAS DE LA PISTA
----------------------------------------------------------------------
-- Minas visibles que parpadean con una luz roja. El servidor decide
-- donde se colocan, cuando se activan, la explosion y el dano. El
-- cliente solo ve el resultado replicado.
Config.Mine = {
	Enabled = true,
	FolderName = "Minas",
	Tag = "Mine",
	-- Remotes (se crean en SniperRemotes)
	ExplodedRemote = "MineExploded",
	RepairedRemote = "MinesRepaired",

	-- Colocacion: una mina por fila, en el primer carril libre. La
	-- comprobacion de espacio evita que aparezcan dentro de una
	-- cobertura, asi siempre se ven.
	Lanes = { -24, -12, 0, 12, 24 },
	StartZ = 48,
	EndZ = 472,
	RowSpacing = 18, -- una mina cada 18 studs (24 minas, antes 12)
	MaxMines = 24,
	Clearance = 5, -- radio libre alrededor de cada mina (studs)

	-- Aspecto
	BaseSize = 3.4,
	BaseThickness = 0.45,
	BaseColor = Color3.fromRGB(38, 40, 44),
	BaseMaterial = Enum.Material.Metal,
	RimColor = Color3.fromRGB(255, 60, 45),
	RimTransparency = 0.25,
	DomeSize = 1.5,
	DomeColor = Color3.fromRGB(255, 45, 35),
	DomeBrightTransparency = 0.05,
	DomeDimTransparency = 0.55,
	LightColor = Color3.fromRGB(255, 40, 30),
	LightRange = 14,
	LightBrightness = 3,
	LightShadows = false,

	-- Parpadeo. Lo dibuja cada cliente (ExplosionClient).
	BlinkInterval = 0.75,
	BlinkOnFraction = 0.45,
	BlinkUpdateInterval = 0.05,
	BlinkPhaseStep = 0.17,
	FuseBlinkSpeed = 5,

	-- Activacion por proximidad
	TriggerRadius = 5,
	TriggerHeight = 6,
	-- Tambien se activan si una cobertura (o uno de sus escombros)
	-- entra en contacto con la mina. El radio es algo menor que el del
	-- jugador para que haga falta acercar la cobertura de verdad.
	TriggerCovers = true,
	TriggerDebris = true,
	ObjectTriggerRadius = 4,
	ObjectTriggerHeight = 6,
	-- Disparos: la mina explota si el rifle le acierta. La mecha del
	-- disparo es mas corta que la de proximidad para que la reaccion
	-- se sienta inmediata. 0 = explota en la siguiente comprobacion.
	Shootable = true,
	ShotFuseTime = 0.12,
	CheckInterval = 0.1, -- cada cuanto se busca a quien la active
	FuseUpdateInterval = 0.05, -- cada cuanto se revisan las mechas
	-- A 16 studs/s se avanzan 13: cruzarla corriendo hace mucho dano, dar
	-- la vuelta salva.
	FuseTime = 0.8,

	-- Explosion y dano
	BlastRadius = 18,
	LethalRadius = 7,
	BlastDamage = 100,
	-- Con una cobertura en medio solo llega esta parte del dano y del
	-- empuje, y la explosion no mata de golpe aunque este pegada.
	CoverDamageScale = 0.3,

	-- Empuje a quien sobrevive (studs/s en el centro; baja con la distancia)
	Push = {
		Enabled = true,
		Force = 90,
		Up = 60,
		StunTime = 0.35, -- segundos sin control mientras vuela
	},

	-- Reaccion en cadena: una mina hace estallar a las cercanas.
	Chain = {
		Enabled = true,
		Radius = 24,
		Delay = 0.15,
		MaxMines = 5, -- minas por cadena como maximo, contando la primera
	},
	-- Las minas comparten la cola FIFO de restauracion con las
	-- coberturas: vuelven en el orden en que explotaron, 2 minutos
	-- despues (Config.Mine.RespawnTime).
	RespawnTime = 120,

	-- Efecto visual. Cada cliente lo dibuja con PoolSize juegos de piezas
	-- que se reutilizan. La onda llega hasta BlastRadius: ensena el alcance.
	Explosion = {
		PoolSize = 6,
		FlashColor = Color3.fromRGB(255, 240, 200),
		FlashSize = 10,
		FlashTime = 0.15,
		FireColor = Color3.fromRGB(255, 120, 35),
		FireSize = 13,
		FireTime = 0.22,
		FlameSize = 11,
		FlameCount = 50,
		WaveColor = Color3.fromRGB(255, 200, 140),
		WaveTime = 0.45,
		LightColor = Color3.fromRGB(255, 90, 40),
		LightRange = 42,
		LightBrightness = 12,
		LightTime = 0.6,
		SmokeColor = Color3.fromRGB(70, 68, 66),
		SmokeSize = 12,
		SmokeCount = 22,
		SmokeLifetime = 2.6,
		SparkColor = Color3.fromRGB(255, 190, 90),
		SparkSize = 0.8,
		SparkCount = 40,
		SparkSpeed = 60,
		SparkLifetime = 1.1,
		ChunkCount = 10, -- trozos de concreto que saltan
		ChunkColor = Color3.fromRGB(95, 95, 98),
		ChunkSize = 1.4,
		ChunkSpeed = 32,
		ChunkUp = 48,
		ChunkLifetime = 2.5,
	},

	-- Sacudida de camara. Baja con la distancia y con el zoom de la mira, no
	-- mueve la punteria y respeta "reducir movimiento" de Roblox.
	Shake = {
		Enabled = true,
		Radius = 110,
		Duration = 0.7,
		Offset = 1, -- studs
		Roll = 4, -- grados
		Speed = 14,
	},

	-- Sonido de la explosion: 3D, mas bajo cuanto mas lejos.
	-- El ID es contenido incluido en el cliente de Roblox (no depende
	-- de un asset del Creator Store); si algun dia falla, cambia el ID.
	Sound = {
		Enabled = true,
		SoundId = "rbxasset://sounds/impact_explosion_03.mp3",
		Volume = 1.1,
		PlaybackSpeed = 0.92,
		PlaybackSpeedVariance = 0.06,
		RollOffMinDistance = 30,
		RollOffMaxDistance = 260,
		RollOffMode = Enum.RollOffMode.InverseTapered,
	},
	-- Dano de la explosion a las coberturas. La mina destruye las celdas
	-- cercanas y deja agrietadas las del borde, reutilizando las mismas
	-- etapas visuales, escombros y colapso que los disparos del rifle.
	CoverBlast = {
		Enabled = true,
		Radius = 20, -- radio de la explosion sobre las coberturas
		Damage = 500, -- dano en el centro; cae con la distancia
		Falloff = 1.2, -- exponente: mas alto = mas concentrado en el centro
		DebrisPush = 34, -- impulso horizontal a los escombros que ya existen
		DebrisUp = 10, -- impulso vertical de esos escombros
		DebrisSpin = 10, -- giro aleatorio anadido
	},

	-- Marca y fractura en el piso. Se deja una cicatriz oscura y trozos
	-- de suelo agrietados/levantados en el punto de la explosion. Es
	-- visual, la dibuja cada cliente y se limpia al reparar la pista.
	Crater = {
		Enabled = true,
		MaxCount = 12, -- al pasarse, el mas viejo se desvanece
		FadeTime = 2,
		Radius = 9, -- radio visible de la marca
		ScarDepth = 0.35, -- grosor de la marca quemada
		ScarPatches = 6, -- manchas circulares superpuestas (forma organica)
		EdgePatches = 8, -- borde irregular chamuscado
		ScarColor = Color3.fromRGB(28, 28, 30),
		ScarTransparency = 0.15,
		RingColor = Color3.fromRGB(52, 46, 38),
		CrackCount = 8, -- grietas radiales
		CrackLengthMin = 4,
		CrackLengthMax = 10,
		CrackWidth = 0.35,
		CrackColor = Color3.fromRGB(18, 18, 20),
		FractureCount = 8, -- trozos de piso fracturado
		FractureSizeMin = Vector3.new(1.8, 0.35, 2.2),
		FractureSizeMax = Vector3.new(3.8, 0.7, 4.8),
		FractureLiftMin = 0.05,
		FractureLiftMax = 0.55,
		FractureTilt = 18, -- grados maximos de inclinacion
		FractureColor = Color3.fromRGB(72, 72, 76),
	},

	-- Hueco real en el piso tras varias explosiones en la misma zona: se
	-- puede caer por el. Se repara en cada relevo (MineReset).
	Hole = {
		Enabled = true,
		ExplosionCount = 2, -- explosiones en la zona para abrirlo
		ZoneRadius = 12, -- studs que cuentan como la misma zona
		MinSpacing = 22, -- separacion entre huecos, para que siempre haya paso
		MaxHoles = 8,
		SizeX = 10, -- ancho del hueco (studs, eje X)
		SizeZ = 10, -- largo del hueco (studs, eje Z)
		EdgeChunkCount = 6, -- trozos rotos en el borde del hueco
		EdgeChunkSizeMin = Vector3.new(0.8, 0.4, 1.0),
		EdgeChunkSizeMax = Vector3.new(2.2, 0.9, 2.8),
		EdgeColor = Color3.fromRGB(62, 62, 66),
		EdgeTopColor = Color3.fromRGB(40, 40, 44),
	},
}


----------------------------------------------------------------------
-- AGARRE Y ARRASTRE DE COBERTURAS
----------------------------------------------------------------------
-- El jugador mantiene E cerca de una cobertura para agarrarla y la
-- mueve con el raton. El servidor valida cada paso (distancia, limites
-- de la pista, velocidad y solapes) y mueve las MISMAS celdas, asi que
-- no se pierde ninguna collision ni el estado de destruccion (salud,
-- etapa visual y huecos).
Config.Grab = {
	Enabled = true,
	Key = Enum.KeyCode.E,

	-- Nombres de los remotes (se crean en SniperRemotes)
	StartRemote = "CoverGrabStart",
	MoveRemote = "CoverGrabMove",
	StopRemote = "CoverGrabStop",
	StateRemote = "CoverGrabState",

	-- Alcance
	PickRadius = 10, -- radio para detectar y agarrar la cobertura mas cercana
	MaxDistance = 14, -- distancia maxima jugador-cobertura al agarrar
	MaxDragDistance = 24, -- distancia maxima mientras se arrastra

	-- Limites de la pista (no se puede sacar la cobertura del mapa)
	TrackMargin = 7, -- studs desde el borde lateral de la pista
	MinZ = 12, -- no se puede arrastrar mas atras de la salida
	MaxZ = 492, -- no se puede arrastrar sobre la rampa

	-- Movimiento
	DragSpeed = 26, -- studs/s maximos (frena teletransportes)
	MaxMoveStep = 2.6, -- studs maximos por actualizacion
	ServerMoveRate = 45, -- actualizaciones/s maximas que acepta el servidor
	MoveInterval = 1 / 30, -- cada cuanto envia el cliente
	SendThreshold = 0.06, -- cambio minimo (studs) para enviar
	Lift = 0.08, -- ajuste del plano del raton sobre el centro de la cobertura
	OverlapPadding = 0.4, -- margen extra al comprobar solapes
	CheckInterval = 0.25, -- revision de seguridad (muerte, distancia, tiempo)
	MaxHoldTime = 60, -- segundos maximos con una cobertura agarrada

	-- Aviso en pantalla (numeros en studs/pixeles, sin depender del tamano)
	HintWidth = 340,
	HintHeight = 30,
	HintOffsetY = -150,
	HintTextSize = 16,
	HintInterval = 0.1,
	HintText = "E  -  Arrastrar cobertura",
	DragText = "Suelta E para colocar",
	HintColor = Color3.fromRGB(120, 220, 255),
	HintTextColor = Color3.fromRGB(235, 245, 255),
	TouchDragText = "Camina para llevarla",
}


----------------------------------------------------------------------
-- MOVILES Y TABLETAS
----------------------------------------------------------------------
-- Solo se aplica a quien juega con el dedo (TouchControls).
Config.Mobile = {
	-- Roblox gira la camara lo mismo con zoom que sin el: con la mira 12x un
	-- roce daba media vuelta. Aqui el giro baja con el zoom y ademas se
	-- multiplica por este valor. Mas alto = mas rapido.
	AimSensitivity = 0.35,
	LaserInterval = 1 / 30, -- segundos entre envios del laser (ahorra red)
	EffectsScale = 0.5, -- parte de humo, chispas, astillas y crateres
	GrabDistance = 8, -- a que distancia por delante se lleva la cobertura
	GrabTurnStep = 25, -- grados que adelanta la cobertura al girar con ella
	TabletScale = 1.5, -- tamano de los botones en pantallas grandes
}


----------------------------------------------------------------------
-- INSTRUCCIONES AL EMPEZAR
----------------------------------------------------------------------
Config.Instructions = {
	Enabled = true,
	ClosedRemote = "InstructionsClosed",
	-- Tope de lectura. Hasta entonces el escudo de salida se mantiene,
	-- salvo que el jugador cierre el panel o salga a la pista.
	MaxTime = 45,
	CloseDistance = 10, -- studs que se puede mover antes de que se cierre
	MaxScale = 1.5, -- ampliacion maxima del panel en pantallas grandes
}


return Config





