--[[
	BuildMapOnStart.server.luau
	Script normal (no ModuleScript) en ServerScriptService.

	Construye el mapa al iniciar el servidor SOLO si no existe ya.
	Si construiste el mapa en modo edicion con el Command Bar, este script no
	toca nada: respeta el mapa que hayas editado a mano en Workspace.

	Despues de asegurar el mapa, vuelve a poner los tags (TrackFloor, Cover,
	SniperPlatform, ...): los .rbxlx no los guardan, y sin ellos no aparece
	el rifle en la plataforma.

	Si quieres que el mapa se regenere en cada Play (ignorando tus cambios
	manuales), cambia build(false) por build(true).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapBuilder = require(script.Parent.MapBuilder)
local Scenery = require(script.Parent.Scenery)

Scenery.applyLighting(require(ReplicatedStorage:WaitForChild("Config")))
MapBuilder.build(false)
MapBuilder.tagExisting()
