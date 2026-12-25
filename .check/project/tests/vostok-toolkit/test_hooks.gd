extends SceneTree

const Hooks = preload("res://mods/VTK/VTKHooks.gd")
const KC = preload("res://mods/VTK/VTKKillCounter.gd")
const CraftNotes = preload("res://mods/VTK/VTKCraftNotes.gd")

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

class TestHooks extends "res://mods/VTK/VTKHooks.gd":
	pass

class SeasonSpy extends TestHooks:
	var applies := 0

	func _season_apply() -> void:
		applies += 1

class FakeLoaderNotes extends Node:
	var notes: Array = []
	var saved: Array = []

	func LoadTaskNotes() -> Array:
		return notes

	func SaveTaskNotes(task, add: bool) -> void:
		saved.append([task, add])
		if add:
			if not notes.has(task):
				notes.append(task)
		elif notes.has(task):
			notes.erase(task)

class FakeNoteCard extends Node:
	var taskData = null

class FakeNotesIface extends Node:
	var notesList = null
	var recipeList = null

# Заглушка RTVModLib: считает вызовы и отдаёт различимые хэндлы, как настоящий.
class FakeHookLib extends Node:
	var names: Array = []
	var ids: Array = []

	func hook(hook_name: String, _cb) -> int:
		var id := ids.size() + 1
		names.append(hook_name)
		ids.append(id)
		return id

class CompleteTaskIface extends Node:
	var notesList = null
	var taskList = null

func t_task_note_removed_on_complete() -> void:
	var ldr := FakeLoaderNotes.new()
	ldr.name = "Loader"
	root.add_child(ldr)
	var h = TestHooks.new()
	root.add_child(h)

	var map := Node.new(); map.name = "Map"; root.add_child(map)
	var core := Node.new(); core.name = "Core"; map.add_child(core)
	var ui := Node.new(); ui.name = "UI"; core.add_child(ui)
	var iface := CompleteTaskIface.new(); iface.name = "Interface"; ui.add_child(iface)
	iface.notesList = Control.new(); iface.add_child(iface.notesList)
	iface.taskList = Control.new(); iface.add_child(iface.taskList)

	var note := {"name": "Duty Calls", "trader": "Doctor"}
	ldr.notes = [note]
	var card := FakeTaskNoteCard.new()
	card.taskData = note
	card.noted = true
	iface.taskList.add_child(card)

	h._on_task_completed({"name": "Other", "trader": "Doctor"})
	ck(ldr.saved.is_empty(), "чужая задача заметку не трогает")
	ck(card.noted, "чужая задача не сбрасывает Added у карточки")

	h._on_task_completed(note)
	ck(ldr.saved.size() == 1 and ldr.saved[0][1] == false, "сдача задачи удаляет заметку")
	ck(not ldr.notes.has(note), "заметка убрана из списка")
	ck(not card.noted, "сдача задачи снимает noted у карточки в Tasks")
	ck(card.updates == 1, "кнопки карточки обновлены после сдачи")

	map.free()
	ldr.free()
	h.queue_free()

# Контракт лоадера: post-колбэк обязан совпасть по арности с методом, иначе
# вызов молча не состоится (в Godot 4.6.3 Callable.callv с лишними аргументами
# не бросает ошибку, а становится no-op). Для void-методов post-хук получает
# ровно аргументы метода; для не-void — args + _result. Так сломались
# interface-initializetasks-post (void, ждал args+_result) и
# interface-startinput-post: _on_tasks_startinput() брал лишний _result, и
# кнопка Deposit не включалась.
# Словарь ниже - полный список всех 26 колбэков: новый хук добавляется сюда же,
# иначе он тихо выпадет из проверки арности. _on_notes_rendered держит 1 из-за
# дефолта _result = null (X1, 5.3.5).
func t_post_callback_arity() -> void:
	var h = TestHooks.new()
	root.add_child(h)
	var expected := {
		"_on_tasks_startinput": 1,
		"_on_tasks_rendered": 0,
		"_on_notes_rendered": 1,
		"_on_context_update_post": 1,
		"_on_task_completed": 1,
		"_on_newgame_post": 2,
		"_on_loadcharacter_post": 0,
		"_on_compiler_spawn": 0,
		"_on_pickup_interact_post": 0,
		"_on_controller_process": 1,
		"_on_fasttransfer_post": 0,
		"_on_contexttransfer_post": 0,
		"_on_release_post": 0,
		"_on_death_ready": 0,
		"_on_death_load_pressed": 0,
		"_on_ai_weapon_damage": 4,
		"_on_ai_explosion": 2,
		"_on_ai_death": 2,
		# WeaponRig.Raycast(spread) — ванильный void с одним аргументом.
		"_on_weapon_raycast": 1,
		"_on_task_complete_pressed": 0,
		"_on_context_take_replace": 0,
		"_on_context_split_replace": 0,
		"_on_pickup_interact_pre": 0,
		"_on_fasttransfer_pre": 0,
		"_on_contexttransfer_pre": 0,
		"_on_grab_pre": 0,
	}
	for m in expected:
		var argc := Callable(h, m).get_argument_count()
		ck(argc == int(expected[m]), "post-колбэк %s принимает %d аргумент(ов)" % [m, int(expected[m])])
	h.queue_free()

class FakeCtx extends Node:
	var interface = null

# Удаление — ванильная кнопка Destroy с удержанием, но ванила показывает её
# только в декоре. Для предмета в гриде мод показывает ту же кнопку вне декора
# и переименовывает в Delete; своей VTKDelete не держит. Сброс Progress нужен,
# чтобы открытие меню не начиналось с накопленного прошлого значения.
func t_context_destroy_shown_in_grid() -> void:
	var h = TestHooks.new()
	root.add_child(h)
	var ctx := FakeCtx.new()
	ctx.name = "Ctx"
	root.add_child(ctx)
	var panel := Control.new(); panel.name = "Panel"; ctx.add_child(panel)
	var margin := Control.new(); margin.name = "Margin"; panel.add_child(margin)
	var box := VBoxContainer.new(); box.name = "Buttons"; margin.add_child(box)
	var destroy := Button.new(); destroy.name = "Destroy"; box.add_child(destroy)
	var prog := ProgressBar.new(); prog.name = "Progress"; destroy.add_child(prog)
	prog.value = 55.0
	destroy.hide()

	var c := _mk_iface2()
	var item := FakeItem.new()
	item.slotData = FakeSD.new()
	c["ig"].add_child(item)
	c["iface"].set("contextItem", item)
	c["iface"].set("contextGrid", c["ig"])
	ctx.interface = c["iface"]
	var lib := FakeLib2.new(); lib._caller = ctx
	h._lib = lib

	h._on_context_update_post(item.slotData)
	ck(destroy.visible, "Destroy показывается для предмета в гриде")
	ck(destroy.text == "Delete", "подпись кнопки — Delete")
	ck(prog.value == 0.0, "прогресс сброшен на открытии меню")
	ck(box.get_node_or_null("VTKDelete") == null, "своей VTKDelete мод не создаёт")

	destroy.hide()
	c["iface"].set("contextGrid", null)
	h._on_context_update_post(item.slotData)
	ck(not destroy.visible, "вне грида Destroy не показываем")

	ctx.free()
	c["iface"].free()
	h.queue_free()

# Кнопка Deposit стоит рядом с ванильными Start Delivery/Complete и обязана
# нести тот же размер шрифта, что и они: ванила задаёт его персональным
# theme_override, а не темой, поэтому без override наша кнопка выпадала бы
# крупнее. Размер берём у соседа, пропуская VTK*-кнопки.
func t_deposit_button_font_matches_sibling() -> void:
	var h = TestHooks.new()
	root.add_child(h)
	var card := Node.new()
	card.name = "Card"
	var margin := Node.new(); margin.name = "Margin"; card.add_child(margin)
	var elems := Node.new(); elems.name = "Elements"; margin.add_child(elems)
	var box := GridContainer.new(); box.name = "Buttons"; elems.add_child(box)
	var vtkjunk := Button.new(); vtkjunk.name = "VTKOther"
	vtkjunk.add_theme_font_size_override("font_size", 99)
	box.add_child(vtkjunk)
	var vanilla := Button.new(); vanilla.name = "Complete"
	vanilla.add_theme_font_size_override("font_size", 27)
	box.add_child(vanilla)
	var btn = h._make_deposit_button(card)
	ck(btn != null, "Deposit-кнопка создаётся")
	ck(btn.get_theme_font_size("font_size") == 27,
		"Deposit-шрифт совпадает с ванильной кнопкой, VTK-сосед пропущен")
	var empty := GridContainer.new()
	ck(h._sibling_button_font_size(empty) == 12, "без ванильного соседа фолбэк 12")
	empty.free()
	card.free()
	h.queue_free()

# E-07: связка депозита — леджер сохраняется ДО списания, и при сбое персиста
# предметы остаются у игрока. Фейки заменяют TraderSave/Interface; DepositHooks
# перехватывает _ledger/_ledger_set, FakeDepGrid фиксирует факт списания.
class FakeDepSD:
	var itemData = null
	var amount := 1

class FakeDepCell extends Control:
	var slotData = null
	var selected := false

	func UpdateDetails() -> void:
		pass

	func State(_name: String) -> void:
		pass

class FakeDepGrid extends Control:
	var picked: Array = []

	func Pick(node) -> void:
		picked.append(node)

class FakeDepIface extends Node:
	var inputTarget = null
	var inventoryGrid = null
	var notesList = null
	var reset_calls := 0
	var start_calls := 0
	var complete_calls := 0
	var initialize_notes_calls := 0
	var completed_task = null
	var input_pressed_at_start := false

	func ResetInput() -> void:
		reset_calls += 1
		inputTarget = null

	func StartInput(target) -> void:
		start_calls += 1
		inputTarget = target
		var btn = target.get_node_or_null("Margin/Elements/Buttons/Input")
		input_pressed_at_start = btn != null and btn.button_pressed

	func Complete(data) -> void:
		complete_calls += 1
		completed_task = data

	func InitializeNotes() -> void:
		initialize_notes_calls += 1

class FakeDepCard extends Node:
	var interface = null
	var taskData = null
	var inputGrid = null
	var noted := false
	var completed_calls := 0

	func _init() -> void:
		var margin := Control.new(); margin.name = "Margin"; add_child(margin)
		var elems := Control.new(); elems.name = "Elements"; margin.add_child(elems)
		var buttons := Control.new(); buttons.name = "Buttons"; elems.add_child(buttons)
		var input_btn := Button.new()
		input_btn.name = "Input"
		input_btn.toggle_mode = true
		input_btn.button_pressed = true
		input_btn.text = "Stop Delivery"
		buttons.add_child(input_btn)
		var dep := Button.new()
		dep.name = "VTKDepositButton"
		dep.text = "Deposit"
		dep.visible = true
		dep.disabled = false
		buttons.add_child(dep)

	func input_button() -> Button:
		return get_node("Margin/Elements/Buttons/Input")

	func deposit_button() -> Button:
		return get_node("Margin/Elements/Buttons/VTKDepositButton")

	func CanComplete() -> void:
		pass

	func Completed() -> void:
		completed_calls += 1

class FakeTaskNoteCard extends Control:
	var taskData = null
	var noted := false
	var updates := 0

	func UpdateNoteButtons() -> void:
		updates += 1

class FakeTaskNoteIface extends Node:
	var taskList = null

class DepositHooks extends "res://mods/VTK/VTKHooks.gd":
	var persisted: Array = []
	var persist_ok := true
	var ledger_data: Dictionary = {}
	var completed_override := false

	func _ledger() -> Dictionary:
		return ledger_data

	func _ledger_set(data: Dictionary) -> bool:
		persisted.append(data)
		return persist_ok

	func _card_completed(_card, _traders = null) -> bool:
		return completed_override

	func _render_task_card(_iface, _card, _traders = null) -> void:
		pass

# Задача требует 3 сигареты, в инвентаре выбрано `offered`.
func _deposit_fixture(offered := 1) -> Dictionary:
	var card := FakeDepCard.new()
	var iface := FakeDepIface.new()
	card.interface = iface
	iface.inputTarget = card
	card.taskData = {"resource_path": "res://Tasks/Cigs.tres", "name": "Cigs", "trader": "Doctor"}
	var in_grid := FakeDepGrid.new()
	card.add_child(in_grid)
	card.inputGrid = in_grid
	var in_cell := FakeDepCell.new()
	in_cell.slotData = FakeDepSD.new()
	in_cell.slotData.itemData = {"file": "Cigarettes", "name": "Cigarettes", "stackable": true}
	in_cell.slotData.amount = 3
	in_grid.add_child(in_cell)
	var inv_grid := FakeDepGrid.new()
	iface.add_child(inv_grid)
	iface.inventoryGrid = inv_grid
	var inv_cell := FakeDepCell.new()
	inv_cell.selected = true
	inv_cell.slotData = FakeDepSD.new()
	inv_cell.slotData.itemData = {"file": "Cigarettes", "name": "Cigarettes", "stackable": true}
	inv_cell.slotData.amount = offered
	inv_grid.add_child(inv_cell)
	return {"card": card, "iface": iface, "inv_grid": inv_grid, "inv_cell": inv_cell}

func t_deposit_ledger_before_consume() -> void:
	var h := DepositHooks.new()
	root.add_child(h)
	var f := _deposit_fixture()

	h._on_deposit_pressed(f["card"])
	ck(h.persisted.size() == 1, "успешный вклад: леджер сохраняется ровно раз")
	ck(f["inv_grid"].picked.size() == 1, "успешный вклад: предмет списан")

	h.free()
	f["card"].free()
	f["iface"].free()

func t_deposit_aborts_when_persist_fails() -> void:
	var h := DepositHooks.new()
	h.persist_ok = false
	root.add_child(h)
	var f := _deposit_fixture()

	h._on_deposit_pressed(f["card"])
	ck(h.persisted.size() == 1, "сбой персиста: леджер всё равно записан (попытка)")
	ck(f["inv_grid"].picked.is_empty(), "сбой персиста: предмет НЕ списан")
	ck(int(f["inv_cell"].slotData.amount) == 1, "сбой персиста: ячейка не тронута")

	h.free()
	f["card"].free()
	f["iface"].free()

# Частичный вклад: Deposit выходит из доставки, как кнопка Stop Delivery.
func t_deposit_partial_resets_delivery() -> void:
	var h := DepositHooks.new()
	root.add_child(h)
	var f := _deposit_fixture()

	h._on_deposit_pressed(f["card"])
	ck(f["iface"].reset_calls == 1, "частичный вклад: доставка остановлена")
	ck(f["iface"].start_calls == 0, "частичный вклад: Complete не запускается")
	ck(f["iface"].complete_calls == 0, "частичный вклад: задача не завершена")
	ck(f["card"].completed_calls == 0, "частичный вклад: карточка не помечена Delivered")
	ck(f["iface"].inputTarget == null, "частичный вклад: inputTarget сброшен")

	h.free()
	f["card"].free()
	f["iface"].free()

# Последний вклад: Deposit сразу завершает задачу, второй клик Complete не нужен.
func t_deposit_final_completes_task() -> void:
	var h := DepositHooks.new()
	root.add_child(h)
	var f := _deposit_fixture(3)

	h._on_deposit_pressed(f["card"])
	ck(f["iface"].complete_calls == 1, "последний вклад: Complete вызван сразу")
	ck(f["iface"].completed_task == f["card"].taskData,
		"последний вклад: завершена та же задача")
	ck(f["card"].completed_calls == 1, "последний вклад: карточка помечена Delivered")

	h.free()
	f["card"].free()
	f["iface"].free()

# Обойма с патронами: amount у неё — это патроны, а не количество обойм.
# Вклад обязан убрать обойму целиком, а не вычесть один патрон, и записать
# ровно одну обойму, а не стек из 20.
func t_deposit_magazine_with_ammo() -> void:
	var h := DepositHooks.new()
	root.add_child(h)
	var f := _deposit_fixture(20)
	f["card"].taskData = {
		"resource_path": "res://Tasks/OldFriend.tres",
		"name": "Old Friend",
		"trader": "Generalist",
	}
	var drum := {"file": "KP_31_Drum", "name": "KP-31 Drum", "stackable": false}
	var task_sd = f["card"].inputGrid.get_child(0).slotData
	task_sd.itemData = drum
	task_sd.amount = 0  # Task.Initialize не ставит amount обоймам
	f["inv_cell"].slotData.itemData = drum
	f["inv_cell"].slotData.amount = 20

	h._on_deposit_pressed(f["card"])
	ck(f["inv_grid"].picked.size() == 1, "обойма с патронами: ячейка списана целиком")
	ck(int(f["inv_cell"].slotData.amount) == 20, "обойма: патроны не вычтены по одному")
	var task_ledger: Dictionary = h.persisted.back().get("res://Tasks/OldFriend.tres", {})
	ck(int(task_ledger.get(0, 0)) == 1, "обойма: вклад равен одной обойме")
	ck(f["iface"].complete_calls == 1, "обойма: последний предмет завершает задачу")

	h.free()
	f["card"].free()
	f["iface"].free()

# Стакающийся предмет по-прежнему списывается по количеству: берём нужные 3
# сигареты из стопки 10, остаток остаётся в инвентаре.
func t_deposit_stackable_keeps_rest() -> void:
	var h := DepositHooks.new()
	root.add_child(h)
	var f := _deposit_fixture(10)

	h._on_deposit_pressed(f["card"])
	ck(f["inv_grid"].picked.is_empty(), "стак: ячейка не удалена")
	ck(int(f["inv_cell"].slotData.amount) == 7, "стак: из стопки взято ровно 3")

	h.free()
	f["card"].free()
	f["iface"].free()

func _deposit_loader(notes: Array = []) -> FakeLoaderNotes:
	var ldr := FakeLoaderNotes.new()
	ldr.name = "Loader"
	ldr.notes = notes
	root.add_child(ldr)
	return ldr

# Частичный вклад выходит из доставки через ResetInput(), а не через
# Task._on_input_toggled(false): зажатая кнопка Start оставалась активной.
func t_deposit_partial_untoggles_input() -> void:
	var h := DepositHooks.new()
	root.add_child(h)
	var f := _deposit_fixture()

	h._on_deposit_pressed(f["card"])
	ck(f["iface"].reset_calls == 1, "частичный вклад: ResetInput вызван")
	ck(not f["card"].input_button().button_pressed, "частичный вклад: кнопка Start отпущена")
	ck(f["card"].input_button().text == "Start Delivery", "частичный вклад: подпись Start Delivery")

	h.free()
	f["card"].free()
	f["iface"].free()

# Добавили депозит, но не успели нажать Add to Notes: незавершённая задача
# сама попадает в заметки, чтобы прогресс не потерялся.
func t_deposit_partial_auto_adds_note() -> void:
	var h := DepositHooks.new()
	root.add_child(h)
	var ldr := _deposit_loader()
	var f := _deposit_fixture()

	h._on_deposit_pressed(f["card"])
	ck(ldr.saved.size() == 1 and ldr.saved[0][1] == true,
		"частичный вклад: задача добавлена в заметки")
	if ldr.saved.size() > 0:
		ck(ldr.saved[0][0] == f["card"].taskData, "частичный вклад: добавлена именно эта задача")
	ck(f["iface"].initialize_notes_calls == 1, "частичный вклад: Notes перестроен")
	ck(ldr.notes.size() == 1, "частичный вклад: заметка есть в списке")

	h._on_deposit_pressed(f["card"])
	ck(ldr.saved.size() == 1, "повторный вклад: заметка не дублируется")
	ck(f["iface"].initialize_notes_calls == 1, "повторный вклад: Notes не перестраивается заново")

	h.free()
	f["card"].free()
	f["iface"].free()
	ldr.free()

func t_deposit_final_does_not_auto_add_note() -> void:
	var h := DepositHooks.new()
	root.add_child(h)
	var ldr := _deposit_loader()
	var f := _deposit_fixture(3)

	h._on_deposit_pressed(f["card"])
	ck(f["iface"].complete_calls == 1, "финальный вклад: задача завершена")
	ck(ldr.saved.is_empty(), "финальный вклад: заметка не добавляется")
	ck(not f["card"].input_button().button_pressed, "финальный вклад: кнопка Start отпущена")
	ck(not f["iface"].input_pressed_at_start, "финальный вклад: Start отпущен до StartInput")

	h.free()
	f["card"].free()
	f["iface"].free()
	ldr.free()

func t_deposit_does_not_auto_add_completed_task() -> void:
	var h := DepositHooks.new()
	h.completed_override = true
	root.add_child(h)
	var ldr := _deposit_loader()
	var f := _deposit_fixture()

	h._on_deposit_pressed(f["card"])
	ck(ldr.saved.is_empty(), "уже сданная задача: заметка не добавляется")

	h.free()
	f["card"].free()
	f["iface"].free()
	ldr.free()

func t_finish_card_untoggles_input() -> void:
	var h := DepositHooks.new()
	root.add_child(h)
	var f := _deposit_fixture()

	h._finish_card(f["iface"], f["card"], f["card"].taskData)
	ck(not f["card"].input_button().button_pressed, "_finish_card: Start отпущен")
	ck(not f["iface"].input_pressed_at_start, "_finish_card: Start отпущен до StartInput")

	h.free()
	f["card"].free()
	f["iface"].free()

func t_finish_card_hides_deposit_button() -> void:
	var h := DepositHooks.new()
	root.add_child(h)
	var f := _deposit_fixture()

	h._finish_card(f["iface"], f["card"], f["card"].taskData)
	ck(not f["card"].deposit_button().visible, "после сдачи Deposit скрыт")
	ck(f["card"].deposit_button().disabled, "после сдачи Deposit выключен")

	h.free()
	f["card"].free()
	f["iface"].free()

func t_complete_press_hides_deposit_without_coverage() -> void:
	var h := DepositHooks.new()
	root.add_child(h)
	var card := FakeDepCard.new()
	root.add_child(card)
	var lib := FakeLib2.new()
	lib._caller = card
	h._lib = lib

	h._on_task_complete_pressed()
	ck(not card.deposit_button().visible, "Complete скрывает Deposit даже без покрытия")
	ck(not lib.skipped, "без покрытия vanilla не пропускается")

	h.free()
	card.free()

# Add to Notes и Remove перестраивают только список Notes. Карточка задачи
# остаётся с прежним флагом noted, поэтому после Start Delivery ванильный
# Selected() -> UpdateNoteButtons() снова показывал активную кнопку Add to Notes.
# Синхронизируем noted с реальным списком заметок на post-хуке InitializeNotes.
func t_notes_sync_marks_task_added() -> void:
	var h := DepositHooks.new()
	root.add_child(h)
	var iface := FakeTaskNoteIface.new()
	var list := Control.new()
	iface.taskList = list
	var card := FakeTaskNoteCard.new()
	card.taskData = {"name": "Old Friend", "trader": "Generalist"}
	list.add_child(card)

	h._sync_task_notes(iface, [{"name": "Old Friend", "trader": "Generalist"}])
	ck(card.noted, "Add to Notes: карточка задачи помечена Added")
	ck(card.updates == 1, "Add to Notes: кнопки обновлены")

	h._sync_task_notes(iface, [])
	ck(not card.noted, "Remove: карточка снова без заметки")
	ck(card.updates == 2, "Remove: кнопки обновлены")

	h._sync_task_notes(iface, [])
	ck(card.updates == 2, "Повторная синхронизация не дёргает кнопки")

	h.free()
	list.free()
	iface.free()

# Миниатюрная замена Loader: рестарт обязан не только стереть сейвы, но и
# вызвать NewGame(), который заново создаёт World/Character/Traders/Cabin/Tent.
# Без Traders.tres LoadTrader/SaveTrader/LoadTaskNotes молча выходят — квесты
# и заметки не переживают рестарт.
class FakeLoader extends Node:
	var new_game_called := false
	var new_game_difficulty := -1
	var new_game_season := -1
	var format_save_called := false
	var loaded_scene := ""

	func NewGame(difficulty: int, season: int) -> void:
		new_game_called = true
		new_game_difficulty = difficulty
		new_game_season = season

	func FormatSave() -> void:
		format_save_called = true

	func LoadScene(scene: String) -> void:
		loaded_scene = scene

# Миниатюрная замена GameData: _on_restart_pressed пишет виталины как
# свойства (gd.health = ...), поэтому нужны настоящие поля, а не Dictionary.
class FakeGD:
	var health := 0.0
	var armStamina := 0.0
	var bodyStamina := 0.0
	var energy := 0.0
	var hydration := 0.0
	var mental := 0.0
	var temperature := 0.0
	var oxygen := 0.0
	var difficulty := 1
	var permadeath := false
	var shelter := false
	var isDead := false
	var tutorial := false
	var currentMap := ""
	var previousMap := ""
	var bleeding := false
	var fracture := false
	var rupture := false
	var burn := false
	var frostbite := false
	var insanity := false
	var dehydration := false
	var headshot := false
	var poisoning := false

# Тело теста ждёт первый кадр: _on_restart_pressed делает
# get_node_or_null("/root/Loader"), а абсолютный путь работает только
# из активного дерева сцены, которого в _init ещё нет.
func _init() -> void:
	process_frame.connect(_run)

func _run() -> void:
	t_kill_event()
	t_player_name()
	t_attacker_snapshot()
	t_damage_record_ttl()
	t_sweep_is_throttled()
	t_kill_counter_birth_in_disabled()
	t_marker_attacker()
	t_explosion_kill()
	t_mine_kill()
	t_mine_raycast_ignores_non_mine()
	t_kill_distance_from_player_body()
	t_player_rig_weapon()
	t_context_destroy_shown_in_grid()
	t_deposit_button_font_matches_sibling()
	t_deposit_ledger_before_consume()
	t_deposit_aborts_when_persist_fails()
	t_deposit_partial_resets_delivery()
	t_deposit_final_completes_task()
	t_deposit_magazine_with_ammo()
	t_deposit_stackable_keeps_rest()
	t_deposit_partial_untoggles_input()
	t_deposit_partial_auto_adds_note()
	t_deposit_final_does_not_auto_add_note()
	t_deposit_does_not_auto_add_completed_task()
	t_finish_card_untoggles_input()
	t_finish_card_hides_deposit_button()
	t_complete_press_hides_deposit_without_coverage()
	t_notes_sync_marks_task_added()
	t_weapon_name_from_weapondata()
	t_ironman_restart_restores_difficulty()
	t_death_ready_unlocks_restart_for_permadeath()
	t_death_load_pressed_runs_restart()
	t_dynamic_restart_stays_dynamic()
	t_season_apply_is_throttled()
	t_death_load_pressed_defers_to_vanilla()
	t_task_note_removed_on_complete()
	t_completed_note_card_is_dropped()
	t_completed_note_drops_open_card()
	t_startinput_renders_only_target()
	t_startinput_syncs_notes_once()
	t_traders_read_once_per_pass()
	t_ledger_from_resource()
	t_gc_ledger_once()
	t_selected_stacks_skips_queued_cells()
	t_post_callback_arity()
	t_hook_handles_are_counted()
	t_equip_pickup_free()
	t_equip_pickup_merge()
	t_equip_pickup_partial_leftover()
	t_equip_pickup_failed_no_move()
	t_equip_pickup_wrong_type_no_move()
	t_context_split_slot()
	t_context_take_slot()
	t_context_take_partial_slot()
	t_context_grid_defers_to_vanilla()
	t_newgame_resets_craft_pins()
	t_death_and_load_keep_craft_pins()
	t_note_groups_keep_collapse_state()
	t_note_group_open_state_survives_vanilla_clear()
	t_rebuild_note_groups_ignores_queued_blocks()
	t_craft_notes_block_ignores_queued_block()
	t_craft_block_open_state_survives_vanilla_clear()
	t_craft_notes_block_is_not_rebuilt_when_unchanged()
	t_craft_subscription_lazy_recovers()
	t_recipe_pin_injected_after_late_recipe_data()
	t_recipe_cards_use_recipe_list_signal()
	t_equip_container_double_click()
	t_equip_container_context()
	t_equip_container_drag()
	t_equip_container_failed_no_move()
	print("")
	if fails == 0:
		print("Hooks tests passed")
		quit(0)
	else:
		print("Hooks tests failed: ", fails)
		quit(1)

# После смерти в ironman Death._ready делает gameData.Reset(): difficulty
# падает с 3 на 1, а LoadWorld возвращает permadeath только при difficulty==3
# в World.tres. Рестарт обязан звать Loader.NewGame(): он форматирует сейв и
# заново пишет World/Character/Traders/Cabin/Tent. Без Traders.tres квесты и
# заметки молча не сохраняются, без World.tres день падает в 0.
class FakeSim extends Node:
	var season := 1

func t_ironman_restart_restores_difficulty() -> void:
	var gd := FakeGD.new()
	gd.difficulty = 1
	gd.isDead = true
	gd.permadeath = false
	gd.shelter = false

	var sim := FakeSim.new()
	sim.name = "Simulation"
	sim.season = 2
	root.add_child(sim)
	var loader := FakeLoader.new()
	loader.name = "Loader"
	root.add_child(loader)

	var h = TestHooks.new()
	root.add_child(h)
	h._on_restart_pressed(gd, true)

	ck(loader.new_game_called, "ironman-рестарт зовёт Loader.NewGame")
	ck(loader.new_game_difficulty == 3, "NewGame получает difficulty 3")
	ck(loader.new_game_season == 2, "сезон берётся из /root/Simulation")
	# shelter/permadeath здесь НЕ проверяем: их по имени сцены выставляет
	# Loader.LoadScene (Loader.gd:252-361), а не мод. Проверяем только то,
	# что мод реально задаёт перед NewGame/LoadScene.
	ck(gd.difficulty == 3,
		"ironman-рестарт восстанавливает difficulty=3, иначе LoadWorld не вернёт permadeath после перехода")
	ck(gd.isDead == false, "ironman-рестарт снимает isDead")

	sim.free()
	loader.free()
	h.queue_free()

# Dynamic-забег после смерти обязан остаться Dynamic: _resolve_start_season
# отдавал только ванильный сезон Simulation (1/2), и NewGame стартовал обычный
# забег - сезоны переставали циклиться.
func t_dynamic_restart_stays_dynamic() -> void:
	var gd := FakeGD.new()
	gd.difficulty = 3
	gd.isDead = true

	var sim := FakeSim.new()
	sim.name = "Simulation"
	sim.season = 2
	root.add_child(sim)
	var loader := FakeLoader.new()
	loader.name = "Loader"
	root.add_child(loader)

	var h = TestHooks.new()
	root.add_child(h)
	h._dyn_enabled = true
	h._on_restart_pressed(gd, true)

	ck(loader.new_game_called, "dynamic-рестарт зовёт NewGame")
	ck(loader.new_game_season == 3, "dynamic-рестарт сохраняет Dynamic (сезон 3), а не ванильный")

	sim.free()
	loader.free()
	h.queue_free()

# Сезон меняется раз в season_cycle_days: опрос /root/Simulation каждый кадр
# ни к чему. _process накапливает delta и применяет сезон не чаще, чем раз в
# SEASON_APPLY_SEC; немедленные вызовы (spawn/new_run/resume) остаются как были.
func t_season_apply_is_throttled() -> void:
	var h := SeasonSpy.new()
	root.add_child(h)
	h._registered = true      # не ходим в _try_register из теста
	h._dyn_enabled = true

	h._process(0.1)
	h._process(0.1)
	ck(h.applies == 0, "первые кадры сезон не применяют")

	h._process(0.4)
	ck(h.applies == 1, "через SEASON_APPLY_SEC сезон применяется один раз")

	h._process(0.1)
	ck(h.applies == 1, "следующий кадр не повторяет применение")

	# Второй проход: после окна SEASON_APPLY_SEC сезон применяется снова.
	h._season_poll = TestHooks.SEASON_APPLY_SEC
	h._process(0.0)
	ck(h.applies == 2, "второй проход через SEASON_APPLY_SEC применяет снова")

	h.queue_free()

class FakeLib2:
	var _caller = null
	var skipped := false

	func skip_super() -> void:
		skipped = true

class FakeDeath extends Control:
	var gameData = null
	var pd: Sprite2D = null
	var btn: Button = null
	var blocker: Panel = null

func _fake_death(permadeath_visible: bool) -> FakeDeath:
	var death := FakeDeath.new()
	death.name = "Death"
	var main := Control.new()
	main.name = "Main"
	death.pd = Sprite2D.new()
	death.pd.name = "Permadeath"
	death.pd.visible = permadeath_visible
	var buttons := Control.new()
	buttons.name = "Buttons"
	death.btn = Button.new()
	death.btn.name = "Load"
	death.btn.text = "Load game"
	death.btn.disabled = true
	death.blocker = Panel.new()
	death.blocker.name = "Blocker"
	buttons.add_child(death.btn)
	main.add_child(death.pd)
	main.add_child(buttons)
	death.add_child(main)
	death.add_child(death.blocker)
	return death

func t_death_ready_unlocks_restart_for_permadeath() -> void:
	var h = TestHooks.new()
	root.add_child(h)
	var lib := FakeLib2.new()
	h._lib = lib

	var death := _fake_death(true)
	root.add_child(death)
	lib._caller = death
	h._on_death_ready()
	ck(death.btn.text == "Restart", "пермадэт: кнопка переименована в Restart")
	ck(death.btn.disabled == false, "пермадэт: кнопка раздизейблена")

	var plain := _fake_death(false)
	root.add_child(plain)
	lib._caller = plain
	h._on_death_ready()
	ck(plain.btn.text == "Load game", "обычная смерть: текст кнопки не тронут")
	ck(plain.btn.disabled == true, "обычная смерть: disabled не тронут")

	death.queue_free()
	plain.queue_free()
	h.queue_free()

func t_death_load_pressed_runs_restart() -> void:
	var sim := FakeSim.new()
	sim.name = "Simulation"
	sim.season = 2
	root.add_child(sim)
	var loader := FakeLoader.new()
	loader.name = "Loader"
	root.add_child(loader)

	var h = TestHooks.new()
	root.add_child(h)
	var lib := FakeLib2.new()
	h._lib = lib

	var gd := FakeGD.new()
	var death := _fake_death(true)
	death.gameData = gd
	root.add_child(death)
	lib._caller = death

	h._on_death_load_pressed()
	ck(lib.skipped, "пермадэт: super подавлен")
	ck(loader.new_game_called, "пермадэт: рестарт зовёт Loader.NewGame")
	ck(loader.new_game_difficulty == 3, "пермадэт: difficulty 3")
	ck(loader.new_game_season == 2, "пермадэт: сезон из /root/Simulation")
	ck(gd.isDead == false, "пермадэт: isDead снят")
	ck(death.blocker.mouse_filter == Control.MOUSE_FILTER_STOP,
		"пермадэт: блокер глотает повторный клик")

	death.queue_free()
	sim.free()
	loader.free()
	h.queue_free()

func t_death_load_pressed_defers_to_vanilla() -> void:
	var loader := FakeLoader.new()
	loader.name = "Loader"
	root.add_child(loader)

	var h = TestHooks.new()
	root.add_child(h)
	var lib := FakeLib2.new()
	h._lib = lib

	var death := _fake_death(false)
	death.gameData = FakeGD.new()
	root.add_child(death)
	lib._caller = death

	h._on_death_load_pressed()
	ck(not lib.skipped, "обычная смерть: super не подавлен")
	ck(not loader.new_game_called, "обычная смерть: NewGame не зовётся")

	death.queue_free()
	loader.free()
	h.queue_free()

# Ванильный путь смерти: WeaponDamage вычитает health и зовёт Death только при
# health <= 0; ExplosionDamage зовёт Death без правки health. Мод решает всё в
# pre-хуке (до тела Death), поэтому dead = true ставим уже после вызова.
func _die_native(h, lib, ai, explosion := false, damage := 50.0) -> void:
	if not explosion:
		ai.health -= damage
	lib._caller = ai
	h._on_ai_death(Vector3.ZERO, 10.0)
	ai.dead = true

func t_kill_event() -> void:
	var evs: Array = []
	var h = TestHooks.new()
	root.add_child(h)
	h.connect("kill_event", func(ev: Dictionary) -> void: evs.append(ev))

	var lib := FakeLib2.new()
	h._lib = lib

	# Игрок убивает AI: запись из weapondamage моложе окна.
	var victim := FakeAgent2.new()
	victim.name = "AI_Bandit"
	victim.variant.faction = 1
	victim.variant.name = "Bandit"
	root.add_child(victim)
	var player := FakeAgent2.new()
	player.name = "PlayerHand"
	player.add_to_group("Player")
	root.add_child(player)
	lib._caller = victim
	h._on_ai_weapon_damage("Head", 35.0, Vector3.ZERO, player)
	_die_native(h, lib, victim, false, 120.0)
	ck(evs.size() == 1, "одно событие на смерть")
	if evs.size() == 1:
		var ev: Dictionary = evs[0]
		ck(str(ev["killer_kind"]) == "player", "убийца — player")
		ck(str(ev["victim_name"]) == "Bandit", "жертва названа Bandit")
		ck(bool(ev["headshot"]), "hitbox Head -> headshot")
		ck(not bool(ev["grenade"]), "обычное убийство не граната")

	# Дедуп: та же жертва умирает второй раз — событие одно.
	_die_native(h, lib, victim, false, 120.0)
	ck(evs.size() == 1, "повторная смерть не даёт второго события")
	# Немедленно освобождаем: иначе её имя "AI_Bandit" займёт следующий
	# узел с тем же именем (add_child авто-переименует дубль в @Node3D@N).
	victim.free()

	# AI убивает AI: Bandit бьёт Nomad.
	var victim2 := FakeAgent2.new()
	victim2.name = "AI_Nomad"
	victim2.variant.faction = 0
	victim2.variant.name = "Nomad"
	root.add_child(victim2)
	var bandit := FakeAgent2.new()
	bandit.name = "AI_Bandit"
	bandit.variant.faction = 1
	bandit.variant.name = "Bandit"
	root.add_child(bandit)
	lib._caller = victim2
	h._on_ai_weapon_damage("Chest", 50.0, Vector3.ZERO, bandit)
	_die_native(h, lib, victim2, false, 120.0)
	ck(evs.size() == 2, "AI-vs-AI событие есть")
	if evs.size() == 2:
		ck(str(evs[1]["killer_name"]) == "Bandit", "убийца Bandit")
		ck(str(evs[1]["victim_name"]) == "Nomad", "жертва Nomad")
		ck(str(evs[1]["killer_kind"]) == "enemy", "bandit -> enemy (красный)")
		ck(str(evs[1]["victim_kind"]) == "nomad", "nomad -> nomad (зелёный)")

	# Старая рана: NPC умер сам. Строка есть, но без убийцы — только череп + имя.
	var victim3 := FakeAgent2.new()
	victim3.name = "AI_Bandit"
	victim3.variant.faction = 1
	victim3.variant.name = "Bandit"
	root.add_child(victim3)
	var count_before := h.get_kill_count()
	lib._caller = victim3
	h._on_ai_weapon_damage("Chest", 10.0, Vector3.ZERO, bandit)
	h._last_damager[victim3.get_instance_id()] = {
		"t": Time.get_ticks_msec() - 60000, "hitbox": "Chest",
		"killer_kind": "enemy", "killer_name": "Bandit", "weapon": "AKM",
	}
	_die_native(h, lib, victim3, false, 120.0)
	ck(evs.size() == 3, "старая рана даёт событие")
	if evs.size() == 3:
		ck(bool(evs[2]["self_death"]), "старая рана помечена self_death")
		ck(str(evs[2]["killer_kind"]) == "" and str(evs[2]["killer_name"]) == "", "у старой раны нет убийцы")
		ck(str(evs[2]["victim_name"]) == "Bandit", "жертва названа и в строке «сам»")
		ck(str(evs[2]["weapon"]) == "" and not bool(evs[2]["headshot"]), "подробности старой раны не показываются")
	ck(h.get_kill_count() == count_before, "старая рана не тикает счётчик")

	# Свежая запись без убийцы (id был null): строки нет, как и раньше.
	var victim4 := FakeAgent2.new()
	victim4.name = "AI_Bandit"
	root.add_child(victim4)
	lib._caller = victim4
	h._last_damager[victim4.get_instance_id()] = {
		"t": Time.get_ticks_msec(), "hitbox": "", "killer_kind": "",
		"killer_name": "", "weapon": "",
	}
	_die_native(h, lib, victim4, false, 120.0)
	ck(evs.size() == 3, "свежая запись без убийцы не показывается")

	# Записи нет вообще (смерть пришла мимо weapondamage): строки нет.
	var victim5 := FakeAgent2.new()
	victim5.name = "AI_Bandit"
	root.add_child(victim5)
	_die_native(h, lib, victim5, false, 120.0)
	ck(evs.size() == 3, "смерть без записи не показывается")

	victim2.queue_free()
	bandit.queue_free()
	victim3.queue_free()
	victim4.queue_free()
	victim5.queue_free()
	player.queue_free()
	h.queue_free()

# Запись живёт, пока жива жертва, поэтому атакующий может умереть раньше неё.
# Имя снимается в момент раны; живая ссылка к моменту смерти уже невалидна.
func t_attacker_snapshot() -> void:
	var evs: Array = []
	var h = TestHooks.new()
	root.add_child(h)
	h.connect("kill_event", func(ev: Dictionary) -> void: evs.append(ev))
	var lib := FakeLib2.new()
	h._lib = lib

	var victim := FakeAgent2.new()
	victim.name = "AI_Nomad"
	victim.variant.faction = 0
	victim.variant.name = "Nomad"
	victim.nickname = "Mikko"
	root.add_child(victim)
	var bandit := FakeAgent2.new()
	bandit.name = "AI_Bandit"
	bandit.variant.faction = 1
	bandit.variant.name = "Bandit"
	root.add_child(bandit)

	lib._caller = victim
	h._on_ai_weapon_damage("Chest", 40.0, Vector3.ZERO, bandit)
	bandit.free()
	_die_native(h, lib, victim, false, 120.0)

	ck(evs.size() == 1, "освобождённый атакующий не теряет килл")
	if evs.size() == 1:
		ck(str(evs[0]["killer_name"]) == "Bandit", "имя убийцы из снимка")
		ck(str(evs[0]["victim_name"]) == "Mikko", "жертва-номад названа никнеймом")

	victim.free()
	h.queue_free()

# 15 с — порог свежести, а не время жизни записи: иначе смерть от старой раны
# нечем описать и строка «череп» не появляется никогда.
func t_damage_record_ttl() -> void:
	var h = TestHooks.new()
	root.add_child(h)
	var lib := FakeLib2.new()
	h._lib = lib
	var controller := FakeAgent2.new()
	controller.name = "AI_Controller"
	root.add_child(controller)
	lib._caller = controller

	var victim := FakeAgent2.new()
	victim.name = "AI_Bandit"
	root.add_child(victim)
	var iid := victim.get_instance_id()
	lib._caller = victim
	h._on_ai_weapon_damage("Chest", 10.0, Vector3.ZERO, null)
	h._last_damager[iid]["t"] = Time.get_ticks_msec() - 60000

	lib._caller = controller
	h._sweep_at = -100000
	h._on_controller_process(0.1)
	ck(h._last_damager.has(iid), "запись живой жертвы переживает окно 15 с")

	var gone := FakeAgent2.new()
	gone.name = "AI_Gone"
	root.add_child(gone)
	var gone_id := gone.get_instance_id()
	lib._caller = gone
	h._on_ai_weapon_damage("Chest", 10.0, Vector3.ZERO, null)
	gone.free()
	lib._caller = controller
	h._sweep_at = -100000
	h._on_controller_process(0.1)
	ck(not h._last_damager.has(gone_id), "запись освобождённой жертвы вычищается")

	victim.free()
	controller.free()
	h.queue_free()

func t_sweep_is_throttled() -> void:
	var h = TestHooks.new()
	root.add_child(h)
	var lib := FakeLib2.new()
	h._lib = lib
	var controller := FakeAgent2.new()
	root.add_child(controller)
	lib._caller = controller

	var stale := 1000000   # id заведомо несуществующего узла
	# Устаревшая запись — старше TTL обхода (600 с), а не «минуту назад»: порог
	# свежести раны (15 с) к чистке _seen_deaths отношения не имеет.
	var old := Time.get_ticks_msec() - TestHooks.SEEN_DEATHS_TTL_MSEC - 60000
	h._sweep_at = -100000   # first sweep must not wait for the 500 ms window
	h._seen_deaths[stale] = old
	h._on_controller_process(0.1)
	ck(not h._seen_deaths.has(stale), "первый обход чистит устаревшую запись")

	h._seen_deaths[stale] = old
	h._on_controller_process(0.1)
	ck(h._seen_deaths.has(stale), "следующий кадр подряд словари не обходит")

	h._sweep_at = -100000
	h._on_controller_process(0.1)
	ck(not h._seen_deaths.has(stale), "после окна обход снова идёт")

	controller.free()
	h.queue_free()

class FakeVariant extends RefCounted:
	var faction := 0
	var name := "Bandit"

# Мина: post-хук выстрела читает её позицию; находка идёт через owner хитбокса.
class FakeMine extends Node3D:
	var isDetonated := false

	func InstantDetonate() -> void:
		isDetonated = true

# Ванильная граната: Detonate есть, InstantDetonate и isDetonated нет.
class FakeGrenade2 extends Node3D:
	func Detonate() -> void:
		pass

# Ваниль бьёт по StaticBody3D со скриптом Surface, а корень мины берёт из owner.
class FakeHitbox extends Node3D:
	pass

class FakeRay extends RefCounted:
	var collider = null

	func is_colliding() -> bool:
		return collider != null

	func get_collider():
		return collider

class FakeAgent2 extends Node3D:
	var dead := false
	var health := 100
	var active := true
	var variant = FakeVariant.new()
	var nickname := ""
	var weapon = null

	func Activate() -> void:
		pass

# Игра отдаёт атакующего как ID-маркер (.../Identifier/ID), а не агента.
# Раньше маркер проваливал _is_agent -> kind "" -> fallback "enemy":
# имя Nomad резолвилось через owner, а цвет горел красным.
func t_marker_attacker() -> void:
	var evs: Array = []
	var h = TestHooks.new()
	root.add_child(h)
	h.connect("kill_event", func(ev: Dictionary) -> void: evs.append(ev))
	var lib := FakeLib2.new()
	h._lib = lib

	var victim := FakeAgent2.new()
	victim.name = "AI_Guard"
	victim.variant.faction = 2
	victim.variant.name = "Guard"
	root.add_child(victim)

	var nomad := FakeAgent2.new()
	nomad.name = "AI_Nomad_2"
	nomad.variant.faction = 0
	nomad.variant.name = "Nomad"
	nomad.weapon = "AKS-74U"
	root.add_child(nomad)
	# Цепочка маркера как в игре: agent/Skeleton3D/Identifier/ID.
	var skel := Node3D.new()
	skel.name = "Skeleton3D"
	nomad.add_child(skel)
	var ident := Node3D.new()
	ident.name = "Identifier"
	skel.add_child(ident)
	var marker := Node3D.new()
	marker.name = "ID"
	ident.add_child(marker)

	lib._caller = victim
	h._on_ai_weapon_damage("Head", 30.0, Vector3.ZERO, marker)
	_die_native(h, lib, victim, false, 120.0)

	ck(evs.size() == 1, "маркер-атакующий: событие есть")
	if evs.size() == 1:
		var ev: Dictionary = evs[0]
		ck(str(ev["killer_kind"]) == "nomad", "маркер поднимается до агента: nomad, не enemy")
		ck(str(ev["killer_name"]) == "Nomad", "имя берётся у агента-предка, хвост _2 срезан")
		ck(str(ev["weapon"]) == "AKS-74U", "оружие берётся у агента-предка")
		ck(str(ev["victim_kind"]) == "enemy", "жертва Guard -> enemy")

	nomad.free()
	victim.free()
	h.queue_free()

# Граната бьёт мимо ai-weapondamage: только ai-explosiondamage
# (probe Task 1, п.4: caller=жертва, id=Area бросившего, grpP=true).
# Без него взрывной килл не попадает ни в счётчик, ни в ленту.
func t_explosion_kill() -> void:
	var evs: Array = []
	var h = TestHooks.new()
	root.add_child(h)
	h.connect("kill_event", func(ev: Dictionary) -> void: evs.append(ev))
	var lib := FakeLib2.new()
	h._lib = lib

	var victim := FakeAgent2.new()
	victim.name = "AI_Bandit"
	victim.variant.faction = 1
	victim.variant.name = "Bandit"
	root.add_child(victim)
	var player := FakeAgent2.new()
	player.name = "PlayerHand"
	player.add_to_group("Player")
	root.add_child(player)

	lib._caller = victim
	h._on_ai_explosion(Vector3.ZERO, player)
	# Взрыв убивает без вычитания health: хватает перехода dead.
	_die_native(h, lib, victim, true)

	ck(evs.size() == 1, "гранатный килл: событие есть")
	if evs.size() == 1:
		var ev: Dictionary = evs[0]
		ck(str(ev["killer_kind"]) == "player", "граната от игрока -> player")
		ck(bool(ev["grenade"]), "EXP -> граната в ленте")
		ck(str(ev["weapon"]) == "", "имени оружия у EXP нет")
	ck(h.get_kill_count() == 1, "гранатный килл посчитан счётчиком")

	# Дедуп и счётчик: та же жертва умирает второй раз.
	_die_native(h, lib, victim, true)
	ck(evs.size() == 1, "гранатный килл не задублирован")
	ck(h.get_kill_count() == 1, "счётчик не задрался на повторе")

	victim.free()
	player.free()
	h.queue_free()

# Мина приходит в ленту без id бросившего: выстрел игрока ловит post-хук
# WeaponRig.Raycast, взвод от NPC зовёт VTKMines.arm_mine_blast, а
# ai-explosiondamage с id == null ищет покрывающую запись в кольце.
func t_mine_kill() -> void:
	var Blasts = preload("res://mods/VTK/VTKBlasts.gd")
	var evs: Array = []
	var h = TestHooks.new()
	root.add_child(h)
	h.connect("kill_event", func(ev: Dictionary) -> void: evs.append(ev))
	var lib := FakeLib2.new()
	h._lib = lib

	# 1. Выстрел игрока по мине: мина в (0,0,0), жертва в 10 м.
	var mine := FakeMine.new()
	mine.name = "Mine"
	root.add_child(mine)
	mine.global_position = Vector3.ZERO
	var hitbox := FakeHitbox.new()
	hitbox.name = "StaticBody3D"
	mine.add_child(hitbox)
	hitbox.owner = mine
	var rig := FakeRig.new()
	rig.name = "WeaponRig"
	root.add_child(rig)
	rig.raycast.collider = hitbox
	h._blasts.clear()
	lib._caller = rig
	h._on_weapon_raycast(0.35)
	ck(h._blasts.size() == 1, "выстрел по мине: одна запись")
	ck(bool(h._blasts[0]["player"]), "выстрел по мине: player=true")
	ck(is_equal_approx(float(h._blasts[0]["h"]), 0.5), "выстрел по мине: взрыв с 0.5 м")

	var victim := FakeAgent2.new()
	victim.name = "AI_Bandit"
	victim.variant.faction = 1
	victim.variant.name = "Bandit"
	root.add_child(victim)
	victim.global_position = Vector3(0, 0, 10)
	lib._caller = victim
	h._on_ai_explosion(Vector3.ZERO, null)
	_die_native(h, lib, victim, true)
	ck(evs.size() == 1, "выстрел по мине: одно событие")
	if evs.size() == 1:
		var ev: Dictionary = evs[0]
		ck(str(ev["killer_kind"]) == "player", "выстрел по мине -> player")
		ck(str(ev["killer_name"]) == "Player", "выстрел по мине подписан игроком")
		ck(bool(ev["mine"]), "выстрел по мине: mine=true")
		ck(bool(ev["grenade"]), "grenade остаётся флагом гейта")
	ck(h.get_kill_count() == 1, "выстрел по мине посчитан игроку")
	ck(h._blasts.size() == 1, "match не съедает запись кольца")

	# 2. Вторая жертва того же взрыва: та же мина, другое тело.
	h._blasts = Blasts.record([], Vector3.ZERO, Time.get_ticks_msec(), 2.0, true)
	var victim2 := FakeAgent2.new()
	victim2.name = "AI_Bandit2"
	victim2.variant.faction = 1
	root.add_child(victim2)
	victim2.global_position = Vector3(0, 0, -10)
	lib._caller = victim2
	h._on_ai_explosion(Vector3.ZERO, null)
	_die_native(h, lib, victim2, true)
	ck(evs.size() == 2, "вторая жертва добавляет событие")
	if evs.size() == 2:
		ck(str(evs[1]["killer_kind"]) == "player" and bool(evs[1]["mine"]),
			"вторая жертва того же взрыва -> player + mine")
	ck(h.get_kill_count() == 2, "обе жертвы посчитаны игроку")

	# 3. Мина сработала сама: NPC наступил, VTKMines._mines_trigger зовёт
	# arm_mine_blast до Detonate (дедуп по meta живёт в VTKMines).
	var mine2 := FakeMine.new()
	mine2.name = "Mine2"
	root.add_child(mine2)
	mine2.global_position = Vector3(100, 0, 0)
	h._blasts.clear()
	h.arm_mine_blast(mine2.global_position, 2.0, false)
	var armed: int = h._blasts.size()
	ck(armed == 1, "взвод от NPC пишет одну запись")
	ck(not bool(h._blasts[0]["player"]), "взвод от NPC: player=false")
	ck(is_equal_approx(float(h._blasts[0]["h"]), 2.0), "взвод от NPC: взрыв с 2 м")

	var victim3 := FakeAgent2.new()
	victim3.name = "AI_Bandit3"
	victim3.variant.faction = 1
	root.add_child(victim3)
	victim3.global_position = Vector3(100, 0, 9)
	lib._caller = victim3
	h._on_ai_explosion(Vector3.ZERO, null)
	_die_native(h, lib, victim3, true)
	ck(evs.size() == 3, "мина сама: событие есть")
	if evs.size() == 3:
		ck(str(evs[2]["killer_kind"]) == "mine", "мина сама -> killer_kind mine")
		ck(str(evs[2]["killer_name"]) == "", "у мины пустое имя убийцы")
		ck(bool(evs[2]["mine"]), "мина сама: mine=true")
	ck(h.get_kill_count() == 2, "мина сама не добавляет килл игроку")

	# 4. Взрыв без записи в кольце: строка не появляется.
	var victim4 := FakeAgent2.new()
	victim4.name = "AI_Bandit4"
	victim4.variant.faction = 1
	root.add_child(victim4)
	victim4.global_position = Vector3(300, 0, 0)
	lib._caller = victim4
	h._on_ai_explosion(Vector3.ZERO, null)
	_die_native(h, lib, victim4, true)
	ck(evs.size() == 3, "взрыв без записи в кольце события не даёт")
	ck(h.get_kill_count() == 2, "счётчик не вырос")

	# 5. Граната ИИ внутри окна: id != null, к мину не уезжает.
	h._blasts = Blasts.record([], Vector3(100, 0, 0), Time.get_ticks_msec(), 2.0, false)
	var thrower := FakeAgent2.new()
	thrower.name = "AI_Thrower"
	thrower.variant.faction = 1
	root.add_child(thrower)
	var victim5 := FakeAgent2.new()
	victim5.name = "AI_Bandit5"
	victim5.variant.faction = 1
	root.add_child(victim5)
	victim5.global_position = Vector3(100, 0, 5)
	lib._caller = victim5
	h._on_ai_explosion(Vector3.ZERO, thrower)
	_die_native(h, lib, victim5, true)
	ck(evs.size() == 4, "граната ИИ: событие есть")
	if evs.size() == 4:
		ck(str(evs[3]["killer_kind"]) == "enemy", "id != null -> граната ИИ, не мина")
		ck(not bool(evs[3]["mine"]), "граната ИИ: mine=false")
	ck(h.get_kill_count() == 2, "граната ИИ не засчитана игроку")

	mine.free(); mine2.free(); thrower.free(); rig.free()
	victim.free(); victim2.free(); victim3.free(); victim4.free(); victim5.free()
	h.queue_free()

# Post-хук стреляет на каждом выстреле, поэтому всё, что не мина, обязано
# выйти молча: пустой рейкаст, коллайдер без owner, граната вместо мины.
func t_mine_raycast_ignores_non_mine() -> void:
	var h = TestHooks.new()
	root.add_child(h)
	var lib := FakeLib2.new()
	h._lib = lib
	h._blasts.clear()

	# 1. Промах: is_colliding() == false.
	var rig := FakeRig.new()
	root.add_child(rig)
	lib._caller = rig
	h._on_weapon_raycast(0.0)
	ck(h._blasts.is_empty(), "промах не пишет запись")

	# 2. Попадание в гранату: Detonate есть, InstantDetonate нет.
	var grenade := FakeGrenade2.new()
	root.add_child(grenade)
	var ghit := FakeHitbox.new()
	grenade.add_child(ghit)
	ghit.owner = grenade
	rig.raycast.collider = ghit
	h._on_weapon_raycast(0.0)
	ck(h._blasts.is_empty(), "граната не считается миной")

	# 3. Попадание в обычную статику без owner-мины.
	var wall := FakeHitbox.new()
	root.add_child(wall)
	rig.raycast.collider = wall
	h._on_weapon_raycast(0.0)
	ck(h._blasts.is_empty(), "статика без мины не пишет запись")

	# 4. Хук вызван без _caller: тихий выход, а не падение.
	lib._caller = null
	h._on_weapon_raycast(0.0)
	ck(h._blasts.is_empty(), "нет caller -> записи нет")

	grenade.free(); wall.free(); rig.free()
	h.queue_free()

# Ни GameData, ни узел игрока не несут имени оружия: настоящее — WeaponRig
# под Camera/Manager, у него data.file (probe: AKM, M4A1, Jaeger_140).
# Дистанция килла — от тела игрока (Controller), а не от Controller/Character:
# в Core.tscn у Character локальный сдвиг (-5, 0, 20), поэтому прежняя привязка
# завышала дистанцию на ~20 м (ESP показывал 50 м, лента — 70 м).
func t_kill_distance_from_player_body() -> void:
	var h = TestHooks.new()
	root.add_child(h)

	var map := Node3D.new(); map.name = "Map"; root.add_child(map)
	var core := Node3D.new(); core.name = "Core"; map.add_child(core)
	var controller := Node3D.new(); controller.name = "Controller"; core.add_child(controller)
	controller.global_position = Vector3.ZERO
	var character := Node3D.new(); character.name = "Character"; controller.add_child(character)
	character.position = Vector3(-5.0, 0.0, 20.0)

	var victim := FakeAgent2.new()
	victim.name = "AI_Bandit"
	victim.variant.faction = 1
	victim.variant.name = "Bandit"
	root.add_child(victim)
	victim.global_position = Vector3(0.0, 0.0, -50.0)

	h._last_damager[victim.get_instance_id()] = {
		"t": Time.get_ticks_msec(),
		"hitbox": "Head",
		"killer_kind": "player",
		"killer_name": "Player",
		"weapon": "AKM",
	}
	var ev: Dictionary = h._resolve_kill(victim)
	ck(is_equal_approx(float(ev.get("distance", -1.0)), 50.0),
		"дистанция килла считается от Controller, а не от сдвинутого Character")

	map.free()
	victim.free()
	h.queue_free()

func t_player_rig_weapon() -> void:
	var h = TestHooks.new()
	root.add_child(h)

	var map := Node3D.new()
	map.name = "Map"
	root.add_child(map)
	var core := Node3D.new()
	core.name = "Core"
	map.add_child(core)
	var cam := Node3D.new()
	cam.name = "Camera"
	core.add_child(cam)
	var mgr := Node3D.new()
	mgr.name = "Manager"
	cam.add_child(mgr)

	var hidden := FakeRig.new()
	hidden.name = "AKM_Rig"
	hidden.data = {"file": "AKM"}
	hidden.visible = false
	mgr.add_child(hidden)
	var current := FakeRig.new()
	current.name = "M4A1_Rig"
	current.data = {"file": "M4A1"}
	mgr.add_child(current)

	ck(h._rig_weapon_name() == "M4A1",
		"оружие игрока берётся из видимого WeaponRig data.file")
	current.data = {"file": "AKM"}
	hidden.visible = true
	ck(h._rig_weapon_name() == "AKM",
		"если риг несколько, берётся видимый")
	hidden.data = {}
	ck(h._rig_weapon_name() == "AKM",
		"риг без data.file пропускается")

	map.free()
	h.queue_free()

# WeaponRig: data.file читает имя оружия, raycast — post-хук Raycast.
class FakeRig extends Node3D:
	var data: Dictionary = {}
	var raycast = FakeRay.new()

class FakeWeaponHolder extends Node:
	var weaponData = null

# E-09: ветка weaponData.name в _weapon_name_of (фолбэк имени оружия) ранее не
# была покрыта — фикстуры рига давали только data.file.
func t_weapon_name_from_weapondata() -> void:
	var h = TestHooks.new()
	root.add_child(h)

	var n := FakeWeaponHolder.new()
	n.weaponData = {"name": "  AKM  "}
	ck(h._weapon_name_of(n) == "AKM", "имя оружия из weaponData.name обрезается")

	var blank := FakeWeaponHolder.new()
	blank.weaponData = {}
	ck(h._weapon_name_of(blank) == "", "пустой weaponData -> пусто")

	var plain := Node.new()
	ck(h._weapon_name_of(plain) == "", "без weaponData и фолбэк-свойств -> пусто")

	n.free()
	blank.free()
	plain.free()
	h.queue_free()

class FakeSD extends RefCounted:
	var itemData = null
	var amount = 1

class FakeItem extends Node:
	var slotData = null
	var details_updated := false
	var selected := false

	func UpdateDetails() -> void:
		details_updated = true

class FakeSlot extends Node:
	var hint := ""

class FakeGrid extends Node:
	var picked: Array = []

	func Pick(n) -> void:
		picked.append(n)

class FakePickup extends Node:
	var slotData = null
	var interface = null

class FakeIface extends Node:
	var inventoryGrid = null
	var equipment = null
	var equipped: Array = []
	var stats_calls := 0
	var created: Array = []
	var contextItem = null
	var contextSlot = null
	var contextGrid = null
	var hoverItem = null
	var hoverGrid = null
	var containerGrid = null

	func Equip(node, sl) -> void:
		equipped.append([node, str(sl.name)])
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		sl.add_child(node)

	func UpdateStats(_force) -> void:
		stats_calls += 1

	func PlayEquip() -> void:
		pass

	func PlayStack() -> void:
		pass

	func Reset() -> void:
		pass

	func HideContext() -> void:
		pass

	func AutoStack(sd, grid) -> bool:
		if grid == null or sd == null:
			return false
		var res = sd.get("itemData")
		if res == null:
			return false
		var maxa := int(res.get("maxAmount"))
		var amt := int(sd.get("amount"))
		for el in grid.get_children():
			if not is_instance_valid(el):
				continue
			var esd = el.get("slotData")
			if esd == null or str(esd.get("itemData").get("file", "")) != str(res.get("file", "")):
				continue
			var room := maxa - int(esd.get("amount"))
			if room <= 0:
				continue
			if amt <= room:
				esd.set("amount", int(esd.get("amount")) + amt)
				return true
			esd.set("amount", int(esd.get("amount")) + room)
			sd.set("amount", amt - room)
			return Create(sd, grid, false)
		return false

	func Create(sd, grid, _use_drop) -> bool:
		created.append(sd)
		if grid == null:
			return false
		var it := FakeItem.new()
		it.slotData = sd
		grid.add_child(it)
		return true

func _mk_iface2() -> Dictionary:
	var iface := FakeIface.new()
	iface.name = "Interface"
	var ig := FakeGrid.new()
	ig.name = "inventoryGrid"
	iface.inventoryGrid = ig
	iface.add_child(ig)
	var equip := Node.new()
	equip.name = "Equipment"
	iface.equipment = equip
	iface.add_child(equip)
	root.add_child(iface)
	return {"iface": iface, "ig": ig, "equip": equip}

func _mk_pickup(iface, sd) -> FakePickup:
	var p := FakePickup.new()
	p.name = "Pickup"
	p.slotData = sd
	p.interface = iface
	root.add_child(p)
	return p

# Свободный слот: подбор уносит подобранное количество из инвентаря в слот.
func t_equip_pickup_free() -> void:
	var h = TestHooks.new()
	root.add_child(h)
	var c := _mk_iface2()
	var lib := FakeLib2.new()
	h._lib = lib
	var rifle := {"file": "AKM", "name": "AKM", "slots": ["Primary"]}
	var primary := FakeSlot.new(); primary.name = "Primary"; primary.hint = "Primary"
	c["equip"].add_child(primary)

	var psd := FakeSD.new(); psd.itemData = rifle; psd.amount = 1
	var p := _mk_pickup(c["iface"], psd)
	lib._caller = p
	h._on_pickup_interact_pre()
	# симуляция ванильного Create: предмет лёг в свободную клетку инвентаря
	var gun := FakeItem.new()
	var gsd := FakeSD.new(); gsd.itemData = rifle; gsd.amount = 1; gun.slotData = gsd
	c["ig"].add_child(gun)
	p.queue_free()
	h._on_pickup_interact_post()
	ck(c["iface"].equipped.size() == 1 and c["iface"].equipped[0][1] == "Primary", "подбор в свободный слот -> Equip")
	h.queue_free()
	c["iface"].free()

# Занятый слот того же типа: подобранное докладывается, отложенное не трогаем.
func t_equip_pickup_merge() -> void:
	var h = TestHooks.new()
	root.add_child(h)
	var c := _mk_iface2()
	var lib := FakeLib2.new()
	h._lib = lib
	var matches := {"file": "Matches", "name": "Matches", "slots": ["Matches"], "stackable": true, "maxAmount": 300, "defaultAmount": 10}
	var mslot := FakeSlot.new(); mslot.name = "Matches"; mslot.hint = "Matches"
	c["equip"].add_child(mslot)
	var occ := FakeItem.new()
	var osd := FakeSD.new(); osd.itemData = matches; osd.amount = 20; occ.slotData = osd
	mslot.add_child(occ)

	var psd := FakeSD.new(); psd.itemData = matches; psd.amount = 20
	var p := _mk_pickup(c["iface"], psd)
	lib._caller = p
	h._on_pickup_interact_pre()
	# симуляция ванильного AutoStack: подобрано 20, в инвентаре уже лежало 10
	var inc := FakeItem.new()
	var isd := FakeSD.new(); isd.itemData = matches; isd.amount = 30; inc.slotData = isd
	c["ig"].add_child(inc)
	p.queue_free()
	h._on_pickup_interact_post()
	ck(int(isd.amount) == 10, "уносим только подобранное: 10 отложенных остаются")
	ck(int(c["equip"].get_child(0).get_child(0).slotData.amount) == 40, "экипированный стек вырос на 20")
	h.queue_free()
	c["iface"].free()

# Свободный слот, в инвентаре излишек: в слот уходит подобранное, остаток
# возвращается в инвентарь.
func t_equip_pickup_partial_leftover() -> void:
	var h = TestHooks.new()
	root.add_child(h)
	var c := _mk_iface2()
	var lib := FakeLib2.new()
	h._lib = lib
	var matches := {"file": "Matches", "name": "Matches", "slots": ["Matches"], "stackable": true, "maxAmount": 300}
	var mslot := FakeSlot.new(); mslot.name = "Matches"; mslot.hint = "Matches"
	c["equip"].add_child(mslot)

	var psd := FakeSD.new(); psd.itemData = matches; psd.amount = 20
	var p := _mk_pickup(c["iface"], psd)
	lib._caller = p
	h._on_pickup_interact_pre()
	var inc := FakeItem.new()
	var isd := FakeSD.new(); isd.itemData = matches; isd.amount = 30; inc.slotData = isd
	c["ig"].add_child(inc)
	p.queue_free()
	h._on_pickup_interact_post()
	ck(c["iface"].equipped.size() == 1, "подобранное ушло в слот")
	ck(int(c["equip"].get_child(0).get_child(0).slotData.amount) == 20, "в слот ушло ровно подобранное")
	var left := 0
	for ch in c["ig"].get_children():
		left += int(ch.get("slotData").get("amount"))
	ck(left == 10, "отложенные 10 вернулись в инвентарь")
	h.queue_free()
	c["iface"].free()

# Неудачный подбор (узел не удалён) и не-экипировка не двигают ничего.
func t_equip_pickup_failed_no_move() -> void:
	var h = TestHooks.new()
	root.add_child(h)
	var c := _mk_iface2()
	var lib := FakeLib2.new()
	h._lib = lib
	var rifle := {"file": "AKM", "name": "AKM", "slots": ["Primary"]}
	var primary := FakeSlot.new(); primary.name = "Primary"; primary.hint = "Primary"
	c["equip"].add_child(primary)

	var psd := FakeSD.new(); psd.itemData = rifle; psd.amount = 1
	var p := _mk_pickup(c["iface"], psd)
	lib._caller = p
	h._on_pickup_interact_pre()
	var gun := FakeItem.new()
	var gsd := FakeSD.new(); gsd.itemData = rifle; gsd.amount = 1; gun.slotData = gsd
	c["ig"].add_child(gun)
	# подбор не удался: узел не в queue_free
	h._on_pickup_interact_post()
	ck(c["iface"].equipped.is_empty(), "неудачный подбор (PlayError) ничего не экипирует")
	h.queue_free()
	c["iface"].free()

func t_equip_pickup_wrong_type_no_move() -> void:
	var h = TestHooks.new()
	root.add_child(h)
	var c := _mk_iface2()
	var lib := FakeLib2.new()
	h._lib = lib
	var beer := {"file": "Beer", "name": "Beer", "slots": []}
	var psd := FakeSD.new(); psd.itemData = beer; psd.amount = 1
	var p := _mk_pickup(c["iface"], psd)
	lib._caller = p
	h._on_pickup_interact_pre()
	p.queue_free()
	h._on_pickup_interact_post()
	ck(c["iface"].equipped.is_empty(), "не экипировка -> слот не трогаем")
	h.queue_free()

# Take/Split из слота экипировки: ванильные ContextTake/ContextSplit в слоте
# молча выходят (contextGrid == null). Возвращаем долю стака в инвентарь.
func t_context_split_slot() -> void:
	var h = TestHooks.new()
	root.add_child(h)
	var c := _mk_iface2()
	var lib := FakeLib2.new()
	h._lib = lib
	lib._caller = c["iface"]
	var matches := {"file": "Matches", "name": "Matches", "slots": ["Matches"], "stackable": true, "maxAmount": 300, "defaultAmount": 10}
	var slot := FakeSlot.new(); slot.name = "Matches"; slot.hint = "Matches"
	c["equip"].add_child(slot)
	var item := FakeItem.new()
	var isd := FakeSD.new(); isd.itemData = matches; isd.amount = 40; item.slotData = isd
	slot.add_child(item)
	c["iface"].set("contextItem", item)
	c["iface"].set("contextSlot", slot)
	c["iface"].set("contextGrid", null)
	h._on_context_split_replace()
	ck(int(isd.amount) == 20, "Split делит стек в слоте пополам")
	ck(c["iface"].created.size() == 1 and int(c["iface"].created[0].get("amount")) == 20, "доля ушла в инвентарь")
	ck(lib.skipped, "Split пропускает ванильное тело (skip_super)")
	h.queue_free()
	c["iface"].free()

func t_context_take_slot() -> void:
	var h = TestHooks.new()
	root.add_child(h)
	var c := _mk_iface2()
	var lib := FakeLib2.new()
	h._lib = lib
	lib._caller = c["iface"]
	var matches := {"file": "Matches", "name": "Matches", "slots": ["Matches"], "stackable": true, "maxAmount": 300, "defaultAmount": 10}
	var slot := FakeSlot.new(); slot.name = "Matches"; slot.hint = "Matches"
	c["equip"].add_child(slot)
	var item := FakeItem.new()
	var isd := FakeSD.new(); isd.itemData = matches; isd.amount = 40; item.slotData = isd
	slot.add_child(item)
	c["iface"].set("contextItem", item)
	c["iface"].set("contextSlot", slot)
	c["iface"].set("contextGrid", null)
	h._on_context_take_replace()
	ck(int(isd.amount) == 30, "Take снимает defaultAmount из слота")
	ck(c["iface"].created.size() == 1 and int(c["iface"].created[0].get("amount")) == 10, "доля ушла в инвентарь")
	ck(lib.skipped, "Take пропускает ванильное тело")
	h.queue_free()
	c["iface"].free()

# Предмет в гриде (contextGrid != null): мод не вмешивается, тело ванили идёт.
# ????????? TAKE ?? ?????: ???? ? ????? ?????? defaultAmount, ???????? ???????.
func t_context_take_partial_slot() -> void:
	var h = TestHooks.new()
	root.add_child(h)
	var c := _mk_iface2()
	var lib := FakeLib2.new()
	h._lib = lib
	lib._caller = c["iface"]
	var matches := {"file": "Matches", "name": "Matches", "slots": ["Matches"], "stackable": true, "maxAmount": 300, "defaultAmount": 20}
	var slot := FakeSlot.new(); slot.name = "Matches"; slot.hint = "Matches"
	c["equip"].add_child(slot)
	var item := FakeItem.new()
	var isd := FakeSD.new(); isd.itemData = matches; isd.amount = 10; item.slotData = isd
	slot.add_child(item)
	c["iface"].set("contextItem", item)
	c["iface"].set("contextSlot", slot)
	c["iface"].set("contextGrid", null)
	h._on_context_take_replace()
	ck(c["iface"].created.size() == 1 and int(c["iface"].created[0].get("amount")) == 10, "????????? TAKE: ? ????????? ???? ???? ???????")
	ck(lib.skipped, "????????? TAKE: ?????? ????????")
	ck(item.is_queued_for_deletion(), "????????? TAKE: ?????? ???? ??????")
	h.queue_free()
	c["iface"].free()

func t_context_grid_defers_to_vanilla() -> void:
	var h = TestHooks.new()
	root.add_child(h)
	var c := _mk_iface2()
	var lib := FakeLib2.new()
	h._lib = lib
	lib._caller = c["iface"]
	var matches := {"file": "Matches", "name": "Matches", "slots": ["Matches"], "stackable": true, "maxAmount": 300, "defaultAmount": 10}
	var item := FakeItem.new()
	var isd := FakeSD.new(); isd.itemData = matches; isd.amount = 40; item.slotData = isd
	c["ig"].add_child(item)
	c["iface"].set("contextItem", item)
	c["iface"].set("contextGrid", c["ig"])
	c["iface"].set("contextSlot", null)
	h._on_context_split_replace()
	ck(int(isd.amount) == 40, "предмет в гриде -> ванильное поведение (не трогаем)")
	ck(not lib.skipped, "супер не пропускается для грида")
	ck(c["iface"].created.is_empty(), "в гриде доля создаётся ванильным кодом, не нами")
	h.queue_free()
	c["iface"].free()

# --- Авто-экип из контейнера -------------------------------------------------
# Грид контейнера назван "containerGrid" и лежит под узлом "Container" — именно
# по имени родителя FastTransfer/ContextTransfer узнают направление переноса.
func _mk_container(iface) -> Dictionary:
	var cont := Node.new(); cont.name = "Container"; iface.add_child(cont)
	var cgrid := FakeGrid.new(); cgrid.name = "containerGrid"; cont.add_child(cgrid)
	iface.containerGrid = cgrid
	return {"node": cont, "grid": cgrid}

# Двойной клик (FastTransfer): предмет переехал из контейнера в инвентарь ->
# уходит в слот.
func t_equip_container_double_click() -> void:
	var h = TestHooks.new(); root.add_child(h)
	var c := _mk_iface2()
	var lib := FakeLib2.new(); h._lib = lib
	var rifle := {"file": "AKM", "name": "AKM", "slots": ["Primary"], "maxAmount": 1}
	var primary := FakeSlot.new(); primary.name = "Primary"; primary.hint = "Primary"
	c["equip"].add_child(primary)
	var k := _mk_container(c["iface"])
	var citem := FakeItem.new()
	var csd := FakeSD.new(); csd.itemData = rifle; csd.amount = 0; citem.slotData = csd
	k["grid"].add_child(citem)
	c["iface"].set("hoverGrid", k["grid"])
	c["iface"].set("hoverItem", citem)
	lib._caller = c["iface"]
	h._on_fasttransfer_pre()
	# ванильный AutoPlace: предмет переехал в инвентарь
	k["grid"].remove_child(citem)
	c["ig"].add_child(citem)
	h._on_fasttransfer_post()
	ck(c["iface"].equipped.size() == 1 and c["iface"].equipped[0][1] == "Primary",
		"двойной клик из контейнера -> Equip")
	h.queue_free()
	c["iface"].free()

# Контекстное Transfer (ContextTransfer) ведёт себя так же, но источник —
# contextItem/contextGrid.
func t_equip_container_context() -> void:
	var h = TestHooks.new(); root.add_child(h)
	var c := _mk_iface2()
	var lib := FakeLib2.new(); h._lib = lib
	var rifle := {"file": "AKM", "name": "AKM", "slots": ["Primary"], "maxAmount": 1}
	var primary := FakeSlot.new(); primary.name = "Primary"; primary.hint = "Primary"
	c["equip"].add_child(primary)
	var k := _mk_container(c["iface"])
	var citem := FakeItem.new()
	var csd := FakeSD.new(); csd.itemData = rifle; csd.amount = 0; citem.slotData = csd
	k["grid"].add_child(citem)
	c["iface"].set("contextGrid", k["grid"])
	c["iface"].set("contextItem", citem)
	lib._caller = c["iface"]
	h._on_contexttransfer_pre()
	k["grid"].remove_child(citem)
	c["ig"].add_child(citem)
	h._on_contexttransfer_post()
	ck(c["iface"].equipped.size() == 1 and c["iface"].equipped[0][1] == "Primary",
		"контекстное Transfer из контейнера -> Equip")
	h.queue_free()
	c["iface"].free()

# Перетаскивание (Grab/Release): предмет из контейнера уронили в инвентарь.
func t_equip_container_drag() -> void:
	var h = TestHooks.new(); root.add_child(h)
	var c := _mk_iface2()
	var lib := FakeLib2.new(); h._lib = lib
	var rifle := {"file": "AKM", "name": "AKM", "slots": ["Primary"], "maxAmount": 1}
	var primary := FakeSlot.new(); primary.name = "Primary"; primary.hint = "Primary"
	c["equip"].add_child(primary)
	var k := _mk_container(c["iface"])
	var citem := FakeItem.new()
	var csd := FakeSD.new(); csd.itemData = rifle; csd.amount = 0; citem.slotData = csd
	k["grid"].add_child(citem)
	c["iface"].set("hoverGrid", k["grid"])
	c["iface"].set("hoverItem", citem)
	lib._caller = c["iface"]
	h._on_grab_pre()
	# ванильный Release: Place перенёс предмет в инвентарь
	k["grid"].remove_child(citem)
	c["ig"].add_child(citem)
	h._on_release_post()
	ck(c["iface"].equipped.size() == 1 and c["iface"].equipped[0][1] == "Primary",
		"перетаскивание из контейнера в инвентарь -> Equip")
	h.queue_free()
	c["iface"].free()

# Неудачный перенос: предмет остался в контейнере (родитель не инвентарь,
# узел не помечен на удаление) -> слот не трогаем.
func t_equip_container_failed_no_move() -> void:
	var h = TestHooks.new(); root.add_child(h)
	var c := _mk_iface2()
	var lib := FakeLib2.new(); h._lib = lib
	var rifle := {"file": "AKM", "name": "AKM", "slots": ["Primary"], "maxAmount": 1}
	var primary := FakeSlot.new(); primary.name = "Primary"; primary.hint = "Primary"
	c["equip"].add_child(primary)
	var k := _mk_container(c["iface"])
	var citem := FakeItem.new()
	var csd := FakeSD.new(); csd.itemData = rifle; csd.amount = 0; citem.slotData = csd
	k["grid"].add_child(citem)
	c["iface"].set("hoverGrid", k["grid"])
	c["iface"].set("hoverItem", citem)
	lib._caller = c["iface"]
	h._on_fasttransfer_pre()
	# перенос не удался (PlayError): предмет остался в контейнере
	h._on_fasttransfer_post()
	ck(c["iface"].equipped.is_empty(), "неудачный перенос из контейнера ничего не экипирует")
	h.queue_free()
	c["iface"].free()

# Слияние стека (AutoStack): контейнерный узел удаляется, инвентарный стек
# растёт — в слот уходит ровно перенесённое количество.
func t_equip_container_stack_merge() -> void:
	var h = TestHooks.new(); root.add_child(h)
	var c := _mk_iface2()
	var lib := FakeLib2.new(); h._lib = lib
	var matches := {"file": "Matches", "name": "Matches", "slots": ["Matches"], "stackable": true, "maxAmount": 300, "defaultAmount": 10}
	var mslot := FakeSlot.new(); mslot.name = "Matches"; mslot.hint = "Matches"
	c["equip"].add_child(mslot)
	var occ := FakeItem.new()
	var osd := FakeSD.new(); osd.itemData = matches; osd.amount = 20; occ.slotData = osd
	mslot.add_child(occ)
	var k := _mk_container(c["iface"])
	var citem := FakeItem.new()
	var csd := FakeSD.new(); csd.itemData = matches; csd.amount = 20; citem.slotData = csd
	k["grid"].add_child(citem)
	c["iface"].set("hoverGrid", k["grid"])
	c["iface"].set("hoverItem", citem)
	lib._caller = c["iface"]
	h._on_fasttransfer_pre()
	# ванильный AutoStack: в инвентаре стек 10 + перенесённые 20 = 30, узел удалён
	var inc := FakeItem.new()
	var isd := FakeSD.new(); isd.itemData = matches; isd.amount = 30; inc.slotData = isd
	c["ig"].add_child(inc)
	citem.queue_free()
	h._on_fasttransfer_post()
	ck(int(isd.amount) == 10, "слияние: в инвентаре остаются отложенные 10")
	ck(int(c["equip"].get_child(0).get_child(0).slotData.amount) == 40,
		"слияние: экипированный стек вырос на перенесённые 20")
	h.queue_free()
	c["iface"].free()

# Х3: ваниль строит карточки из LoadTaskNotes() ДО post-хука, поэтому сданная
# заметка висела на экране до переоткрытия вкладки. Данные при этом уже
# почищены - терялась только строка.
func t_completed_note_card_is_dropped() -> void:
	var h = TestHooks.new()
	root.add_child(h)
	var ldr := FakeLoaderNotes.new()
	ldr.name = "Loader"
	root.add_child(ldr)
	var note := {"name": "Duty Calls", "trader": "Doctor"}
	ldr.notes = [note]

	var card = FakeNoteCard.new()
	card.taskData = {"name": "Duty Calls", "trader": "Doctor"}
	root.add_child(card)

	h._prune_note_cards([card], ldr.notes, {"doctor": {"Duty Calls": true}}, ldr)
	ck(card.is_queued_for_deletion(), "сданная заметка убирается сразу")
	ck(ldr.saved.size() == 1 and ldr.saved[0][1] == false, "и стирается из сейва заметок")

	var live = FakeNoteCard.new()
	live.taskData = {"name": "Still here", "trader": "Doctor"}
	root.add_child(live)
	h._prune_note_cards([live], [], {}, ldr)
	ck(not live.is_queued_for_deletion(), "несданная заметка остаётся в списке")

	h.free()
	ldr.free()

# Х3: сдача задачи происходит не на вкладке Notes, а карточки уже построены
# и висят в скрытом списке. Ваниль перерисовывает их только по нажатию вкладки,
# поэтому сданная карточка должна уйти из списка в момент сдачи.
func t_completed_note_drops_open_card() -> void:
	var h = TestHooks.new()
	root.add_child(h)
	var ldr := FakeLoaderNotes.new()
	ldr.name = "Loader"
	root.add_child(ldr)

	var map := Node.new(); map.name = "Map"; root.add_child(map)
	var core := Node.new(); core.name = "Core"; map.add_child(core)
	var ui := Node.new(); ui.name = "UI"; core.add_child(ui)
	var iface := FakeNotesIface.new(); iface.name = "Interface"; ui.add_child(iface)
	var list := Node.new(); iface.add_child(list)
	iface.notesList = list

	var completed_task := {"name": "Duty Calls", "trader": "Doctor"}
	var card := FakeNoteCard.new()
	card.taskData = completed_task
	list.add_child(card)
	var other := FakeNoteCard.new()
	other.taskData = {"name": "Still here", "trader": "Doctor"}
	list.add_child(other)

	h._on_task_completed(completed_task)
	ck(card.is_queued_for_deletion(), "сданная заметка исчезает из открытой вкладки сразу")
	ck(not other.is_queued_for_deletion(), "остальные карточки Notes остаются")

	h.free()
	map.free()
	ldr.free()

# Х7/Д4: queue_free отложен до конца кадра, поэтому ячейка, уже помеченная
# на удаление, остаётся "валидной" и "выбранной" - и попадала во вклад,
# который commit фиксирует ДО списания.
func t_selected_stacks_skips_queued_cells() -> void:
	var h := TestHooks.new()
	root.add_child(h)
	var iface := FakeIface.new()
	root.add_child(iface)
	var grid := Node.new()
	iface.add_child(grid)
	iface.inventoryGrid = grid

	var live := FakeItem.new()
	live.selected = true
	live.slotData = FakeSD.new()
	live.slotData.amount = 0
	live.slotData.itemData = {"file": "Cigarettes", "name": "Cigarettes"}
	grid.add_child(live)

	var dead := FakeItem.new()
	dead.selected = true
	dead.slotData = FakeSD.new()
	dead.slotData.itemData = {"file": "Cigarettes", "name": "Cigarettes"}
	grid.add_child(dead)
	dead.queue_free()

	var out := h._selected_stacks(iface)
	ck(out.size() == 1, "ячейка, помеченная на удаление, не попадает в выборку")
	ck(out.size() == 1 and out[0]["ref"] == live, "живая выбранная ячейка осталась")
	ck(out.size() == 1 and int(out[0]["amount"]) == 1, "amount 0 (нестакуемый) считается за один")

	iface.free()
	h.free()

# X6: лог считал сумму пяти массивов и +2, то есть печатал 22 при 25 хуках - и
# врал ещё до всякой поломки. Единственная честная цифра - число хэндлов,
# вернувшихся из hook(), поэтому их надо складывать в одном месте.
func t_hook_handles_are_counted() -> void:
	var h = TestHooks.new()
	root.add_child(h)
	var lib := FakeHookLib.new()
	root.add_child(lib)
	h._lib = lib
	h._do_register()
	ck(lib.names.size() == 29, "регистрируются все 29 хуков")
	ck(h._hook_ids.size() == lib.names.size(), "каждый hook() кладёт хэндл в _hook_ids")
	var seen := {}
	for id in h._hook_ids:
		seen[id] = true
	ck(seen.size() == h._hook_ids.size(), "хэндлы различимы")
	var uniq := {}
	for n in lib.names:
		uniq[n] = true
	ck(uniq.size() == lib.names.size(), "имена хуков не повторяются")
	for gone in ["interface-resetinput-post", "task-_on_add_pressed-post", "task-_on_remove_pressed-post"]:
		ck(not uniq.has(gone), "избыточный хук %s не регистрируется" % gone)
	h._do_register()
	ck(lib.names.size() == 29, "повторный _do_register не регистрирует хуки заново")
	h.queue_free()
	lib.queue_free()

# П1: клик по карточке задачи меняет только inputTarget, то есть disabled у
# Deposit/Complete одной карточки. Полный проход списка на каждый клик - работа
# в мусор, а с леджером и Traders.tres - ещё и чтение файла на карточку.
class RenderSpy extends TestHooks:
	var drawn: Array = []

	func _render_task_card(_iface, card, _traders = null) -> void:
		drawn.append(card)

class TaskIface extends Node:
	var taskList = null
	var inputTarget = null

func t_startinput_renders_only_target() -> void:
	var h := RenderSpy.new()
	root.add_child(h)
	var iface := TaskIface.new()
	root.add_child(iface)
	iface.taskList = GridContainer.new()
	iface.add_child(iface.taskList)
	var lib := FakeLib2.new()
	lib._caller = iface
	h._lib = lib
	var a := FakeNoteCard.new()
	var b := FakeNoteCard.new()
	iface.taskList.add_child(a)
	iface.taskList.add_child(b)
	iface.inputTarget = a

	h._on_tasks_startinput(a)
	ck(h.drawn.size() == 1, "StartInput рисует одну карточку, а не весь список")
	if h.drawn.size() == 1:
		ck(h.drawn[0] == a, "рисуется именно карточка-цель")

	iface.free()
	h.queue_free()

# StartInput синхронизирует noted один раз на проход и приглушает Deposit
# только у нецелевых карточек, без отложенного полного прохода по задачам.
class StartNotesSpy extends TestHooks:
	var read_calls := 0
	var drawn: Array = []

	func _load_task_notes() -> Array:
		read_calls += 1
		return []

	func _render_task_card(_iface, card, _traders = null) -> void:
		drawn.append(card)

class DepositTaskCard extends Control:
	var taskData = null
	var noted := false

	func UpdateNoteButtons() -> void:
		pass

func _deposit_card(td) -> DepositTaskCard:
	var card := DepositTaskCard.new()
	card.taskData = td
	var margin := Control.new(); margin.name = "Margin"; card.add_child(margin)
	var elems := Control.new(); elems.name = "Elements"; margin.add_child(elems)
	var buttons := Control.new(); buttons.name = "Buttons"; elems.add_child(buttons)
	var dep := Button.new(); dep.name = "VTKDepositButton"; buttons.add_child(dep)
	return card

func t_startinput_syncs_notes_once() -> void:
	var h := StartNotesSpy.new()
	root.add_child(h)
	var iface := TaskIface.new()
	root.add_child(iface)
	iface.taskList = GridContainer.new()
	iface.add_child(iface.taskList)
	var lib := FakeLib2.new()
	lib._caller = iface
	h._lib = lib
	var a := _deposit_card({"name": "A", "trader": "Doctor"})
	var b := _deposit_card({"name": "B", "trader": "Doctor"})
	iface.taskList.add_child(a)
	iface.taskList.add_child(b)
	iface.inputTarget = a

	h._on_tasks_startinput(a)
	ck(h.read_calls <= 1, "StartInput читает список заметок не более одного раза")
	ck(h.drawn.size() == 1 and h.drawn[0] == a, "StartInput рисует только цель")
	ck(not a.get_node("Margin/Elements/Buttons/VTKDepositButton").disabled, "Deposit у цели активен")
	ck(b.get_node("Margin/Elements/Buttons/VTKDepositButton").disabled, "Deposit у остальных карточек выключен")

	iface.free()
	h.queue_free()

# П2: Traders.tres - файл на диске, а _traders() его грузит. Полный проход
# списка читал его на каждую карточку; теперь один раз и отдаёт дальше.
class TradersSpy extends TestHooks:
	var calls := 0
	var traders_obj = null
	var seen: Array = []

	func _traders(force_reload: bool = false) -> Variant:
		calls += 1
		return traders_obj

	# GC леджера читает тот же файл; к этому тесту его чтения отношения не
	# имеют, поэтому заглушено.
	func _gc_ledger_once() -> void:
		pass

	func _render_task_card(_iface, card, traders = null) -> void:
		seen.append(traders)

func t_traders_read_once_per_pass() -> void:
	var h := TradersSpy.new()
	root.add_child(h)
	var iface := TaskIface.new()
	root.add_child(iface)
	iface.taskList = GridContainer.new()
	iface.add_child(iface.taskList)
	for i in range(3):
		iface.taskList.add_child(FakeNoteCard.new())
	var lib := FakeLib2.new()
	lib._caller = iface
	h._lib = lib
	var save := Resource.new()
	save.set_meta("vtk_deposits", {"res://Task.tres": {0: 1}})
	h.traders_obj = save

	h._on_tasks_rendered()
	ck(h.calls == 1, "Traders.tres читается один раз на проход, а не на карточку")
	ck(h.seen.size() == 3, "проход рисует все живые карточки")
	if h.seen.size() == 3:
		ck(h.seen[0] == save and h.seen[2] == save, "в карточки передан тот же ресурс")

	h.calls = 0
	h.seen.clear()
	h._on_tasks_rendered()
	ck(h.calls == 1, "повторный проход тоже читает файл один раз")

	iface.free()
	h.queue_free()

func t_ledger_from_resource() -> void:
	var h := TestHooks.new()
	root.add_child(h)
	ck(h._ledger_from(null).is_empty(), "нет TraderSave -> пустой леджер")
	var save := Resource.new()
	save.set_meta("vtk_deposits", {"k": {0: 2}})
	ck(int(h._ledger_from(save)["k"][0]) == 2, "леджер берётся из переданного ресурса")
	save.set_meta("vtk_deposits", "broken")
	ck(h._ledger_from(save).is_empty(), "не-словарь в мете -> пустой леджер")
	h.queue_free()

# П3: ключи леджера не появляются и не исчезают в течение сессии (только с
# апдейтом игры), а _resource_exists - обращение к ФС. Проверяем один раз.
class GcSpy extends TestHooks:
	var ledger_data: Dictionary = {}
	var writes := 0

	func _ledger() -> Dictionary:
		return ledger_data

	func _ledger_set(_data: Dictionary) -> bool:
		writes += 1
		return true

	func _resource_exists(_path: String) -> bool:
		return false

func t_gc_ledger_once() -> void:
	var h := GcSpy.new()
	root.add_child(h)
	h._gc_ledger_once()
	ck(h.writes == 0, "пустой леджер: GC ничего не пишет")
	ck(not h._gc_done, "пустой леджер не защёлкивает GC")

	h.ledger_data = {"res://Gone.tres": {0: 1}}
	h._gc_ledger_once()
	ck(h.writes == 1, "первый проход чистит ключ несуществующего ресурса")
	ck(h._gc_done, "проход отмечен")

	h.ledger_data = {"res://Gone2.tres": {0: 1}}
	h._gc_ledger_once()
	ck(h.writes == 1, "повторный проход уже не проверяет ключи")

	h.queue_free()

func t_kill_counter_birth_in_disabled() -> void:
	var Feed = preload("res://mods/VTK/VTKFeed.gd")
	var block = Feed.new()
	root.add_child(block)
	ck(not block.is_processing(), "rozhdyonnyy vyklyuchennyy ne krutit _process")
	block.configure(false, false, false)
	ck(not block.is_processing(), "vyklyuchennyy blok ne krutit _process")

	var probe = Node.new()
	root.add_child(probe)
	ck(block._pending.is_empty(), "vyklyuchennyy blok ne kopit uzly")

	block.configure(true, true, true)
	ck(block.is_processing(), "vklyuchennyy blok snova obrabatyvaetsya")
	ck(block._pending.is_empty(), "vklyuchenie ne ostavlyaet musora")

	var probe2 = Node.new()
	root.add_child(probe2)
	ck(block._pending.size() == 1, "vklyuchennyy blok kopit fiktivnyy uzel")

	probe.free()
	probe2.free()
	block.free()

# Ник игрока живёт в записи о ране, рядом с именем AI-убийцы: лента остаётся
# самодостаточным снимком и ничего не знает о конфиге.
func t_player_name() -> void:
	var evs: Array = []
	var h = TestHooks.new()
	root.add_child(h)
	h.connect("kill_event", func(ev: Dictionary) -> void: evs.append(ev))
	h._lib = FakeLib2.new()
	var player := FakeAgent2.new()
	player.add_to_group("Player")
	root.add_child(player)

	var v1 := FakeAgent2.new()
	v1.name = "AI_Bandit"
	v1.variant.faction = 1
	root.add_child(v1)
	h.set_player_name("Vasya")
	h._lib._caller = v1
	h._on_ai_weapon_damage("Chest", 10.0, Vector3.ZERO, player)
	_die_native(h, h._lib, v1, false, 120.0)

	var v2 := FakeAgent2.new()
	v2.name = "AI_Bandit"
	v2.variant.faction = 1
	root.add_child(v2)
	h._lib._caller = v2
	h._on_ai_explosion(Vector3.ZERO, player)
	_die_native(h, h._lib, v2, true)

	var v3 := FakeAgent2.new()
	v3.name = "AI_Bandit"
	v3.variant.faction = 1
	root.add_child(v3)
	h.set_player_name("   ")
	h._lib._caller = v3
	h._on_ai_weapon_damage("Chest", 10.0, Vector3.ZERO, player)
	_die_native(h, h._lib, v3, false, 120.0)

	ck(evs.size() == 3, "три события игрока")
	if evs.size() == 3:
		ck(str(evs[0]["killer_name"]) == "Vasya", "ник в оружейном килле")
		ck(str(evs[1]["killer_name"]) == "Vasya" and bool(evs[1]["grenade"]), "ник в гранатном килле")
		ck(str(evs[2]["killer_name"]) == "Player", "пустой ник -> Player")

	v1.free()
	v2.free()
	v3.free()
	player.free()
	h.queue_free()

# Новая игра и permadeath-рестарт проходят через Loader.NewGame: на этой границе
# craft-пины обязаны очищаться, а при обычной смерти и загрузке сейва — нет.
class CraftResetSpy extends TestHooks:
	var resets := 0

	func _craft_reset_for_new_run(_path: String = "user://MCM/vostok-toolkit/VTKCraftPins.json") -> void:
		resets += 1

func t_newgame_resets_craft_pins() -> void:
	var h := CraftResetSpy.new()
	root.add_child(h)
	h._on_newgame_post(3, 1)
	ck(h.resets == 1, "новая игра сбрасывает craft-пины")

	var path := "user://vtk_test_craft_pins.json"
	var plain := TestHooks.new()
	root.add_child(plain)
	plain._craft_state = {"recipes": {"res://Recipes/A.tres": {"key": "res://Recipes/A.tres"}}}
	plain._craft_loaded = true
	plain._pending_craft_key = "res://Recipes/A.tres"
	plain._craft_reset_for_new_run(path)
	var saved := CraftNotes.load_state(path)
	ck(saved.get("recipes", {}).is_empty(), "файл пинов очищен")
	ck(plain._craft_state.get("recipes", {}).is_empty(), "состояние пинов очищено")
	ck(plain._pending_craft_key == "", "отложенная отпинка сброшена")

	plain.free()
	h.queue_free()

func t_death_and_load_keep_craft_pins() -> void:
	var h := CraftResetSpy.new()
	root.add_child(h)
	var death := Node.new()
	death.name = "Death"
	root.add_child(death)
	var lib := FakeLib2.new()
	lib._caller = death
	h._lib = lib
	h._craft_state = {"recipes": {"res://Recipes/A.tres": {"key": "res://Recipes/A.tres"}}}
	h._craft_loaded = true
	h._pending_craft_key = "res://Recipes/A.tres"

	h._on_death_ready()
	h._on_loadcharacter_post()
	ck(h.resets == 0, "обычная смерть и загрузка не сбрасывают пины")
	ck(h._craft_state.get("recipes", {}).size() == 1, "пины сохранились после смерти и загрузки")
	ck(h._pending_craft_key == "res://Recipes/A.tres", "отложенная отпинка сохранилась")

	death.free()
	h.queue_free()

func t_note_groups_keep_collapse_state() -> void:
	var h := TestHooks.new()
	root.add_child(h)
	var list := VBoxContainer.new()
	root.add_child(list)
	var a := FakeNoteCard.new()
	a.taskData = {"name": "A", "trader": "Doctor"}
	list.add_child(a)
	var b := FakeNoteCard.new()
	b.taskData = {"name": "B", "trader": "Doctor"}
	list.add_child(b)

	h._rebuild_note_groups(list)
	var group = list.get_node_or_null("VTKNotesBlock_Doctor")
	ck(group != null, "группа по трейдеру создана")
	if group == null:
		list.free()
		h.free()
		return
	var toggle = group.get_meta("vtk_note_toggle")
	var content = group.get_meta("vtk_note_content")
	ck(not content.visible, "по умолчанию группа свёрнута")
	ck(toggle.text == "Show", "по умолчанию кнопка Show")
	toggle.pressed.emit()
	ck(content.visible, "Show раскрывает содержимое")

	var c := FakeNoteCard.new()
	c.taskData = {"name": "C", "trader": "Doctor"}
	list.add_child(c)
	h._rebuild_note_groups(list)
	ck(list.get_node_or_null("VTKNotesBlock_Doctor") == group, "группа не пересоздана при обновлении")
	ck(content.visible, "раскрытое состояние сохраняется")
	ck(content.get_child_count() == 3, "все три карточки перенесены в группу")

	list.free()
	h.free()

func t_note_group_open_state_survives_vanilla_clear() -> void:
	var h := TestHooks.new()
	root.add_child(h)
	var list := VBoxContainer.new()
	root.add_child(list)
	var a := FakeNoteCard.new()
	a.taskData = {"name": "A", "trader": "Doctor"}
	list.add_child(a)
	h._rebuild_note_groups(list)
	var group = list.get_node_or_null("VTKNotesBlock_Doctor")
	var toggle = group.get_meta("vtk_note_toggle")
	toggle.pressed.emit() # Show

	# vanilla InitializeNotes clears children and adds fresh cards
	for c in list.get_children():
		c.queue_free()
	var fresh := FakeNoteCard.new()
	fresh.taskData = {"name": "A2", "trader": "Doctor"}
	list.add_child(fresh)
	h._rebuild_note_groups(list)

	var new_group = list.get_node_or_null("VTKNotesBlock_Doctor")
	ck(new_group != null, "группа пересоздана после очистки vanilla")
	if new_group != null:
		var content = new_group.get_meta("vtk_note_content")
		var new_toggle = new_group.get_meta("vtk_note_toggle") as Button
		ck(content.visible, "раскрытое состояние пережило очистку vanilla")
		ck(new_toggle.text == "Hide", "кнопка Hide после очистки vanilla")

	list.free()
	h.free()

# Ванильный InitializeNotes делает queue_free() всем детям notesList и добавляет
# новые карточки. Старые VTK-группы в этот момент "живые", но уже в очереди на
# удаление — переиспользовать их нельзя, иначе свежие карточки уйдут вместе с ними.
func t_rebuild_note_groups_ignores_queued_blocks() -> void:
	var h := TestHooks.new()
	root.add_child(h)
	var list := VBoxContainer.new()
	root.add_child(list)
	var old := FakeNoteCard.new()
	old.taskData = {"name": "Old", "trader": "Doctor"}
	list.add_child(old)
	h._rebuild_note_groups(list)
	var old_group = list.get_node_or_null("VTKNotesBlock_Doctor")
	ck(old_group != null, "предусловие: старая группа создана")

	# Симуляция vanilla InitializeNotes: всё старое очищается, приходят свежие карточки.
	for c in list.get_children():
		c.queue_free()
	var fresh := FakeNoteCard.new()
	fresh.taskData = {"name": "New", "trader": "Doctor"}
	list.add_child(fresh)
	var fresh2 := FakeNoteCard.new()
	fresh2.taskData = {"name": "Other", "trader": "Generalist"}
	list.add_child(fresh2)

	h._rebuild_note_groups(list)
	var doctor = list.get_node_or_null("VTKNotesBlock_Doctor")
	var generalist = list.get_node_or_null("VTKNotesBlock_Generalist")
	ck(doctor != null, "после очистки создана новая группа Doctor")
	ck(generalist != null, "после очистки создана новая группа Generalist")
	if doctor != null:
		ck(not doctor.is_queued_for_deletion(), "группа Doctor не в очереди на удаление")
		var content = doctor.get_meta("vtk_note_content")
		ck(content.get_child_count() == 1, "в Doctor только свежая карточка")
	if generalist != null:
		ck(not generalist.is_queued_for_deletion(), "группа Generalist не в очереди на удаление")

	list.free()
	h.free()

func t_craft_notes_block_ignores_queued_block() -> void:
	var h := TestHooks.new()
	root.add_child(h)
	var iface := FakeNotesIface.new()
	root.add_child(iface)
	iface.notesList = VBoxContainer.new()
	iface.add_child(iface.notesList)
	h._craft_state = {"recipes": {"k": {"key": "k", "name": "Item", "output_name": "Out",
		"inputs": [{"name": "Wood", "need": 1, "set_aside": 0}]}}}
	h._craft_loaded = true

	h._render_craft_notes(iface)
	var old = iface.notesList.get_node_or_null("VTKCraftNotesBlock")
	ck(old != null, "предусловие: craft-блок создан")
	old.queue_free()

	h._render_craft_notes(iface)
	var block = iface.notesList.get_node_or_null("VTKCraftNotesBlock")
	ck(block != null, "craft-блок пересоздан после очистки vanilla")
	if block != null:
		ck(not block.is_queued_for_deletion(), "новый craft-блок не в очереди на удаление")

	iface.free()
	h.free()

func t_craft_block_open_state_survives_vanilla_clear() -> void:
	var h := TestHooks.new()
	root.add_child(h)
	var iface := FakeNotesIface.new()
	root.add_child(iface)
	iface.notesList = VBoxContainer.new()
	iface.add_child(iface.notesList)
	h._craft_state = {"recipes": {"k": {"key": "k", "name": "Item", "output_name": "Out",
		"inputs": [{"name": "Wood", "need": 1, "set_aside": 0}]}}}
	h._craft_loaded = true

	h._render_craft_notes(iface)
	var block = iface.notesList.get_node_or_null("VTKCraftNotesBlock")
	var toggle = block.get_meta("vtk_note_toggle")
	toggle.pressed.emit() # Show

	for c in iface.notesList.get_children():
		c.queue_free()
	h._render_craft_notes(iface)

	var new_block = iface.notesList.get_node_or_null("VTKCraftNotesBlock")
	ck(new_block != null, "craft-блок пересоздан после очистки")
	if new_block != null:
		var content = new_block.get_meta("vtk_note_content") as Control
		var new_toggle = new_block.get_meta("vtk_note_toggle") as Button
		ck(content.visible, "раскрытие Crafts пережило очистку vanilla")
		ck(new_toggle.text == "Hide", "кнопка Hide у Crafts после очистки")

	iface.free()
	h.free()

func t_craft_notes_block_is_not_rebuilt_when_unchanged() -> void:
	var h := TestHooks.new()
	root.add_child(h)
	var iface := FakeNotesIface.new()
	root.add_child(iface)
	iface.notesList = VBoxContainer.new()
	iface.add_child(iface.notesList)
	h._craft_state = {"recipes": {"k": {"key": "k", "name": "Item", "output_name": "Out",
		"inputs": [{"name": "Wood", "need": 1, "set_aside": 0}]}}}
	h._craft_loaded = true

	h._render_craft_notes(iface)
	var block = iface.notesList.get_node_or_null("VTKCraftNotesBlock")
	ck(block != null, "блок Crafts создан")
	if block == null:
		iface.free()
		h.free()
		return
	h._render_craft_notes(iface)
	ck(iface.notesList.get_node_or_null("VTKCraftNotesBlock") == block,
		"без изменения пинов блок не пересоздаётся")

	h._craft_state = {"recipes": {"k": {"key": "k", "name": "Item", "output_name": "Out",
		"inputs": [{"name": "Wood", "need": 1, "set_aside": 1}]}}}
	h._render_craft_notes(iface)
	ck(iface.notesList.get_node_or_null("VTKCraftNotesBlock") != block,
		"при изменении пина блок пересоздаётся")

	iface.free()
	h.free()

class FakeRecipeCard extends Control:
	var recipeData = null

func t_craft_subscription_lazy_recovers() -> void:
	var h := TestHooks.new()
	root.add_child(h)
	h._craft_recipe_list = null
	h._ensure_craft_node_added()
	ck(h.get("_craft_recipe_list") == null, "без recipeList подписки нет")

	var map := Node.new(); map.name = "Map"; root.add_child(map)
	var core := Node.new(); core.name = "Core"; map.add_child(core)
	var ui := Node.new(); ui.name = "UI"; core.add_child(ui)
	var iface := FakeNotesIface.new(); iface.name = "Interface"; ui.add_child(iface)
	iface.notesList = VBoxContainer.new(); iface.add_child(iface.notesList)
	var recipes := VBoxContainer.new(); recipes.name = "recipeList"; iface.add_child(recipes)
	iface.recipeList = recipes

	# симуляция: recipeList появился позже, ленивый retry подхватывает
	h._maybe_ensure_craft_subscription()
	ck(h._craft_recipe_list == recipes, "ленивая подписка нашла recipeList")

	var card := FakeRecipeCard.new()
	card.recipeData = {"resource_path": "res://Recipes/A.tres", "name": "A"}
	var margin := Control.new(); margin.name = "Margin"; card.add_child(margin)
	var elems := Control.new(); elems.name = "Elements"; margin.add_child(elems)
	var content := Control.new(); content.name = "Content"; elems.add_child(content)
	var buttons := GridContainer.new(); buttons.name = "Buttons"; content.add_child(buttons)
	recipes.add_child(card)
	ck(card.find_child("VTKPinButton", true, false) != null, "Pin появляется после ленивой подписки")

	map.free()
	h.free()

func t_recipe_pin_injected_after_late_recipe_data() -> void:
	var h := TestHooks.new()
	root.add_child(h)
	var map := Node.new(); map.name = "Map"; root.add_child(map)
	var core := Node.new(); core.name = "Core"; map.add_child(core)
	var ui := Node.new(); ui.name = "UI"; core.add_child(ui)
	var iface := FakeNotesIface.new(); iface.name = "Interface"; ui.add_child(iface)
	iface.notesList = VBoxContainer.new(); iface.add_child(iface.notesList)
	var recipes := VBoxContainer.new(); recipes.name = "recipeList"; iface.add_child(recipes)
	iface.recipeList = recipes
	h._ensure_craft_node_added()

	# vanilla: add_child first, Initialize() sets recipeData after
	var card := FakeRecipeCard.new()
	var margin := Control.new(); margin.name = "Margin"; card.add_child(margin)
	var elems := Control.new(); elems.name = "Elements"; margin.add_child(elems)
	var content := Control.new(); content.name = "Content"; elems.add_child(content)
	var buttons := GridContainer.new(); buttons.name = "Buttons"; content.add_child(buttons)
	recipes.add_child(card)
	card.recipeData = {"resource_path": "res://Recipes/B.tres", "name": "B"}

	h._maybe_ensure_craft_subscription()
	ck(card.find_child("VTKPinButton", true, false) != null, "Pin появляется после позднего recipeData")

	map.free()
	h.free()

func t_recipe_cards_use_recipe_list_signal() -> void:
	var h := TestHooks.new()
	root.add_child(h)
	var global_connected := false
	for c in node_added.get_connections():
		if c["callable"].get_object() == h:
			global_connected = true
	ck(not global_connected, "глобальный tree.node_added не используется")

	var map := Node.new(); map.name = "Map"; root.add_child(map)
	var core := Node.new(); core.name = "Core"; map.add_child(core)
	var ui := Node.new(); ui.name = "UI"; core.add_child(ui)
	var iface := FakeNotesIface.new(); iface.name = "Interface"; ui.add_child(iface)
	iface.notesList = VBoxContainer.new(); iface.add_child(iface.notesList)
	var recipes := VBoxContainer.new(); recipes.name = "recipeList"; iface.add_child(recipes)
	iface.recipeList = recipes
	h._ensure_craft_node_added()
	ck(h.get("_craft_recipe_list") == recipes, "подписка держится на recipeList")

	var card := FakeRecipeCard.new()
	card.recipeData = {"resource_path": "res://Recipes/A.tres", "name": "A"}
	var margin := Control.new(); margin.name = "Margin"; card.add_child(margin)
	var elems := Control.new(); elems.name = "Elements"; margin.add_child(elems)
	var content := Control.new(); content.name = "Content"; elems.add_child(content)
	var buttons := GridContainer.new(); buttons.name = "Buttons"; content.add_child(buttons)
	recipes.add_child(card)
	ck(card.find_child("VTKPinButton", true, false) != null,
		"Pin-кнопка инъектируется при появлении карточки в recipeList")

	map.free()
	h.free()
