extends Control

signal returned(rescue_message: String)

enum RescueCause { DEFEAT, EXHAUSTION }
enum DamageKind { DIRECT, GROUND_FIRE, STATUS }

const FONT: Font = preload("res://assets/fonts/game_font.tres")
const CombatLog := preload("res://scripts/field_combat_log.gd")
const QuestHUD := preload("res://scripts/field_quest_hud.gd")
const Care := preload("res://scripts/party_care.gd")
const PartyHUD := preload("res://scripts/field_party_hud.gd")
const FieldLoot := preload("res://scripts/field_loot.gd")
const FieldActionFx := preload("res://scripts/field_action_fx.gd")
# A direct city shortcut, never part of the normal expedition or journal lists.
const BOSS_TEST := {
	"id": "boss_test", "name": "보스 테스트", "type": "테스트", "maps": 1, "terrain": "grassland",
	"floors": [{"width": 1800, "height": 1800, "monsters": [], "trees": [], "walls": [], "no_respawn": true}]
}
const RaidArena := preload("res://scripts/raid_arena.gd")
const Threat := preload("res://scripts/field_threat.gd")
const FieldParty := preload("res://scripts/field_party.gd")
const RaidCompany := preload("res://scripts/raid_company.gd")
const RaidSigns := preload("res://scripts/raid_signs.gd")
const RAID_TEST := {
	"id": "death_knight_raid", "name": "죽음의 기사 · 푸른 봉인실", "type": "테스트", "maps": 1,
	"floors": [{"width": RaidArena.SIZE.x, "height": RaidArena.SIZE.y, "trees": [], "walls": [],
		"monsters": [{"kind": "death_knight", "boss": true, "x": RaidArena.BOSS.x, "y": RaidArena.BOSS.y}],
		"no_respawn": true}]
}
const TEST_BOSSES := {
	"slime_king": "대왕슬라임", "hobgoblin": "홉고블린", "gray_wolf": "붉은 늑대", "bandit_leader": "도적 두목",
	"redmane_boar": "흰색 갈기", "skeleton_knight": "해골 기사",
	"red_hood_bandit_leader": "붉은 두건 도적단 두목",
	"queen_spider": "거대 여왕 거미", "death_knight": "죽음의 기사",
}
const Obstacles := preload("res://scripts/field_obstacles.gd")
const Meadow := preload("res://scripts/field_meadow.gd")
const Cave := preload("res://scripts/field_cave.gd")
const Forest := preload("res://scripts/field_forest.gd")
const Outpost := preload("res://scripts/guild_outpost.gd")
const TILE := 64
const GRASSLAND_ATLAS := preload("res://assets/terrain/grassland32.png")
const HIT_FLASH_DURATION := 0.20
const HIT_FLASH_COLOR := Color("#ff303b")
const NOTICE_DURATION := 1.1
const NOTICE_GAP := 8.0
const NOTICE_BOTTOM := 19.0
const DETECTION_DISTANCE := 162.0
const BOSS_DETECTION_DISTANCE := 243.0
enum Behavior { IDLE, PATROL, CHASE }
const SLIME_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/Slime/1.png"),
	preload("res://resource/Sprites/Monster/Slime/2.png"),
	preload("res://resource/Sprites/Monster/Slime/3.png"),
	preload("res://resource/Sprites/Monster/Slime/4.png"),
]
const SLIME_KING_FRAMES: Array[Texture2D] = [
	preload("res://resource/Sprites/Monster/SlimeKing/1.png"),
	preload("res://resource/Sprites/Monster/SlimeKing/2.png"),
	preload("res://resource/Sprites/Monster/SlimeKing/3.png"),
	preload("res://resource/Sprites/Monster/SlimeKing/4.png"),
]
const SLIME_FPS := 4.0
const CAMERA_ZOOM := 1.0
const AdventurerPreview := preload("res://scripts/adventurer_preview.gd")
const FieldSlimeKing := preload("res://scripts/field_slime_king.gd")
const MonsterAttack := preload("res://scripts/monster_attack.gd")
const WhiteMane := preload("res://scripts/field_white_mane.gd")
const RedWolfSkills := preload("res://scripts/field_red_wolf.gd")
const Queen := preload("res://scripts/field_queen_spider.gd")
const SpiderSkills := preload("res://scripts/field_spider.gd")
const FieldAnimal := preload("res://scripts/field_animal.gd")
const BanditLeaderSkills := preload("res://scripts/field_bandit_leader.gd")
const RedHoodSlam := preload("res://scripts/field_red_hood_slam.gd")
const DeathStrike := preload("res://scripts/field_death_strike.gd")
const KnightSmash := preload("res://scripts/field_knight_smash.gd")
const HobgoblinSkills := preload("res://scripts/field_hobgoblin_skills.gd")
const HumanoidDash := preload("res://scripts/field_hobgoblin_dash.gd")
const FieldHumanoid := preload("res://scripts/field_humanoid.gd")
# Both goblin sprites already include their ground shadow.
const HUMANOIDS_WITH_GROUND_SHADOW := [
	"bandit", "bandit_leader", "red_hood_bandit", "red_hood_bandit_leader",
	"skeleton", "skeleton_elite", "skeleton_knight", "gnoll", "lizardman",
	"forest_troll", "wasteland_troll", "ogre", "corrupted_golem",
]
const FieldWeapon := preload("res://scripts/field_weapon.gd")
const OBJECT_SCALE := FieldWeapon.SCALE
const WEAPON_PIVOT_Y := -10
const HEALTH_BAR_GAP := 8.0
const FieldSkills := preload("res://scripts/field_skills.gd")
const GAUGE_FRAME := preload("res://resource/UI/field_gauge.png")
const JAB_WINDUP := 0.070
const JAB_CONTACT := 0.130
const JAB_RELEASE := 0.167
const JAB_END := 0.327
const JAB_REACH := 21.0 * OBJECT_SCALE
const JAB_SOUND := preload("res://assets/audio/jab.wav")
const JAB_HIT_SOUND := preload("res://assets/audio/jab_hit.wav")
const SLOT_SIZE := 44
const SLOT_GAP := 4
const SLOT_COUNT := 10

var region: Dictionary
var testing := false
var raid_test := false
var raid_spectating := false
var raid_id := ""
var raid_report := {}
var company: RaidCompany
var raid_score := preload("res://scripts/raid_score.gd").new()
var party := FieldParty.new()
var pet_safety := preload("res://scripts/pet_safety.gd").new()
var threat := Threat.new()
# Local sprite bounds, independent of world position and facing. Shared by
# enemies targeting the same adventurer and discarded with this expedition.
var _body_shapes := {}
var _attack_epoch := 0
var _source: Dictionary = {}
var pet_participants := {}
var pet_greeting := ""
var original_player: Dictionary
var original_log: Array[String]
var floor_index := 0
var position_on_map := Vector2.ZERO
var world_size := Vector2.ZERO
var floor_data: Dictionary
var enemy_navigation: AStarGrid2D
var navigation: AStarGrid2D
var outpost: Outpost
var forest: Forest
var obstacles: Obstacles
var grassland: Meadow
var meadow_layouts: Array = []
var waypoints := PackedVector2Array()
var tree_art: Texture2D
var world_view := Node2D.new()
var dungeon_ground: Node2D
var dungeon_tiles: Array[Texture2D] = []
var camera := Vector2.ZERO
var enemies: Array[Dictionary] = []
var loot: Array[Dictionary] = []
var trip: Dictionary = {}
var receipt: FieldLoot.Receipt
var combat_log := CombatLog.new()
var quest_hud: QuestHUD
var party_hud: PartyHUD
var boss_targets := preload("res://scripts/field_boss_targets.gd").new()
var status_cards := preload("res://scripts/field_status_cards.gd").new()
var loot_panel := FieldLoot.new()
var shots: Array[Dictionary] = []
var effects: Array[Dictionary] = []
var visited: Dictionary = {}
var region_boss := ""
var dominant_species := ""
var cooldowns: Dictionary
var skills := FieldSkills.new(self)
var combat_activity := preload("res://scripts/combat_activity.gd").new()
var shortcuts := preload("res://scripts/field_shortcuts.gd").new()
var action_fx := FieldActionFx.new()
var cooldown_labels: Array[Label] = []
var cooldown_tenths := PackedInt32Array()
var field_companions: Array[Dictionary] = []
var player_bleed: Dictionary = {}
var player_poison: Dictionary = {}
var venom_shots: Array[SpiderSkills.Venom] = []
var player_lift: Dictionary = {}
var player_stun_until := 0.0
var player_stun_duration := 0.0
var companion_hp := {}  # Roster index to HP for this expedition, including floor changes.
var jab_audio := AudioStreamPlayer.new()
var attack_delay := 0.0
var attack_held := false
var attack_elapsed := 0.0
var attack_duration := 0.0
var attack_sprite: Dictionary
var swing: FieldWeapon.Swing
var spear_carry := FieldWeapon.SpearCarry.new()
var attack_kind := ""
var skill_swing := false
var attack_damage := 0.0
var attack_stun_chance := 0.0
var aim_direction := Vector2.LEFT
var attack_direction := Vector2.LEFT
var cut_center := Vector2.ZERO
var hit_enemies: Array[Dictionary] = []
var practiced_swing := false
var next_defense_practice: Dictionary = {}
var attack_slot := "left"
var pending_offhand: Dictionary
var clock := 0.0
var food_hud := preload("res://scripts/satiety_hud.gd").new()
var last_attack := -10.0
var running := false
var player_hit_until := 0.0
var last_combat := -10.0
var recovery_clock := 0.0
var walking := false
var facing := -1
var quick_buttons: Array[Button] = []
var locomotion_time := 0.0
var walk_target := Vector2(-1, -1)
var closed := false
var title_label: Label

var resources: Dictionary = {}
var terrain_seed := randi()
var grassland_tiles := PackedByteArray()
var tile_columns := 0
var ground_tile_size := TILE
var meadow: Texture2D
var adventurers: Texture2D
var exits: Button


func _ready() -> void:
	# Roll once per outing. Bonus monsters stay inside their own species' zone.
	if region.has("bossPool"):
		region_boss = region.bossPool.pick_random()
		dominant_species = Game.data.monsters[region_boss].baseKind
	raid_test = region.id == RAID_TEST.id
	testing = raid_test or region.id == BOSS_TEST.id
	if testing:
		# Keep normal combat, equipment and skill behavior on an expendable copy.
		original_player = Game.player
		original_log = Game.log_entries
		Game.player = original_player.duplicate(true)
		Game.log_entries = original_log.duplicate()
	else:
		combat_activity.begin(Game.player, Game.data.items)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if raid_test:
		meadow = load("res://assets/terrain/blue_seal.png")
	elif region.floors[0].has("outpost"):
		meadow = Game.texture("assets/terrain/%s.png" % region.floors[0].outpost)
	elif region.get("terrain") == "grassland":
		if not testing and region.id != "madris_grassland":
			meadow_layouts = Meadow.layouts_for(region.id)
		if meadow_layouts.is_empty():
			meadow = GRASSLAND_ATLAS
			ground_tile_size = meadow.get_height()
	elif not region.floors[0].has("grove") and not region.floors[0].has("cave"):
		meadow = Game.texture("assets/terrain/cave.png" if region.type == "던전" else "assets/terrain/meadow-variants64.png")
	adventurers = Game.texture("assets/adventurers.png")
	cooldowns = Game.player.get_or_add("skillCooldowns", {})
	add_child(jab_audio)
	add_child(world_view)
	world_view.draw.connect(_draw_world)
	resized.connect(_update_camera)
	_hud()
	add_child(loot_panel)
	loot_panel.take_requested.connect(_pickup)
	if not testing:
		party.assemble()
	_enter_floor(0, false)
	if raid_test:
		raid_id = Game.raid.battle_id()
		raid_score.begin(self)
		if Game.player.hp <= 0:
			_watch_raid()
	# The same departure roster and haul survive every floor change.
	if not testing:
		trip = Game.loot.begin(region.name, party.actors)
		if not trip.is_empty():
			receipt = FieldLoot.Receipt.new()
			add_child(receipt)


# A skill can hold its victims while the victim is aiming back at the boss.
# Break that cycle even on a mid-cast return or a floor change.
func _release_targets() -> void:
	for ally: Dictionary in allied_units():
		ally.erase("focus")
		ally.erase("strike")
		if ally.has("shield_ai"):
			ally.shield_ai.bash.cancel()
		FieldParty.Positions.clear(ally)


func _exit_tree() -> void:
	skills.clear_enhancement()
	skills.holy.reset()
	_release_targets()
	if testing:
		Game.player = original_player
		Game.log_entries = original_log


func _summon_test_boss(kind: String) -> void:
	if not testing or raid_test or closed or not TEST_BOSSES.has(kind):
		return
	# Repeated tests can share the arena without retaining defeated bosses.
	for i in range(enemies.size() - 1, -1, -1):
		if enemies[i].hp <= 0 and enemies[i].hit_until <= clock:
			enemies.remove_at(i)
	enemies.append(_spawn(kind, _test_spawn_point(), "", true))
	world_view.queue_redraw()


func _test_spawn_point() -> Vector2:
	# Prefer the v318 center. Keep new bosses and their health bars distinguishable.
	var center := world_size / 2
	var count := TEST_BOSSES.size()
	const SPACING := 112.0
	# Reserve one position per button on the ring plus the center for repeat summons.
	var radius := maxf(160.0, ceilf(SPACING / (2.0 * sin(PI / count))))
	for i in count + 1:
		var at := center if i == 0 else center + Vector2.from_angle((i - 1) * TAU / count) * radius
		if not enemies.any(func(e: Dictionary): return e.hp > 0 and e.at.distance_squared_to(at) < SPACING * SPACING):
			return at
	return center


func _hud() -> void:
	add_child(combat_log)
	add_child(status_cards)
	status_cards.setup(combat_log)
	if testing and not raid_test:
		var heading := VBoxContainer.new()
		heading.position = Vector2(16, 10)
		resized.connect(func(): heading.position.x = 16 + maxf(0, (size.x - world_size.x * CAMERA_ZOOM) / 2))
		heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(heading)
		title_label = _hud_label(heading, 28)
		title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var summons := GridContainer.new()
		summons.columns = 3
		summons.mouse_filter = Control.MOUSE_FILTER_IGNORE
		heading.add_child(summons)
		for kind: String in TEST_BOSSES:
			var summon := _button(summons, TEST_BOSSES[kind], _summon_test_boss.bind(kind))
			summon.theme_type_variation = &"CreatorChoice"
			summon.custom_minimum_size = Vector2(124, 46)
	else:
		title_label = _hud_label(self, 28)
		title_label.position = Vector2(294, 22)
		quest_hud = QuestHUD.new()
		add_child(quest_hud)
		if not testing:
			# Composite portraits, labels and meters before applying opacity.
			var overlay := CanvasGroup.new()
			overlay.self_modulate.a = 0.8
			add_child(overlay)
			party_hud = PartyHUD.new()
			overlay.add_child(party_hud)
			party_hud.command_requested.connect(_party_command)
	exits = _button(self, "레이드 철수" if raid_test else "도시 귀환", _return_to_city)
	var exit_size := exits.get_combined_minimum_size() + Vector2(12, 12)
	exits.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	exits.offset_left = -exit_size.x / 2
	exits.offset_right = exit_size.x / 2
	exits.offset_top = 8
	exits.offset_bottom = 8 + exit_size.y
	exits.hide()

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_bottom", 4)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.size_flags_vertical = Control.SIZE_SHRINK_END
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", SLOT_GAP)
	margin.add_child(column)
	var meters := HBoxContainer.new()
	meters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meters.add_theme_constant_override("separation", SLOT_GAP)
	column.add_child(meters)
	_add_meter(meters, "hp", "HP", Color("#ad4845"))
	_add_meter(meters, "mp", "MP", Color("#427ea6"))
	_add_meter(meters, "sp", "SP", Color("#50855b"))
	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation", SLOT_GAP)
	column.add_child(slots)
	for index in SLOT_COUNT:
		_add_slot(slots, index)
	slots.add_child(shortcuts)
	shortcuts.setup(quick_buttons, SLOT_COUNT * (SLOT_SIZE + SLOT_GAP) - SLOT_GAP)
	shortcuts.dash_requested.connect(_dash)
	refresh_slots()
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", SLOT_GAP)
	column.add_child(pair)
	_add_meter(pair, "actionPoints", "행동력", Color("#ab7d3f"))
	_add_meter(pair, "satiety", "포만감", Color("#63955a"))
	add_child(boss_targets)
	# Container layout and pet scrolling can finish after the combat tick.
	resources.hp.meter.item_rect_changed.connect(boss_targets.refresh.bind(self))
	if party_hud:
		party_hud.scroll.value_changed.connect(boss_targets.refresh.bind(self).unbind(1))
	add_child(food_hud)
	food_hud.setup(resources.satiety.meter, raid_test or not testing, true)
	_update_hud()


func _hud_label(parent: Control, font_size: int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("#fff4db"))
	label.add_theme_color_override("font_outline_color", Color("#2b201b"))
	label.add_theme_constant_override("outline_size", 4)
	parent.add_child(label)
	return label


func _add_meter(parent: Control, key: String, caption: String, tint: Color) -> void:
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.custom_minimum_size.y = 24
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var border := StyleBoxTexture.new()
	border.texture = GAUGE_FRAME
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		border.set_texture_margin(side, 5)
		border.set_content_margin(side, 4)
	frame.add_theme_stylebox_override("panel", border)
	parent.add_child(frame)
	var meter := ProgressBar.new()
	meter.size_flags_vertical = Control.SIZE_FILL
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.show_percentage = false
	meter.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	var fill := StyleBoxFlat.new()
	fill.bg_color = tint
	fill.border_width_top = 2
	fill.border_color = tint.lightened(0.30)
	meter.add_theme_stylebox_override("fill", fill)
	frame.add_child(meter)
	var label := _hud_label(meter, 17)
	meter.custom_minimum_size.y = label.get_theme_font("font").get_height(label.get_theme_font_size("font_size"))
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	resources[key] = {"meter": meter, "label": label, "caption": caption, "previous": -1.0}
	if key == "hp":
		var ward_bar := ColorRect.new()
		ward_bar.color = Color("#ffcb55")
		ward_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ward_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		ward_bar.offset_top = -2
		ward_bar.offset_bottom = 1
		ward_bar.hide()
		meter.add_child(ward_bar)
		resources[key].ward_bar = ward_bar


func _add_slot(parent: Control, index: int) -> void:
	var button := _button(parent, "", _use_slot.bind(index, true))
	button.custom_minimum_size = Vector2.ONE * SLOT_SIZE
	quick_buttons.append(button)
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width", 28)
	var number := _hud_label(button, 14)
	number.text = str((index + 1) % 10)
	number.position = Vector2(4, 1)
	var cover := _hud_label(button, 19)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cover.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var shade := StyleBoxFlat.new()
	shade.bg_color = Color("#19141bcc")
	shade.content_margin_top = 12 # Leave room for the selected slot's number.
	cover.add_theme_stylebox_override("normal", shade)
	cover.hide()
	cooldown_labels.append(cover)
	cooldown_tenths.append(0)


func refresh_slots() -> void:
	skills.shield.validate(self)
	# Do not resume a charge or an unfinished aura windup with a different weapon.
	if (skills.charge and Game.item_at_slot(attack_slot).get("type") != skills.charge.weapon) \
			or (skills.winding_strike() and Game.item_at_slot(attack_slot).get("type") != skills.heavy_swing.weapon) \
			or (skills.wave and not skills.wave.launched and Game.item_at_slot(attack_slot).get("type") != skills.wave.weapon):
		attack_duration = 0.0
		skills.interrupt_motion()
	if not testing:
		combat_activity.equip(Game.player, Game.data.items)
	for actor: Dictionary in party.actors:
		Game.Potions.refresh(actor)
	if quest_hud:
		quest_hud.refresh()
	shortcuts.refresh_consumables()
	_update_dash_slot()
	for index in quick_buttons.size():
		var button := quick_buttons[index]
		var skill: Dictionary = Game.data.active.get(_slot_skill(index), {})
		button.disabled = skill.is_empty()
		button.icon = Game.texture(skill.get("icon", ""))
		button.tooltip_text = "" if skill.is_empty() else "%s, %s" % [skill.name, FieldSkills.tooltip_description(skill)]


func _slot_skill(index: int) -> String:
	var quick: Array = Game.player.quickSlots
	if index >= quick.size():
		return ""
	var id := str(quick[index]).trim_prefix("skill:")
	return id if id != "dash" and Game.data.active.has(id) and Game.player.activeSkills.has(id) else ""


func _use_slot(index: int, from_button := false) -> void:
	var id := _slot_skill(index)
	if not id.is_empty():
		skills.select(id, from_button)


func _button(parent: Node, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _equip_monster(actor: Dictionary, equipped := "") -> void:
	var kind: String = actor.kind
	var weapon := ""
	if kind in ["goblin", "hobgoblin", "orc", "death_knight"] or kind in FieldHumanoid.SKELETONS or kind in FieldHumanoid.BANDITS:
		actor.humanoid = FieldHumanoid.new(kind, equipped)
		weapon = actor.humanoid.weapon
	else:
		# Monsters without a layered rig can also have a sheet loadout.
		weapon = Game.choose_monster_weapon(kind, equipped)
	actor.weapon = weapon
	actor.combat = Game.monster_stats(kind, weapon)
	if testing or kind == "death_knight" or actor.has("companion"):
		return
	var maximum := party.enemy_max_hp(actor.combat.max, actor.get("boss", false) or Threat.boss(self, actor))
	if maximum != actor.combat.max:
		# Unarmed monsters can share the catalog entry used for XP and pet growth.
		if is_same(actor.combat, Game.data.monsters[kind]):
			actor.combat = actor.combat.duplicate()
		actor.combat.max = maximum


func _spawn(type: String, at: Vector2, weapon := "", boss := false, companion := false) -> Dictionary:
	var actor := {"kind": type, "at": at, "home": at, "cooldown": 0.0, "hit_until": 0.0, "tame_reaction_until": 0.0, "respawn": 0.0, "boss": boss}
	if companion:
		actor.companion = true
	_reset_behavior(actor)
	_equip_monster(actor, weapon)
	actor.hp = float(actor.combat.max)
	if type in ["wolf", "gray_wolf", "boar", "redmane_boar", "giant_spider", "armored_spider", "blade_spider", "queen_spider"]:
		actor.animal = FieldAnimal.new(type)
	# Use the resting body to keep contact stable while the sprite bobs or walks.
	var body := _enemy_bounds(actor, true)
	actor.contact_offset = body.position + body.size * Vector2(0.5, 0.6) - at.round()
	actor.contact_half_size = (body.size * Vector2(0.28, 0.22)).clamp(Vector2(4, 3), Vector2(40, 33))
	return actor


func _enter_floor(index: int, right: bool) -> void:
	_release_targets()
	# A dungeon floor emptied by taming is still a visited, cleared floor.
	if not enemies.is_empty() or (not floor_data.is_empty() and region.type == "던전"):
		# Discard pending telegraphs before this floor is cached.
		for actor: Dictionary in enemies:
			actor.erase("strike")
			Threat.clear(actor)
			actor.erase("party_protected_until")
			actor.erase("party_protected_epoch")
			if actor.has("humanoid"):
				actor.humanoid.stop_attack()
			if actor.has("dash") or actor.has("animal_skills"):
				_reset_behavior(actor)
			elif actor.has("king"):
				if actor.king.phase == FieldSlimeKing.Phase.JUMP:
					actor.at = actor.king.origin
				_reset_behavior(actor)
		visited[floor_index] = {"enemies": enemies, "loot": loot}
	attack_held = false
	attack_duration = 0.0
	spear_carry = FieldWeapon.SpearCarry.new()
	pending_offhand = {}
	var transferring := index != floor_index and not floor_data.is_empty()
	floor_index = index
	enemies = []
	loot = []
	# Projectiles and knock-up coordinates belong to a floor. Timed effects
	# belong to the expedition and use the uninterrupted field clock.
	var dodge_until := skills.dodge_until
	skills.reset()
	if transferring:
		skills.dodge_until = dodge_until
	else:
		player_bleed.clear()
		player_poison.clear()
		player_stun_until = 0.0
		player_stun_duration = 0.0
	venom_shots.clear()
	player_lift.clear()
	status_cards.refresh(self, exhausted())
	action_fx.reset()
	shots.clear()
	effects.clear()
	walk_target = Vector2(-1, -1)
	waypoints.clear()
	floor_data = region.floors[index]
	world_size = Vector2(floor_data.width, floor_data.height)
	if meadow == GRASSLAND_ATLAS:
		tile_columns = ceili(world_size.x / ground_tile_size)
		grassland_tiles.resize(tile_columns * ceili(world_size.y / ground_tile_size))
		var terrain_rng := RandomNumberGenerator.new()
		terrain_rng.seed = hash([terrain_seed, region.id, index])
		var last_variant := int(meadow.get_width() / ground_tile_size) - 1
		for cell in grassland_tiles.size():
			grassland_tiles[cell] = terrain_rng.randi_range(0, last_variant)
	position_on_map = Vector2(world_size.x - 145 if right else 145, world_size.y / 2)
	if testing and not raid_test:
		position_on_map.x = 112
	navigation = null
	enemy_navigation = null
	outpost = null
	forest = null
	obstacles = null
	grassland = null
	if not floor_data.trees.is_empty():
		tree_art = Game.texture("assets/field-trees.png")
	if raid_test:
		obstacles = RaidArena.new()
		navigation = obstacles.movement
	elif not meadow_layouts.is_empty():
		grassland = Meadow.new(meadow_layouts[index], world_size, index == 1)
		grassland_tiles = grassland.tiles
		meadow = grassland.ground
	elif floor_data.has("cave"):
		obstacles = Cave.new(floor_data.cave, world_size)
		navigation = obstacles.movement
		meadow = load("res://assets/terrain/spider_cave/%s.png" % floor_data.cave)
	elif floor_data.has("grove"):
		forest = Forest.new(floor_data.grove, world_size)
		obstacles = forest
		navigation = forest.movement
		meadow = load("res://assets/terrain/forest/%s.png" % floor_data.grove)
	elif floor_data.has("outpost"):
		outpost = Outpost.new(floor_data.outpost)
		navigation = outpost.movement
	elif not floor_data.walls.is_empty():
		navigation = AStarGrid2D.new()
		navigation.region = Rect2i(0, 0, 38, 29)
		navigation.cell_size = Vector2.ONE * TILE
		navigation.offset = Vector2.ONE * TILE / 2
		navigation.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
		navigation.update()
		for y in range(29):
			for x in range(38):
				navigation.set_point_solid(Vector2i(x, y), not floor_data.walls[y * 38 + x])
	# Retain static tile commands across camera movement. This canvas
	# shares the exact world transform and is invalidated on floor change.
	if navigation and not obstacles and not outpost and meadow and meadow.get_width() == TILE * 2:
		if not dungeon_ground:
			var atlas := meadow.get_image()
			for i in 2:
				dungeon_tiles.append(ImageTexture.create_from_image(atlas.get_region(Rect2i(i * TILE, 0, TILE, TILE))))
			dungeon_ground = Node2D.new()
			dungeon_ground.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
			dungeon_ground.show_behind_parent = true
			world_view.add_child(dungeon_ground)
			dungeon_ground.draw.connect(_draw_dungeon_ground)
		dungeon_ground.show()
		dungeon_ground.queue_redraw()
	elif dungeon_ground:
		dungeon_ground.hide()
	if visited.has(index):
		enemies = visited[index].enemies
		loot = visited[index].loot
	else:
		for spawn: Dictionary in floor_data.monsters:
			if spawn.get("dominantOnly", false) and spawn.kind != dominant_species:
				continue
			var boss: bool = spawn.get("boss", false)
			var kind: String = region_boss if boss and not region_boss.is_empty() else spawn.kind
			var enemy := _spawn(kind, Vector2(spawn.x, spawn.y), "", boss)
			enemy.spawn_index = spawn.get("spawn", -1)
			enemies.append(enemy)

	if raid_test:
		field_companions.clear()
		# The sign-up list already includes registered followers, in party order.
		var participants := Game.raid.participants()
		var slots := RaidArena.formation(participants.size())
		position_on_map = slots[0]
		company = RaidCompany.new(self, participants, slots)
		threat.enter(self)
	else:
		party.enter(self, right)
		threat.enter(self)
		if party_hud:
			party_hud.rebuild(self)
			party_hud.refresh(self)
	boss_targets.refresh(self)
	_separate_monsters()
	title_label.text = "%s %d층" % [region.name, index + 1] if floor_data.has("cave") else region.name
	exits.visible = _is_exit()
	_update_camera()
	_refresh_loot()
	world_view.queue_redraw()


func _keyboard_movement() -> Vector2:
	var movement := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		movement.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		movement.y += 1
	if Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		movement.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		movement.x += 1
	return movement


func _process(delta: float) -> void:
	if closed or region.is_empty():
		return
	clock += delta
	# Expire the ally modifier before any attacks can use the previous frame's stats.
	if skills.holy.blessing:
		skills.holy.sync_blessing()
	Game.tick_consumables(delta)
	_tick_periodic_damage(player_bleed, {}, "출혈")
	if not closed:
		_tick_periodic_damage(player_poison, {}, "중독")
	if closed:
		return
	action_fx.advance(clock)
	if not testing and Game.tick_exploration(delta) > 0:
		if Game.player.actionPoints in [30, 20, 10]:
			Toast.post("행동력이 %d 남았습니다." % Game.player.actionPoints)
		if int(Game.player.actionPoints) <= 0:
			_rescue(RescueCause.EXHAUSTION)
			return
	for key: String in cooldowns:
		cooldowns[key] = maxf(0.0, float(cooldowns[key]) - delta)
	var movement := _keyboard_movement()
	if movement != Vector2.ZERO:
		walk_target = Vector2(-1, -1)
		waypoints.clear()
	elif walk_target.x >= 0:
		while obstacles and not waypoints.is_empty() and _open_segment(position_on_map, waypoints[0]):
			walk_target = waypoints[0]
			waypoints.remove_at(0)
		if position_on_map.distance_to(walk_target) < (1.0 if outpost or obstacles else 8.0):
			if waypoints.is_empty():
				walk_target = Vector2(-1, -1)
			else:
				walk_target = waypoints[0]
				waypoints.remove_at(0)
		else:
			movement = position_on_map.direction_to(walk_target)
	var previous := position_on_map
	# Share this frame’s stats for movement, recovery and raid rescue estimates.
	# Attacks and incoming hits still recalculate power/defense after passive gains.
	var stats := Game.stats()
	var skill_moving := skills.leap != null or skills.charge != null
	var dashing := skills.dash_left > 0 or skill_moving
	if not raid_spectating:
		if skill_moving:
			# Advance skill movement before the camera and formation sample our feet.
			_tick_basic_attack(delta)
			movement = Vector2.ZERO
		_move_adventurer(movement, Input.is_key_pressed(KEY_SHIFT), delta, stats)
	if not company:
		party.orders.moved(self, previous, delta, dashing)
	_update_camera()
	if absf(position_on_map.y - world_size.y / 2) < 96:
		if position_on_map.x < 54 and floor_index > 0:
			_enter_floor(floor_index - 1, true)
		elif position_on_map.x > world_size.x - 54 and floor_index + 1 < int(region.maps):
			if region.type != "던전" or _floor_cleared():
				_enter_floor(floor_index + 1, false)
			else:
				Toast.post("다음 층으로 가려면 이 층의 적을 모두 처치하세요.")
	if not raid_spectating and attack_duration == 0.0 and not skills.shield.bashing() and skills.holy_cast.is_empty():
		_track_aim(screen_to_world(get_local_mouse_position()))
	var moved := not position_on_map.is_equal_approx(previous)
	if walking != moved:
		walking = moved
		locomotion_time = 0.0
	else:
		locomotion_time = fmod(locomotion_time + delta * (18 if running else (12 if walking else 6)), 4.0)
	if skills.charge and skills.charge.driving(attack_elapsed):
		running = moved
		locomotion_time = fmod(skills.charge.traveled / 16.0, 4.0)
	if not raid_spectating and not skill_moving:
		_tick_basic_attack(delta)
	if not testing:
		if moved:
			combat_activity.notice()
		combat_activity.advance(Game.player, delta)
	exits.visible = _is_exit()
	# New clutches join the update on the following frame.
	var expired_brood := false
	for index in enemies.size():
		var actor: Dictionary = enemies[index]
		_tick_enemy(actor, delta)
		if closed:
			return
		if actor.hp <= 0 and actor.has("brood_owner") and actor.hit_until <= clock:
			expired_brood = true
	# Repeated casts must not leave an ever-growing list of dead summons.
	if expired_brood:
		for i in range(enemies.size() - 1, -1, -1):
			var actor: Dictionary = enemies[i]
			if actor.hp <= 0 and actor.has("brood_owner") and actor.hit_until <= clock:
				enemies.remove_at(i)
	_tick_shots(delta)
	if not closed:
		_tick_venom()
	if closed:
		return
	skills.advance(delta)
	if company:
		company.advance(self, delta, stats)
		# Resolve after all damage events in this tick, including in-flight shots.
		if enemies[0].hp <= 0 or _raid_wiped():
			_finish()
			return
	else:
		_tick_companions(delta, stats.walkSpeed)
	_separate_monsters()
	recovery_clock += delta
	if recovery_clock >= 1.0:
		recovery_clock -= 1.0
		_recover_resources(stats)
	_update_hud(stats)
	_refresh_loot()
	world_view.queue_redraw()


func _recover_resources(maximum: Dictionary = Game.stats()) -> void:
	if not raid_spectating:
		Game.recover_second(Game.player, maximum, clock - last_combat)
	party.recover_second(clock)


func exhausted(threshold := -1.0) -> bool:
	if Game.player.sp <= 0:
		return true
	if not Game.player.get("spRecovering", false):
		return false
	return Game.player.sp < (Game.stats().spExhaustionThreshold if threshold < 0 else threshold)


func stun_party_member(ally: Dictionary, until: float) -> void:
	if until <= clock or (not ally.is_empty() and Care.protected(ally, clock)):
		return
	if not ally.is_empty():
		ally.stun_until = maxf(ally.get("stun_until", 0.0), until)
		ally.erase("strike")
		if ally.has("shield_ai"):
			ally.shield_ai.bash.cancel()
		FieldParty.Positions.clear(ally)
		if ally.has("humanoid"):
			ally.humanoid.stop_attack()
		return
	if player_stun_until <= clock:
		combat_log.affliction("기절")
	if until > player_stun_until:
		player_stun_until = until
		player_stun_duration = until - clock
	attack_duration = 0.0
	pending_offhand = {}
	skills.interrupt_motion()
	walk_target = Vector2(-1, -1)
	waypoints.clear()


func _move_adventurer(movement: Vector2, sprint: bool, delta: float, stats: Dictionary = Game.stats()) -> void:
	if clock < player_stun_until or skills.shield.bashing() or (skills.thrust and not skills.thrust.struck) \
			or skills.winding_strike() or (skills.wave and not skills.wave.launched):
		movement = Vector2.ZERO
	var recovering := exhausted(stats.spExhaustionThreshold)
	Game.player.spRecovering = recovering
	running = false
	if skills.dash_left > 0:
		skills.advance_dash(delta)
	elif not recovering and movement != Vector2.ZERO:
		var step_time := minf(delta, float(Game.player.sp) / stats.runSpCost) if sprint and stats.runSpCost > 0 else delta
		var before := position_on_map
		var distance: float = stats.walkSpeed * (1.5 if sprint else 1.0) * step_time
		if walk_target.x >= 0:
			distance = minf(distance, before.distance_to(walk_target))
		position_on_map = _move(before, movement.normalized() * distance)
		running = sprint and not position_on_map.is_equal_approx(before)
		if running:
			var remaining := maxf(0, float(Game.player.sp) - stats.runSpCost * step_time)
			# Keep sub-frame consumption, clearing float noise at exact SP boundaries.
			Game.player.sp = roundf(remaining) if absf(remaining - roundf(remaining)) < 1e-9 else remaining
			Game.player.spRecovering = Game.player.sp <= 0
	if not running:
		Game.recover_stamina(Game.player, stats, clock - last_attack, delta)


func _floor_cleared(index: int = floor_index) -> bool:
	# Walking back to the entrance leaves the final floor in this outing's cache.
	if index != floor_index and not visited.has(index):
		return false
	var occupants: Array = enemies if index == floor_index else visited[index].enemies
	for enemy: Dictionary in occupants:
		if enemy.hp > 0:
			return false
	return true


func _clamp_position(at: Vector2) -> Vector2:
	return at.clamp(Vector2(24, 24), world_size - Vector2(24, 24))


func _tile_at(at: Vector2) -> Vector2i:
	if obstacles:
		return Vector2i((at / Obstacles.CELL).floor())
	return Vector2i((at / (Outpost.CELL if outpost else TILE)).floor())


func _walkable_tile(tile: Vector2i) -> bool:
	return navigation == null or (navigation.is_in_boundsv(tile) and not navigation.is_point_solid(tile))


func _clear_line(from: Vector2, to: Vector2) -> bool:
	if obstacles:
		return obstacles.clear_segment(from, to, true)
	if outpost:
		return outpost.clear_segment(outpost.sight, from, to)
	if navigation == null:
		return true
	var steps := maxi(1, ceili(from.distance_to(to) / 12))
	var last := Vector2i(-1, -1)
	for i in steps + 1:
		var tile := Vector2i((from.lerp(to, float(i) / steps) / TILE).floor())
		if i > 0 and tile == last:
			continue
		if not _walkable_tile(tile):
			return false
		last = tile
	return true


func _set_destination(target: Vector2) -> void:
	var destination := _clamp_position(target)
	# Repeated taps must not restart the path at the centre of this cell.
	if navigation and not waypoints.is_empty() and waypoints[-1].is_equal_approx(destination) \
			and _open_segment(position_on_map, walk_target):
		return
	waypoints.clear()
	walk_target = destination
	if navigation == null:
		return
	var direct := _open_segment(position_on_map, destination) if outpost or obstacles else _clear_line(position_on_map, destination)
	if direct:
		return
	var start := _route_cell(navigation, position_on_map) if obstacles else _tile_at(position_on_map)
	var goal := _route_cell(navigation, destination) if obstacles else _tile_at(destination)
	if not _walkable_tile(start) or not _walkable_tile(goal):
		walk_target = Vector2(-1, -1)
		return
	waypoints = navigation.get_point_path(start, goal)
	if (outpost or obstacles) and not waypoints.is_empty():
		walk_target = waypoints[0]
		waypoints.remove_at(0)
		waypoints.append(destination)
	elif waypoints.size() > 1:
		walk_target = waypoints[1]
		waypoints.remove_at(0)
		waypoints.remove_at(0)
		waypoints.append(destination)
	else:
		walk_target = Vector2(-1, -1)


# In tile dungeons test each covered cell once, including the 12px foot
# margin. Only accept a shortcut if the entire swept rectangle is clear.
func _floor_clear(a: Vector2, b: Vector2) -> bool:
	var lo := Vector2i(((a.min(b) - Vector2(12, 12)) / TILE).floor())
	var hi := Vector2i(((a.max(b) + Vector2(12, 12)) / TILE).floor())
	if lo == hi:
		return _walkable_tile(lo)
	if not navigation.is_in_boundsv(lo) or not navigation.is_in_boundsv(hi):
		return false
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			if navigation.is_point_solid(Vector2i(x, y)):
				return false
	return true


func _passable(at: Vector2) -> bool:
	if obstacles:
		return obstacles.clear_segment(at, at)
	if outpost:
		return _walkable_tile(_tile_at(at))
	if navigation and not _floor_clear(at, at):
		return false
	for tree: Dictionary in floor_data.trees:
		if at.distance_squared_to(Vector2(tree.x, tree.y)) < 625:
			return false
	return true


func _can_step(from: Vector2, to: Vector2) -> bool:
	return obstacles.clear_segment(from, to) if obstacles else _passable(to)


func _move(origin: Vector2, displacement: Vector2) -> Vector2:
	if navigation == null and not obstacles and not outpost and floor_data.trees.is_empty():
		return _clamp_position(origin + displacement)
	var at := origin
	var steps := maxi(1, ceili(displacement.length() / 10))
	var offset := displacement / steps
	for i in range(steps):
		var goal := _clamp_position(at + offset)
		if obstacles and obstacles.clear_segment(at, goal):
			at = goal
			continue
		var horizontal := Vector2(goal.x, at.y)
		if _can_step(at, horizontal):
			at.x = goal.x
		var vertical := Vector2(at.x, goal.y)
		if _can_step(at, vertical):
			at.y = goal.y
	return at


func _airborne(actor: Dictionary) -> bool:
	if actor.has("king"):
		return actor.king.airborne(clock)
	return actor.get("technique") is DeathStrike and actor.technique.airborne(clock)


func _separate_monsters() -> void:
	var living: Array[Dictionary] = []
	var centers := PackedVector2Array()
	var extents := PackedVector2Array()
	for actor: Dictionary in enemies + field_companions:
		if actor.hp > 0 and not _airborne(actor):
			living.append(actor)
			centers.append(_contact_center(actor))
			extents.append(actor.contact_half_size)
	# Revisit contacts because moving one neighbour can touch the next.
	for pass_index in 4:
		var moved := false
		for i in living.size() - 1:
			var center := centers[i]
			var half := extents[i]
			for j in range(i + 1, living.size()):
				var offset := centers[j] - center
				if absf(offset.x) >= half.x + extents[j].x:
					continue
				var overlap := half + extents[j] - offset.abs()
				if overlap.x <= 0.01 or overlap.y <= 0.01:
					continue
				if _separate_pair(living[i], living[j], offset, overlap):
					moved = true
				# The next pair must see both positions, even after a subpixel wall slide.
				center = _contact_center(living[i])
				centers[i] = center
				centers[j] = _contact_center(living[j])
		if not moved:
			break


func _contact_center(actor: Dictionary) -> Vector2:
	var offset: Vector2 = actor.contact_offset
	if (actor.has("animal") and actor.animal.facing > 0) or (actor.has("humanoid") and actor.humanoid.facing > 0):
		offset.x = -offset.x
	return actor.at + offset


func _locked_in_skill(actor: Dictionary) -> bool:
	return actor.has("egg") or (actor.has("king") and actor.king.active()) \
		or (actor.has("dash") and actor.dash.active()) \
		or (actor.has("technique") and actor.technique.active()) \
		or (actor.has("animal_skills") and actor.animal_skills.active())


func _separate_pair(a: Dictionary, b: Dictionary, offset: Vector2, overlap: Vector2) -> bool:
	# Keep the warning and landing location fixed when other monsters crowd the boss.
	var fixed_a := _locked_in_skill(a) or (a.has("companion") and party.orders.stationary())
	var fixed_b := _locked_in_skill(b) or (b.has("companion") and party.orders.stationary())
	if fixed_a and fixed_b:
		return false
	var axis := Vector2.AXIS_X if overlap.x < overlap.y else Vector2.AXIS_Y
	for attempt in 2:
		var push := Vector2.ZERO
		push[axis] = overlap[axis] * (-1 if offset[axis] < 0 else 1)
		var start: Vector2 = a.at
		if not fixed_a:
			a.at = _move(start, -push * 0.5)
		# At a wall or map edge, let the other monster take up the remaining distance.
		var remainder: Vector2 = push + (a.at - start)
		var other_start: Vector2 = b.at
		if not fixed_b:
			b.at = _move(other_start, remainder)
		remainder -= b.at - other_start
		if not fixed_a and remainder.length_squared() > 0.0001:
			a.at = _move(a.at, -remainder)
		if not a.at.is_equal_approx(start) or not b.at.is_equal_approx(other_start):
			return true
		axis = Vector2.AXIS_Y if axis == Vector2.AXIS_X else Vector2.AXIS_X
	return false


func _reset_behavior(enemy: Dictionary) -> void:
	enemy.erase("armor_until")
	enemy.erase("strike")
	enemy.erase("knockback")
	if "질주" in Game.data.monsters[enemy.kind].get("skills", []):
		enemy.dash = HumanoidDash.new()
	if enemy.kind in ["hobgoblin", "bandit_leader"]:
		enemy.technique = BanditLeaderSkills.new() if enemy.kind == "bandit_leader" else HobgoblinSkills.new()
	elif enemy.kind == "red_hood_bandit_leader":
		enemy.technique = RedHoodSlam.new()
	elif enemy.kind == "skeleton_knight":
		enemy.technique = KnightSmash.new()
	elif enemy.kind == "death_knight":
		enemy.technique = DeathStrike.new()
	elif enemy.kind == "queen_spider":
		enemy.erase("flights")
		enemy.animal_skills = Queen.new()
	elif enemy.kind in SpiderSkills.RULES:
		enemy.animal_skills = SpiderSkills.new(enemy.kind)
	elif enemy.kind == "redmane_boar":
		enemy.animal_skills = WhiteMane.new()
	elif enemy.kind == "gray_wolf":
		enemy.animal_skills = RedWolfSkills.new()
	elif enemy.kind == "slime_king":
		enemy.king = FieldSlimeKing.new(SLIME_KING_FRAMES[0])
	enemy.behavior = Behavior.IDLE
	enemy.wait = randf_range(0.4, 4.0) if randf() < 0.5 else 0.0
	enemy.destination = enemy.home
	enemy.notice_until = -1.0
	Threat.clear(enemy)
	enemy.erase("party_protected_until")
	enemy.erase("party_protected_epoch")
	enemy.route = PackedVector2Array()
	enemy.repath_at = 0.0
	enemy.route_goal = enemy.home


func _rest(enemy: Dictionary) -> void:
	enemy.behavior = Behavior.IDLE
	enemy.wait = randf_range(2.0, 4.0)


func _open_segment(from: Vector2, to: Vector2) -> bool:
	if obstacles:
		return obstacles.clear_segment(from, to)
	if outpost:
		return outpost.clear_segment(navigation, from, to)
	if from.is_equal_approx(to):
		return _passable(from)
	if navigation and (from.distance_squared_to(to) > 256 * 256 or not _floor_clear(from, to)):
		for offset: Vector2 in [Vector2(-12, -12), Vector2(12, -12), Vector2(-12, 12), Vector2(12, 12)]:
			if not _clear_line(from + offset, to + offset):
				return false
	for tree: Dictionary in floor_data.trees:
		var trunk := Vector2(tree.x, tree.y)
		if Geometry2D.get_closest_point_to_segment(trunk, from, to).distance_squared_to(trunk) < 625:
			return false
	return true


func _patrol(enemy: Dictionary, step: float, delta: float) -> void:
	if enemy.kind == "queen_spider":
		return
	if enemy.behavior == Behavior.IDLE:
		enemy.wait -= delta
		if enemy.wait > 0:
			return
		for attempt in 16:
			var target := _clamp_position(enemy.home + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(48, 160))
			if enemy.at.distance_to(target) >= 32 and _open_segment(enemy.at, target):
				enemy.destination = target
				enemy.behavior = Behavior.PATROL
				break
		if enemy.behavior == Behavior.IDLE:
			_rest(enemy)
			return
	var previous: Vector2 = enemy.at
	enemy.at = _move(previous, (enemy.destination - previous).limit_length(step))
	if enemy.at.distance_to(enemy.destination) < 1 or previous.is_equal_approx(enemy.at):
		_rest(enemy)


func _enemy_grid() -> AStarGrid2D:
	if navigation:
		return navigation
	if enemy_navigation == null:
		enemy_navigation = AStarGrid2D.new()
		var cell := 32
		enemy_navigation.region = Rect2i(Vector2i.ZERO, Vector2i((world_size / cell).ceil()))
		enemy_navigation.cell_size = Vector2.ONE * cell
		enemy_navigation.offset = Vector2.ONE * cell / 2
		enemy_navigation.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		enemy_navigation.update()
		for tree: Dictionary in floor_data.trees:
			var trunk := Vector2(tree.x, tree.y)
			var center := Vector2i(trunk / cell)
			for y in range(center.y - 2, center.y + 3):
				for x in range(center.x - 2, center.x + 3):
					var tile := Vector2i(x, y)
					if enemy_navigation.is_in_boundsv(tile) and enemy_navigation.get_point_position(tile).distance_to(trunk) < 38:
						enemy_navigation.set_point_solid(tile)
	return enemy_navigation


func _route_cell(grid: AStarGrid2D, at: Vector2) -> Vector2i:
	var center := Vector2i((at / grid.cell_size).floor())
	# On centred grids the containing cell is a closest candidate. Check
	# its approach before considering neighbours on the other side of a corner.
	if grid.offset == grid.cell_size * 0.5 and grid.is_in_boundsv(center) and not grid.is_point_solid(center):
		var cell := grid.get_point_position(center)
		if _clamp_position(cell) == cell and _open_segment(at, cell):
			return center
	# At the edge of a trunk the 3x3 neighbourhood can lie entirely
	# within the pathfinder's clearance margin. Try one extra ring only
	# when the nearest ring has no directly reachable tile.
	for radius in [1, 2]:
		var nearest := Vector2i(-1, -1)
		var best := INF
		for y in range(center.y - radius, center.y + radius + 1):
			for x in range(center.x - radius, center.x + radius + 1):
				if radius == 2 and absi(x - center.x) < 2 and absi(y - center.y) < 2:
					continue
				var tile := Vector2i(x, y)
				if not grid.is_in_boundsv(tile) or grid.is_point_solid(tile):
					continue
				var point := grid.get_point_position(tile)
				var distance := point.distance_squared_to(at)
				if distance < best and _clamp_position(point) == point and _open_segment(at, point):
					nearest = tile
					best = distance
		if nearest.x >= 0:
			return nearest
	return Vector2i(-1, -1)


func _pursue_point(enemy: Dictionary, destination: Vector2, step: float) -> void:
	var target := destination
	if _open_segment(enemy.at, destination):
		enemy.route.clear()
		enemy.repath_at = 0.0
	else:
		if (outpost or obstacles) and not enemy.route.is_empty() and not _open_segment(enemy.at, enemy.route[0]):
			enemy.route.clear()
			enemy.repath_at = 0.0
		if clock >= enemy.repath_at and (enemy.route.is_empty() or enemy.route_goal.distance_to(destination) > 24) \
				and (not company or not enemy.has("member") or company.allow_path(enemy)):
			var grid := _enemy_grid()
			var start := _route_cell(grid, enemy.at)
			var end := _route_cell(grid, destination)
			enemy.route.clear()
			if start.x >= 0 and end.x >= 0:
				enemy.route = grid.get_point_path(start, end)
			enemy.repath_at = clock + 0.8
			enemy.route_goal = destination
		# Pop the visible prefix once, even on long straight corridors.
		var skip := 0
		while skip + 1 < enemy.route.size() and _open_segment(enemy.at, enemy.route[skip + 1]):
			skip += 1
		if skip > 0:
			enemy.route = enemy.route.slice(skip)
		if enemy.route.is_empty():
			return
		target = _clamp_position(enemy.route[0])
		if enemy.at.distance_to(target) < 1:
			enemy.route.remove_at(0)
	enemy.at = _move(enemy.at, (target - enemy.at).limit_length(step))


func _engage(enemy: Dictionary) -> void:
	enemy.notice_until = clock + NOTICE_DURATION
	if enemy.behavior == Behavior.CHASE:
		return
	enemy.behavior = Behavior.CHASE
	if enemy.get("technique") is DeathStrike:
		enemy.technique.engage(clock)
	var special = enemy.get("animal_skills")
	if special is Queen:
		special.engage(clock)
	elif special:
		special.first_ready = clock + (0.4 if enemy.kind == "gray_wolf" else 0.25)
	if enemy.has("king"):
		enemy.king.next_skill = clock + FieldSlimeKing.FIRST_DELAY


# Do not retain live actor dictionaries on the boss. A companion can already
# reference this enemy through focus. A cast follows only its original target.
func target_feet(enemy: Dictionary) -> Vector2:
	var key := Threat.current(enemy)
	return position_on_map if key == Threat.PLAYER else threat.units.get(key, {}).get("at", position_on_map)


func commit_aim(enemy: Dictionary) -> Vector2:
	enemy.cast_key = Threat.current(enemy)
	enemy.cast_at = target_feet(enemy)
	return enemy.cast_at


# Raid warnings use a fixed point until the action completes or is cancelled.
func release_aim(enemy: Dictionary) -> void:
	enemy.erase("cast_key")
	enemy.erase("cast_at")


func cast_feet(enemy: Dictionary) -> Vector2:
	if not enemy.has("cast_key"):
		return target_feet(enemy)
	var key: String = enemy.cast_key
	if not raid_test and threat.alive(key):
		enemy.cast_at = position_on_map if key == Threat.PLAYER else threat.units[key].at
	return enemy.cast_at


func allied_units() -> Array:
	return field_companions + party.actors


func provoke(enemy: Dictionary, duration: float) -> void:
	# A separate deadline preserves poison, stun and committed boss attacks.
	threat.lock(self, enemy, Threat.PLAYER, duration)
	party.orders.contact(self, enemy, party.orders.epoch)


func _tick_enemy(enemy: Dictionary, delta: float) -> void:
	# Skills can use shared species data for damage. Keep the actual attacker
	# separate so two enemies of the same species cannot share retaliation.
	_source = enemy
	var first_shot := venom_shots.size()
	_advance_enemy(enemy, delta)
	for i in range(first_shot, venom_shots.size()):
		venom_shots[i].source = enemy
	_source = {}


func _advance_enemy(enemy: Dictionary, delta: float) -> void:
	if enemy.has("status"):
		skills.tick_status(enemy)
	if raid_test and enemy.behavior != Behavior.CHASE:
		company.tactics.acquire(self, enemy)
	if enemy.hp > 0 and (enemy.has("taunt_until") or (enemy.get("behavior") == Behavior.CHASE \
			and (threat.units.size() > 1 or Threat.current(enemy) != Threat.PLAYER))):
		threat.review(self, enemy)
	if enemy.hp <= 0:
		if not enemy.has("brood_owner") and not floor_data.no_respawn and region.type == "필드" and clock > float(enemy.respawn) and position_on_map.distance_to(enemy.home) > 240:
			enemy.erase("pet_contacts")
			enemy.at = enemy.home
			_reset_behavior(enemy)
			enemy.erase("status")
			enemy.cooldown = 0.0
			_equip_monster(enemy)
			enemy.hp = float(enemy.combat.max)
			if enemy.has("animal"):
				enemy.animal = FieldAnimal.new(enemy.kind)
		return
	if raid_test and clock < 3.0:
		enemy.humanoid.advance(enemy.at, enemy.at, Rect2(), false, delta)
		return
	if enemy.has("egg"):
		Queen.Brood.tick_egg(self, enemy)
		return
	if enemy.kind == "queen_spider":
		Queen.Brood.advance(self, enemy)
	var king: FieldSlimeKing = enemy.get("king")
	if king and king.phase == FieldSlimeKing.Phase.VOLLEY:
		for hit in king.advance_volley(cast_feet(enemy), clock, self):
			if not hit.ally.is_empty():
				_hit_companion(hit.ally, enemy.combat, FieldSlimeKing.Volley.DAMAGE_FRACTION)
			elif hit.time >= skills.dodge_until:
				_take_monster_hit(enemy.combat, FieldSlimeKing.Volley.DAMAGE_FRACTION)
				if closed:
					return
		if king.active():
			return
	if king and king.leaping():
		var landed := king.advance(enemy, cast_feet(enemy), clock)
		if landed:
			enemy.route.clear()
			enemy.repath_at = 0.0
			for ally: Dictionary in allied_units():
				if ally.hp > 0 and ally.at.distance_squared_to(king.target) <= FieldSlimeKing.RADIUS ** 2 and _clear_line(king.target, ally.at):
					_hit_companion(ally, enemy.combat, 1.0)
			if position_on_map.distance_squared_to(king.target) <= FieldSlimeKing.RADIUS ** 2 and _clear_line(king.target, position_on_map):
				_take_monster_hit(enemy.combat)
				if closed:
					return
		if king.active():
			world_view.position += king.shake(clock)
			return
	var dash: HumanoidDash = enemy.get("dash")
	if dash:
		dash.fx.advance(clock)
	var technique = enemy.get("technique")
	if technique:
		# A released projectile can still be travelling after its caster recovers.
		var was_casting: bool = enemy.kind in ["bandit_leader", "skeleton_knight", "red_hood_bandit_leader", "death_knight"] and technique.active()
		technique.advance(self, enemy)
		if closed or was_casting or technique.active():
			return
	if dash and dash.active():
		dash.advance(self, enemy, delta)
		return
	var special = enemy.get("animal_skills")
	if skills.has_status(enemy, "기절"):
		if special:
			special.cancel()
		enemy.erase("strike")
		if enemy.has("humanoid"):
			enemy.humanoid.stop_attack()
			enemy.erase("swing_key")
		elif enemy.has("animal"):
			enemy.animal.advance(Vector2.ZERO, delta)
		return
	if special and special.active():
		special.advance(self, enemy, delta)
		return
	enemy.cooldown = maxf(0, float(enemy.cooldown) - delta)
	if _advance_strike(enemy, delta):
		return
	var before: Vector2 = enemy.at
	# Normal fields detect the player. A committed swing keeps its victim
	# while the next pursuit may have changed due to a taunt.
	var swinging: bool = enemy.has("humanoid") and enemy.humanoid.duration > 0
	var key: String = enemy.get("swing_key", Threat.PLAYER) if swinging else Threat.current(enemy)
	var victim: Dictionary = threat.units[key] if threat.units.has(key) else {}
	var goal: Vector2 = position_on_map if victim.is_empty() else victim.at
	var distance := goal.distance_to(enemy.at)
	var sight_range := 540.0 if enemy.boss else 360.0
	if special is Queen and enemy.behavior == Behavior.CHASE:
		sight_range = Queen.RAIN_RADIUS
	var visible := (not swinging or threat.alive(key)) and distance <= sight_range and _clear_line(enemy.at, goal)
	# Keep forced pursuit separate from natural detection. Never restart the
	# alert animation or reset a boss windup while the lock is active.
	if enemy.has("taunt_until"):
		enemy.behavior = Behavior.CHASE
	elif not raid_test and enemy.behavior != Behavior.CHASE and visible:
		var detect := BOSS_DETECTION_DISTANCE if enemy.boss else DETECTION_DISTANCE
		var reacted_until := maxf(enemy.hit_until, enemy.tame_reaction_until)
		var provoked := reacted_until > 0.0 and clock < reacted_until + 1.5
		if distance <= detect or provoked:
			_engage(enemy)
	var chasing: bool = enemy.behavior == Behavior.CHASE
	if obstacles and visible and not _open_segment(enemy.at, goal):
		visible = false # Detour until even the last step to melee range is clear.
	var definition: Dictionary = enemy.combat
	var speed := Game.field_walk_speed(definition.attributes.agi)
	if not chasing:
		speed *= 0.5
	var step := speed * delta * (0.7 if skills.has_status(enemy, "동상") else 1.0)
	if swinging and not threat.alive(key):
		enemy.humanoid.stop_attack()
		enemy.erase("swing_key")
		return
	# Hold pathfinding during displacement. Existing attacks, cooldowns and
	# status timers keep advancing without applying a stun.
	var pushed := enemy.has("knockback")
	if chasing and not pushed:
		if technique and visible and technique.try_skill(self, enemy, distance):
			return
		if dash and visible and dash.approach(self, enemy, distance, goal):
			return
		if special and visible:
			var casting: bool = special.try_skill(self, enemy, distance, goal) if special is SpiderSkills else special.try_skill(self, enemy, distance)
			if casting:
				enemy.cooldown = 0.35
				return
		if enemy.kind == "queen_spider" and visible and distance <= Queen.SPIT_RANGE and clock >= special.first_ready:
			enemy.animal.advance(Vector2.ZERO, delta)
			enemy.animal.facing = 1 if goal.x > enemy.at.x else -1
			return
		if king and visible and king.try_skill(enemy.at, goal, clock, enemy.hp * 2 <= definition.max):
			commit_aim(enemy)
			if king.phase == FieldSlimeKing.Phase.VOLLEY:
				king.volley.watch(self)
			enemy.cooldown = 0.0
			return
		var stop := FieldHumanoid.STOP_DISTANCE if enemy.has("humanoid") else MonsterAttack.REACH
		# Diagonal approaches can stop a fraction of a pixel outside the radius.
		if enemy.has("humanoid") and enemy.humanoid.ranged:
			stop = FieldHumanoid.BOW_RANGE
		if not visible or (distance > stop and not is_equal_approx(distance, stop)):
			_pursue_point(enemy, goal, minf(step, distance - stop) if visible else step)
		elif enemy.kind != "queen_spider" and not enemy.has("humanoid") and enemy.cooldown == 0:
			enemy.cooldown = maxf(0.7, float(definition.attackInterval))
			enemy.strike = MonsterAttack.new(enemy, goal, _party_bounds(victim).get_center(), clock)
			enemy.strike.victim_key = key
			if victim.has("shield_ai"):
				victim.shield_ai.review_at = clock
	elif not raid_test and not pushed:
		_patrol(enemy, step, delta)

	if enemy.has("animal"):
		enemy.animal.advance(enemy.at - before, delta)
	elif enemy.has("humanoid"):
		var target := Rect2()
		if chasing and visible:
			target = _party_bounds(victim)
		var reach := FieldHumanoid.BOW_RANGE if enemy.humanoid.ranged else FieldHumanoid.ATTACK_DISTANCE
		var contact: bool = enemy.humanoid.advance(before, enemy.at, target, enemy.at.distance_to(goal) <= reach + 0.001, delta)
		if raid_test and enemy.kind == "death_knight":
			# Resolve at first contact (including a dodge) or at the end of
			# a miss. Cancelled swings never reach either verdict.
			if enemy.humanoid.committed:
				raid_score.commit(key, clock < enemy.get("taunt_until", -INF))
			if contact or ((swinging or enemy.humanoid.committed) and enemy.humanoid.duration == 0):
				raid_score.resolve()
		if not swinging and enemy.humanoid.duration > 0:
			enemy.swing_key = key
			if victim.has("shield_ai"):
				victim.shield_ai.review_at = clock
		elif swinging and enemy.humanoid.duration == 0:
			enemy.erase("swing_key")
		if contact and threat.alive(key):
			if enemy.humanoid.ranged:
				_fire_monster_arrow(enemy)
				return
			if not victim.is_empty() or clock >= skills.dodge_until:
				action_fx.melee_hit(enemy.humanoid.contact, enemy.humanoid.aim, clock, false)
			_hostile_hit(victim, definition)
		if dash and swinging and enemy.humanoid.duration == 0 and chasing and visible and not closed:
			dash.sidestep(self, enemy)


# Unarmed monsters and tamed allies share the same contact and recovery timing.
func _advance_strike(actor: Dictionary, delta: float) -> bool:
	var strike: MonsterAttack = actor.get("strike")
	if not strike:
		return false
	var elapsed := clock - strike.started
	if not strike.resolved and elapsed >= MonsterAttack.CONTACT - 0.000001:
		strike.resolved = true
		var friendly := not strike.target.is_empty()
		var victim: Dictionary = strike.target if friendly else threat.units.get(strike.victim_key, {})
		var valid: bool = victim.get("hp", 0) > 0 and enemies.has(victim) if friendly else threat.alive(strike.victim_key)
		var goal: Vector2 = position_on_map if victim.is_empty() else victim.at
		var distance: float = actor.at.distance_to(goal)
		var in_range := distance <= MonsterAttack.REACH or is_equal_approx(distance, MonsterAttack.REACH)
		if friendly and valid:
			in_range = FieldParty.Positions.Pets.reaches(actor, victim) and _open_segment(actor.at, goal)
		if valid and in_range and _clear_line(actor.at, goal):
			var definition: Dictionary = actor.combat
			if not friendly:
				strike.center = _party_bounds(victim).get_center()
				if _hostile_hit(victim, definition) and not closed:
					match strike.roll_status():
						"기절":
							stun_party_member(victim, clock + MonsterAttack.SPIDER_STUN)
						"출혈":
							_apply_bleed(victim, definition.name)
			else:
				strike.center = _enemy_bounds(victim).get_center()
				var dealt := _hit(victim, definition.damage, false, 1.0, true, -1, actor)
				if dealt > 0 and victim.hp > 0:
					var status := strike.roll_status()
					if not status.is_empty():
						var duration: float = MonsterAttack.SPIDER_STUN if status == "기절" else FieldSkills.STATUS_SECONDS[status]
						skills.apply_status(victim, status, dealt, duration, actor.get("id", ""))
	if elapsed >= MonsterAttack.END:
		actor.erase("strike")
	if elapsed >= MonsterAttack.RETURNED:
		return false
	if actor.has("animal"):
		actor.animal.advance(Vector2.ZERO, delta)
	return true


func _hostile_hit(victim: Dictionary, definition: Dictionary) -> bool:
	if victim.is_empty():
		return _take_monster_hit(definition)
	if victim.hp > 0:
		_hit_companion(victim, definition, 1.0)
	return victim.hp > 0


func _party_bounds(victim: Dictionary) -> Rect2:
	if victim.is_empty():
		return _player_body_bounds()
	if victim.kind != "party_member":
		return _enemy_bounds(victim)
	var scale_xy := Vector2(victim.facing, 1) * OBJECT_SCALE
	var pose := Transform2D(0, scale_xy, 0, victim.at.round() - AdventurerPreview.FEET * scale_xy)
	return pose * _adventurer_bounds(victim.look, int(victim.motion), victim.walking)


func _player_body_bounds() -> Rect2:
	return _field_body_transform(position_on_map.round()) * _adventurer_bounds(Game.player.appearance, int(locomotion_time), walking)


func _adventurer_bounds(look: Dictionary, step: int, moving: bool) -> Rect2:
	var frame := step + (5 if moving else 1)
	var key := Vector3i(look.gender, look.skin, frame)
	if not _body_shapes.has(look.armor):
		_body_shapes[look.armor] = {}
	var shapes: Dictionary = _body_shapes[look.armor]
	if shapes.has(key):
		return shapes[key]
	var armor := Game.texture(AdventurerPreview.ROOT + "Armor/%s/%d.png" % [look.armor, frame])
	var head := Game.texture(AdventurerPreview.ROOT + "Characters/head/%s%d.png" % ["m" if look.gender == 0 else "f", look.skin])
	var torso := FieldWeapon.visible_rect(armor) if armor else Rect2(10, 23, 12, 9)
	var face := FieldWeapon.visible_rect(head) if head else Rect2(9, 10, 16, 14)
	face.position.y += AdventurerPreview.body_bob(step, moving)
	var bounds := torso.merge(face)
	bounds.position += AdventurerPreview.BODY
	shapes[key] = bounds
	return bounds


func _take_monster_hit(definition: Dictionary, damage_fraction := 1.0, magic := false, element := "normal") -> bool:
	if raid_spectating or clock < skills.dodge_until:
		return false
	last_combat = clock
	var stats := Game.stats()
	var taken := _monster_damage(definition, stats, damage_fraction, magic, element)
	if not magic:
		taken = skills.shield.reduce_hit(self, taken)
	# Only direct hits train equipment. Repeated ticks of bleed and poison bypass this.
	for slot: String in ["body", "right"]:
		if magic and slot == "right":
			continue
		var item: Dictionary = Game.data.items.get(Game.item_at_slot(slot).get("type", ""), {})
		var id := Game.defense_passive(item)
		if id != "" and clock >= next_defense_practice.get(id, 0.0):
			Game.practice(id, 1)
			next_defense_practice[id] = clock + 0.5
	party.orders.incoming(self, _source, {})
	_hurt_player(taken, definition.name)
	if skills.guard:
		skills.counter_on_hit(_source)
	return true


func _hurt_player(taken: int, attacker := "") -> void:
	if raid_spectating:
		return
	var incoming := taken
	taken = skills.holy.absorb(self, Game.player, taken)
	if not attacker.is_empty():
		if taken < incoming:
			combat_log.absorb(attacker, incoming - taken, taken)
		else:
			combat_log.hit(attacker, taken)
	if taken <= 0:
		return
	Game.player.hp = maxi(0, int(Game.player.hp) - taken)
	player_hit_until = clock + HIT_FLASH_DURATION
	world_view.queue_redraw()
	if int(Game.player.hp) == 0:
		if raid_test:
			raid_score.fall(Threat.PLAYER, clock)
		_rescue(RescueCause.DEFEAT)


func _damage_roll(attack: float, defense: float) -> float:
	return attack * attack / maxf(1.0, attack + defense) * randf_range(0.9, 1.1)


func _damage(attack: float, defense: float, multiplier := 1.0) -> int:
	return maxi(1, floori(_damage_roll(attack, defense) * multiplier))


func _monster_damage(attacker: Dictionary, target: Dictionary, fraction: float, magic: bool, element: String) -> int:
	var base: int
	if magic:
		base = _damage(attacker.magicAttack, target.magicDefense, Game.element_multiplier(target, element))
	else:
		base = _damage(attacker.damage, target.defense)
	return maxi(1, roundi(base * fraction))


func _nearest(from: Vector2, maximum: float) -> Dictionary:
	var target := {}
	for enemy: Dictionary in enemies:
		var distance := from.distance_to(enemy.at)
		if enemy.hp > 0 and distance < maximum:
			target = enemy
			maximum = distance
	return target


func _weapon_center(sprite: Dictionary = {}) -> Vector2:
	var bob := AdventurerPreview.body_bob(int(locomotion_time), walking)
	return position_on_map.round() + (Vector2(0, bob + WEAPON_PIVOT_Y) + FieldWeapon.grip_offset(sprite)) * OBJECT_SCALE


func _track_aim(target: Vector2) -> void:
	var delta := target - _weapon_center(Game.player.appearance.weapon)
	if delta.length_squared() < 4.0:
		return
	aim_direction = delta.normalized()
	if absf(delta.x) >= 0.5:
		facing = 1 if delta.x > 0 else -1


func _basic_attack(auto_target := false) -> void:
	if closed or clock < player_stun_until or not skills.holy_cast.is_empty() or skills.melee or skills.heavy_swing or skills.guard or skills.thrust or skills.leap or skills.charge or skills.shield.bashing() or skills.dash_left > 0 or skills.aiming != "" or attack_delay > 0 or attack_duration > 0:
		return
	var left := Game.attack_weapon("left")
	var right := Game.attack_weapon("right")
	if left.is_empty() and not right.is_empty():
		_start_swing("right", auto_target)
	elif _start_swing("left", auto_target) and not right.is_empty():
		pending_offhand = right


func _start_swing(slot: String, auto_target: bool) -> bool:
	var item := Game.attack_weapon(slot)
	var attack := Game.attack_spec(Game.stats(), slot, item)
	var cost := int(attack.spCost)
	if exhausted() or Game.player.sp < cost:
		Toast.post("공격에 필요한 SP가 부족합니다.")
		return false
	var kind: String = attack.kind
	if kind == "bow" and not Game.consume_arrow():
		Toast.post("화살이 없습니다. 대장간에서 구입하세요.")
		return false
	party.orders.offensive_input(clock)
	_attack_epoch = party.orders.epoch
	var aim_at := screen_to_world(get_local_mouse_position())
	if auto_target:
		var target := _nearest(position_on_map, 600.0 if kind == "bow" else 125.0)
		if not target.is_empty():
			aim_at = _enemy_bounds(target).get_center()
	Game.player.sp -= cost
	if Game.player.sp <= 0:
		Game.player.spRecovering = true
	attack_delay = attack.interval
	_begin_weapon_motion(slot, aim_at, kind, attack_delay)
	attack_damage = attack.power
	attack_stun_chance = attack.stunChance
	if kind == "bow":
		_release_arrow()
	return true


func play_weapon_skill(slot: String, kind: String, point: Vector2, duration: float) -> void:
	pending_offhand = {}
	attack_held = false
	_begin_weapon_motion(slot, point, kind, duration, true)


func _begin_weapon_motion(slot: String, aim_at: Vector2, kind: String, duration: float, visual_only := false) -> void:
	_track_aim(aim_at)
	attack_direction = aim_direction
	hit_enemies.clear()
	practiced_swing = false
	last_attack = clock
	last_combat = clock
	combat_activity.notice()
	skill_swing = visual_only
	attack_elapsed = 0.0
	attack_slot = slot
	attack_kind = kind
	if kind == "unarmed":
		attack_sprite = {}
		swing = null
		attack_duration = JAB_END
		jab_audio.stream = JAB_SOUND
		jab_audio.play()
		world_view.queue_redraw()
		return
	attack_sprite = Game.weapon_sprites.get(Game.item_at_slot(slot).get("type", ""), {})
	if attack_sprite.get("family") == "two_spear":
		spear_carry.begin()
	attack_duration = 0.0 if kind == "bow" else FieldWeapon.motion_duration(attack_sprite, duration)
	swing = FieldWeapon.basic_swing(attack_sprite, attack_duration) if kind != "bow" else null
	cut_center = _weapon_center(attack_sprite)
	world_view.queue_redraw()


func _advance_attack(delta: float) -> void:
	attack_delay = maxf(0.0, attack_delay - delta)
	var spear_attack: bool = attack_duration > 0 and attack_sprite.get("family") == "two_spear"
	if attack_duration > 0:
		var previous := attack_elapsed
		attack_elapsed = minf(attack_elapsed + delta, attack_duration)
		var phase := attack_elapsed / attack_duration
		if skills.melee:
			skills.melee.update_motion(self)
		elif skills.leap:
			skills.leap.move(self)
		elif skills.charge:
			skills.charge.move(self)
		# Skill hits come from the skill area, never from the basic blade sweep.
		if attack_kind == "unarmed":
			if previous < JAB_CONTACT and attack_elapsed >= JAB_CONTACT:
				_resolve_jab()
		elif not skill_swing:
			_sweep_melee(previous / attack_duration, phase)
			cut_center = _weapon_center(attack_sprite)
		if phase >= 1.0:
			attack_duration = 0.0
	if spear_attack or Game.player.appearance.weapon.get("family") == "two_spear":
		# Skill poses retain their own windup, thrust and contact timeline.
		var stage := -1.0
		if skills.charge:
			stage = skills.charge.phase(attack_elapsed)
		elif spear_attack:
			stage = 1.0 if skill_swing or attack_duration == 0.0 else attack_elapsed / attack_duration
		# The next swing starts later in this tick, after the cooldown reaches zero.
		var follow := attack_held and not skill_swing and clock >= player_stun_until and not exhausted()
		if follow:
			var item := Game.attack_weapon(attack_slot)
			follow = not item.is_empty() and Game.player.sp >= Game.data.items[item.type].spCost
		spear_carry.advance(delta, stage, follow, locomotion_time, walking, running)


func _tick_basic_attack(delta: float) -> void:
	# Carry frame overshoot into the next hand so 0.336 s does not round up every swing.
	var remaining := delta - attack_delay if 0.0 < attack_delay and attack_delay < delta else 0.0
	_advance_attack(delta)
	if attack_delay == 0 and not pending_offhand.is_empty():
		var queued := pending_offhand
		pending_offhand = {}
		if is_same(queued, Game.attack_weapon("right")):
			_start_swing("right", false)
	if attack_held:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_basic_attack()
		else:
			attack_held = false
	if remaining > 0.0 and attack_delay > 0.0 and Game.dual_wielding():
		_advance_attack(remaining)


func _field_body_transform(feet: Vector2) -> Transform2D:
	var scale_xy := Vector2(-facing, 1) * OBJECT_SCALE
	return Transform2D(0, scale_xy, 0, feet - AdventurerPreview.FEET * scale_xy)


func _jab_origin() -> Vector2:
	return position_on_map.round() + Vector2.UP * (8 * OBJECT_SCALE)


func _resolve_jab() -> void:
	var origin := _jab_origin()
	var end := origin + attack_direction * JAB_REACH
	var nearest := Vector2.INF
	var target: Dictionary = {}
	for enemy: Dictionary in enemies:
		var delta: Vector2 = enemy.at - position_on_map
		if enemy.hp <= 0 or delta.dot(attack_direction) < 0:
			continue
		var bounds := _enemy_bounds(enemy).grow(2.5 * OBJECT_SCALE)
		var contact := FieldWeapon.bounds_entry(origin, end, bounds)
		if not contact.is_finite() or not _clear_line(position_on_map, enemy.at):
			continue
		var distance := origin.distance_squared_to(contact)
		if distance < origin.distance_squared_to(nearest) or (contact == nearest and delta.length_squared() < position_on_map.distance_squared_to(target.at)):
			nearest = contact
			target = enemy
	if not target.is_empty() and _hit(target, attack_damage, false, 1.0, false, _attack_epoch) > 0:
		action_fx.jab_hit(nearest + attack_direction * (3 * OBJECT_SCALE), attack_direction, clock)
		jab_audio.stream = JAB_HIT_SOUND
		jab_audio.play()


func _sweep_melee(previous: float, phase: float) -> void:
	var art := _weapon_image(attack_sprite)
	var length := FieldWeapon.blade_length(art, attack_sprite)
	var width := 2.0 if not art else clampf(FieldWeapon.visible_rect(art).size.x * 0.32, 1.0, 4.0)
	var thrust: bool = attack_sprite.get("family") == "two_spear"
	for transform in FieldWeapon.sweep_poses(previous, phase, cut_center, _weapon_center(attack_sprite),
			attack_direction, facing, attack_slot == "right", art != null, 0.0, thrust, swing):
		var tip := transform * (Vector2.UP * length)
		for enemy: Dictionary in enemies:
			if enemy.hp <= 0 or enemy in hit_enemies:
				continue
			var bounds := _enemy_bounds(enemy).grow(width * OBJECT_SCALE)
			var contact := FieldWeapon.bounds_entry(transform.origin, tip, bounds)
			if contact.is_finite() and _clear_line(position_on_map, enemy.at):
				hit_enemies.append(enemy)
				if swing or thrust:
					action_fx.melee_hit(contact, attack_direction, clock, thrust)
				var multiplier := 1.0
				if attack_kind == "polearm" and FieldWeapon.polearm_tip_hit(transform.origin, tip, bounds, contact):
					multiplier = FieldWeapon.POLEARM_TIP_MULTIPLIER
				var dealt := _hit(enemy, attack_damage, false, multiplier, false, _attack_epoch)
				if dealt > 0 and enemy.hp > 0 and attack_stun_chance > 0 and randf() < attack_stun_chance:
					skills.apply_status(enemy, "기절", dealt)
				if dealt > 0 and not practiced_swing:
					Game.practice(attack_kind, 1)
					practiced_swing = true


func _enemy_texture(enemy: Dictionary, resting := false) -> Texture2D:
	if enemy.has("animal"):
		return enemy.animal.body()
	if enemy.has("humanoid"):
		return enemy.humanoid.body()
	if enemy.kind in ["slime", "slime_king"]:
		var frames := SLIME_KING_FRAMES if enemy.kind == "slime_king" else SLIME_FRAMES
		var charging: bool = enemy.has("king") and enemy.king.phase == FieldSlimeKing.Phase.VOLLEY
		return frames[0 if resting or charging else floori(clock * SLIME_FPS) % frames.size()]
	return Game.texture(Game.data.monster_art.get(enemy.kind, ""))


func _enemy_bounds(enemy: Dictionary, resting := false) -> Rect2:
	if enemy.has("egg"):
		return Rect2(enemy.at - Vector2(20, 40), Vector2(40, 42))
	if not resting and enemy.has("king") and enemy.king.leaping():
		return enemy.king.bounds(enemy.at, clock)
	if enemy.has("animal"):
		return enemy.animal.bounds(enemy.at if resting else _visual_feet(enemy), OBJECT_SCALE)
	if enemy.has("humanoid"):
		if not resting and enemy.get("technique") is DeathStrike and enemy.technique.leap:
			return enemy.humanoid.body_bounds(_visual_feet(enemy))
		return enemy.humanoid.body_bounds(enemy.at)
	var body := Transform2D(0, Vector2.ONE * OBJECT_SCALE, 0, enemy.at.round())
	var art := _enemy_texture(enemy, resting)
	if art:
		var visible := FieldWeapon.visible_rect(art)
		visible.position -= Vector2(art.get_width() / 2.0, art.get_height())
		return body * visible
	if enemy.kind.contains("slime"):
		var bounce := 0.0 if resting else sin(clock * 6.0 + enemy.home.x) * 3
		return body * Rect2(Vector2(-18, -30 + bounce), Vector2(36, 36))
	return body * Rect2(-10, -25, 20, 25)


func _hit(enemy: Dictionary, damage: float, magic: bool, multiplier := 1.0, companion := false, launched := -1, source: Dictionary = {}) -> int:
	return _direct_hit(enemy, damage, magic, multiplier, companion, "normal", {}, launched, source).get("damage", 0)


# Contact is decided by the caller. NPCs use their own crit and weapon effects;
# tamed monsters still use the species rules, without adventurer passives.
func npc_weapon_hit(actor: Dictionary, enemy: Dictionary, attack: Dictionary, tip := false,
		launch_stats: Dictionary = {}) -> int:
	if actor.hp <= 0 or attack.is_empty():
		return 0
	var multiplier := FieldWeapon.POLEARM_TIP_MULTIPLIER if attack.kind == "polearm" and tip else 1.0
	# A fired arrow keeps its original power and critical bonuses across equipment swaps.
	var stats: Dictionary = actor.combat if launch_stats.is_empty() else launch_stats
	var dealt := int(_direct_hit(enemy, attack.power, false, multiplier, true, "normal", stats, -1, actor).get("damage", 0))
	if dealt > 0 and enemy.hp > 0 and attack.stunChance > 0 and randf() < attack.stunChance:
		skills.apply_status(enemy, "기절", dealt)
	return dealt


# The debuff belongs to the actor, never to its shared species or gear.
func _physical_defense(enemy: Dictionary) -> float:
	var defense := float(enemy.combat.get("defense", 0))
	if clock < enemy.get("armor_until", -INF):
		defense *= 1.0 - Game.data.active.armor_break.armorReduction
	return defense


func armor_break_hit(enemy: Dictionary, power: float, epoch: int) -> Dictionary:
	var skill: Dictionary = Game.data.active.armor_break
	var result := _direct_hit(enemy, power, false, 1.0, false, "normal", {}, epoch, {}, skill.armorPenetration)
	if not result.is_empty() and enemy.hp > 0:
		enemy.armor_until = clock + skill.armorSeconds
	return result


func _direct_hit(enemy: Dictionary, damage: float, magic: bool, multiplier := 1.0, companion := false,
		element := "normal", caster: Dictionary = {}, launched := -1, source: Dictionary = {},
		penetration := 0.0) -> Dictionary:
	if enemy.hp <= 0 or (enemy.has("dash") and clock < enemy.dash.dodge_until):
		return {}
	var defense := float(enemy.combat.get("magicDefense", 0)) if magic else _physical_defense(enemy) * (1.0 - penetration)
	var base := _damage_roll(damage, defense)
	if magic:
		base *= Game.element_multiplier(enemy.combat, element)
	base *= multiplier
	var critical := false
	var rate := 100.0
	if not companion or not caster.is_empty():
		var luck := Game.luck_stats() if caster.is_empty() else caster
		critical = randf() * 100.0 < luck.criticalChance
		if critical:
			rate = luck.criticalRate
	# Round once, after defense, variance and any direct-hit multipliers.
	var dealt := maxi(1, floori(base * rate / 100.0))
	var pet_name := ""
	if companion and source.has("record"):
		Game.PetGrowth.contact(self, enemy, source)
		pet_name = source.get("name", "")
	_deal_damage(enemy, dealt, DamageKind.DIRECT, companion, critical, pet_name,
			source.get("id", "") if companion else Threat.PLAYER)
	if not companion or not source.is_empty():
		threat.record(self, enemy, source, dealt)
	if not companion:
		party.orders.contact(self, enemy, party.orders.epoch if launched < 0 else launched)
	return {"damage": dealt, "base": maxi(1, floori(base)), "critical": critical}


func _damage_number(enemy: Dictionary, dealt: int, critical: bool, ground_fire: bool) -> void:
	var at: Vector2 = enemy.at
	# The draw pass adds 62 px of lift. Leave room for tall sprites and the king's crown.
	at.y = minf(at.y, _enemy_bounds(enemy).position.y + 52)
	if enemy.kind == "slime_king":
		at.y = minf(at.y, enemy.at.y - 30)
	if ground_fire:
		at.y -= 24
	# Move only this target's older labels, accounting for how far they have floated.
	var top := at.y
	for index in range(effects.size() - 1, -1, -1):
		var previous := effects[index]
		if previous.until <= clock or not is_same(previous.get("actor"), enemy):
			continue
		var rise: float = (clock + 0.6 - previous.until) * 28
		previous.at.y = minf(previous.at.y, top - 36 + rise)
		top = previous.at.y - rise
	effects.append({"at": at, "actor": enemy, "until": clock + 0.6, "critical": critical,
		"label": str(dealt) + ("!" if critical else ""), "px": 30 if critical else 24,
		"color": Color("#ff3030") if critical else Color.WHITE, "outline": Color.BLACK})


func _deal_damage(enemy: Dictionary, dealt: int, kind := DamageKind.DIRECT, companion := false,
		critical := false, pet_name := "", source_id := Threat.PLAYER) -> void:
	if dealt <= 0 or enemy.hp <= 0 or (enemy.has("dash") and clock < enemy.dash.dodge_until):
		return
	var target: String = "거미알" if enemy.has("egg") else Game.data.monsters[enemy.kind].name
	if kind != DamageKind.STATUS:
		combat_log.attack(target, dealt, companion, critical, pet_name)
	if raid_test and enemy.kind == "death_knight":
		raid_score.damage(source_id, mini(dealt, int(enemy.hp)))
	enemy.hp -= dealt
	enemy.hit_until = clock + HIT_FLASH_DURATION
	last_combat = clock
	_damage_number(enemy, dealt, critical, kind == DamageKind.GROUND_FIRE)
	if enemy.hp <= 0:
		enemy.erase("status")
		enemy.erase("armor_until")
		enemy.erase("strike")
		if enemy.has("animal_skills"):
			enemy.animal_skills.cancel()
		if enemy.has("technique"):
			if enemy.technique is DeathStrike:
				enemy.technique.cancel(self, enemy)
			enemy.technique = enemy.technique.get_script().new()
		if enemy.has("king"):
			enemy.king.phase = FieldSlimeKing.Phase.READY
			enemy.king.volley.shots.clear()
		if enemy.has("egg"):
			enemy.broken = clock
			enemy.hit_until = clock + 0.42
			return
		if enemy.kind == "queen_spider":
			enemy.erase("flights")
			for egg: Dictionary in enemies:
				if egg.has("egg") and egg.hp > 0 and is_same(egg.brood_owner, enemy):
					egg.hp = 0
					egg.hit_until = 0.0
		var equipped: String = enemy.weapon
		var drops: Array[String]
		var previous_xp := int(Game.player.experience)
		if raid_test:
			# Raid equipment goes into host-city stock only on a confirmed victory.
			drops = []
		elif testing:
			# Test loot only lives in the arena's temporary player inventory.
			drops = Game.roll_monster_drops(enemy.kind, equipped)
		else:
			enemy.respawn = clock + 20
			drops = Game.defeat(enemy.kind, region.get("mission", ""), enemy.get("spawn_index", -1),
				equipped, region.id, party.actors)
			if enemy.boss and region.type == "필드":
				Guild.on_boss_kill(region.id, enemy.kind)
		var xp := int(Game.player.experience) - previous_xp
		if not testing:
			Game.PetGrowth.reward(enemy, xp)
		combat_log.kill(target, xp)
		if not drops.is_empty():
			loot.append(FieldLoot.drop(enemy.at, drops, clock))


func _release_arrow() -> void:
	var origin := _weapon_center() + aim_direction * FieldWeapon.BOW_ORBIT_RADIUS
	if _clear_line(_weapon_center(), origin):
		action_fx.fired_at = clock
		shots.append({"at": origin, "origin": origin, "direction": aim_direction, "damage": attack_damage, "left": 600.0, "epoch":_attack_epoch})


func _fire_monster_arrow(actor: Dictionary) -> void:
	var archer: FieldHumanoid = actor.humanoid
	var center := archer.center(actor.at)
	var origin := center + archer.aim * FieldWeapon.BOW_ORBIT_RADIUS
	# Include the distance to the bow when a target is already within arm's reach.
	var shot := {"at":origin, "origin":origin, "launch":center, "direction":archer.aim, "left":600.0}
	if actor.get("companion", false):
		shot.companion = true
		shot.owner = actor
		shot.epoch = party.orders.epoch
		shot.damage = actor.combat.damage
	else:
		shot.enemy_kind = actor.kind
		shot.party_collision = Threat.ordinary(self, actor) or Threat.boss(self, actor)
		shot.attacker = actor.combat
		shot.source = actor
	shots.append(shot)


func _tick_venom() -> void:
	for i in range(venom_shots.size() - 1, -1, -1):
		_source = venom_shots[i].source
		var alive := venom_shots[i].advance(self)
		_source = {}
		if closed:
			return
		if not alive:
			venom_shots.remove_at(i)


func _tick_shots(delta: float) -> void:
	for index in range(shots.size() - 1, -1, -1):
		var shot := shots[index]
		var step := minf(530.0 * delta, shot.left)
		var previous: Vector2 = shot.get("launch", shot.at)
		shot.erase("launch")
		shot.at += shot.direction * step
		shot.left -= step
		if shot.has("enemy_kind"):
			var entry := FieldWeapon.bounds_entry(previous, shot.at, _player_body_bounds())
			var victim := {}
			if shot.get("party_collision", false) and threat.units.size() > 1:
				var closest := previous.distance_squared_to(entry)
				# Filter distant actors before looking up exact animated sprite bounds.
				var corridor := Rect2(previous, Vector2.ZERO).expand(shot.at).grow(160.0)
				for key: String in threat.units:
					if key == Threat.PLAYER:
						continue
					var ally: Dictionary = threat.units[key]
					if ally.hp <= 0 or not corridor.has_point(ally.at):
						continue
					var point := FieldWeapon.bounds_entry(previous, shot.at, _party_bounds(ally))
					var distance := previous.distance_squared_to(point)
					if distance < closest:
						entry = point
						closest = distance
						victim = ally
			if entry.is_finite() and _clear_line(previous, entry):
				shots.remove_at(index)
				if not victim.is_empty() or clock >= skills.dodge_until:
					action_fx.impact(entry, shot.direction, shot.origin.distance_to(entry), clock)
					_source = shot.get("source", {})
					_hostile_hit(victim, shot.attacker)
					_source = {}
					if closed:
						return
			elif shot.left <= 0 or not _clear_line(previous, shot.at):
				shots.remove_at(index)
			continue
		var target := {}
		var nearest := INF
		var contact := Vector2.ZERO
		# Only engaged enemies can intercept party fire. Reject distant candidates
		# before looking up animated bounds, then verify protection at contact.
		var npc_shot := shot.has("npc_attack")
		var targets: Array = party.orders.threats if npc_shot else enemies
		var path := Rect2(previous, Vector2.ZERO).expand(shot.at).grow(192)
		for candidate: Dictionary in targets:
			var enemy: Dictionary = candidate.enemy if npc_shot else candidate
			if enemy.hp <= 0 or (npc_shot and not path.has_point(enemy.at) and not enemy.has("king")):
				continue
			var bounds := _enemy_bounds(enemy)
			var entry := FieldWeapon.bounds_entry(previous, shot.at, bounds)
			if not entry.is_finite() or (npc_shot and not party.orders.can_hit(enemy, clock, shot.epoch)):
				continue
			var distance := previous.distance_squared_to(entry)
			if distance < nearest and _clear_line(previous, entry):
				nearest = distance
				target = enemy
				contact = entry
		if not target.is_empty():
			action_fx.impact(contact, shot.direction, shot.origin.distance_to(contact), clock)
			var companion: bool = shot.get("companion", false)
			var launched: int = shot.get("epoch", party.orders.epoch)
			if companion and not npc_shot and not party.orders.can_hit(target, clock, launched):
				shots.remove_at(index)
				continue
			if npc_shot:
				npc_weapon_hit(shot.owner, target, shot.npc_attack, false, shot.launch_stats)
			elif _hit(target, shot.damage, false, 1.0, companion, launched, shot.get("owner", {})) > 0 and not companion:
				Game.practice("bow", 1)
		if not target.is_empty() or shot.left <= 0 or not _clear_line(previous, shot.at):
			shots.remove_at(index)


# Store party bleeds only on the expedition, never in the save or on the boss.
func _wolf_hit(ally: Dictionary, fraction: float) -> void:
	var player := ally.is_empty()
	var attacker: Dictionary = Game.data.monsters.gray_wolf
	if player:
		if clock < skills.dodge_until:
			return
		_take_monster_hit(attacker, fraction)
		if closed:
			return
	else:
		_hit_companion(ally, attacker, fraction)
		if ally.hp <= 0:
			return
	_apply_bleed(ally, attacker.name)


func _apply_bleed(ally: Dictionary, source: String) -> void:
	if not ally.is_empty() and Care.protected(ally, clock):
		return
	var bleed: Dictionary = player_bleed if ally.is_empty() else ally.get_or_add("bleed", {})
	_apply_periodic_damage(bleed, ally, source, "출혈")


func _apply_poison(ally: Dictionary, source: String) -> void:
	if not ally.is_empty() and Care.protected(ally, clock):
		return
	var poison: Dictionary = player_poison if ally.is_empty() else ally.get_or_add("poison", {})
	_apply_periodic_damage(poison, ally, source, "중독")


func _apply_periodic_damage(state: Dictionary, ally: Dictionary, source: String, status: String) -> void:
	# Reapplication extends the duration without stacking damage or delaying the next tick.
	if state.is_empty():
		var maximum: float
		if ally.is_empty():
			maximum = Game.stats().hp
		elif ally.kind == "party_member":
			maximum = ally.max_hp
		else:
			maximum = ally.combat.max
		state.damage = FieldSkills.Ailments.periodic_damage(status, maximum)
		state.next = clock + FieldSkills.tick_interval(status)
		if ally.is_empty():
			combat_log.affliction(status, source)
	state.until = clock + FieldSkills.STATUS_SECONDS[status]
	if clock >= state.get("notice_ready", 0.0):
		state.notice_ready = clock + 0.6
		var feet: Vector2 = position_on_map if ally.is_empty() else ally.at
		var bleeding := status == "출혈"
		effects.append({"at": feet + Vector2.UP * (62 if bleeding else 20), "until": clock + 0.6,
			"label": status, "bleeding": bleeding, "color": Color("ffb59a") if bleeding else Color("ceff74"),
			"outline": Color("401722") if bleeding else Color("23352b")})


func _tick_periodic_damage(state: Dictionary, ally: Dictionary, status: String) -> void:
	if state.is_empty():
		return
	while state.next <= minf(clock, state.until):
		state.next += FieldSkills.tick_interval(status)
		last_combat = clock
		var at: Vector2 = position_on_map if ally.is_empty() else ally.at
		if status == "중독":
			at.y -= 22 # Keep simultaneous bleed and poison ticks readable.
		# Absorption already displays both the shield spend and any excess.
		var target: Dictionary = Game.player if ally.is_empty() else ally
		if skills.holy.ward_remaining(self, target) == 0 and (ally.is_empty() or not Care.protected(ally, clock)):
			effects.append({"at": at + Vector2.UP * 23, "until": clock + 0.45, "label": "-%d" % state.damage,
				"color": Color("ceff74") if status == "중독" else Color("#ff9282"), "outline": Color("#401722")})
		if ally.is_empty():
			_hurt_player(state.damage)
			if closed or raid_spectating:
				return
		else:
			_hurt_companion(ally, state.damage)
			if ally.hp <= 0:
				state.clear()
				return
	if clock >= state.until:
		state.clear()


func _hit_companion(ally: Dictionary, attacker: Dictionary, fraction: float, magic := false, element := "normal") -> void:
	if Care.protected(ally, clock):
		return
	var damage := _monster_damage(attacker, ally.combat, fraction, magic, element)
	if not magic and ally.has("shield_ai"):
		damage = ally.shield_ai.reduce_hit(clock, damage)
	if ally.has("record"):
		Game.PetGrowth.contact(self, _source, ally)
	party.orders.incoming(self, _source, ally)
	_hurt_companion(ally, damage)


func _hurt_companion(ally: Dictionary, damage: int) -> void:
	if Care.protected(ally, clock) or damage <= 0:
		return
	if ally.kind == "party_member":
		ally.last_combat = clock
	else:
		Care.engaged(ally, clock)
	damage = skills.holy.absorb(self, ally, damage)
	if damage <= 0:
		return
	ally.hp = maxi(0, int(ally.hp) - damage)
	ally.hit_until = clock + HIT_FLASH_DURATION
	if ally.kind != "party_member":
		Care.sync(self, ally, damage)
	if ally.hp == 0:
		if ally.has("shield_ai"):
			ally.shield_ai.reset()
		if raid_test:
			raid_score.fall(ally.id, clock)
		FieldParty.Positions.clear(ally)
		Care.fall(self, ally)


func add_field_companion(record: Dictionary, at: Vector2, index: Variant = -1, owner_id := "player") -> Dictionary:
	var ally := _spawn(record.kind, at, record.get("weapon", ""), false, true)
	if not ally.weapon.is_empty():
		record.weapon = ally.weapon
	if record.has("growth"):
		ally.combat = Game.PetGrowth.stats(record, ally.weapon)
	ally.roster_index = index
	ally.owner_id = owner_id
	ally.name = record.get("name", "")
	ally.hp = companion_hp.get(index, record.hp)
	if record.has("petId") and not testing:
		ally.record = record
	Care.engaged(ally, clock)
	Care.update_retreat(ally)
	field_companions.append(ally)
	threat.register(ally)
	return ally


func apply_pet_growth(pet: Dictionary) -> void:
	for actor in field_companions:
		if is_same(actor.get("record"), pet) and actor.hp > 0:
			actor.combat = Game.PetGrowth.stats(pet, actor.weapon)
			skills.holy.sync_blessing()
			actor.hp = pet.hp
			Care.sync(self, actor)
			party_hud.rebuild(self)
			_update_hud()
			return


func _tick_companions(delta: float, walk_speed: float = Game.stats().walkSpeed) -> void:
	for npc in party.actors:
		if npc.has("bleed") and npc.hp > 0:
			_tick_periodic_damage(npc.bleed, npc, "출혈")
		if npc.has("poison") and npc.hp > 0:
			_tick_periodic_damage(npc.poison, npc, "중독")
	for i in range(field_companions.size() - 1, -1, -1):
		var pet := field_companions[i]
		if pet.hp <= 0 and clock >= pet.get("fades_at", INF):
			threat.units.erase(FieldParty.Orders._key(pet))
			field_companions.remove_at(i)
			if party_hud:
				party_hud.rebuild(self)
	party.advance(self, delta, walk_speed)
	pet_safety.read(self)
	for ally in field_companions:
		if ally.has("bleed") and ally.hp > 0:
			_tick_periodic_damage(ally.bleed, ally, "출혈")
		if ally.has("poison") and ally.hp > 0:
			_tick_periodic_damage(ally.poison, ally, "중독")
		if ally.hp <= 0:
			continue
		Care.regenerate(self, ally)
		ally.cooldown = maxf(0, ally.cooldown - delta)
		var retreat: bool = ally.get("retreating", false)
		if retreat and ally.has("focus"):
			FieldParty.Orders._assign(ally, FieldParty.Orders.State.FOLLOW)
		var stay := party.orders.stationary() and (not retreat or party.orders.command == FieldParty.Orders.Command.STOP)
		if clock < ally.get("stun_until", 0.0) or (stay and not ally.has("focus")):
			if ally.has("animal"):
				ally.animal.advance(Vector2.ZERO, delta)
			elif ally.has("humanoid"):
				ally.humanoid.advance(ally.at, ally.at, Rect2(), false, delta)
			continue
		var prior: Vector2 = ally.at
		if pet_safety.evade(self, ally, walk_speed * 1.3, delta):
			if ally.has("animal"):
				ally.animal.advance(ally.at - prior, delta)
			elif ally.has("humanoid"):
				ally.humanoid.advance(prior, ally.at, Rect2(), false, delta)
			continue
		ally.erase("evading")
		if retreat:
			ally.erase("strike")
			if ally.has("humanoid"):
				ally.humanoid.stop_attack()
		if _advance_strike(ally, delta):
			continue
		var before: Vector2 = ally.at
		var bounds := Rect2()
		var ranged: bool = ally.has("humanoid") and ally.humanoid.ranged
		var target: Dictionary = ally.get("focus", {})
		var goal := position_on_map
		var in_combat := not target.is_empty()
		if in_combat and (ally.has("strike") or (ally.has("humanoid") and ally.humanoid.duration > 0)):
			Care.engaged(ally, clock)
		# Approach briefly, then keep the hearts clear of the player before joining formation.
		var greeting: bool = not in_combat and clock < ally.get("tame_reveal_at", -INF) + FieldSkills.TamingFx.FOLLOW_DELAY
		if not in_combat and not greeting:
			if retreat:
				Care.retreat_to_owner(self, ally, walk_speed, delta)
			else:
				party.formation.follow(self, ally, walk_speed, delta)
			if ally.has("animal"):
				ally.animal.advance(ally.at - before, delta)
			elif ally.has("humanoid"):
				ally.humanoid.advance(before, ally.at, Rect2(), false, delta)
			continue
		if in_combat and target.hp <= 0:
			FieldParty.Positions.clear(ally)
			continue
		if in_combat and not ranged:
			_pet_melee(ally, target, delta)
			continue
		if in_combat:
			goal = target.at
			if not _open_segment(ally.at, goal):
				if party.orders.stationary():
					ally.humanoid.stop_attack()
					ally.humanoid.advance(before, before, Rect2(), false, delta)
					continue
				var speed := Game.field_walk_speed(ally.combat.attributes.agi)
				_pursue_point(ally, goal, speed * delta)
				if ally.has("animal"):
					ally.animal.advance(ally.at - before, delta)
				elif ally.has("humanoid"):
					ally.humanoid.stop_attack()
					ally.humanoid.advance(before, ally.at, Rect2(), false, delta)
				continue
			bounds = _enemy_bounds(target)
		var stop_distance := 112.0 if greeting else FieldHumanoid.BOW_RANGE
		if not party.orders.stationary() and ally.at.distance_to(goal) > stop_distance:
			var speed := Game.field_walk_speed(ally.combat.attributes.agi)
			if greeting:
				speed = 96.0 if clock < ally.tame_reveal_at - 0.35 else 0.0
			var step := speed * delta
			if ally.has("humanoid") and bounds.has_area():
				step = minf(step, ally.at.distance_to(goal) - stop_distance)
			if outpost or obstacles:
				_pursue_point(ally, goal, step)
			else:
				ally.at = _move(ally.at, (goal - ally.at).limit_length(step))
		if ally.has("animal"):
			ally.animal.advance(ally.at - before, delta)
		elif ally.has("humanoid") and ally.humanoid.advance(before, ally.at, bounds, in_combat and ally.at.distance_to(goal) <= FieldHumanoid.BOW_RANGE, delta):
			Care.engaged(ally, clock)
			_fire_monster_arrow(ally)


func _pet_melee(ally: Dictionary, target: Dictionary, delta: float) -> void:
	var before: Vector2 = ally.at
	var humanoid := ally.has("humanoid")
	var ready := FieldParty.Positions.Pets.ready(self, ally, target)
	if ready and ally.has("station"):
		ally.station.progress = clock
	if not ready and not party.orders.stationary() and not (humanoid and ally.humanoid.duration > 0):
		FieldParty.Positions.approach(self, ally, Game.field_walk_speed(ally.combat.attributes.agi), delta)
	if humanoid:
		if ally.humanoid.advance(before, ally.at, _enemy_bounds(target), ready, delta) and _clear_line(ally.at, target.at):
			action_fx.melee_hit(ally.humanoid.contact, ally.humanoid.aim, clock, false)
			_hit(target, ally.combat.damage, false, 1.0, true, -1, ally)
	else:
		if ready and ally.cooldown <= 0:
			Care.engaged(ally, clock)
			ally.cooldown = ally.combat.attackInterval
			ally.strike = MonsterAttack.new(ally, target.at, _enemy_bounds(target).get_center(), clock, target)
		if ally.has("animal"):
			ally.animal.advance(ally.at - before, delta)


func _update_cooldown_slots() -> void:
	for index in quick_buttons.size():
		var id := _slot_skill(index)
		var tenths := ceili(float(cooldowns.get(id, 0)) * 10)
		# A negative value denotes a temporary lock, never a paid cooldown.
		if tenths == 0 and skills.shield.locked(id):
			tenths = -1
		var disabled := raid_spectating or clock < player_stun_until or id.is_empty() or tenths != 0
		if quick_buttons[index].disabled != disabled:
			quick_buttons[index].disabled = disabled
		if tenths == cooldown_tenths[index]:
			continue
		cooldown_tenths[index] = tenths
		var label := cooldown_labels[index]
		label.visible = tenths != 0
		if tenths < 0:
			label.text = "잠금"
		elif tenths > 0:
			label.text = "%.1f" % (tenths / 10.0)


func _update_dash_slot(tired: bool = exhausted()) -> void:
	var level := int(Game.player.get("activeProgress", {}).get("dash", {}).get("level", 0))
	var cost := FieldSkills.resource_cost(Game.data.active.dash, level)
	shortcuts.update_dash(cooldowns.get("dash", 0.0), Game.player.sp < cost or tired, clock < player_stun_until)


func _dash() -> void:
	if not Game.player.activeSkills.has("dash") or not skills.can_use("dash"):
		return
	skills.select("dash", true)
	_update_dash_slot()


func _update_hud(maximum: Dictionary = Game.stats()) -> void:
	_update_cooldown_slots()
	var tired := exhausted(maximum.spExhaustionThreshold)
	_update_dash_slot(tired)
	food_hud.refresh()
	status_cards.refresh(self, tired)
	if party_hud:
		party_hud.refresh(self)
	boss_targets.refresh(self)
	for key: String in resources:
		var entry: Dictionary = resources[key]
		var meter: ProgressBar = entry.meter
		var limit: int = Game.MAX_SATIETY if key == "satiety" else maximum[key]
		var current: float = Game.player[key]
		if key == "hp":
			var ward_bar: ColorRect = entry.ward_bar
			var remaining := skills.holy.ward_remaining(self, Game.player)
			ward_bar.visible = remaining > 0
			if remaining > 0:
				ward_bar.anchor_right = float(remaining) / skills.holy.ward_max(self, Game.player)
		var resized_meter := meter.max_value != limit
		if not resized_meter and current == entry.previous:
			continue
		if resized_meter:
			meter.max_value = limit
		meter.value = current
		# SP changes fractionally, but its label only shows whole points.
		if resized_meter or int(entry.previous) != int(current):
			entry.label.text = "%s %d / %d" % [entry.caption, current, limit]
		entry.previous = current


func _refresh_loot() -> void:
	loot_panel.refresh(loot, position_on_map, clock, world_view.transform, size)


func _pickup(selected := "") -> void:
	if closed:
		return
	var displayed := loot_panel.pouch
	_refresh_loot()
	var pouch := loot_panel.pouch
	if pouch.is_empty():
		Toast.post("가까운 전리품이 없습니다.")
		return
	if not selected.is_empty() and (not is_same(displayed, pouch) or not pouch.items.has(selected)):
		return
	var received := PackedStringArray()
	var rows: Array[Dictionary] = []
	var blocked := ""
	for type: String in pouch.items.keys():
		if not selected.is_empty() and selected != type:
			continue
		# Resolve every unit before reducing the ground stack. A partial
		# pickup leaves any excess available after changing the recipient.
		var amounts := {}
		while pouch.items[type] > 0:
			var recipient := ""
			if testing:
				recipient = "player" if Game.add_item(type) else ""
			else:
				recipient = Game.loot.collect(trip, type, party.actors)
			if recipient.is_empty():
				blocked = Game.bag_failure(type) if testing else Game.loot.failure
				break
			pouch.items[type] -= 1
			amounts[recipient] = amounts.get(recipient, 0) + 1
		for id: String in amounts:
			var label := "%s ×%d" % [Game.data.items[type].name, amounts[id]]
			if receipt:
				var carrier := ""
				for member: Dictionary in trip.members:
					if member.id == id:
						carrier = member.name
						break
				rows.append({"type":type, "label":label, "carrier":carrier})
				label += " (%s 가방)" % carrier
			received.append(label)
		if pouch.items[type] == 0:
			pouch.items.erase(type)
	if pouch.items.is_empty():
		loot.erase(pouch)
	_refresh_loot()
	if not received.is_empty():
		shortcuts.refresh_consumables()
		if quest_hud:
			quest_hud.refresh()
		Game.record("%s 획득" % ", ".join(received))
		if receipt:
			receipt.present(rows, Game.loot.recipient() == "random", loot_panel)
		else:
			Toast.post(Game.log_entries.front())
	if not blocked.is_empty():
		Toast.post(blocked)
	loot_panel.queue_redraw()
	world_view.queue_redraw()


func _city_exit_area() -> Rect2:
	if testing:
		return Rect2(0, world_size.y / 2 - 48, 64, 96)
	return Rect2(0, world_size.y / 2 - 125, 115, 250)


func _is_exit() -> bool:
	return raid_test or (floor_index == 0 and _city_exit_area().has_point(position_on_map))


func _raid_wiped() -> bool:
	return raid_spectating and not party.actors.any(func(actor): return actor.hp > 0)


func _watch_raid() -> void:
	raid_spectating = true
	attack_held = false
	attack_duration = 0.0
	pending_offhand = {}
	walking = false
	running = false
	skills.interrupt_motion()
	skills.shield.reset()
	skills.clear_enhancement()
	skills.holy.reset()
	skills.healing.reset()
	player_bleed.clear()
	player_poison.clear()
	player_lift.clear()
	player_stun_until = 0.0
	company.command = RaidCompany.Orders.Command.AUTO
	shortcuts.hide()
	title_label.text = "전투 불능 · 관전 중"
	_update_hud()


func _return_to_city() -> void:
	if not closed and _is_exit():
		if raid_test and enemies[0].hp > 0 and not _raid_wiped():
			shortcuts.menu_requested.emit("raid_retreat")
			return
		if not testing:
			Game.record("탐험을 마치고 %s에 돌아왔습니다." % Game.city(Game.player.city).name)
		_finish()


func _rescue(cause: RescueCause) -> void:
	if closed:
		return
	if raid_test:
		_watch_raid()
		return
	if testing:
		Toast.post("보스 테스트를 마치고 도시로 돌아왔습니다.")
		_finish()
		return
	var lose_bag: bool = cause == RescueCause.EXHAUSTION or Game.player.difficulty == Game.IRONMAN
	if lose_bag:
		for item: Dictionary in Game.player.items.duplicate():
			if not item.has("slot"):
				Game.remove_item(item)
	var maximum := Game.stats()
	for meter in ["hp", "mp", "sp"]:
		Game.player[meter] = maximum[meter]
	Game.player.spRecovering = false
	var exhausted_on_return := cause == RescueCause.EXHAUSTION
	Game.player.actionPoints = 0 if exhausted_on_return else maximum.actionPoints
	var reason := "행동력이 바닥나 의식을 잃었습니다." if exhausted_on_return else "전투 중 쓰러져 의식을 잃었습니다."
	var bag_notice := "가방 속 물품을 모두 잃었습니다." if lose_bag else "가방 속 물품을 모두 보관했습니다."
	Game.record(reason + " 도시로 구조되었습니다. " + bag_notice)
	if region.type == "던전":
		Game.add_activity("dungeon_failure", "던전 공략 실패", "%s에서 구조됨" % region.name)
	else:
		Game.add_activity("failure", "탐험 실패", "%s에서 구조됨" % region.name)
	var recovery := "HP, MP, SP가 모두 회복되었습니다. 행동력은 0입니다." if exhausted_on_return else "HP, MP, SP와 행동력이 모두 회복되었습니다."
	_finish(reason + "\n지나가던 모험가들이 당신을 도시까지 데려다주었습니다.\n" + bag_notice + "\n\n" + recovery, lose_bag)


func _finish(rescue_message := "", lose_bag := false) -> void:
	if closed:
		return
	closed = true
	skills.clear_enhancement()
	skills.holy.reset()
	if raid_test:
		var outcome := "victory" if enemies[0].hp <= 0 else ("defeat" if _raid_wiped() else "retreat")
		raid_report = {"id":raid_id, "city":Game.raid.state.city, "outcome":outcome,
			"seconds":floori(clock), "rows":raid_score.finish(self)}
	# The exit, return spell and scroll all finish here.
	if not testing:
		party.store_resources()
	if not testing and rescue_message.is_empty():
		pet_greeting = Game.PetGrowth.homecoming(pet_participants)
		if region.type == "던전" and Game.player.hp > 0 and Game.player.actionPoints > 0 and _floor_cleared(int(region.maps) - 1):
			Guild.on_dungeon_clear(region.id)
		Game.add_activity("return", "탐험 귀환", "%s에서 복귀" % region.name)
	if not testing:
		Game.loot.finish(trip, lose_bag)
	returned.emit(rescue_message)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_DISABLED]:
		attack_held = false
		skills.held_slot = -1
		skills.aiming = ""


func _input(event: InputEvent) -> void:
	if event is InputEventKey and not event.pressed and event.keycode >= KEY_0 and event.keycode <= KEY_9:
		if skills.held_slot == (int(event.keycode) - int(KEY_0) + 9) % 10:
			skills.held_slot = -1
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		attack_held = false


func _offer_potion(key: String) -> void:
	var type: String = Game.player.potionSlots.get(key, "")
	if type.is_empty() or Game.quantity(type) <= 0 or clock < player_stun_until:
		return
	if not Game.is_potion(type) or Game.data.items[type].heal != "hp":
		Toast.post("동료에게는 체력 물약만 줄 수 있습니다.")
		return
	if Game.consumable_remaining(type) > 0:
		return
	attack_held = false
	skills.held_slot = -1
	skills.aiming = "give:" + key
	Toast.post("체력 물약을 줄 동료나 초상화를 클릭하세요.")


func _target_action(id: String, point: Vector2) -> bool:
	var portrait: Dictionary = party_hud.actor_at(point) if party_hud else {}
	if id.begins_with("give:"):
		if portrait.is_empty():
			portrait = skills.heal_target_at(screen_to_world(point), Care.GIVE_RANGE)
		return Care.give(self, id.trim_prefix("give:"), portrait)
	return skills.cast(id, screen_to_world(point), portrait)


func _cast_wheel_skill(point: Vector2, portrait: Dictionary = {}) -> void:
	var id := _slot_skill(shortcuts.wheel_index)
	if id.is_empty():
		Toast.post("이 슬롯에 등록된 스킬이 없습니다.")
		shortcuts.flash_skill(false)
		return
	shortcuts.flash_skill(skills.cast(id, point, portrait))
	_update_cooldown_slots()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and not closed and not raid_spectating:
		if event.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
			skills.aiming = ""
			shortcuts.scroll_skills(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
			accept_event()
			return
		# Keep right-click cancel for a reticle opened by a number key or HUD button.
		if not skills.aiming.is_empty() and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			var selected := skills.aiming
			skills.aiming = ""

			if event.button_index == MOUSE_BUTTON_LEFT:
				_target_action(selected, event.position)
			accept_event()
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			var target: Vector2 = screen_to_world(event.position)
			if event.device == InputEvent.DEVICE_ID_EMULATION and _nearest(target, 42).is_empty():
				_set_destination(target)
			else:
				attack_held = true
				_basic_attack()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_cast_wheel_skill(screen_to_world(event.position), party_hud.actor_at(event.position) if party_hud else {})
			accept_event()


func _party_command(order: int) -> void:
	if closed or (party.actors.is_empty() and field_companions.is_empty() and not company):
		return
	if company:
		company.toggle(self, order)
	else:
		party.orders.toggle(self, order)
	status_cards.refresh(self, exhausted())
	if party_hud:
		party_hud.refresh(self)


func _unhandled_key_input(event: InputEvent) -> void:
	if closed or not event.pressed or event.is_echo() or (raid_spectating and event.physical_keycode != KEY_ESCAPE):
		return
	match event.physical_keycode:
		KEY_F, KEY_G, KEY_H:
			if not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
				_party_command({KEY_F:FieldParty.Orders.Command.RALLY, KEY_G:FieldParty.Orders.Command.HOLD, KEY_H:FieldParty.Orders.Command.STOP}[event.physical_keycode])
				accept_event()
		KEY_SPACE: _dash()
		KEY_CTRL: _pickup()
		KEY_F1, KEY_F2, KEY_F3, KEY_F4:
			if not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
				var key: String = Game.CONSUMABLE_KEYS[event.physical_keycode - KEY_F1]
				if event.shift_pressed:
					_offer_potion(key)
				else:
					if skills.aiming.begins_with("give:"):
						skills.aiming = ""
					shortcuts.use_consumable(key)
				accept_event()
		KEY_ESCAPE:
			if not skills.aiming.is_empty():
				skills.aiming = ""

				accept_event()
			else:
				_return_to_city()
		_:
			if clock >= player_stun_until and event.keycode >= KEY_0 and event.keycode <= KEY_9:
				var index := (int(event.keycode) - int(KEY_0) + 9) % 10
				_use_slot(index)
				if Game.data.active.get(_slot_skill(index), {}).get("castType") == "projectile":
					skills.held_slot = index


func _update_camera() -> void:
	var visible_size := size / CAMERA_ZOOM
	# Center each axis that fits entirely on screen, and follow the player on larger axes.
	var travel := world_size - visible_size
	var origin := travel.min(Vector2.ZERO) / 2
	var focus: Vector2 = enemies[0].at if raid_spectating else position_on_map
	camera = (focus - visible_size / 2).clamp(origin, travel.max(origin))
	camera = (camera * CAMERA_ZOOM).round() / CAMERA_ZOOM
	world_view.transform = Transform2D(0, Vector2.ONE * CAMERA_ZOOM, 0, -camera * CAMERA_ZOOM)
	world_view.queue_redraw()


func screen_to_world(point: Vector2) -> Vector2:
	return world_view.transform.affine_inverse() * point


func _draw_dungeon_ground() -> void:
	# Submit each horizontal run once. Keep the two texture types together
	# so the renderer can batch the entire floor without a full-size bitmap.
	for kind in 2:
		var tint := Color.WHITE if kind == 0 else Color("#716865")
		for y in navigation.region.size.y:
			var start := -1
			for x in navigation.region.size.x + 1:
				if x < navigation.region.size.x and navigation.is_point_solid(Vector2i(x, y)) == (kind == 1):
					if start < 0:
						start = x
				elif start >= 0:
					var rect := Rect2(start * TILE, y * TILE, (x - start) * TILE, TILE)
					dungeon_ground.draw_texture_rect(dungeon_tiles[kind], rect.intersection(Rect2(Vector2.ZERO, world_size)), true, tint)
					start = -1


func _draw_terrain(visible_area: Rect2) -> void:
	if dungeon_ground and dungeon_ground.visible:
		return
	if outpost or obstacles or grassland:
		world_view.draw_texture_rect(meadow, Rect2(Vector2.ZERO, world_size), false)
		if grassland:
			grassland.draw_mushrooms(world_view, visible_area)
		return
	var first := Vector2i((visible_area.position.max(Vector2.ZERO) / ground_tile_size).floor())
	var last := Vector2i((visible_area.end.min(world_size) / ground_tile_size).ceil())
	var tint := Color.WHITE
	if region.id.contains("ash_forest"):
		tint = Color("#9c9f9a")
	elif region.id.contains("swamp") or region.id == "grootslang_raid":
		tint = Color("#7b9d8f")
	elif region.id.contains("madris") or region.id == "brown_plains":
		tint = Color("#c2a581")
	for y in range(first.y, last.y):
		for x in range(first.x, last.x):
			var at := Vector2(x, y) * ground_tile_size
			var variant: int
			var tile_tint := tint
			if not grassland_tiles.is_empty():
				variant = grassland_tiles[y * tile_columns + x]
			elif navigation:
				variant = 0 if _walkable_tile(Vector2i(x, y)) else 1
				tile_tint = Color("#716865") if variant == 1 else Color.WHITE
			else:
				variant = posmod(x * 37 + y * 11 + x * y, int(meadow.get_width() / ground_tile_size))
			var extent := (world_size - at).min(Vector2.ONE * ground_tile_size)
			world_view.draw_texture_rect_region(meadow, Rect2(at, extent), Rect2(Vector2(variant * ground_tile_size, 0), extent), tile_tint)


func _draw_world() -> void:
	if meadow == null:
		return
	var visible_area := Rect2(camera, size / CAMERA_ZOOM)
	_draw_terrain(visible_area)
	# The spider cave already has stairs painted at its active exits.
	if not raid_test and not floor_data.has("cave"):
		if floor_index == 0:
			world_view.draw_rect(_city_exit_area(), Color("#d4bc7468"))
		else:
			world_view.draw_rect(Rect2(Vector2(0, world_size.y / 2 - 70), Vector2(74, 114)), Color("#a6dfc099"))
		if floor_index + 1 < int(region.maps):
			world_view.draw_rect(Rect2(Vector2(world_size.x - 74, world_size.y / 2 - 70), Vector2(74, 114)), Color("#a6dfc099"))
	var loot_view := visible_area.grow(64)
	var monster_view := visible_area.grow(160 * OBJECT_SCALE)
	var tree_view := visible_area.grow(120 * OBJECT_SCALE)
	for entry: Dictionary in loot:
		if loot_view.has_point(entry.at):
			FieldLoot.draw_bag(world_view, entry, clock)
	var order: Array[Dictionary] = []
	for enemy: Dictionary in enemies:
		# Keep remote warnings visible when the caster walks off camera.
		var remote_cast: bool = enemy.get("technique") is DeathStrike and (enemy.technique.lightning != null \
				or (enemy.technique.leap != null and monster_view.has_point(enemy.technique.origin)))
		if (enemy.hp > 0 or enemy.hit_until > clock) and (monster_view.has_point(enemy.at) or remote_cast):
			order.append(enemy)
	for tree: Dictionary in floor_data.trees:
		var at := Vector2(tree.x, tree.y)
		if tree_view.has_point(at):
			order.append({"at": at, "kind": "tree", "style": tree.style})
	for ally in field_companions:
		if monster_view.has_point(ally.at) and (ally.hp > 0 or ally.get("fades_at", ally.hit_until) > clock):
			order.append(ally)
	if company:
		for actor in company.actors:
			if visible_area.grow(128).has_point(actor.at):
				order.append(actor)
	else:
		party.visible_members(order, visible_area.grow(128))
	# Keep the short step, depth sort, bush occlusion and shadow together.
	var player_step := skills.heavy_swing.step_offset(attack_elapsed) if skills.heavy_swing else Vector2.ZERO
	if skills.wave and swing and swing.wave and attack_duration > 0.0:
		player_step = skills.wave.step_offset(clock)
	if skills.thrust:
		player_step = skills.thrust.motion.offset(attack_elapsed)
	if skills.shield.bashing():
		player_step = FieldSkills.Shield.Fx.step_offset(facing, clock - skills.shield.bash_started, skills.shield.direction)
	order.append({"at": position_on_map + player_step, "kind": ""})
	var actor_positions := PackedVector2Array()
	if forest:
		for actor in order:
			actor_positions.append(actor.at)
		for tree in forest.trees:
			if visible_area.intersects(tree.dst):
				order.append(tree)
	for entity: Dictionary in order:
		if entity.kind in ["raid_member", "party_member"]:
			RaidCompany.draw_shadow(world_view, entity, clock)
			continue
		if raid_test and entity.kind == "death_knight" and entity.hp > 0 and not _airborne(entity):
			RaidSigns.draw_aura(world_view, entity.at.round(), clock)
		if entity.get("technique") is DeathStrike and entity.technique.leap:
			entity.technique.leap.draw_shadow(world_view, entity, clock - entity.technique.started)
		elif entity.kind == "" and skills.leap:
			var airborne := skills.leap.height(attack_elapsed) / skills.leap.HEIGHT
			AdventurerPreview.draw_ground_shadow(world_view, _shadow_anchor(entity), OBJECT_SCALE * (1.0 - 0.40 * airborne))
		elif entity.kind == "" or entity.kind in HUMANOIDS_WITH_GROUND_SHADOW:
			AdventurerPreview.draw_ground_shadow(world_view, _shadow_anchor(entity), OBJECT_SCALE)
		elif entity.has("humanoid") and entity.humanoid.ground_shadow:
			entity.humanoid.draw_ground_shadow(world_view, entity.at)
		elif entity.has("animal") and not entity.has("egg"):
			entity.animal.draw_shadow(world_view, _shadow_anchor(entity), OBJECT_SCALE)
		if entity.has("dash") and entity.hp > 0:
			entity.dash.fx.draw_dash(world_view, clock)
		if entity.has("technique") and entity.hp > 0:
			entity.technique.draw_ground(world_view, entity, clock)
		if entity.has("animal_skills") and entity.hp > 0:
			entity.animal_skills.draw_ground(world_view, clock)
		if entity.has("king") and entity.hp > 0:
			entity.king.draw_ground(world_view, entity.at, clock)
	action_fx.draw_dash(world_view, clock)
	skills.draw_ground()
	skills.healing.draw_ground(world_view, position_on_map)
	skills.taunt.draw_ground(world_view, position_on_map, clock)
	if grassland:
		grassland.sort_with_bushes(order, visible_area)
	else:
		order.sort_custom(func(a: Dictionary, b: Dictionary): return a.at.y < b.at.y)
	var meadow_bodies: Array[Rect2] = []
	for entity: Dictionary in order:
		if grassland and entity.kind in Meadow.PROPS:
			grassland.draw_prop(world_view, entity, grassland.bush_opacity(entity, meadow_bodies))
		elif entity.kind in ["raid_member", "party_member"]:
			if entity.has("fallen_here"):
				RaidCompany.draw_fallen(world_view, entity)
				continue
			if entity.has("shooter") and entity.shooter.aiming and entity.has("focus"):
				entity.shooter.draw(world_view, entity, clock)
			elif entity.has("shield_ai") and entity.shield_ai.bash.active():
				entity.shield_ai.bash.draw(self, entity)
			elif entity.has("melee") and entity.melee.aiming(entity, clock):
				entity.melee.draw(world_view, entity)
			else:
				RaidCompany.draw_body(world_view, entity, clock)
			if entity.has("shield_ai"):
				entity.shield_ai.draw(self, entity)
			if entity.kind == "party_member":
				FieldParty.draw_health(world_view, entity)
				if grassland:
					meadow_bodies.append(Rect2(entity.at - Vector2(24, 52), Vector2(48, 52)))
		elif entity.kind == "tree" and forest:
			forest.draw_tree(world_view, entity, actor_positions)
		elif entity.kind == "tree":
			world_view.draw_texture_rect_region(tree_art, Rect2(entity.at - Vector2(48, 103) * OBJECT_SCALE, Vector2(96, 120) * OBJECT_SCALE), Rect2(float(entity.style) * 96, 0, 96, 120))
		elif _airborne(entity):
			continue
		elif entity.kind.is_empty():
			_draw_adventurer(player_step)
			if grassland:
				var player_body := _player_body_bounds()
				player_body.position += player_step
				meadow_bodies.append(player_body)
		else:
			_draw_enemy(entity)
			if grassland and entity.hp > 0:
				meadow_bodies.append(_enemy_bounds(entity))
	for entity: Dictionary in order:
		if _airborne(entity):
			_draw_enemy(entity)
		if entity.has("king") and entity.hp > 0:
			entity.king.draw_front(world_view, clock)
		# Foliage can cover a body but should never hide its combat indicators.
		if grassland and entity.has("combat") and entity.kind != "party_member":
			_draw_enemy_indicators(entity)
	# A shot can still be on screen while the mouth is outside the camera.
	for enemy: Dictionary in enemies:
		if enemy.has("animal_skills") and enemy.hp > 0:
			enemy.animal_skills.draw_front(world_view, clock)
			if enemy.kind == "queen_spider":
				Queen.Brood.draw_flights(world_view, enemy, clock)
		if enemy.has("technique") and enemy.hp > 0:
			enemy.technique.draw_front(world_view, clock)
		if enemy.has("king") and enemy.king.phase == FieldSlimeKing.Phase.VOLLEY:
			enemy.king.volley.draw_shots(world_view)
	if not raid_spectating and (raid_test or not party.actors.is_empty()):
		RaidSigns.draw_player(world_view, position_on_map.round())
	skills.draw()
	skills.healing.draw_front(world_view, position_on_map)
	for actor in party.actors:
		Game.Potions.draw(world_view, actor, clock)
	skills.taunt.draw(world_view, position_on_map, clock)
	action_fx.draw_arrows(world_view, shots, clock)
	skills.shield.draw(self, player_step + WhiteMane.lift_offset(player_lift, clock))
	action_fx.draw_sparks(world_view, clock)
	for shot in venom_shots:
		shot.draw(world_view, clock)
	if not player_poison.is_empty():
		SpiderSkills.Venom.draw_poison(world_view, position_on_map, clock)
	WhiteMane.Stomp.draw_stun(world_view, position_on_map, player_stun_until - clock)
	for ally: Dictionary in field_companions:
		if ally.hp > 0 and not ally.get("poison", {}).is_empty():
			SpiderSkills.Venom.draw_poison(world_view, ally.at, clock)
		if ally.hp > 0 and ally.has("stun_until"):
			WhiteMane.Stomp.draw_stun(world_view, ally.at, ally.stun_until - clock)
	for actor: Dictionary in order:
		if actor.has("strike"):
			actor.strike.draw(world_view, clock, OBJECT_SCALE)
	for index in range(effects.size() - 1, -1, -1):
		var effect := effects[index]
		if effect.until < clock:
			effects.remove_at(index)
		else:
			if effect.get("bleeding", false):
				RedWolfSkills.draw_drops(world_view, effect.at + Vector2.DOWN * 36, clock + 0.6 - effect.until)
			world_view.draw_set_transform(effect.at, 0, Vector2.ONE / CAMERA_ZOOM)
			var rise: float = 62 + (0.6 - (effect.until - clock)) * 28
			var px: int = effect.get("px", 22)
			var width := FONT.get_string_size(effect.label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			var pos := Vector2(-roundf(width * 0.5), -roundf(rise))
			var stroke := 6 if effect.get("critical", false) else 5
			world_view.draw_string_outline(FONT, pos, effect.label, HORIZONTAL_ALIGNMENT_LEFT, -1, px, stroke, effect.outline)
			world_view.draw_string(FONT, pos, effect.label, HORIZONTAL_ALIGNMENT_LEFT, -1, px, effect.color)
			world_view.draw_set_transform(Vector2.ZERO)


func _hit_tint(until: float, base := Color.WHITE) -> Color:
	# Hold at full strength for the first half, then ease back to the actor's color.
	var strength := smoothstep(0.0, HIT_FLASH_DURATION * 0.5, until - clock)
	return base.lerp(HIT_FLASH_COLOR, strength)


func _weapon_phase() -> float:
	if skills.charge:
		return skills.charge.phase(attack_elapsed)
	if skills.melee:
		return skills.melee.phase(attack_elapsed, swing, attack_direction)
	return attack_elapsed / attack_duration


func _draw_adventurer(player_step: Vector2) -> void:
	if raid_spectating:
		RaidCompany.draw_fallen(world_view, {"at":position_on_map, "facing":facing, "look":Game.player.appearance})
		return
	var lift := WhiteMane.lift_offset(player_lift, clock) + player_step
	var step := int(locomotion_time)
	var moving := walking
	if skills.leap:
		lift.y -= skills.leap.height(attack_elapsed)
		step = skills.leap.motion.body_step(attack_elapsed)
		moving = step >= 0
		step = maxi(0, step)
	var enhancement := skills.enhancement
	var gesture := 0.0
	if enhancement:
		enhancement.fx.draw_ground(world_view, position_on_map + lift, clock - enhancement.started, enhancement.duration)
		if attack_duration <= 0:
			gesture = FieldSkills.Body.Fx.gesture(clock - enhancement.started)
	var tint := _hit_tint(player_hit_until)
	var dual := Game.dual_wielding()
	_draw_field_weapons(false, tint, lift, dual, gesture)
	world_view.draw_set_transform_matrix(_field_body_transform(position_on_map.round() + lift))
	var lean := -Vector2.ONE * maxf(skills.healing.gesture, skills.taunt.gesture)
	if skills.shield.bashing():
		lean = FieldSkills.Shield.Fx.lean(clock - skills.shield.bash_started)
	elif skills.guard:
		lean = Vector2(-1, 1)
	if attack_duration > 0:
		var phase := _weapon_phase()
		if attack_kind == "unarmed":
			var offset := _jab_pull() - 3 * _jab_extension()
			lean = Vector2(roundf(offset * absf(attack_direction.x)), roundf(-offset * attack_direction.y))
		elif skills.charge and skills.charge.driving(attack_elapsed):
			lean = Vector2(-3, 1)
		elif skills.thrust:
			lean = skills.thrust.motion.lean(attack_elapsed)
		elif skills.leap:
			lean = skills.leap.motion.lean(attack_elapsed)
		elif skills.heavy_swing:
			lean = skills.heavy_swing.lean(attack_elapsed)
		elif swing:
			lean = swing.lean(phase)
		elif attack_sprite.get("family") == "two_spear":
			lean = FieldWeapon.Thrust.lean(phase)
	if gesture > 0:
		lean += Vector2(facing, -1) * gesture
		tint = tint.lerp(Color(0.94, 1.16, 1.65), gesture)
	AdventurerPreview.draw_body(world_view, Game.player.appearance, step, moving, tint, lean)
	world_view.draw_set_transform(Vector2.ZERO)
	_draw_field_weapons(true, tint, lift, dual, gesture)
	if enhancement:
		enhancement.fx.draw_front(world_view, position_on_map + lift, clock - enhancement.started, enhancement.duration)


func _jab_pull() -> float:
	return smoothstep(0.0, JAB_WINDUP, attack_elapsed) - smoothstep(JAB_RELEASE, JAB_END, attack_elapsed)


func _jab_extension() -> float:
	return smoothstep(JAB_WINDUP, JAB_CONTACT, attack_elapsed) - smoothstep(JAB_RELEASE, JAB_END, attack_elapsed)


func _jab_palm() -> Vector2:
	var body := _field_body_transform(position_on_map.round())
	var rest := body * AdventurerPreview.free_palm(false, int(locomotion_time), walking)
	rest.x -= facing * 2 * OBJECT_SCALE * _jab_pull()
	return rest.lerp(_jab_origin() + attack_direction * JAB_REACH, _jab_extension()).round()


func _dual_wield_pose(pose: Transform2D, sprite: Dictionary, offhand: bool, active: bool, extension: float) -> Transform2D:
	return AdventurerPreview.dual_pose(pose, sprite, offhand, active, extension, facing, walking and int(locomotion_time) in [1, 2])


func _draw_field_weapons(foreground: bool, tint: Color, lift: Vector2, dual: bool, gesture: float) -> void:
	for slot: String in ["left", "right"]:
		var active := attack_duration > 0.0 and attack_slot == slot
		var type: String = Game.item_at_slot(slot).get("type", "")
		if active and attack_kind == "unarmed":
			if foreground:
				var fist := _jab_palm() + lift
				if skills.healing.gesture > 0:
					skills.healing.caster_point = fist
				if attack_elapsed >= 0.099 and attack_elapsed < 0.148:
					FieldActionFx.draw_jab_streaks(world_view, fist, attack_direction)
				_draw_free_hand(fist, false, tint)
			continue
		var offhand := slot == "right"
		var sprite: Dictionary = attack_sprite if active else Game.weapon_sprites.get(type, {})
		if offhand and not active:
			sprite = AdventurerPreview.offhand_sprite(type)
			if sprite.get("family") == "one_shield":
				if foreground:
					var shield_pose := _field_body_transform(position_on_map.round() + lift)
					if skills.shield.bashing():
						var grip := AdventurerPreview.free_palm(true, int(locomotion_time), walking) + Vector2.RIGHT
						shield_pose = FieldSkills.Shield.Fx.shield_pose(shield_pose, grip, clock - skills.shield.bash_started, skills.shield.direction)
					else:
						shield_pose = shield_pose.translated_local(Vector2(1, -3) * skills.taunt.gesture)
					world_view.draw_set_transform_matrix(shield_pose)
					AdventurerPreview.draw_shield(world_view, Game.player.appearance.skin, sprite, int(locomotion_time), walking, tint)
					world_view.draw_set_transform(Vector2.ZERO)
				continue
		var center := _weapon_center(sprite) + lift
		var image := _weapon_image(sprite)
		var leap := skills.leap if active else null
		var heavy := skills.heavy_swing if active else null
		var counter := skills.thrust if active else null
		var phase := _weapon_phase() if active and not heavy and not counter else -1.0
		var ranged: bool = sprite.get("family") == "two_bow"
		var thrust: bool = sprite.get("family") == "two_spear"
		var aim := attack_direction if active and not ranged else aim_direction
		var pose := FieldWeapon.pose(center, aim, facing, phase, offhand, ranged, image != null and type != "arrow", 0.0, thrust, swing if active else null)
		if thrust and (not active or not skill_swing or skills.charge):
			pose = spear_carry.pose(pose, center, facing)
		var ready_in_front := false
		if dual:
			var extension := swing.extension(phase) if active and swing and not counter else 0.0
			pose = _dual_wield_pose(pose, sprite, offhand, active, extension)
			ready_in_front = offhand and extension < 0.35
		if skills.guard and slot == skills.guard.slot:
			var amount := smoothstep(0.0, 0.14, clock - skills.guard.started)
			pose = FieldSkills.Thrust.Pose.brace(pose, center, facing, amount)
			ready_in_front = true
		if counter:
			pose = counter.motion.pose(pose, center, facing, attack_elapsed)
			ready_in_front = true
		if heavy:
			pose = heavy.pose(pose, center, facing, attack_elapsed)
			ready_in_front = pose.origin.x * facing >= center.x * facing
		if ranged:
			pose.origin -= aim * action_fx.recoil(clock)
		var in_front := ready_in_front or ranged or thrust or (active and -pose.y.y > 0.0)
		if leap:
			var feet := position_on_map.round() + lift
			pose = leap.motion.pose(feet, facing, attack_elapsed)
			in_front = leap.motion.in_front(feet, facing, pose)
			if not foreground:
				leap.motion.draw_trail(world_view, feet, facing, attack_elapsed, pose, leap.feet_at)
		var two_handed := int(sprite.get("equip_type", 0)) > 0
		if image and type != "arrow":
			if foreground == in_front:
				if not offhand and gesture > 0:
					pose.origin += Vector2(-4 * facing, -8) * gesture
					pose = pose.rotated_local(-0.37 * gesture)
				if not offhand and skills.taunt.gesture > 0 and attack_duration <= 0:
					pose.origin += Vector2(2 * facing, -4) * OBJECT_SCALE * skills.taunt.gesture
					pose = pose.rotated_local(-0.4 * skills.taunt.gesture)
				if not offhand and skills.healing.gesture > 0:
					if sprite.get("family") == "two_staff" and attack_duration <= 0:
						pose = skills.healing.staff_pose(pose, facing, OBJECT_SCALE)
						skills.healing.caster_point = pose * (Vector2.UP * (FieldWeapon.blade_length(image, sprite) - 2))
					else:
						skills.healing.caster_point = pose.origin
				if heavy:
					heavy.draw_trail(world_view, center, facing, attack_elapsed, pose, image, sprite)
				elif active and not ranged and not leap and not counter:
					var length := FieldWeapon.blade_length(image, sprite)
					FieldWeapon.draw_trail(world_view, pose, center, aim, facing, offhand, phase, length, thrust, swing)
				world_view.draw_set_transform_matrix(pose)
				var rect := FieldWeapon.held_rect(image, sprite)
				rect.position += AdventurerPreview.weapon_art_offset(sprite)
				world_view.draw_texture_rect(image, rect, false, tint)
				var palm := AdventurerPreview.field_palm(image, sprite)
				AdventurerPreview.draw_hand(world_view, Game.player.appearance.skin, sprite, palm, offhand and not (dual and active), tint)
				if two_handed:
					AdventurerPreview.draw_hand(world_view, Game.player.appearance.skin, sprite, palm + AdventurerPreview.support_offset(sprite), false, tint)
				world_view.draw_set_transform(Vector2.ZERO)
				if counter:
					counter.motion.draw_trail(world_view, pose, attack_elapsed, FieldWeapon.blade_length(image, sprite))
		elif active and foreground == in_front:
			_draw_free_hand(pose.origin, offhand, tint)
		elif not active and foreground:
			if skills.leap:
				_draw_free_hand(skills.leap.motion.free_hand(position_on_map.round() + lift, facing, attack_elapsed), offhand, tint)
				continue
			var body := _field_body_transform(position_on_map.round() + lift)
			var palm := AdventurerPreview.free_palm(offhand, int(locomotion_time), walking)
			palm += (Vector2(1, -3) if offhand else Vector2(-2, -4)) * skills.taunt.gesture
			if not offhand and skills.healing.gesture > 0:
				palm += Vector2(-2, -4) * skills.healing.gesture
				skills.healing.caster_point = body * palm
			_draw_free_hand(body * palm, offhand, tint)
		if two_handed:
			break


func _draw_free_hand(at: Vector2, offhand: bool, tint: Color) -> void:
	world_view.draw_set_transform(at, 0, Vector2(-facing, 1) * OBJECT_SCALE)
	AdventurerPreview.draw_hand(world_view, Game.player.appearance.skin, {}, Vector2.ZERO, offhand, tint)
	world_view.draw_set_transform(Vector2.ZERO)


func _weapon_image(sprite: Dictionary) -> Texture2D:
	if sprite.is_empty():
		return null
	return Game.texture(AdventurerPreview.ROOT + sprite.path + ".png")


func _visual_feet(enemy: Dictionary) -> Vector2:
	var at: Vector2 = enemy.at.round()
	if enemy.get("technique") is DeathStrike and enemy.technique.leap:
		at.y -= enemy.technique.leap.height(clock - enemy.technique.started)
	if enemy.has("lift"):
		at += WhiteMane.lift_offset(enemy.lift, clock)
	if enemy.has("knockback"):
		at.y -= 6.0 * sin(PI * enemy.knockback.age(clock))
	if enemy.kind == "redmane_boar" and enemy.hp > 0:
		at += enemy.animal_skills.offset(clock)
	return at.round()


func _ground_anchor(entity: Dictionary) -> Vector2:
	var ground: Vector2 = entity.at
	if entity.kind == "" or entity.kind in FieldHumanoid.SKELETONS or entity.kind in FieldHumanoid.BANDITS:
		ground.y += OBJECT_SCALE
	elif entity.kind == "redmane_boar" and entity.hp > 0:
		ground += entity.animal_skills.lunge(clock)
	return ground.round()


func _attack_offset(actor: Dictionary) -> Vector2:
	var step := MonsterAttack.offset(actor, clock, OBJECT_SCALE)
	if actor.get("animal_skills") is SpiderSkills or actor.get("animal_skills") is Queen:
		step += actor.animal_skills.offset(clock)
	return step


func _shadow_anchor(entity: Dictionary) -> Vector2:
	var ground := _ground_anchor(entity)
	# Share the body's short attack step, but never its airborne height.
	if entity.has("animal") and entity.animal.ground_shadow and entity.hp > 0:
		ground += _attack_offset(entity)
	return ground


# Keep the health bar steady throughout attacks and jumps.
func _enemy_health_bar_anchor(enemy: Dictionary) -> Vector2:
	var ground := _ground_anchor(enemy)
	if enemy.kind in HUMANOIDS_WITH_GROUND_SHADOW:
		ground.y += (AdventurerPreview.SHADOW.get_height() - AdventurerPreview.SHADOW_ABOVE_FEET) * OBJECT_SCALE
	elif enemy.has("animal"):
		ground.y += enemy.animal.shadow_bottom * OBJECT_SCALE
	elif enemy.has("king") and enemy.king.leaping():
		ground.y += 6 # Maximum lower edge of the projected leap shadow.
	return ground + Vector2.DOWN * HEALTH_BAR_GAP / CAMERA_ZOOM


func _enemy_notice_anchor(enemy: Dictionary) -> Vector2:
	var at := _visual_feet(enemy)
	var head_y: float
	if enemy.has("humanoid"):
		head_y = enemy.humanoid.head_top(at)
	elif enemy.has("animal"):
		head_y = enemy.animal.label_top(at, OBJECT_SCALE)
	else:
		head_y = _enemy_bounds(enemy).position.y
	# Leave room for angled weapons beside the head.
	if enemy.kind == "hobgoblin":
		at.x -= enemy.humanoid.facing * 10.0 / CAMERA_ZOOM
	elif enemy.kind == "goblin":
		at.x -= enemy.humanoid.facing * 4.0 / CAMERA_ZOOM
	return Vector2(at.x, floorf(head_y) - (NOTICE_BOTTOM + NOTICE_GAP) / CAMERA_ZOOM)


func _enemy_overhead_anchor(enemy: Dictionary) -> Vector2:
	var at := _visual_feet(enemy)
	var head_y: float = enemy.animal.label_top(at, OBJECT_SCALE) if enemy.has("animal") else _enemy_bounds(enemy).position.y
	var top := Vector2(at.x, floorf(head_y) - 5)
	if enemy.has("king"):
		top.y -= 5
	elif enemy.kind == "skeleton_knight":
		# Leave space for the raised greatsword and its glint.
		top.y -= 92
	elif enemy.has("technique"):
		top.y -= 76 if enemy.kind == "bandit_leader" else 60
	elif enemy.has("humanoid"):
		# Leave the raised hand axe and club visible throughout the cut.
		top.y -= 28
	return top


func _draw_enemy(enemy: Dictionary) -> void:
	var at := _visual_feet(enemy)
	if enemy.hp > 0:
		at += _attack_offset(enemy)
		if enemy.kind == "gray_wolf":
			at += enemy.animal_skills.offset(clock)
	if enemy.has("welcome_until") and clock < enemy.welcome_until:
		at.y -= roundf(absf(sin((enemy.welcome_until - clock) * TAU)) * 8.0)
	var tint := FieldSkills.Ailments.tint(enemy, clock)
	var reveal: float = enemy.get("tame_reveal_at", -INF)
	if not enemy.has("companion") and clock >= reveal and clock < reveal + 0.15:
		tint = Color("#ffc7a3")
	tint = _hit_tint(enemy.hit_until, tint)
	if enemy.has("fades_at"):
		tint.a = clampf((enemy.fades_at - clock) / Care.FADE, 0, 1)
	if enemy.has("egg"):
		Queen.Brood.draw(world_view, enemy, clock, tint)
		return
	if enemy.has("born"):
		Queen.Fx.burst(world_view, at + Vector2.UP * 20, (clock - enemy.born) / 0.49, 49)
	if enemy.has("king") and enemy.king.leaping():
		enemy.king.draw_body(world_view, at, clock, tint)
	elif enemy.has("technique") and enemy.technique.active():
		enemy.technique.draw_body(world_view, enemy, clock, tint)
	elif enemy.has("humanoid"):
		enemy.humanoid.draw(world_view, at, tint)
	elif enemy.has("animal"):
		enemy.animal.draw(world_view, at, OBJECT_SCALE, tint)
	else:
		world_view.draw_set_transform(at, 0, Vector2.ONE * OBJECT_SCALE)
		_draw_monster_sprite(enemy, tint)
		world_view.draw_set_transform(Vector2.ZERO)
		if enemy.has("king") and enemy.king.phase == FieldSlimeKing.Phase.VOLLEY:
			enemy.king.volley.draw_charge(world_view, clock)
	if not grassland:
		_draw_enemy_indicators(enemy)


func _draw_enemy_indicators(enemy: Dictionary) -> void:
	if enemy.hp <= 0:
		return
	if skills.has_status(enemy, "기절") and enemy.status["기절"].get("shield_bash", false):
		FieldSkills.Shield.Fx.draw_stun(world_view, enemy.at, enemy.status["기절"].until - clock)
	var definition: Dictionary = enemy.combat
	var reveal: float = enemy.get("tame_reveal_at", -INF)
	var width := 60.0
	var top := _enemy_health_bar_anchor(enemy)
	world_view.draw_set_transform(top, 0, Vector2.ONE / CAMERA_ZOOM)
	world_view.draw_rect(Rect2(Vector2(-width / 2, 0), Vector2(width, 5)), Color("#15251f"))
	world_view.draw_rect(Rect2(Vector2(-width / 2, 0), Vector2(width * clampf(float(enemy.hp) / float(definition.max), 0, 1), 5)), Color("#8deaaf") if enemy.get("companion", false) else Color("#d17463"))
	if clock < enemy.get("armor_until", -INF):
		FieldSkills.ArmorBreak.draw_badge(world_view, Vector2(width / 2 + 15, 0))
	# Auxiliary text stays below the bar so status changes never move it.
	if enemy.has("status"):
		FieldSkills.Ailments.draw_labels(world_view, enemy, clock)
	elif enemy.has("companion") and clock >= reveal:
		var warded := skills.holy.ward_remaining(self, enemy) > 0
		if warded:
			skills.holy.draw_ward_bar(world_view, self, enemy, Vector2(-width / 2, 6), int(width))
		var tag := "동료"
		var text_width := FONT.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var pos := Vector2(-roundf(text_width / 2), 30 if warded else 23)
		world_view.draw_string_outline(FONT, pos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color("#422d22"))
		world_view.draw_string(FONT, pos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#f9e8bb"))
	world_view.draw_set_transform(Vector2.ZERO)
	if clock < enemy.notice_until and (clock < reveal or clock > reveal + FieldSkills.TamingFx.RESULT_TIME):
		_draw_notice(_enemy_notice_anchor(enemy), enemy.notice_until - clock)
	elif clock < enemy.get("taunt_until", -INF) and not enemy.has("companion"):
		skills.taunt.draw_mark(world_view, _enemy_notice_anchor(enemy), clock - enemy.notice_until, enemy.taunt_until - clock)


func _draw_monster_sprite(enemy: Dictionary, tint: Color) -> void:
	var art := _enemy_texture(enemy)
	if art:
		var dimensions := art.get_size()
		world_view.draw_texture_rect(art, Rect2(Vector2(-dimensions.x / 2, -dimensions.y), dimensions), false, tint)
	elif enemy.kind.contains("slime"):
		var bounce := sin(clock * 6.0 + enemy.home.x) * 3
		world_view.draw_circle(Vector2(0, -12 + bounce), 18, tint * Color("#35564a"), true, -1, true)
		world_view.draw_circle(Vector2(-1, -14 + bounce), 14, tint * Color("#86bca0"), true, -1, true)
		world_view.draw_rect(Rect2(Vector2(-6, -18 + bounce), Vector2(3, 4)), tint * Color("#1b372f"))
		world_view.draw_rect(Rect2(Vector2(4, -18 + bounce), Vector2(3, 4)), tint * Color("#1b372f"))
	else:
		var row := 26 if enemy.kind.contains("goblin") else 4
		var shading := Color("#a5ba83") if enemy.kind.contains("goblin") else Color("#c6c0b2")
		world_view.draw_texture_rect_region(adventurers, Rect2(Vector2(-16, -31), Vector2(32, 36)), Rect2(0, row * 36, 32, 36), tint * shading)


func _draw_notice(at: Vector2, remaining: float) -> void:
	var age := NOTICE_DURATION - remaining
	var rise := roundf(4 * (1.0 - sin(minf(age / 0.18, 1.0) * PI / 2)))
	var pop := lerpf(0.7, 1.0, minf(age / 0.12, 1.0))
	var alpha := minf(remaining / 0.35, 1.0)
	var outline := Color("#35191b")
	var red := Color("#ff3939")
	var shine := Color("#ff9393")
	world_view.draw_set_transform(at + Vector2(0, rise / CAMERA_ZOOM), 0, Vector2.ONE * pop / CAMERA_ZOOM)
	world_view.draw_rect(Rect2(-5, -14, 10, 20), Color(outline, alpha))
	world_view.draw_rect(Rect2(-5, NOTICE_BOTTOM - 10, 10, 10), Color(outline, alpha))
	world_view.draw_rect(Rect2(-3, -12, 6, 16), Color(red, alpha))
	world_view.draw_rect(Rect2(-3, 11, 6, 6), Color(red, alpha))
	world_view.draw_rect(Rect2(-2, -11, 2, 10), Color(shine, alpha))
	world_view.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
