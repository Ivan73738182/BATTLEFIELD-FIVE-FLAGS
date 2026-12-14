extends RefCounted
## Команды матча. Подключается через preload, autoload не нужен.

const WHITE := 0
const YELLOW := 1
const NEUTRAL := -1


static func color_of(team: int) -> Color:
	if team == WHITE:
		return Color(0.96, 0.96, 0.96)
	if team == YELLOW:
		return Color(0.98, 0.82, 0.12)
	return Color(0.5, 0.5, 0.5)


static func title_of(team: int) -> String:
	if team == WHITE:
		return "БЕЛЫЕ"
	if team == YELLOW:
		return "ЖЁЛТЫЕ"
	return "нейтр."
