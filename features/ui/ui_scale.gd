extends RefCounted

const SETTINGS_PATH := "user://ui.cfg"
const OPTIONS := ["자동", "작게", "기본", "크게", "매우 크게"]
const SCALES := [1.0, 0.875, 1.0, 1.25, 1.5]
# 기본 패널과 창 경계에 필요한 여유.
const PANEL_LIMIT := Vector2(488, 308)

static func safe_area(viewport: Viewport, window: Window) -> Rect2:
	var visible := viewport.get_visible_rect()
	if window.size.x < 240 or window.size.y < 180:
		return visible
	return visible.intersection(
		viewport.get_final_transform().affine_inverse() * Rect2(Vector2.ZERO, window.size))

static func factor(index: int, screen: Rect2) -> float:
	var wanted: float = SCALES[index]
	if index == 0 and screen.size.x >= 880 and screen.size.y >= 560:
		wanted = 1.25
	var fit := (screen.size - Vector2(16, 16)) / PANEL_LIMIT
	return clampf(wanted, 0.5, maxf(0.5, floorf(minf(fit.x, fit.y) * 8.0) / 8.0))

# 큰 창 때문에 나머지 HUD까지 축소하지 않는다.
static func fit_panel(screen: Rect2, size: Vector2, requested: float) -> float:
	var limit := (screen.size - Vector2(12, 12)) / size
	return minf(requested, minf(limit.x, limit.y))

static func center(panel: Control, screen: Rect2, ui_scale: float) -> void:
	ui_scale = fit_panel(screen, panel.size, ui_scale)
	panel.pivot_offset = Vector2.ZERO
	panel.scale = Vector2.ONE * ui_scale
	panel.global_position = (screen.get_center() - panel.size * ui_scale / 2.0).round()
