extends RefCounted

var field: Control
var started: float
var duration: float
var attack_factor: float
var defense_factor: float


func _init(owner_field: Control, skill: Dictionary, level: int, passive_level: int) -> void:
	field = owner_field
	started = field.clock
	duration = skill.effectDuration / 1000.0
	var growth := level_bonus(skill, level, passive_level)
	attack_factor = 1.0 + skill.attackBonus + growth
	defense_factor = 1.0 + skill.defenseBonus + growth


static func level_bonus(skill: Dictionary, level: int, passive_level: int) -> float:
	var levels := clampi(level, 0, skill.levelScalingCap) + clampi(passive_level, 0, skill.levelScalingCap)
	return levels * skill.bonusPerLevel


func remaining() -> float:
	return started + duration - field.clock


# Choose independently, so a stronger attack buff cannot mask a better defense buff.
# Compute from current equipment each time, including after a stronger effect expires.
static func apply_strongest(totals: Dictionary, buffs: Dictionary) -> void:
	var attack := 1.0
	var defense := 1.0
	for id: String in buffs:
		var buff = buffs[id]
		if not buff or not is_instance_valid(buff.field) or buff.remaining() <= 0:
			continue
		attack = maxf(attack, buff.attack_factor)
		defense = maxf(defense, buff.defense_factor)
	totals.attack *= attack
	if totals.has("offhandAttack"):
		totals.offhandAttack *= attack
	totals.defense *= defense
