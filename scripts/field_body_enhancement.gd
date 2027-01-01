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


# Only the multipliers are fixed on cast. Equipment can change during the buff.
func apply(totals: Dictionary) -> void:
	if remaining() <= 0:
		return
	totals.attack *= attack_factor
	if totals.has("offhandAttack"):
		totals.offhandAttack *= attack_factor
	totals.defense *= defense_factor
