# -*- coding: utf-8 -*-
r"""Проверка раскладки picker по всем модулям mods/vostok-toolkit/mods/VTK/*.gd.

Стенд .check ловит парсинг, макет - дизайн. Ни один из них не знает, что кнопка
"+ Добавить" не должна вернуться, а боковая колонка - должна. Здесь ровно эта
проверка: символы, которых быть не должно, и символы, которые должны быть.

Сканируются все модули VTK, а не только VTKUI.gd: после декомпозиции монолита
символы живут в разных файлах, и жёсткая привязка к одному файлу ослепила бы
стенд. GONE/GONE_RE проверяются по каждому модулю отдельно (вернувшийся символ -
провал в любом из них), PRESENT - хотя бы в одном, FUNCS - по телу функции в
том модуле, где она теперь определена.

Списки пополняются вместе с задачами плана: каждая задача добавляет свои.

Использование: python .check\layout_check.py
"""
import glob
import io
import os
import re
import sys

MODULES_GLOB = str(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                "..", "mods", "vostok-toolkit", "mods", "VTK", "*.gd"))
REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ALL_SOURCES_GLOB = str(os.path.join(REPO_ROOT, "mods", "**", "*.gd"))

# Встроенный NUL не переживает UTF-8: Godot при загрузке скрипта печатает
# "Unicode parsing error ... Unexpected NUL character", а в строке остаётся
# U+FFFD. Поймать это иначе нечем - стенд парсинга такой литерал принимает.
NUL_ESCAPE_RE = re.compile(r"\\u0000|\\x00")

# X2: [hooks] в mod.txt - часть контракта с лоадером. Имена хуков живут в
# литералах _lib.hook("..."), и modloader собирает их сканом _re_hook_call:
# если скан ужесточат, хуки тихо перестанут оборачиваться. Проход сверяет, что
# каждый литерал покрыт объявлением метода в [hooks].
# Проверка односторонняя: литерал без объявления - провал, а объявленный, но
# никем не хукаемый метод не ловится. Сравнение регистронезависимое, потому что
# литералы строчные (ai-weapondamage против ванильного AI.WeaponDamage), то есть
# канонический регистр взять неоткуда - опечатку в регистре [hooks] стенд не
# поймает, это остаётся на глаза и на игру.
MOD_TXT = os.path.join(REPO_ROOT, "mods", "vostok-toolkit", "mod.txt")
HOOK_SRC = "VTKHooks.gd"
HOOK_RE = re.compile(r'_lib\.hook\("([^"]+)"')
# Число литералов: его печатает отчёт, и его же ждут AGENTS.md и приёмка плана.
# Если VTKHooks.gd переименуют, hook_requirements вернёт пусто, и проход молча
# отчитается "HOOKS: 0" вместо провала - ровно тот тихий отказ, ради которого
# он заведён. Счётчик - единственная страховка от этого.
HOOK_COUNT = 28
# Префикс имени хука -> файл ванильного скрипта. Единственная ручная часть:
# неизвестный префикс - провал, иначе новый хук выпал бы из проверки молча.
HOOK_CLASS = {
    "controller": "Controller", "ai": "AI", "trader": "Trader",
    "interface": "Interface", "task": "Task", "loader": "Loader",
    "compiler": "Compiler", "death": "Death", "context": "Context",
    "pickup": "Pickup", "weaponrig": "WeaponRig",
}

GONE = [
    "_make_target_chip",
    "_make_equip_block",
    "_gear_grid_open",
    "+ Add",
    "- Add",
    "_toggle_gear_picker",
    "_gear_picker",
    "_make_gear_shelf",
    "_gear_shelves",
    "_make_gear_block",
    '"[x] "',
    '"[ ] "',
    "_type_colors",
    "_cat_color",
    "func _make_att_toggle(",
    "_chrome_stat",
    "_set_stat",
    "_rail_tab",
    "_clock_label",
    "_clock_text",
    "_stat_msg",
    "_make_dot_texture",
    "mcm_ref",
    "mcm_box",
    "box_icon",
    "hintline",
    "Fine settings (noise, thermal palette, UI hotkey) live in MCM.",
    "All mod keys are registered there automatically.",
    "Toggle state is stored in ui_toggles.json and survives restarts.",
    "DashedBorder",
    "_make_dark_style",
    "Draft.slot_label",
    '"Target: "',
    "cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL",
    "_target_subcategories",
    "_target_filter_items",
    "_open_att_path",
    "_dark_border",
    "_add_depth",
    "_make_create_btn",
    "parent.add_child(_rail_box)",
    "parent.add_child(_right_box)",
    "_cycle_quick_key_789",
    "_clear_draft",
    "clear_btn",
    "_equip_box",
    "_slots_flow",
    "_make_slot_chip",
    "_side_slots_box",
    "_make_slot_row",
    "_rebuild_gear_chips",
    "_make_gear_chip",
    "_gear_chips",
    '"No gear"',
    "_rebuild_att_box",
    "_equip_att_box",
    "_gear_att_box",
    "_toggle_focus",
    "_apply_focus",
    "_focus_btn",
    "_focus_mode",
    "⛶ Fullscreen",
    "Vector2(800, 880)",
    "Vector2(792, 30)",
    "Vector2(792, 800)",
    "⚡",
    "_summary_head",
    "_gear_mag_tail",
    "_fill_summary",
    "_make_weapon_cell",
    "_make_body_zone",
    "BodySilhouette",
    "EQ_CELL_H",
    "EQ_WEAP_H",
    "EQ_SMALL_H",
    # Фоновая сетка 1×1 удалена в 4.10.2: слоты рисуются прямоугольниками, а не
    # поверх ряда мелких ячеек. Цвет заливки фона - маркер возврата слоя.
    "#171410",
    # Телепорт 4.11.2: переключатель Карты/Убежища/Торговцы заменён на три равные
    # колонки-карточки. Эти символы - маркеры возврата переключателя.
    "_tp_switch",
    "_make_tp_section_row",
    "_make_tp_section_style",
    "_tp_section_btns",
    "_current_tp_section",
    "_tp_head",
    "_tp_count",
    # Стена инвентаря 4.12.1: чипы 1×1 без рамки. Рамка чипа - маркер возврата,
    # как и прежняя укладка по реальным размерам (_gear_cell_size, row_h).
    'VTKSurface.surface("normal"))',
    "row_h := 1",
    "_gear_cell_size",
    "grid 8 columns",
    # Превью 4.13: кнопка удаления в колонке Управление называется текстом
    # «Удалить», а не крестиком из старой карточки.
    'del_btn.text = "✕"',
    # Кнопки Сохранить/Отмена 4.13: в Done они пересоздаются в колонке
    # Управление, а не висят строкой под карточкой. Оба прежних блока
    # (превью и Done) удалены - строка `actions` возвращаться не должна.
    "var actions := HBoxContainer.new()",
    # 4.13.4: кнопка хоткея в колонке управления не мельче соседних
    'qk_btn.add_theme_font_size_override("font_size", 9)',
    # 4.13.4: подпись счётчика под карточкой Done удалена, имя и хоткей переехали
    # в колонку управления - их строки под карточкой и старые метки возвращать
    # нельзя.
    "_done_meta",
    'Loc.txt("Loadout")',
    'Loc.txt(" items")',
    'Loc.txt("Name:")',
    'Loc.txt("Hotkey:")',
    # 4.13.7: язык переехал в MCM, переключатель ушёл из вкладки - возвращать
    # его функции и ключи локали нельзя.
    "_make_lang_row",
    "_make_seg_btn_style",
    "_on_lang_button",
    "_lang_btns",
    'Loc.txt("Interface language")',
    'Loc.txt("Switch between English and Russian")',
    'Loc.txt("Interface")',
    # 4.13.7: вкладка «Настройки» удалена, её тумблер и json-хранилище тоже —
    # возврат любого из этих символов = откат плана.
    "_build_settings_tab",
    "_make_settings_header",
    "_make_toggle_row",
    "_kc_toggle",
    "_save_toggles",
    "_restore_toggles",
    "_save_mcm_bool",
    "TOGGLE_CFG",
    "ui_toggles.json",
    'Loc.txt("Settings")',
    "_kc_btn",
    "_kc_active",
    "_spawn_gear",
    "Spawn into inventory",
    "spawn_gear(",
    # 5.3.0: фуллскрин-панель закрывала ванильные тосты, возврат = откат плана.
    "_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)",
    # 5.3.0: вкладки живут в шапке окна, отдельный ряд удалён.
    "tab_bar",
    # 5.3.0: кнопки превью переехали из колонки в полосу над карточками.
    "_make_control_column",
    # 5.3.2: старая таксономия по type заменена группами шага 1 и шага 2.
    "func category_of(",
    "func category_allowed(",
    "func category_keys(",
    "func category_label(",
    "func shelves_of(",
    "func facets_of(",
    "CATEGORY_ALIASES",
    "WEAPON_SLOTS",
    "NO_SUB_FOLDERS",
    "Picker.category_label",
    # 5.7.1: Mine.gd в runtime-sensitive skip-list модлоадера, хуки не встают.
    # Взвод от NPC пишет VTKMines, выстрел игрока ловит weaponrig-raycast-post.
    "_on_mine_detonate",
    "_on_mine_instantdetonate",
    "_mine_caller",
]

GONE_RE = [
    (r"(?<!side_)\b_slots_box\b", "_slots_box без префикса side_"),
]

# Фолбек-панель смерти убрана в 4.8.3: панель с кнопками Restart / Main Menu /
# Quit, которая появлялась через 20 секунд ожидания ванильной "Load Game".
# Символы жили в VTKHooks.gd, вне VTKUI - поэтому список отдельный от GONE;
# с 4.17.12 оба сканируют все модули, но список оставлен ради явной группировки
# и счётчика HOOKS_GONE в отчёте.
HOOKS_GONE = [
    "_build_fallback_panel",
    "_on_menu_pressed",
    "_on_quit_pressed",
    "_death_restart_btn",
]

# Палитра живёт в одном файле: литерал Color("#...") вне VTKSurface - ошибка
# стенда, а не стиль. VTKSurface сам держит литералы, поэтому он единственный
# файл в белом списке.
HEX_OK = {"VTKSurface.gd"}
HEX_RE = re.compile(r'Color\("#')

PRESENT = [
    "_page_columns",
    "const RefreshScope = preload(",
    "func refresh(",
    "SIDE_WIDTH := 232",
    "_on_slot_row_input",
    "_make_dot",
    "_target_bar",
    "_make_facet_row",
    "_on_facet_input",
    "mine_detonated",
    "MINE_PNG",
    "VTK_NPC_Detector",
    "func set_mines(",
    "arm_mine_blast",
    "_set_gear_facet",
    "_refresh_gear_catalog",
    "_gear_facets_box",
    "_gear_grid",
    "gear_facet_key",
    "Picker.buckets",
    "Picker.equip_group_of",
    "Picker.inventory_group_of",
    "Picker.group_label",
    "_done_preview",
    "_build_set_preview",
    "_make_grid_columns",
    "target_cat",
    "target_sub",
    "_reset_target_filters",
    "_make_filter_chip",
    "_make_filter_row",
    "Picker.subcategory_of",
    "gear_sub_key",
    "gear_subs_collapsed",
    "_gear_subfacets",
    "_set_gear_sub",
    "Picker.order_subcategories",
    "_make_att_cell",
    "attachment_resource",
    "has_attachment",
    "last_placed",
    "VTKSurface.surface",
    "VTKSurface.panel",
    "VTKSurface.style_button",
    "Picker.item_art",
    "_validate_target_filters",
    "_target_cats",
    "_target_subs",
    "open_equip_att",
    "open_gear_att",
    "kill_counter_enabled",
    "kill_feed_enabled",
    "player_name",
    "set_player_name",
    "04. KillFeed",
    "func _apply_hud(",
    "func _ensure_hud(",
    "VTKFeed.gd",
    "_rail_box",
    "_right_box",
    "_preview_box",
    "RAIL_WIDTH :=",
    "_refresh_preview",
    "_selected_set",
    "_select_set",
    "CreateCard",
    "draw_dashes",
    "_begin_bind",
    "_bind_target",
    "_pending_qk",
    "set_quick_key_unique",
    "_make_mini_btn",
    "_equip_grid_box",
    "_equip_cell_style",
    "_make_equip_cell",
    "_make_equip_grid",
    "_make_equip_preview",
    "Picker.equip_layout",
    "EQUIP_GRID",
    "VTKLook.card",
    "INVEN_COLS := 5",
    "EQ_COL_W := 447",
    "EQ_CELL := 70",
    "INVEN_CELL := 70",
    # Высота окна подобрана под 1080p: внутри h - 73, «Готово» просит 740.
    "H_MAX := 840.0",
    # Шапка: три зоны, равные боковые держат вкладки по центру.
    "RAIL_H := 40",
    "TAB_W := 170",
    "TAB_H := 40",
    "HEADER_SIDE := 168",
    "VTKSurface.tab_style",
    "_rotates_icon",
    "_apply_qk_btn",
    "_done_bind_btn",
    "Assign key",
    "gear_only_selected",
    "ChosenRow",
    "_att_overlay",
    "_close_att_overlay",
    "_refresh_att_overlay",
    "_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)",
    "VTKLook.window_size",
    "_fit_window",
    "_fit_height",
    "_make_inventory_wall",
    "_equip_styles",
    "_inven_bg_style",
    "_make_inventory_panel",
    "INVEN_COLS",
    "INVEN_ROWS",
    "_make_tp_column",
    "_tp_cards",
    "VTKLook.flow_columns",
    "VTKSurface.lock_icon",
    'Loc.txt("Not unlocked yet")',
    "var rail := HBoxContainer.new()",
    "_make_control_row",
    'Loc.txt("Delete")',
    "28 if level else 31",
    "rail_sep",
    "Dropdown",
    '"language"',
]

# Проверки внутри тела функции. Простое вхождение строки тут не годится:
# "size_flags_vertical = Control.SIZE_EXPAND_FILL" встречается в файле
# десяток раз и само по себе ничего не гарантирует. Схлопывание полок в
# ноль как раз и вышло из того, что флаг стоял не везде, где нужен, поэтому
# проверять надо конкретную функцию.
# С 4.8.4 клетка снаряжения: под именем три ряда (счётчик с обвесами, крупные
# «− n +», кнопка «В инвентарь»), ✕ — красный в правом верхнем углу. Стенд
# держит кнопку спавна и угол через FUNCS по телу _make_item_cell, а откат
# иконки-спавна ловит GONE «⚡».
FUNCS = [
    ("_page_wrap", ["size_flags_vertical = Control.SIZE_EXPAND_FILL"],
     "обёртка страницы обязана тянуться по вертикали"),
    ("_page_columns", [
        "size_flags_vertical = Control.SIZE_EXPAND_FILL",
        "mv.size_flags_vertical = Control.SIZE_EXPAND_FILL",
    ], "колонки страницы обязаны тянуться по вертикали"),
    ("_build_page_equipment", [
        "shelves_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL",
        "shelves_scroll.custom_minimum_size",
    ], "у полок с предметами есть и растягивание, и пол по высоте"),
    ("_build_page_gear", [
        "_gear_grid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL",
    ], "каталог снаряжения тянется по вертикали"),
    ("_rebuild_gear_grid", ["gear_only_selected"],
     "фильтр «Только выбранные» живёт в сетке каталога"),
    ("_items_for_target", ["eq_group"],
     "предметы без слота не попадают на шаг 1"),
    ("_rebuild_shelves", ["Picker.buckets", "eq_subs"],
     "полка строится по группе, фильтр подкатегории - по набору слотов"),
    ("_rebuild_target_bar", ["_make_filter_row", "margin_left", "show_subs"],
     "подкатегории шага 1 идут отдельным рядом с отступом, а не в потоке категорий"),
    ("_build_ui", [
        "_main_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL",
        "vb.size_flags_vertical = Control.SIZE_EXPAND_FILL",
        "_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL",
        "rail.add_child(mid)",
        "_tab_btns.append(btn)",
    ], "цепочка табов обязана тянуться от скролла до таба, вкладки - в середине шапки"),
    ("_make_header_zone", [
        "custom_minimum_size = Vector2(VTKLook.HEADER_SIDE, 0)",
        "Control.SIZE_EXPAND_FILL",
    ], "боковые зоны шапки одинаковой ширины держат вкладки по центру"),
    ("_fit_window", ["VTKLook.window_size", "offset_right"],
     "окно считается правилом, а не якорем на весь вьюпорт"),
    ("_fit_height", ["custom_minimum_size"],
     "содержимое тянется до низа окна"),
    ("_build_teleport_tab", [
        "_make_tp_column",
        "Control.SIZE_EXPAND_FILL",
        "_tp_cards",
    ], "телепорт: карточки раскладываются по ширине окна"),
    ("_make_tp_column", [
        "Control.SIZE_EXPAND_FILL",
    ], "колонки телепорта делят ширину поровну"),
    ("_tp_row_style", ["18, 18, 18, 18"],
     "строка телепорта крупная: поля 18 вместо 10"),
    ("_tp_row", ["VTKSurface.lock_icon", "VTKSurface.INK_OFF"],
     "запертая строка гаснет и показывает замок"),
    ("_refresh_teleport_tab", ["is_shelter_unlocked"],
     "замок ставится там, где телепорт откажет: неоткрытое убежище"),
    ("refresh_teleport_rows", ["_refresh_teleport_tab"],
     "пересборка строк телепорта - отдельный вход для окна и настроек"),
    ("set_panel_open", ["refresh_teleport_rows"],
     "открытие окна пересобирает замки: убежище могли открыть при закрытом окне"),
    ("set_travel_unlocked", ["refresh_teleport_rows"],
     "смена опции «только открытые» сразу обновляет замки в окне"),
    ("_switch_tab", ["focus", "font_hover_color"],
     "у вкладки нет серой рамки фокуса, а активная не теряет золото на ховере"),
    ("_build_stepper", [
        "_page_label.size_flags_horizontal = Control.SIZE_SHRINK_END",
        "card.size_flags_horizontal = Control.SIZE_EXPAND_FILL",
    ], "три шага делят всю ширину, а подпись страницы прижата вправо и не съедает остаток"),
    ("_set_search", ["_search_debounce.start()"],
     "живой поиск дебаунсится перед пересборкой"),
    ("_apply_search", ["_validate_target_filters(found)"],
     "живой поиск валидирует фильтры на посчитанном наборе, а не считает его дважды"),
    ("_build_loadouts_tab", [
        "row.add_child(rail_panel)",
        "rail_panel.add_child(_rail_box)",
        "row.add_child(_right_box)",
    ], "рейл (в подложке) и правая колонка лежат в HBox-ряду, а не в вертикальном табе"),
    ("_make_item_cell", [
        "PRESET_TOP_RIGHT",
    ], "✕ в правом верхнем углу клетки снаряжения"),
    ("_make_equip_preview", ["VTKLook.card", "EQ_CELL"],
     "превью экипировки: карточка с общим заголовком, ширина от сетки"),
    ("_make_equip_cell", [
        "_on_slot_row_input",
        "Picker.item_art",
        "_rotates_icon",
    ], "клетка сетки кликабельна, показывает иконку и крутит стволы дулом вверх"),
    ("_build_set_preview", [
        "_make_equip_preview(eq)",
        "_make_inventory_panel(gear)",
        "if fill else Control.SIZE_SHRINK_BEGIN",
        "controls != null",
        "head_sep",
        "HFlowContainer",
    ], "превью: полоса управления над карточками, Done по содержимому"),
    ("_refresh_slots", [
        "_make_equip_grid",
    ], "укладка берётся из кэша _build_equip_layout и строится _make_equip_grid"),
    ("_build_equip_layout", [
        "Picker.equip_layout",
        "Picker.all_slots",
    ], "чистая раскладка Picker считается один раз в кэш"),
    ("_make_inventory_wall", [
        "INVEN_ROWS",
        "Control.SIZE_SHRINK_BEGIN",
    ], "стена: всегда 8+ рядов, квадратная, не тянется"),
    ("_wall_item", [
        "_art_texture_rect",
    ], "чип инвентаря рисует иконку через общий билдер"),
    ("_art_texture_rect", [
        "Picker.item_art",
    ], "общий TextureRect клеток: кроп иконки через Picker"),
    ("_refresh_preview", [
        "_make_control_row(",
        "Loc.txt(\"Delete\")",
    ], "превью: кнопки в полосе над карточками, удаление текстом"),
    ("_build_page_done", [
        "_done_preview = shell",
        "_name_input",
    ], "Done: пустая оболочка под превью, поле имени и кнопка хоткея на месте"),
    ("_entry", ['"name":', 'it.get("name"'],
     "запись каталога несёт name — шаг 2 фильтрует поиск по нему"),
]


# X19: русский текст прошёл через cp1251 и стал «РЎРµС‚» - двойное
# кодирование. Roundtrip line.encode("cp1251").decode("utf-8") ловит ровно
# это: валидный кириллический/ASCII текст после него не распаковывается или
# не меняется. C1-управляющие (U+0080-U+009F) roundtrip проходит - смешанная
# кодировка чинится руками, поэтому флагается отдельно.
C1_RE = re.compile(r"[\u0080-\u009f]")


def mojibake_targets():
    """README-карточки модов, CHANGELOG-и, headless-тесты и исходники всех модов.

    Исходники добавлены после реального случая: `Set-Content -Encoding utf8`
    поверх файла без явного чтения в UTF-8 перекодировал русские комментарии
    VTKPicker.gd в «Р§РёСЃС‚С‹Рµ», и стенд этого не заметил - глоб обходил только
    карточки и тесты. Комментарии при упаковке срезаются, поэтому игрок бага не
    видел, но исходник был испорчен.
    """
    pats = [
        os.path.join(REPO_ROOT, "README.md"),
        os.path.join(REPO_ROOT, "mods", "*", "*.md"),
        os.path.join(REPO_ROOT, ".check", "project", "tests", "**", "*.gd"),
        ALL_SOURCES_GLOB,
    ]
    seen = set()
    for p in pats:
        for path in sorted(glob.glob(p, recursive=True)):
            seen.add(os.path.abspath(path))
    return sorted(seen)


def esc(s):
    return s.encode("ascii", "backslashreplace").decode("ascii")


def modules():
    """Тексты модулей VTK: [(имя файла, текст), ...]."""
    out = []
    for path in sorted(glob.glob(MODULES_GLOB)):
        out.append((os.path.basename(path),
                    io.open(path, encoding="utf-8").read()))
    return out


def func_bodies(mods, name):
    """Все тела функции name: [(имя файла, тело), ...].

    Больше одного файла - уже пахнет копией, оставшейся в монолите после выноса.
    """
    pat = re.compile(r"^func %s\(.*?^(?=^func |\Z)" % re.escape(name),
                     re.S | re.M)
    out = []
    for fname, src in mods:
        m = pat.search(src)
        if m:
            out.append((fname, m.group(0)))
    return out


def declared_hooks():
    """{класс: {метод в нижнем регистре}} из секции [hooks] mod.txt."""
    out = {}
    in_hooks = False
    for line in io.open(MOD_TXT, encoding="utf-8"):
        s = line.strip()
        if s.startswith("["):
            in_hooks = s == "[hooks]"
            continue
        if not in_hooks or "=" not in s or s.startswith("#"):
            continue
        path, methods = s.split("=", 1)
        cls = os.path.basename(path.strip()).replace(".gd", "")
        out.setdefault(cls, set()).update(
            m.strip().lower() for m in methods.split(",") if m.strip())
    return out


def hook_requirements(mods):
    """[(хук, класс, метод)] по литералам _lib.hook(...) в VTKHooks.gd."""
    src = dict(mods).get(HOOK_SRC, "")
    out = []
    for hook in HOOK_RE.findall(src):
        core = hook
        for suffix in ("-pre", "-post"):
            if core.endswith(suffix):
                core = core[:-len(suffix)]
                break
        prefix, _, method = core.partition("-")
        out.append((hook, HOOK_CLASS.get(prefix, ""), method))
    return out


def main():
    mods = modules()
    bad = 0
    for s in GONE:
        hits = [f for f, src in mods if s in src]
        if hits:
            bad += 1
            print("  GONE    %-34s встречается в %s"
                  % (esc(s), ", ".join(hits)))
    for pattern, what in GONE_RE:
        hits = [f for f, src in mods if re.search(pattern, src)]
        if hits:
            bad += 1
            print("  GONE-RE %-34s встречается в %s"
                  % (esc(what), ", ".join(hits)))
    for s in PRESENT:
        if not any(s in src for _, src in mods):
            bad += 1
            print("  MISS    %-34s не найдено" % esc(s))
    for name, needed, what in FUNCS:
        bodies = func_bodies(mods, name)
        if not bodies:
            bad += 1
            print("  NOFUNC  %-34s функция не найдена" % esc(name))
            continue
        if len(bodies) > 1:
            bad += 1
            print("  DUP     %-34s определена в %s"
                  % (esc(name), ", ".join(f for f, _ in bodies)))
        for s in needed:
            if not any(s in body for _, body in bodies):
                bad += 1
                print("  FUNC    %-34s нет %s (%s)"
                      % (esc(name), esc(s), esc(what)))
    declared = declared_hooks()
    hooks = hook_requirements(mods)
    if len(hooks) != HOOK_COUNT:
        bad += 1
        print("  HOOKS   %-34s ожидалось %d литералов _lib.hook, найдено %d"
              % (esc(HOOK_SRC), HOOK_COUNT, len(hooks)))
    for hook, cls, method in hooks:
        if not cls:
            bad += 1
            print("  HOOK    %-34s неизвестный префикс имени хука" % esc(hook))
        elif method.lower() not in declared.get(cls, set()):
            bad += 1
            print("  HOOK    %-34s %s.%s нет в [hooks] mod.txt"
                  % (esc(hook), cls, method))
    for s in HOOKS_GONE:
        hits = [f for f, src in mods if s in src]
        if hits:
            bad += 1
            print("  HOOKS-GONE %-31s встречается в %s"
                  % (esc(s), ", ".join(hits)))

    hex_hits = 0
    for fname, src in mods:
        if fname in HEX_OK:
            continue
        for n, line in enumerate(src.splitlines(), 1):
            found = HEX_RE.findall(line)
            if found:
                hex_hits += len(found)
                bad += 1
                print("  HEX     %-34s %s:%d (%d)" % (fname, fname, n, len(found)))

    nul_rows = 0
    for path in sorted(glob.glob(ALL_SOURCES_GLOB, recursive=True)):
        src = io.open(path, encoding="utf-8", errors="replace").read()
        for n, line in enumerate(src.splitlines(), 1):
            if "\x00" in line or NUL_ESCAPE_RE.search(line):
                nul_rows += 1
                bad += 1
                print("  NUL     %-34s %s:%d"
                      % (os.path.basename(path),
                         os.path.relpath(path, REPO_ROOT).replace("\\", "/"), n))

    moji_rows = 0
    moji_report = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                               "mojibake_report.txt")
    report = io.open(moji_report, "w", encoding="utf-8", newline="\n")
    for path in mojibake_targets():
        rel = os.path.relpath(path, REPO_ROOT).replace("\\", "/")
        src = io.open(path, encoding="utf-8", errors="replace").read()
        for n, line in enumerate(src.splitlines(), 1):
            s = line.rstrip("\r")
            if C1_RE.search(s):
                moji_rows += 1
                bad += 1
                report.write("%s:%d: C1-control char: %s\n" % (rel, n, s))
                continue
            try:
                fixed = s.encode("cp1251").decode("utf-8")
            except (UnicodeError, ValueError):
                continue
            if fixed != s:
                moji_rows += 1
                bad += 1
                report.write("%s:%d: double-encoded: %s\n" % (rel, n, fixed))
    report.close()
    if moji_rows:
        print("  MOJIBAKE счёт в %s (выхлоп UTF-8: консоль кириллицу искажает)"
              % os.path.relpath(moji_report, REPO_ROOT).replace("\\", "/"))

    print("GONE: %d, GONE_RE: %d, PRESENT: %d, FUNCS: %d, HOOKS_GONE: %d, HEX: %d, NUL: %d, HOOKS: %d, MOJIBAKE: %d"
          % (len(GONE), len(GONE_RE), len(PRESENT), len(FUNCS),
             len(HOOKS_GONE), hex_hits, nul_rows, len(hooks), moji_rows))
    if bad:
        print("RESULT: раскладка разошлась с планом: %d" % bad)
        sys.exit(1)
    print("RESULT: символы раскладки на месте")


main()
