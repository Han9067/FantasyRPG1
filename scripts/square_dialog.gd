extends RefCounted

const AdventurerPreview := preload("res://scripts/adventurer_preview.gd")
const Records := preload("res://scripts/social_records.gd")
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT
const GREEN := Color("#22583c")
const GREETINGS := {
	"활발함": ["반가워요! 모험을 좋아하시나 봐요.", "오늘은 어디로 떠나실 건가요?"],
	"내성적": ["저, 먼저 말을 걸어 주셨네요.", "여긴 조용해서 이야기하기 좋아요."],
	"친절함": ["어서 오세요. 먼 길을 오셨나요?", "잠시 쉬면서 차라도 한잔 하시겠어요?"],
	"까칠함": ["무슨 일이죠? 곧 떠날 참인데요.", "뭐, 잠깐이라면 시간은 있어요."],
	"거만함": ["제 이름은 들어 보셨겠지요?", "오늘은 어떤 무용담을 들려드릴까요?"],
	"신중함": ["출발 전에 길을 살피는 중입니다.", "낯선 길일수록 준비가 중요하지요."],
	"다혈질": ["기다리다 지쳐 버리겠군요!", "이럴 땐 들판을 한바탕 달려야 하는데."],
}

var square: Control
var ui: Control


func _init(parent_square: Control) -> void:
	square = parent_square
	ui = square.ui


func _paper(section: String, title: String, height: int) -> Panel:
	var popup: PopupPanel = ui._skill_popup(square.get_window(), section)
	var body: VBoxContainer = ui._service_popup_body(popup, title, true)
	var root := Control.new()
	root.custom_minimum_size = Vector2(742, height + 1)
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	body.add_child(root)
	popup.popup_hide.connect(square.refresh_social)
	return square._panel(root, 0, 0, 742, height, ui.IVORY, ui.DARK_BROWN)


func _portrait(parent: Control, npc: Dictionary, x: int, y: int, w: int, h: int, zoom: int) -> void:
	var portrait := AdventurerPreview.new()
	portrait.fixed_zoom = zoom
	square._place(parent, portrait, x, y, w, h)
	portrait.use_npc(npc)


func _header(paper: Panel, npc: Dictionary, first: String, second: String) -> void:
	var photo: Panel = square._panel(paper, 20, 20, 151, 156, square.PALE, square.TRIM)
	_portrait(photo, npc, 0, 0, 151, 156, 4)
	square._text(paper, 195, 17, 238, 51, npc.name, 33, ui.INK)
	var rank := "모험가 %s등급   ·   Lv.%d" % [npc.adventurerRank, npc.level]
	square._text(paper, 438, 17, 278, 51, rank, 23, square.SUB, RIGHT)
	square._line(paper, 195, 73, 521, 2)
	square._text(paper, 195, 83, 521, 40, first, 25, ui.DARK_BROWN)
	square._text(paper, 195, 126, 521, 40, second, 25, ui.DARK_BROWN)


func _button(paper: Panel, x: int, y: int, text: String, action: Callable, primary := true) -> void:
	var button: Button = ui._button(paper, text, action, primary)
	button.add_theme_font_size_override("font_size", 26)
	button.position = Vector2(x, y)
	button.size = Vector2(194, 57)
	button.focus_mode = Control.FOCUS_NONE


func talk(npc: Dictionary) -> void:
	var result: Dictionary = Game.social.talk(npc)
	if not result.ok:
		Toast.post(result.reason)
		return
	var offer: Dictionary = Game.social.offer(npc)
	var paper := _paper("npc_talk", "대화하기", 427)
	var popup := paper.get_window() as PopupPanel
	var lines: Array = GREETINGS.get(npc.personality, GREETINGS["친절함"])
	var greeting: String = lines[0] if result.first else "다시 뵙네요, %s 님." % Game.player.name
	_header(paper, npc, greeting, lines[1])
	var row: Panel = square._panel(paper, 20, 194, 702, 83, Color("#f4e5bf"), square.TRIM)
	square.relations.heart(row, 17, 29)
	square._text(row, 58, 16, 88, 50, "호감도", 23, square.SUB)
	square._text(row, 144, 16, 126, 50, "%d / 100" % result.score, 25, ui.INK, CENTER)
	square.relations.badge(row, 276, 22, 109, 40, Game.social.label(result.score), 21)
	square._line(row, 400, 20, 2, 43)
	var feedback := "오늘은 이미 대화했습니다."
	if result.gain > 0:
		feedback = ("첫 대화  +%d" if result.first else "오늘의 대화  +%d") % result.gain
	elif result.score >= Records.TALK_LIMIT:
		feedback = "대화 호감도 상한 도달"
	square._text(row, 410, 16, 282, 50, feedback, 22, GREEN if result.gain else square.SUB, CENTER)
	var hint: String = "동료 제안 가능  ·  필요 호감도 %d" % offer.required if offer.ok else offer.reason
	square._text(paper, 20, 287, 702, 47, hint, 23, square.SUB, CENTER)
	_button(paper, 274, 344, "확인", popup.hide)
	ui._fit_service(popup)


static func _with_particle(value: String, consonant: String, vowel: String) -> String:
	var code := value.unicode_at(value.length() - 1)
	return value + (consonant if (code - 0xac00) % 28 != 0 else vowel)


func invite(npc: Dictionary) -> void:
	var offer: Dictionary = Game.social.offer(npc)
	if not offer.ok:
		Toast.post(offer.reason)
		return
	var linked: bool = offer.discount > 0 and not offer.friend.is_empty()
	var y := 324 if linked else 231
	var paper := _paper("npc_invite", "동료 제안", y + 191)
	var popup := paper.get_window() as PopupPanel
	var line := "함께 모험을 떠나자는 말씀이시죠?"
	if linked:
		var friend_name := _with_particle(offer.friend.name, "과", "와")
		line = friend_name + " 함께라면 안심이 되는군요."
		var tie: Panel = square._panel(paper, 20, 194, 702, 83, Color("#f4e5bf"), square.TRIM)
		_portrait(tie, offer.friend, 6, 3, 80, 77, 2)
		var caption := friend_name + "의 관계"
		square._text(tie, 92, 17, 153, 48, caption, 18 if caption.length() > 7 else 22, square.SUB)
		square.relations.badge(tie, 249, 22, 84, 40, offer.stage, 21)
		square._line(tie, 356, 20, 2, 43)
		square._text(tie, 380, 16, 299, 50, "필요 호감도 %d 감소" % offer.discount, 25, GREEN, CENTER)
	_header(paper, npc, line, "저도 기꺼이 힘을 보태겠습니다.")
	square.relations.heart(paper, 29, y - 13)
	square._text(paper, 72, y - 22, 182, 45, "현재 호감도", 23, square.SUB)
	square._text(paper, 228, y - 25, 100, 50, str(offer.score), 28, ui.INK, RIGHT)
	square._line(paper, 355, y - 17, 2, 36)
	square._text(paper, 385, y - 22, 180, 45, "필요 호감도", 23, square.SUB)
	if linked:
		square._text(paper, 541, y - 25, 49, 50, str(offer.base), 26, square.SUB, RIGHT)
		_arrow(paper, 608, y)
	square._text(paper, 649, y - 25, 57, 50, str(offer.required), 28, GREEN, RIGHT)
	square._line(paper, 20, y + 38, 702, 2)
	var question := _with_particle(npc.name, "을", "를") + " 동료로 맞이할까요?"
	square._text(paper, 20, y + 47, 702, 47, question, 26, ui.INK, CENTER)
	var count := "합류 후  %d / %d명" % [offer.count + 1, Game.social.LIMIT]
	square._text(paper, 20, y + 103, 290, 31, count, 22, square.SUB, CENTER)
	var share := "전리품 점유율  %d%%" % Game.loot.RATES.get(npc.adventurerRank, 8)
	square._text(paper, 20, y + 135, 290, 31, share, 20, GREEN, CENTER)
	_button(paper, 313, y + 107, "예", _confirm.bind(popup, npc))
	_button(paper, 523, y + 107, "아니오", popup.hide, false)
	ui._fit_service(popup)


# The short-lived dialog builder is already gone when the button fires.
static func _confirm(popup: PopupPanel, npc: Dictionary) -> void:
	if not is_instance_valid(popup) or not popup.visible:
		return
	var joined: bool = Game.social.recruit(npc)
	popup.hide()
	if joined:
		Toast.post(_with_particle(npc.name, "이", "가") + " 파티에 합류했습니다.")
	else:
		Toast.post(Game.social.offer(npc).reason)


func _arrow(paper: Control, x: int, y: int) -> void:
	var icon := Control.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	square._place(paper, icon, x, y - 10, 25, 20)
	icon.draw.connect(func():
		icon.draw_rect(Rect2(0, 8, 23, 4), GREEN)
		for i in 5:
			icon.draw_rect(Rect2(13 + 2 * i, 2 * i, 4, 4), GREEN)
			icon.draw_rect(Rect2(13 + 2 * i, 16 - 2 * i, 4, 4), GREEN)
	)
