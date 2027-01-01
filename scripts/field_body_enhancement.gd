extends RefCounted

const ID := "body_enhancement"
const Fx := preload("res://scripts/field_body_enhancement_fx.gd")

var fx := Fx.new()
var field: Control
var started: float
var duration: float
var attack_factor: float
var defense_factor: float


func _init(owner_field: Control, skill: Dictionary, level: int, aura: int) -> void:
	field = owner_field
	started = field.clock
	duration = skill.effectDuration / 1000.0
	var levels := clampi(level, 0, skill.levelScalingCap) + clampi(aura, 0, skill.levelScalingCap)
	var growth: float = levels * skill.bonusPerLevel
	attack_factor = 1.0 + skill.attackBonus + growth
	defense_factor = 1.0 + skill.defenseBonus + growth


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
