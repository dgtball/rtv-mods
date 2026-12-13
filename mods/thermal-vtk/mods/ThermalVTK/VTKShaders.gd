extends RefCounted
# Builds the direct-color stencil contour shaders. The body pass writes the
# stencil and can render the silhouette fill; the ring pass reads the stencil
# and draws only the grown band outside the body.

const BODY_LOS_SRC := preload("res://mods/ThermalVTK/VTKEspBody.gdshader")
const BODY_XRAY_SRC := preload("res://mods/ThermalVTK/VTKEspBodyXray.gdshader")
const RING_LOS_SRC := preload("res://mods/ThermalVTK/VTKEspRing.gdshader")
const RING_XRAY_SRC := preload("res://mods/ThermalVTK/VTKEspRingXray.gdshader")
const BODY_SCOPED_SRC := preload("res://mods/ThermalVTK/VTKEspBodyScoped.gdshader")
const RING_SCOPED_SRC := preload("res://mods/ThermalVTK/VTKEspRingScoped.gdshader")
const MINE_SCOPED_SRC := preload("res://mods/ThermalVTK/VTKMineScoped.gdshader")
const MARK_LOS_SRC := preload("res://mods/ThermalVTK/VTKEspMark.gdshader")
const MARK_XRAY_SRC := preload("res://mods/ThermalVTK/VTKEspMarkXray.gdshader")

static func body_los() -> Shader:
	return BODY_LOS_SRC

static func body_xray() -> Shader:
	return BODY_XRAY_SRC

static func ring_los() -> Shader:
	return RING_LOS_SRC

static func ring_xray() -> Shader:
	return RING_XRAY_SRC

static func body_scoped() -> Shader:
	return BODY_SCOPED_SRC

static func ring_scoped() -> Shader:
	return RING_SCOPED_SRC

static func mine_scoped() -> Shader:
	return MINE_SCOPED_SRC

static func mark_los() -> Shader:
	return MARK_LOS_SRC

static func mark_xray() -> Shader:
	return MARK_XRAY_SRC

