--[[
	Config.luau
	ModuleScript que debe vivir en ReplicatedStorage con el nombre exacto "Config".

	FUENTE UNICA DE VERDAD (Documento Maestro, seccion 6).
	Ningun sistema debe escribir numeros a mano: todo se lee de aqui.

	Los valores marcados APROBADO vienen de D-01 a D-09.
	Los marcados PROPUESTA son puntos de partida para probar, no verdades.
]]

local Config = {}

Config.Version = "0.42.0"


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
			-- Trozos que suelta cada celda, como parte de su tamano.
			Pieces = { Vector3.new(0.9, 0.12, 0.3), Vector3.new(0.14, 0.8, 0.28) },
			Density = 0.35,
			Color = Color3.fromRGB(128, 94, 66),
			ColorSpread = 0.16, -- diferencia de tono entre celdas (desgaste)
			Material = Enum.Material.WoodPlanks,
			DamageTint = Color3.fromRGB(70, 50, 36),
			DustColor = Color3.fromRGB(190, 160, 120),
			GrainsPerHit = 10,
			DustPerHit = 5,
		},
		LowWall = {
			-- 5x2x1: cinco columnas. El centro se desmorona primero y
			-- los laterales siguen en pie hasta recibir fuego.
			Divisions = Vector3.new(5, 2, 1),
			CellHealth = 150,
			Pieces = { Vector3.new(0.55, 0.35, 0.8), Vector3.new(0.35, 0.22, 0.6) },
			Density = 1.6, -- la piedra cae a plomo
			Color = Color3.fromRGB(128, 124, 136),
			ColorSpread = 0.22,
			Material = Enum.Material.Cobblestone,
			DamageTint = Color3.fromRGB(70, 67, 76),
			DustColor = Color3.fromRGB(205, 203, 196),
			GrainsPerHit = 12,
			DustPerHit = 6,
		},
		Barrel = {
			-- 3 secciones redondas apiladas, la del centro mas ancha. El eje
			-- X es la altura: el barril esta girado. Dos o tres disparos lo
			-- deshacen.
			Divisions = Vector3.new(3, 1, 1),
			Round = true,
			Bulge = 1.12, -- ancho extra de la seccion del centro
			CellHealth = 80,
			Pieces = {
				Vector3.new(1.3, 0.08, 0.26), Vector3.new(1.1, 0.26, 0.08), Vector3.new(0.9, 0.08, 0.24),
			},
			Density = 0.35,
			Color = Color3.fromRGB(118, 78, 58),
			ColorSpread = 0.1,
			Material = Enum.Material.WoodPlanks,
			DamageTint = Color3.fromRGB(58, 40, 32),
			DustColor = Color3.fromRGB(176, 142, 108),
			GrainsPerHit = 9,
			DustPerHit = 5,
		},
		Sandbags = {
			-- Tres hileras de sacos. Aguantan poco cada una, pero caen de
			-- arriba abajo.
			Divisions = Vector3.new(3, 3, 1),
			CellHealth = 90,
			Pieces = { Vector3.new(0.6, 0.5, 0.6), Vector3.new(0.35, 0.3, 0.4) },
			Density = 1.2,
			Color = Color3.fromRGB(150, 134, 102),
			ColorSpread = 0.1,
			Material = Enum.Material.Sand,
			DamageTint = Color3.fromRGB(84, 72, 54),
			DustColor = Color3.fromRGB(214, 190, 146),
			GrainsPerHit = 12,
			DustPerHit = 8,
		},
		Container = {
			-- La cobertura mas grande: protege a varios a la vez.
			Divisions = Vector3.new(4, 2, 2),
			CellHealth = 160,
			Pieces = { Vector3.new(0.8, 0.6, 0.08), Vector3.new(0.5, 0.08, 0.5) },
			Density = 1.4,
			Color = Color3.fromRGB(62, 98, 108),
			ColorSpread = 0.06,
			Material = Enum.Material.Metal,
			DamageTint = Color3.fromRGB(40, 46, 50),
			DustColor = Color3.fromRGB(150, 160, 166),
			GrainsPerHit = 9,
			DustPerHit = 4,
		},
		Column = {
			-- Columna de piedra en pie: alta y estrecha. Al romper la base
			-- cae entera. Girada como el barril: el eje X es la altura.
			Divisions = Vector3.new(3, 1, 1),
			Round = true,
			CellHealth = 170,
			Pieces = { Vector3.new(0.5, 0.5, 0.7), Vector3.new(0.4, 0.35, 0.45), Vector3.new(0.25, 0.3, 0.3) },
			Density = 1.6,
			Color = Color3.fromRGB(134, 128, 142),
			ColorSpread = 0.14,
			Material = Enum.Material.Slate,
			DamageTint = Color3.fromRGB(72, 68, 78),
			DustColor = Color3.fromRGB(205, 203, 196),
			GrainsPerHit = 12,
			DustPerHit = 6,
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
	},

	-- Marcas de dano que dibuja cada cliente (CoverLookClient). Grietas por
	-- celda en cada etapa de Stages, y agujeros donde entran las balas.
	Marks = {
		CracksPerStage = { 0, 2, 5 },
		CrackColor = Color3.fromRGB(22, 17, 20),
		HoleSize = 0.42,
		HoleColor = Color3.fromRGB(14, 11, 13),
		MaxHoles = 40,
		LooseFallTime = 1.6, -- lo que se ve caer un liston o un aro suelto
	},

	-- Escombros fisicos del servidor. Duran Lifetime segundos (menos que
	-- Restore.Delay: un escombro en el sitio de una mina no la deja volver)
	-- y nunca pasan de MaxActive: los mas viejos se desvanecen.
	--
	-- La forma y el peso dependen del material: Cells[tipo].Pieces/Density.
	Debris = {
		Enabled = true,
		FolderName = "EscombrosServidor",
		MaxActive = 80,
		HardLimit = 120, -- tope total, con los que se desvanecen
		Lifetime = 20,
		FadeTime = 0.6,
		CollisionGroup = "Escombros", -- no choca con los personajes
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
-- Coberturas y minas comparten una cola (RestoreQueue): cada una vuelve a
-- su sitio original pasado Delay, en el orden en que cayeron. El tiempo
-- cuenta desde que la cobertura queda destruida del todo, o desde que la
-- mina explota. Si el sitio esta ocupado por un jugador o por otra
-- cobertura, espera ahi sin perder el turno y sin frenar a las demas.
Config.Restore = {
	Enabled = true,
	Delay = 30, -- segundos
	Interval = 0.1, -- pausa entre dos reapariciones (orden visible)
	Retry = 1, -- segundos entre intentos si el sitio esta ocupado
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
-- El alcance importa: desde el puesto (z ~ 894) hasta la salida (z = 10)
-- hay ~885 studs. Con la mira 4x no se llega; con la 12x si.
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
			Range = 480, -- studs maximos del raycast
			Reticle = "Duplex",
		},
		{
			Name = "Mira 8x",
			Zoom = 22,
			Range = 830,
			Reticle = "MilDot",
		},
		{
			Name = "Mira 12x",
			Zoom = 10,
			Range = 1250,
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
		KeepRifleVisible = true, -- el modelo del rifle no se oculta al apuntar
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
		RollOffMaxDistance = 1500,
		RollOffMode = Enum.RollOffMode.InverseTapered,
	},

	-- Recarga (ReloadClient). Times: momentos de la recarga, de 0 a 1.
	-- SoundClient usa los mismos para que sonido y gesto coincidan.
	ReloadTag = "RifleRecargando",
	ReloadView = {
		Enabled = true,
		FieldOfView = 46,
		Shade = 0.45, -- cuanto se oscurece la mira detras del rifle
		CaseSpeed = 14,
		Times = {
			Raised = 0.1, -- rifle a la vista
			MagOut = 0.2, -- sale el cargador vacio
			MagGone = 0.33,
			MagBack = 0.42, -- entra el nuevo
			MagIn = 0.6,
			BoltUp = 0.77, -- cerrojo: levantar, atras y cerrar
			BoltBack = 0.83,
			BoltClose = 0.88,
			Lower = 0.94,
		},
		Colors = {
			Body = Color3.fromRGB(44, 47, 54),
			Chassis = Color3.fromRGB(86, 92, 70),
			Metal = Color3.fromRGB(78, 83, 94),
			Steel = Color3.fromRGB(176, 182, 192),
			Accent = Color3.fromRGB(88, 226, 20),
			Lens = Color3.fromRGB(90, 190, 255),
			Brass = Color3.fromRGB(226, 176, 70),
			Copper = Color3.fromRGB(196, 108, 62),
			Glove = Color3.fromRGB(40, 42, 48),
			Sleeve = Color3.fromRGB(122, 30, 34),
		},
		-- Lo que ven los demas, en grados y studs.
		Body = {
			GripOffset = Vector3.new(0.12, -0.55, 0.35),
			GripTurn = Vector3.new(-20, 18, 45),
			Arms = {
				RightShoulder = Vector3.new(-8, 0, -6),
				RightElbow = Vector3.new(10, 0, 0),
				Waist = Vector3.new(-5, 4, 0),
				Neck = Vector3.new(-10, 0, 0),
			},
			LeftArm = {
				LeftShoulder = Vector3.new(52, 0, 34),
				LeftElbow = Vector3.new(72, 0, 12),
			},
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
		-- rapido sin correr los studs de la pista). false = no se entrega al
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

	TrackLength = 800, -- studs (500 hasta v0.35)
	TrackWidth = 84, -- ancho total (60 hasta v0.35)
	FloorThickness = 2,
	RailHeight = 4,
	-- Muro invisible sobre barandillas, rampa y torre. Solo lo notan los
	-- personajes: balas, laser y explosiones lo atraviesan.
	LimitHeight = 72,
	LimitGroup = "Limites",
	-- Rejas que salen de la barandilla hacia dentro: cortan el carril libre
	-- del borde. Paran a los personajes, no a las balas. Los sitios posibles
	-- caen justo entre dos filas de minas (Mine.StartZ y RowSpacing).
	SideGates = {
		StartZ = 57,
		Step = 18,
		Gap = 54, -- minimo entre dos rejas del mismo lado
		Length = 10,
		Height = 13,
		Color = Color3.fromRGB(52, 50, 60),
	},
	FloorMaterial = Enum.Material.Slate,
	RailMaterial = Enum.Material.Cobblestone,
	RailColor = Color3.fromRGB(74, 68, 84),
	RampColor = Color3.fromRGB(92, 86, 102),
	PlatformColor = Color3.fromRGB(80, 74, 90),
	MarkerColor = Color3.fromRGB(150, 108, 214), -- linea cada 100 studs

	-- Plataforma de salida: casi todo el ancho, para que 30 personas
	-- aparezcan repartidas. La primera cobertura esta en z = 24.
	Spawn = {
		Size = Vector3.new(74, 1, 14),
		Z = 10,
		Color = Color3.fromRGB(38, 104, 82),
		Transparency = 0.45,
	},

	-- Carriles donde se colocan las coberturas (x en studs, 0 = centro)
	CoverLanes = { -33, -22, -11, 0, 11, 22, 33 },
	FirstRowOffset = 24, -- primera fila de coberturas empieza aqui

	-- Tres tramos (P-06)
	Sections = {
		{
			Name = "Salida",
			ZStart = 0,
			ZEnd = 180,
			RowSpacing = 20, -- muchas coberturas, para entrar en ritmo
			MinCovers = 3,
			MaxCovers = 5,
			CoverTypes = { "Crate", "LowWall", "Barrel", "Sandbags", "Column" },
			Color = Color3.fromRGB(142, 136, 152),
		},
		{
			Name = "TramoMedio",
			ZStart = 180,
			ZEnd = 620,
			RowSpacing = 36, -- mas abierto: decide quien arriesga
			MinCovers = 2,
			MaxCovers = 4,
			CoverTypes = { "Crate", "LowWall", "Barrel", "Sandbags", "Container", "Column" },
			Color = Color3.fromRGB(130, 123, 141),
		},
		{
			Name = "ZonaFinal",
			ZStart = 620,
			ZEnd = 800,
			RowSpacing = 26, -- densidad media + rampa de captura
			MinCovers = 3,
			MaxCovers = 4,
			CoverTypes = { "LowWall", "Crate", "Barrel", "Sandbags", "Container" },
			Color = Color3.fromRGB(118, 110, 130),
		},
	},

	-- Tableros de puntos, uno a cada lado de la pista y girados hacia la
	-- salida para verlos nada mas aparecer.
	Boards = {
		Size = Vector3.new(44, 34, 1), -- ancho, alto, grosor (studs)
		OffsetX = 66, -- distancia al centro de la pista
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
	Lanes = { -36, -24, -12, 0, 12, 24, 36 },
	StartZ = 48,
	EndZ = 772,
	RowSpacing = 18, -- una mina cada 18 studs
	MaxMines = 41,
	Clearance = 5, -- radio libre alrededor de cada mina (studs)

	-- Aspecto
	BaseSize = 3.4,
	BaseThickness = 0.45,
	BaseColor = Color3.fromRGB(38, 40, 44),
	BaseMaterial = Enum.Material.Metal,
	RimColor = Color3.fromRGB(255, 60, 45),
	RimTransparency = 0.25,
	ShellColor = Color3.fromRGB(88, 96, 62), -- segundo escalon
	ClawColor = Color3.fromRGB(240, 184, 28), -- garras de aviso
	DomeSize = 1.5,
	FuseColor = Color3.fromRGB(255, 214, 90), -- luz con la mecha encendida
	DomeColor = Color3.fromRGB(255, 45, 35),
	DomeBrightTransparency = 0.05,
	DomeDimTransparency = 0.55,
	LightColor = Color3.fromRGB(255, 40, 30),
	LightRange = 14,
	LightBrightness = 2.2,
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
	-- puede caer por el. Se repara cuando vuelve la mina o la cobertura que
	-- habia ahi, y en cada relevo (MineReset).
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
	MaxZ = 792, -- no se puede arrastrar sobre la rampa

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
-- ASPECTO: DARK FANTASY
----------------------------------------------------------------------
-- La luz ambiente es alta a proposito: oscuros son el cielo y las ruinas;
-- la pista queda clara para distinguir a un corredor desde la torre.
Config.Look = {
	Lighting = {
		ClockTime = 22, -- noche con luna
		GeographicLatitude = 25,
		Brightness = 3,
		Ambient = Color3.fromRGB(190, 176, 215),
		OutdoorAmbient = Color3.fromRGB(190, 176, 215),
		ColorShift_Top = Color3.fromRGB(70, 40, 90),
		EnvironmentDiffuseScale = 0.35,
		EnvironmentSpecularScale = 0.2,
		ExposureCompensation = 0.8,
		GlobalShadows = true,
	},
	Atmosphere = {
		Density = 0.2, -- mas alto = menos se ve a lo lejos
		Offset = 0.1,
		Color = Color3.fromRGB(128, 108, 158),
		Decay = Color3.fromRGB(62, 44, 84),
		Glare = 0.2,
		Haze = 1,
	},
	Sky = {
		StarCount = 4500,
		MoonAngularSize = 24,
		SunAngularSize = 8,
	},
	ColorCorrection = {
		Brightness = 0.01,
		Contrast = 0.12,
		Saturation = -0.08,
		TintColor = Color3.fromRGB(238, 230, 255),
	},

	-- Ruinas alrededor de la pista (Scenery). Puro decorado.
	Scenery = {
		Enabled = true,
		AbyssY = -70,
		AbyssColor = Color3.fromRGB(16, 13, 22),
		StoneMaterial = Enum.Material.Cobblestone,
		StoneColor = Color3.fromRGB(62, 56, 72),
		TrimColor = Color3.fromRGB(84, 76, 96),
		WoodColor = Color3.fromRGB(64, 46, 36),
		IronColor = Color3.fromRGB(54, 48, 52),
		FarColor = Color3.fromRGB(36, 30, 48),
		WindowColor = Color3.fromRGB(214, 140, 255),
		PierSpacing = 60, -- studs entre pilas del puente
		RuinsStartZ = 175, -- antes de aqui taparian los tableros
		PillarSpacing = 55,
		PillarMin = 10, -- altura de los pilares sobre la pista
		PillarMax = 24,
		ArchZ = { 330, 560 },
		ArchHeight = 34, -- por encima de la linea de tiro de la torre
		FarTowers = 20,
		TorchSpacing = 48,
		TorchRange = 26,
		TorchBrightness = 2.2,
		FlameColor = Color3.fromRGB(255, 150, 64),
		FlameEndColor = Color3.fromRGB(190, 40, 90),
		FlameRate = 9,
	},
}


----------------------------------------------------------------------
-- PATIO DE PRISION
----------------------------------------------------------------------
-- Muros con alambre, torres de vigilancia, porticos de sector y detalles
-- de la pista (Prison). Nada de esto choca ni frena balas.
Config.Prison = {
	Enabled = true,
	ConcreteMaterial = Enum.Material.Concrete,
	ConcreteColor = Color3.fromRGB(82, 78, 90),
	ConcreteDark = Color3.fromRGB(54, 50, 60),
	SteelColor = Color3.fromRGB(48, 46, 54),
	ClothColor = Color3.fromRGB(158, 22, 26), -- rojo de los carteles
	StarColor = Color3.fromRGB(236, 222, 196),
	HazardColor = Color3.fromRGB(196, 150, 48),

	WallStartZ = 165, -- antes de aqui taparia los tableros
	WallOffset = 16, -- studs por fuera de la barandilla
	WallTop = 5,
	WirePostSpacing = 20,

	-- Torres de vigilancia: lado (1 = izquierda del corredor) y z.
	Towers = {
		{ -1, 205 }, { 1, 330 }, { -1, 400 }, { 1, 535 }, { -1, 600 }, { 1, 745 },
	},
	TowerOffset = 36,
	TowerHeight = 30,
	-- Los reflectores barren el cielo, nunca la pista: no deslumbran al
	-- francotirador ni delatan a un corredor.
	SearchColor = Color3.fromRGB(226, 236, 255),
	SearchLength = 150,
	SearchSweep = 45, -- grados a cada lado
	SearchPitch = 32, -- grados hacia arriba
	SearchSpeed = 0.35,

	GateHeight = 40, -- por encima de la linea de tiro de la torre
	LampSpacing = 52, -- farolas enjauladas en la barandilla
	LampColor = Color3.fromRGB(255, 214, 150),
	LampRange = 24,
	LampBrightness = 1.4,
	RubbleSpacing = 9,
	FenceHeight = 6, -- reja sobre la barandilla
	FenceSpacing = 20,
}


----------------------------------------------------------------------
-- SONIDO Y MUSICA
----------------------------------------------------------------------
-- IDs de las bibliotecas que Roblox ofrece gratis para juegos de Roblox:
-- efectos de "ProSoundEffects" y musica de "APMOfficial". Con varios IDs se
-- elige uno al azar.
Config.Audio = {
	Enabled = true,
	EffectsVolume = 1,
	MaxWorldSounds = 24, -- a la vez, sin contar pasos

	Steps = {
		Stride = 5.2, -- studs entre dos pasos
		Distance = 70, -- se oyen hasta aqui
		Stone = { 9114523161, 9114523351, 9114523345, 9114523358 },
		Wood = { 9120880067, 9120880314 },
		Metal = { 9118244756, 9125818616 },
		Sand = { 9118768193, 9118767941, 9118768256, 9118768199 },
		Volume = { Stone = 0.45, Wood = 0.5, Metal = 0.3, Sand = 0.35 },
		-- Lo que no esta aqui suena a piedra.
		Materials = {
			[Enum.Material.Wood] = "Wood",
			[Enum.Material.WoodPlanks] = "Wood",
			[Enum.Material.Metal] = "Metal",
			[Enum.Material.CorrodedMetal] = "Metal",
			[Enum.Material.DiamondPlate] = "Metal",
			[Enum.Material.Sand] = "Sand",
			[Enum.Material.Fabric] = "Sand",
		},
	},

	-- A que suena cada tipo de cobertura.
	Covers = {
		Crate = "Wood", Barrel = "Wood", LowWall = "Stone",
		Column = "Stone", Sandbags = "Sand", Container = "Metal",
	},
	Hit = {
		Wood = { Ids = { 9120962232, 9120962381, 9120962638 }, Volume = 0.8, Distance = 260 },
		Stone = { Ids = { 9118598279, 9118598469 }, Volume = 0.9, Distance = 260 },
		Metal = { Ids = { 9116684830, 9116684733 }, Volume = 0.7, Distance = 300 },
		Sand = { Ids = { 9118768193, 9118768256 }, Volume = 0.8, Distance = 220 },
	},
	Break = {
		Wood = { Ids = { 9120801590, 9120801707, 9120801774 }, Volume = 1, Distance = 320, Time = 3 },
		Stone = { Ids = { 9118586709, 9125869141 }, Volume = 1, Distance = 320, Time = 3 },
		Metal = { Ids = { 9116546594, 9116546326 }, Volume = 0.7, Distance = 360, Time = 4 },
		Sand = { Ids = { 9118767967, 9118767938 }, Volume = 1, Distance = 260, Time = 3 },
	},
	Drag = {
		Volume = 0.5,
		Wood = 9120842179, Stone = 9113807243, Metal = 9116893222, Sand = 9113807243,
	},
	MineBeep = { Ids = { 9118777437 }, Volume = 1.5, Distance = 26, Time = 1 },
	Torch = { Id = 9112780462, Volume = 0.35, Distance = 42 },
	Ambience = {
		{ Id = 9114057128, Volume = 0.8 }, -- viento
		{ Id = 9112846454, Volume = 0.05 }, -- presos a lo lejos
	},

	Cues = {
		Death = { Ids = { 9113480915 }, Volume = 0.8, Distance = 200 },
		Ricochet = { Ids = { 9118168585, 9118168273, 9118168320 }, Volume = 0.6 },
		MagOut = { Ids = { 9113104176 }, Volume = 0.8 },
		MagIn = { Ids = { 9113104337 }, Volume = 0.8 },
		Bolt = { Ids = { 9116728376 }, Volume = 0.8 },
		Scope = { Ids = { 9119717523 }, Volume = 0.5 },
		Empty = { Ids = { 9114706610 }, Volume = 2 },
		HitMarker = { Ids = { 9113568548 }, Volume = 0.7 },
		Points = { Ids = { 9126073001 }, Volume = 0.4 },
		NewSniper = { Ids = { 9119661640 }, Volume = 0.3 },
		Notice = { Ids = { 9113763639 }, Volume = 0.5 },
		Click = { Ids = { 9119717529 }, Volume = 0.5 },
	},

	-- Voz del dictador al ganar puntos. La genera Roblox con su voz
	-- masculina en espanol (101; la femenina es la 102).
	Voice = {
		Enabled = true,
		Text = "¡Has ganado %d puntos!",
		VoiceId = "101",
		Pitch = -4, -- semitonos: mas bajo = mas grave (-12 a 12)
		Speed = 0.9, -- 0.5 a 2
		Volume = 1.6, -- 0 a 3
		GatherTime = 0.3, -- segundos: los puntos que llegan juntos se suman
		Pause = 0.3, -- entre dos frases
		MaxDelay = 3, -- si tarda mas en generarse, no se dice
		Preload = { 10, 100 },
		-- Sonido de megafono en una plaza.
		Equalizer = { LowGain = -4, MidGain = 5, HighGain = -8, MidRange = NumberRange.new(350, 3500) },
		Distortion = { Level = 0.25 },
		Reverb = { DecayTime = 1.8, EarlyDelayTime = 0.08, DryLevel = 0, WetLevel = -9 },
	},

	Music = {
		Volume = 0.5,
		FadeIn = 0.8, -- segundos, aproximados
		FadeOut = 2.5,
		Layers = {
			{ Id = 1843821342, Volume = 0.5 }, -- calma: "Tension Repeat Drones 22"
			{ Id = 1842923627, Volume = 0.55 }, -- tension: "Stealth Raid"
			{ Id = 1838618449, Volume = 0.6 }, -- peligro: "Drums Of War (Drums Only)"
		},
		Heartbeat = { Id = 9043365842, Volume = 0.8 }, -- el laser te apunta
	},
	-- Que sube la musica a "peligro" y cuanto dura (distancias en studs).
	Tension = {
		Hold = 6,
		LaserDistance = 14,
		ImpactDistance = 25,
		BlastDistance = 60,
		TowerDistance = 150, -- tramo final: peligro para los dos roles
		StartZ = 40, -- pasada la salida, con francotirador, hay tension
	},
}


----------------------------------------------------------------------
-- CARTELES GIGANTES
----------------------------------------------------------------------
-- Los dibuja PosterArt con el personaje de Roblox del dueno: no hay
-- imagenes que subir. Imagen 1 = multitud con banderas; 2 = franjas.
Config.Posters = {
	Enabled = true,
	UserId = 11599392454, -- el personaje que sale (danicontroll)
	UserName = "@danicontroll",
	Title = "TODOS SERAN",
	BigTitle = "CALVOS",
	BigTitleScale = 1.8, -- 1 = 100 puntos; bajar si la palabra es mas larga
	PaperColor = Color3.fromRGB(236, 222, 196),
	InkColor = Color3.fromRGB(178, 22, 24),
	DarkColor = Color3.fromRGB(24, 22, 26),
	GoldColor = Color3.fromRGB(214, 168, 74),
	Ambient = Color3.fromRGB(150, 145, 140), -- luz del dibujo
	LightColor = Color3.fromRGB(255, 244, 225),
	CanvasSize = Vector2.new(600, 800), -- resolucion de cada cara
	Brightness = 0.6, -- del cartel en el mapa
	LoadAttempts = 4, -- intentos de cargar el personaje

	Size = Vector2.new(57, 76), -- ancho y alto en studs (proporcion 3:4)
	OffsetX = 88, -- distancia al centro de la pista
	BaseY = 22, -- altura del borde inferior: los focos asoman sobre el muro
	LookAhead = 150, -- miran a la pista este tramo antes de llegar
	-- Lado (1 = izquierda del corredor), z e imagen. Se ven por los dos
	-- lados: el corredor de frente y el francotirador por detras.
	List = {
		{ 1, 235, 1 }, { -1, 305, 2 }, { 1, 435, 2 }, { -1, 505, 1 }, { 1, 640, 1 }, { -1, 700, 2 },
	},
	-- El mas grande, detras de la torre: se ve desde la salida.
	Main = { Size = Vector2.new(108, 144), BaseY = 46, Behind = 46, Image = 1, BeamTransparency = 0.8 },

	-- Focos en el suelo que alumbran hacia arriba.
	Lamps = 3,
	MainLamps = 5,
	LampColor = Color3.fromRGB(255, 240, 206),
	LampBrightness = 8,
	LampAngle = 70,
	BeamTransparency = 0.72, -- haz visible (1 = invisible)
	-- Sombra arriba del todo (1 = ninguna); abajo no hay.
	TopShade = 0.72,
}


-- Detalle de las coberturas (CoverLookClient). Lo dibuja cada cliente.
Config.CoverLook = {
	Enabled = true,
	BeamWidth = 0.55, -- listones de las cajas
	BeamOut = 0.12, -- cuanto sobresalen
	BeamColor = Color3.fromRGB(78, 56, 42),
	IronColor = Color3.fromRGB(72, 64, 66),
	HoopWidth = 0.28,
	WallMaterial = Enum.Material.Slate,
	StoneColor = Color3.fromRGB(96, 91, 106),
	StoneLightColor = Color3.fromRGB(146, 141, 154),
	CapColor = Color3.fromRGB(108, 101, 118),
	MossColor = Color3.fromRGB(98, 122, 84),
	MossChance = 0.25,
	BagColor = Color3.fromRGB(226, 208, 168),
	BagDarkColor = Color3.fromRGB(186, 166, 128),
	RibColor = Color3.fromRGB(96, 138, 148),
}


----------------------------------------------------------------------
-- ASPECTO: CINTA VHS
----------------------------------------------------------------------
-- Va por debajo de la interfaz. Niveles: 1 completo, 2 suave (solo lineas
-- y bordes), 3 apagado. Cada jugador lo cambia con el boton VHS o la V.
Config.Vhs = {
	Enabled = true,
	StartLevel = 1,
	TouchLevel = 2, -- nivel inicial en movil y tableta
	LineSpacing = 4, -- pixeles entre lineas de barrido
	MaxLines = 270,
	LineStrength = 0.13, -- 0 = invisibles, 1 = negras
	Vignette = 0.4,
	Fringe = 0.22, -- color corrido en los bordes
	LeftColor = Color3.fromRGB(255, 40, 80),
	RightColor = Color3.fromRGB(40, 220, 255),
	Bloom = 0.35,
	BandInterval = 14, -- segundos entre pasadas de la banda
	BandTime = 3.5, -- lo que tarda en bajar
	BandStrength = 0.07,
	NoiseCount = 14,
	NoiseRate = 10, -- cambios por segundo
	NoiseChance = 0.3, -- parte del ruido visible a la vez
	NoiseStrength = 0.45,
	CleanBelowFov = 60, -- con mas zoom que este no hay ruido ni banda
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
-- ESCUDO DE PAGO
----------------------------------------------------------------------
-- Se compra en la salida con Robux. El precio real es el del producto en el
-- panel de creador de Roblox; Price solo se ensena si no se puede leer.
Config.Shield = {
	ProductId = 3748934270, -- "Escudo 2 minutos"; 0 = no esta a la venta
	Price = 200,
	Duration = 120, -- segundos; dos compras se suman
	BuyDistance = 25, -- studs tras la salida en los que aun se ofrece
	RescueDepth = 8, -- studs bajo el suelo: con escudo, un hueco no mata
	Key = Enum.KeyCode.B,
	Color = Color3.fromRGB(90, 180, 255),
	WarnTime = 10, -- ultimos segundos, en otro color
	WarnColor = Color3.fromRGB(255, 96, 84),
}


----------------------------------------------------------------------
-- MANDO Y CONSOLA
----------------------------------------------------------------------
Config.Gamepad = {
	Keys = {
		Fire = Enum.KeyCode.ButtonR2,
		Reload = Enum.KeyCode.ButtonX,
		Scope = Enum.KeyCode.ButtonL2, -- siguiente mira
		ScopeNext = Enum.KeyCode.ButtonR1,
		ScopePrevious = Enum.KeyCode.ButtonL1,
		Grab = Enum.KeyCode.ButtonX, -- el corredor no tiene rifle que recargar
		Accept = Enum.KeyCode.ButtonA,
		Back = Enum.KeyCode.ButtonB,
		Help = Enum.KeyCode.DPadUp,
		Vhs = Enum.KeyCode.DPadLeft,
		Music = Enum.KeyCode.DPadRight,
		Shield = Enum.KeyCode.DPadDown,
	},
	-- Con la mira. 1 = la imagen gira en pantalla lo mismo que sin zoom.
	AimSensitivity = 0.4,
	-- La mira va mas lenta cerca de un corredor a la vista. No apunta sola
	-- ni frena sobre quien esta a cubierto. 1 = sin ayuda.
	AimSlowdown = 0.5,
	AimSlowdownArea = 0.08, -- tamano de esa zona (parte del alto de pantalla)
	-- Televisor: se ve de lejos y puede recortar los bordes.
	TvScale = 1.5,
	TvMargin = 0.03, -- parte de la pantalla que se deja libre en cada borde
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





