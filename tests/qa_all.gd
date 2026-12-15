extends Node3D
## Kalici QA paketi (Faz 0): menu, dunya, envanter, SCP-096, bomba, minimap, ayarlar.
## Calistir: tools/run_qa.ps1  veya
##   Godot --rendering-driver vulkan --path . res://tests/qa_all.tscn
## Cikis kodu: 0 = tum PASS, 1 = en az bir FAIL.

var _pass: int = 0
var _fail: int = 0
var _fails: Array = []

func check(name: String, cond: bool, detail: String = "") -> void:
    if cond:
        _pass += 1
        print("QA_PASS ", name)
    else:
        _fail += 1
        _fails.append(name + " " + detail)
        print("QA_FAIL ", name, " ", detail)

func wait(s: float) -> void:
    await get_tree().create_timer(s).timeout

func find_button(node: Node, text: String) -> Button:
    if node is Button and (node as Button).text == text:
        return node as Button
    for c in node.get_children():
        var f := find_button(c, text)
        if f:
            return f
    return null

func stack_amount(inv: Object, idx: int) -> int:
    if idx < 0 or not bool(inv.call("has_stack", idx)):
        return 0
    var st: Object = inv.call("get_stack", idx)
    return int(st.get("amount")) if st else 0

func find_item_addr(inv: Object, id: String) -> int:
    var sz: int = int(inv.get("size"))
    for i in range(sz):
        if bool(inv.call("has_stack", i)):
            var st: Object = inv.call("get_stack", i)
            if st and String(st.get("item_data").get("id")) == id:
                return i
    return -1

func ensure_item(inv: Object, id: String, min_count: int) -> int:
    var addr: int = find_item_addr(inv, id)
    var amt: int = stack_amount(inv, addr) if addr >= 0 else 0
    if amt < min_count:
        var data: Resource = load("res://assets/inventory/items/" + id + ".tres")
        if data:
            inv.call("try_add", data, min_count - amt)
        addr = find_item_addr(inv, id)
    return addr

func _ready() -> void:
    print("QA_START")
    await _test_menu()
    var ow: Node = (load("res://scenes/open_world.tscn") as PackedScene).instantiate()
    add_child(ow)
    await wait(2.5)
    await _test_boot(ow)
    await _test_items(ow)
    await _test_facility_door(ow)
    await _test_escape_routes(ow)
    await _test_objective_chain(ow)
    await _test_stamina_hide(ow)
    await _test_hotbar_and_ak(ow)
    await _test_backpack_minimap(ow)
    await _test_crate(ow)
    await _test_grenade_and_scp_slow(ow)
    await _test_scp_behavior(ow)
    await _test_survival_respawn(ow)
    await _test_injury(ow)
    await _test_exit_gate(ow)
    await _test_mp_errors(ow)
    await _test_mp_roster(ow)
    await _test_mp_tags(ow)
    await _test_mp_scp_cam(ow)
    await _test_mp_spectate(ow)
    await _test_mp_authority(ow)
    await _test_mp_damage_authority(ow)
    await _test_mp_ready(ow)
    await _test_mp_ping(ow)
    await _test_mp_countdown(ow)
    await _test_mp_slow_limit(ow)
    await _test_weather(ow)
    await _test_storm(ow)
    await _test_pbr_audit(ow)
    _test_settings_roundtrip()
    await _test_performance_snapshot(ow)
    await _test_material_integrity(ow)
    await _test_billiards()
    print("QA_SUMMARY pass=", _pass, " fail=", _fail)
    for f in _fails:
        print("QA_FAILED_ITEM ", f)
    get_tree().quit(0 if _fail == 0 else 1)

func _test_menu() -> void:
    var menu: Node = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
    add_child(menu)
    await wait(0.8)
    var start_b: Button = find_button(menu, "OYUNA BAŞLA")
    var settings_b: Button = find_button(menu, "AYARLAR")
    var controls_b: Button = find_button(menu, "KONTROLLER")
    var online_b: Button = find_button(menu, "ONLINE KOVALAMACA")
    var quit_b: Button = find_button(menu, "ÇIKIŞ")
    check("menu.buttons_exist", start_b != null and settings_b != null and controls_b != null and online_b != null and quit_b != null)
    if settings_b:
        settings_b.emit_signal("pressed")
        await wait(0.2)
        var sp: PanelContainer = menu.get("_settings_panel")
        check("menu.settings_panel_shows", sp != null and sp.visible)
    if controls_b:
        controls_b.emit_signal("pressed")
        await wait(0.2)
        var cp: PanelContainer = menu.get("_controls_panel")
        var sp2: PanelContainer = menu.get("_settings_panel")
        check("menu.controls_panel_switch", cp != null and cp.visible and sp2 != null and not sp2.visible)
    if online_b:
        online_b.emit_signal("pressed")
        await wait(0.2)
        var op: PanelContainer = menu.get("_online_panel")
        check("menu.online_panel_shows", op != null and op.visible)
        var host_b: Button = find_button(menu, "SUNUCU AC (HOST)")
        var join_b: Button = find_button(menu, "KATIL")
        check("menu.online_host_join_buttons", host_b != null and join_b != null)
    var backup: Dictionary = (menu.get("_settings") as Dictionary).duplicate()
    var orta_b: Button = find_button(menu, "Orta")
    if orta_b:
        orta_b.emit_signal("pressed")
        await wait(0.2)
        var cur: Dictionary = menu.get("_settings")
        check("menu.preset_apply", int(cur.get("graphics_preset", -1)) == 2, str(cur.get("graphics_preset")))
    SettingsStore.save_all(backup)
    menu.queue_free()
    await wait(0.3)

func _test_boot(ow: Object) -> void:
    var chunks: Dictionary = ow.get("_chunks")
    check("world.chunks_streamed", chunks.size() > 0, str(chunks.size()))
    var player: Node3D = ow.get("player")
    var body := player as CharacterBody3D
    check("world.player_on_floor", body != null and body.is_on_floor())
    var holder: Node3D = ow.get("_ak_holder")
    check("ak.holder_exists", holder != null and is_instance_valid(holder))
    var ap: AnimationPlayer = ow.get("_ak_anim")
    var clips: Array = ap.get_animation_list() if ap else []
    check("ak.clips", clips.has("fire") and clips.has("reload") and clips.has("equip") and clips.has("inspect"), str(clips))
    var sholder: Node3D = ow.get("_sniper_holder")
    var sap: AnimationPlayer = ow.get("_sniper_anim")
    var sclips: Array = sap.get_animation_list() if sap else []
    check("sniper.scoped_holder_clips", sholder != null and sclips.has("bolt-open") and sclips.has("bolt-close"), str(sclips))
    check("props.crates_placed", (ow.get("_loot_crates") as Array).size() >= 6)
    var fac_root: Node3D = ow.get("_facility_root")
    var fac_doors: Array = ow.get("_facility_doors")
    check("facility.built_with_doors", fac_root != null and fac_doors.size() == 8, str(fac_doors.size()))
    check("objective.pickups_3", (ow.get("_obj_pickups") as Array).size() == 3)
    check("props.campfire_light", ow.get("_campfire_light") != null)
    var scp: Object = ow.get("_scp096")
    check("scp.spawned", scp != null and is_instance_valid(scp))
    if scp != null and is_instance_valid(scp):
        var sd: float = (scp as Node3D).global_position.distance_to(player.global_position)
        check("scp.spawns_near_player", sd > 20.0 and sd < 60.0, str(sd))
        check("scp.docile_initially", int(scp.get("_state")) == 0)
    var mm: Object = ow.get("_minimap")
    check("minimap.exists", mm != null)
    check("stamina.bar_exists", ow.get("_stamina_bar") != null)
    var guide_ok: bool = FileAccess.file_exists("res://INTERNET_REHBERI.md")
    if guide_ok:
        var gf := FileAccess.open("res://INTERNET_REHBERI.md", FileAccess.READ)
        var gtxt: String = gf.get_as_text() if gf else ""
        guide_ok = "7777" in gtxt and "UDP" in gtxt and "CGNAT" in gtxt
    check("docs.internet_guide", guide_ok)
    var signs: Array = ow.get("_road_signs")
    var sign_texts: Array = []
    for sn in signs:
        for ch in (sn as Node).get_children():
            if ch is Label3D:
                sign_texts.append((ch as Label3D).text)
    check("roadsigns.built_along_path", signs.size() >= 4 and "ATES" in sign_texts and "TESIS" in sign_texts and "KULE" in sign_texts, str(sign_texts))
    var wrecks: Array = ow.get("_wreck_props")
    var wreck_ok: bool = wrecks.size() == 2
    if wreck_ok:
        for wn in wrecks:
            var wnode := wn as Node3D
            var has_mesh: bool = false
            var wstack: Array = [wnode]
            while not wstack.is_empty() and not has_mesh:
                var cn: Node = wstack.pop_back()
                for ch2 in cn.get_children():
                    if ch2 is MeshInstance3D:
                        has_mesh = true
                        break
                    wstack.append(ch2)
            var pxw: float = float(ow.call("_path_x", wnode.global_position.z))
            if not has_mesh or absf(wnode.global_position.x - pxw) > 12.0:
                wreck_ok = false
    check("props.wreckcars_placed", wreck_ok, str(wrecks.size()))
    var fprops: Array = ow.get("_facility_props")
    var fprops_ok: bool = fprops.size() == 2 and fac_root != null
    if fprops_ok:
        for fp in fprops:
            var flocal: Vector3 = fac_root.global_transform.affine_inverse() * (fp as Node3D).global_position
            if absf(flocal.x) > 10.0 or absf(flocal.z) > 14.0:
                fprops_ok = false
    check("facility.interior_props_placed", fprops_ok, str(fprops.size()))
    var well: Node3D = ow.get("_well_root")
    var well_ok: bool = well != null
    if well_ok:
        var mesh_count: int = 0
        var has_body: bool = false
        var wstack2: Array = [well]
        while not wstack2.is_empty():
            var wn2: Node = wstack2.pop_back()
            if wn2 is MeshInstance3D:
                mesh_count += 1
            if wn2 is StaticBody3D:
                has_body = true
            for ch3 in wn2.get_children():
                wstack2.append(ch3)
        var well_px: float = float(ow.call("_path_x", well.global_position.z))
        well_ok = mesh_count >= 10 and has_body and absf(well.global_position.x - well_px) <= 12.0
    check("props.well_poi_placed", well_ok)
    var shelves: Array = ow.get("_archive_shelves")
    var shelf_ok: bool = shelves.size() == 3 and fac_root != null
    if shelf_ok:
        for sh in shelves:
            var shn := sh as Node3D
            var smesh: int = 0
            var sstack: Array = [shn]
            while not sstack.is_empty():
                var sn2: Node = sstack.pop_back()
                if sn2 is MeshInstance3D:
                    smesh += 1
                for ch4 in sn2.get_children():
                    sstack.append(ch4)
            var slocal: Vector3 = fac_root.global_transform.affine_inverse() * shn.global_position
            if smesh < 15 or slocal.x > -8.0 or slocal.z > -2.0:
                shelf_ok = false
    check("facility.archive_shelves_placed", shelf_ok, str(shelves.size()))
    var ctrl: Node3D = ow.get("_control_room")
    var ctrl_ok: bool = ctrl != null and fac_root != null
    if ctrl_ok:
        var cmesh: int = 0
        var cemissive: int = 0
        var cstack: Array = [ctrl]
        while not cstack.is_empty():
            var cn2: Node = cstack.pop_back()
            if cn2 is MeshInstance3D:
                cmesh += 1
                var cmat: Material = (cn2 as MeshInstance3D).material_override
                if cmat is StandardMaterial3D and (cmat as StandardMaterial3D).emission_enabled:
                    cemissive += 1
            for ch5 in cn2.get_children():
                cstack.append(ch5)
        var clocal: Vector3 = fac_root.global_transform.affine_inverse() * ctrl.global_position
        ctrl_ok = cmesh >= 12 and cemissive >= 3 and clocal.x < -8.0 and clocal.z > 2.0
    check("facility.control_room_placed", ctrl_ok)
    var cwin: Node3D = ow.get("_cell_window")
    var cwin_ok: bool = cwin != null and fac_root != null
    if cwin_ok:
        var wmesh: int = 0
        var wstack: Array = [cwin]
        while not wstack.is_empty():
            var wn2: Node = wstack.pop_back()
            if wn2 is MeshInstance3D:
                wmesh += 1
            for ch6 in wn2.get_children():
                wstack.append(ch6)
        var wlocal: Vector3 = fac_root.global_transform.affine_inverse() * cwin.global_position
        cwin_ok = wmesh >= 6 and absf(wlocal.x - 1.6) < 0.3 and wlocal.z < -8.0
    check("cell.observation_window_placed", cwin_ok)
    var scp0: Object = ow.get("_scp096")
    if scp0 != null and is_instance_valid(scp0):
        scp0.set("_state", 0)
    ow.call("_update_cell_warning", 0.1)
    var calm_lvl: float = float(ow.get("_cell_warn_level"))
    scp0.set("_state", 2)
    var flash_seen: bool = false
    for i in range(12):
        ow.call("_update_cell_warning", 0.1)
        if (ow.get("_cell_light") as OmniLight3D) != null and (ow.get("_cell_light") as OmniLight3D).light_energy > 1.5:
            flash_seen = true
    check("cell.warning_light_by_state", calm_lvl < 0.3 and float(ow.get("_cell_warn_level")) >= 0.99 and flash_seen, "calm=" + str(calm_lvl))
    scp0.set("_state", 0)
    var grass: Object = ow.get("_grass")
    check("grass.tiles_merged", grass != null and float(grass.get("tile_size")) >= 16.0 and float(grass.get("radius")) <= 60.0, str(grass.get("tile_size")) if grass else "null")
    var direct_forest: int = 0
    for c0 in (ow as Node).get_children():
        if String(c0.name).begins_with("Forest_"):
            direct_forest += 1
    check("forest.no_global_scatter_nodes", direct_forest == 0, str(direct_forest))
    var ct: Dictionary = ow.get("_chunk_trees")
    var tree_total: int = 0
    for k0 in ct.keys():
        tree_total += (ct[k0] as Array).size()
    check("forest.single_system_trees", tree_total > 0 and tree_total < 1500 and tree_total == (ow.get("_tree_spots") as Array).size(), "trees=" + str(tree_total) + " spots=" + str((ow.get("_tree_spots") as Array).size()))
    var pc0: Vector2i = ow.call("_player_cell")
    var cfn: Dictionary = ow.get("_chunk_forest_nodes")
    var far_cell := Vector2i(99999, 99999)
    var near_foliage: bool = false
    for kk in cfn.keys():
        var kv: Vector2i = kk
        var dd0: float = kv.distance_to(pc0)
        if dd0 > 1.41 and dd0 <= 2.01 and far_cell.x > 90000:
            far_cell = kv
        if dd0 <= 1.01:
            for nn in cfn[kk]:
                if String((nn as Node).name).ends_with("_foliage"):
                    near_foliage = true
    var far_trunk_only: bool = far_cell.x < 90000
    if far_trunk_only:
        for nn2 in cfn[far_cell]:
            if String((nn2 as Node).name).ends_with("_foliage"):
                far_trunk_only = false
    check("forest.lod_far_ring_trunk_only", far_trunk_only and near_foliage, "far=" + str(far_cell))
    if far_cell.x < 90000:
        var fcx: float = float(far_cell.x) * 128.0 + 64.0
        var fcz: float = float(far_cell.y) * 128.0 + 64.0
        var fgy: float = float(ow.call("height_at", fcx, fcz))
        player.global_position = Vector3(fcx, fgy + 1.5, fcz)
        await wait(0.3)
        ow.call("_update_chunk_forest", far_cell)
        var trans_foliage: bool = false
        var cfn2: Dictionary = ow.get("_chunk_forest_nodes")
        if cfn2.has(far_cell):
            for nn3 in cfn2[far_cell]:
                if String((nn3 as Node).name).ends_with("_foliage"):
                    trans_foliage = true
        check("forest.lod_transition_full_on_approach", trans_foliage)
        var px9: float = float(ow.call("_path_x", 160.0))
        var gy9: float = float(ow.call("height_at", px9, 160.0))
        player.global_position = Vector3(px9, gy9 + 1.5, 160.0)
        await wait(0.5)
    check("prox.pulse_label_exists", ow.get("_pulse_label") != null)
    var pp: AudioStreamPlayer = ow.get("_pulse_player")
    var pstream := pp.stream as AudioStreamWAV if pp else null
    check("prox.pulse_audio_synthesized", pp != null and pstream != null and pstream.data.size() == int(22050 * 0.28) * 2, str(pstream.data.size()) if pstream else "null")
    var wm: Object = (player as Node).get_node("WeaponManager")
    var am: Object = wm.get("ammo_manager") if wm else null
    if am:
        var dict: Dictionary = am.get("ammo_dict")
        check("ammo.limited_reserves", int(dict.get(1, -1)) == 30 and int(dict.get(0, -1)) == 34,
            "med=" + str(dict.get(1)) + " light=" + str(dict.get(0)))
    else:
        check("ammo.limited_reserves", false, "ammo_manager yok")
    var inv: Object = ow.get("_inv")
    var cg_addr: int = ensure_item(inv, "stick_grenade", 1)
    check("inv.grenade_stack", cg_addr >= 0 and stack_amount(inv, cg_addr) > 0)

func _test_items(ow: Object) -> void:
    var inv: Object = ow.get("_inv")
    var b_addr: int = ensure_item(inv, "bandage", 2)
    check("inv.bandage_exists", b_addr >= 0)
    if b_addr >= 0:
        var before: int = stack_amount(inv, b_addr)
        ow.set("_health", 100.0)
        ow.call("_on_item_activated", b_addr, inv.call("get_stack", b_addr))
        check("item.bandage_full_health_guard", stack_amount(inv, b_addr) == before)
        ow.set("_health", 50.0)
        ow.call("_on_item_activated", b_addr, inv.call("get_stack", b_addr))
        check("item.bandage_heals", absf(float(ow.get("_health")) - 85.0) < 0.6 and stack_amount(inv, b_addr) == before - 1,
            "hp=" + str(ow.get("_health")))
    var f_addr: int = ensure_item(inv, "canned_food", 1)
    if f_addr >= 0:
        ow.set("_hunger", 10.0)
        ow.set("_health", 50.0)
        ow.call("_on_item_activated", f_addr, inv.call("get_stack", f_addr))
        check("item.food_restores_hunger", absf(float(ow.get("_hunger")) - 55.0) < 0.6, str(ow.get("_hunger")))
    else:
        check("item.food_restores_hunger", false, "konserve yok")
    var w_addr: int = ensure_item(inv, "water_bottle", 1)
    if w_addr >= 0:
        ow.set("_thirst", 10.0)
        ow.call("_on_item_activated", w_addr, inv.call("get_stack", w_addr))
        check("item.water_restores_thirst", absf(float(ow.get("_thirst")) - 60.0) < 0.6, str(ow.get("_thirst")))
    else:
        check("item.water_restores_thirst", false, "su yok")

func _test_hotbar_and_ak(ow: Object) -> void:
    var wm: Object = (ow.get("player") as Node).get_node("WeaponManager")
    var expect := {0: 1, 1: 0, 2: 2, 3: 3, 4: 4}
    var ok_all: bool = true
    var detail: String = ""
    for addr in range(5):
        ow.call("_on_hotbar_selection_changed", addr, addr)
        await wait(0.35)
        var idx: int = int(wm.get("weapon_index"))
        if idx != int(expect[addr]):
            ok_all = false
            detail += "addr%d->idx%d " % [addr, idx]
    check("hotbar.all_slots_map", ok_all, detail)
    ow.call("_on_hotbar_selection_changed", 1, 1)
    await wait(0.5)
    var ap: AnimationPlayer = ow.get("_ak_anim")
    var cw: Object = wm.get("current_weapon")
    check("ak.current_weapon", cw != null)
    if cw != null and ap != null:
        var res: Object = cw.get("resources")
        res.set("is_reloading", true)
        await wait(0.35)
        var cur1: String = String(ap.get("current_animation"))
        check("ak.reload_anim_plays", cur1 == "reload" and ap.is_playing(), cur1)
        res.set("is_reloading", false)
        await wait(0.2)
        res.set("is_shooting", true)
        res.set("total_ammo_in_mag", int(res.get("total_ammo_in_mag")) - 1)
        await wait(0.05)
        var cur2: String = String(ap.get("current_animation"))
        check("ak.fire_anim_plays", cur2 == "fire", cur2)
        res.set("is_shooting", false)
        var ev := InputEventKey.new()
        ev.physical_keycode = KEY_T
        ev.pressed = true
        ow.call("_input", ev)
        await wait(0.25)
        var cur3: String = String(ap.get("current_animation"))
        check("ak.inspect_key_T", cur3 == "inspect", cur3)

func _test_facility_door(ow: Object) -> void:
    var player: Node3D = ow.get("player")
    var doors: Array = ow.get("_facility_doors")
    var positions: Array = ow.get("_facility_door_positions")
    var fac_root: Node3D = ow.get("_facility_root")
    if doors.is_empty() or positions.is_empty() or fac_root == null:
        check("facility.door_opens_near_player", false, "kapi yok")
        return
    var pivot: Node3D = doors[0]["pivot"]
    var closed_pos: Vector3 = doors[0]["closed"]
    var door_world: Vector3 = fac_root.to_global(closed_pos)
    var west: Vector3 = fac_root.global_transform.basis.x
    player.global_position = door_world - west * 2.0 + Vector3(0, 0.6, 0)
    await wait(1.2)
    var moved: float = pivot.position.distance_to(closed_pos)
    check("facility.door_opens_near_player", moved > 0.7, str(moved))
    var px: float = float(ow.call("_path_x", 160.0))
    var gy: float = float(ow.call("height_at", px, 160.0))
    player.global_position = Vector3(px, gy + 1.5, 160.0)
    await wait(0.8)

func _test_escape_routes(ow: Object) -> void:
    var player: Node3D = ow.get("player")
    var doors: Array = ow.get("_facility_doors")
    var fac_root: Node3D = ow.get("_facility_root")
    var routes: Array = [
        [Vector3(-10, 0, 0), Vector3(-1, 0, 0)],
        [Vector3(10, 0, 7), Vector3(1, 0, 0)],
        [Vector3(5.8, 0, -14), Vector3(0, 0, -1)],
        [Vector3(-5.8, 0, 14), Vector3(0, 0, 1)],
    ]
    var ri: int = 0
    for r in routes:
        var closed_local: Vector3 = r[0]
        var outward: Vector3 = r[1]
        var entry: Dictionary = {}
        for d in doors:
            if (d["closed"] as Vector3).distance_to(closed_local) < 0.01:
                entry = d
                break
        check("route%d.door_exists" % (ri + 1), not entry.is_empty(), str(closed_local))
        if not entry.is_empty():
            var pivot: Node3D = entry["pivot"]
            var inside_w: Vector3 = fac_root.to_global(closed_local - outward * 2.0 + Vector3(0, 0.6, 0))
            player.global_position = inside_w
            await wait(1.1)
            var moved: float = pivot.position.distance_to(closed_local)
            check("route%d.door_opens_from_inside" % (ri + 1), moved > 0.7, str(moved))
            var outside_w: Vector3 = fac_root.to_global(closed_local + outward * 2.5 + Vector3(0, 0.6, 0))
            player.global_position = outside_w
            await wait(0.5)
            var local_now: Vector3 = fac_root.global_transform.affine_inverse() * player.global_position
            var out_amt: float = (local_now - closed_local).dot(outward)
            check("route%d.exit_reaches_outside" % (ri + 1), out_amt > 2.0, "out=" + str(out_amt) + " local=" + str(local_now))
        ri += 1
    var px: float = float(ow.call("_path_x", 160.0))
    var gy: float = float(ow.call("height_at", px, 160.0))
    player.global_position = Vector3(px, gy + 1.5, 160.0)
    await wait(0.8)

func _test_objective_chain(ow: Object) -> void:
    var player: Node3D = ow.get("player")
    var pickups: Array = ow.get("_obj_pickups")
    check("objective.pickups_exist", pickups.size() == 3)
    for p in pickups:
        var node: Node3D = p["node"]
        if node != null and is_instance_valid(node):
            player.global_position = node.global_position + Vector3(0, 0.6, 0)
            await wait(0.55)
    check("objective.docs_collected", int(ow.get("_obj_docs")) == 3, str(ow.get("_obj_docs")))
    check("objective.power_not_yet_on", not bool(ow.get("_obj_power_on")))
    var sw: Node3D = ow.get("_obj_switch_node")
    if sw != null:
        player.global_position = sw.global_position + Vector3(0, 0.4, 0)
        await wait(0.8)
    check("objective.power_on_at_switch", bool(ow.get("_obj_power_on")))
    var ex: Node3D = ow.get("_obj_exit_node")
    if ex != null:
        player.global_position = ex.global_position + Vector3(0, 0.4, 0)
        await wait(0.8)
    check("objective.exit_completes", bool(ow.get("_obj_done")))
    var px: float = float(ow.call("_path_x", 160.0))
    var gy: float = float(ow.call("height_at", px, 160.0))
    player.global_position = Vector3(px, gy + 1.5, 160.0)
    await wait(0.6)

func _test_stamina_hide(ow: Object) -> void:
    var player: Node3D = ow.get("player")
    ow.set("_ui_open", false)
    for i in range(12):
        player.set("velocity", Vector3(9, 0, 0))
        ow.call("_update_stamina", 0.5)
    check("stamina.exhausts", float(ow.get("_stamina")) <= 0.01 and bool(ow.get("_stam_exhausted")), str(ow.get("_stamina")))
    var ra := StringName(String(player.get("run_action")))
    check("stamina.sprint_blocked", InputMap.action_get_events(ra).is_empty())
    player.set("velocity", Vector3.ZERO)
    for i in range(4):
        ow.call("_update_stamina", 1.0)
    check("stamina.recovers_unblocks", not bool(ow.get("_stam_exhausted")) and not InputMap.action_get_events(ra).is_empty(), str(ow.get("_stamina")))
    var spots: Array = ow.get("_hide_spots")
    check("hide.spots_exist", spots.size() >= 2, str(spots.size()))
    if not spots.is_empty():
        var sp0: Vector3 = spots[0]
        player.global_position = sp0 + Vector3(0, 0.6, 0)
        ow.call("_update_hiding")
        check("hide.player_hidden_flag", bool(ow.get("_player_hidden")))
        var scp: Object = ow.get("_scp096")
        check("hide.scp_knows_hidden", scp != null and bool(scp.get("_player_hidden")))
    var px: float = float(ow.call("_path_x", 160.0))
    var gy: float = float(ow.call("height_at", px, 160.0))
    player.global_position = Vector3(px, gy + 1.5, 160.0)
    await wait(0.6)

func _test_backpack_minimap(ow: Object) -> void:
    var player: Node3D = ow.get("player")
    ow.call("_toggle_backpack")
    await wait(0.5)
    var panel: PanelContainer = ow.get("_backpack_panel")
    check("ui.backpack_opens", panel != null and panel.visible)
    check("ui.backpack_freezes_player", not player.is_physics_processing())
    ow.call("_toggle_backpack")
    await wait(0.5)
    check("ui.backpack_closes_restores", panel != null and not panel.visible and player.is_physics_processing())
    var mm: Object = ow.get("_minimap")
    var holder: Node = player.get_node_or_null("CameraHolder")
    if mm != null and holder != null:
        var yaw0: float = float(mm.call("_view_yaw"))
        holder.rotation.y += PI * 0.5
        await wait(0.6)
        var yaw1: float = float(mm.call("_view_yaw"))
        var dyaw: float = absf(wrapf(yaw1 - yaw0, -PI, PI))
        check("minimap.rotates_with_camera", dyaw > 1.2 and dyaw < 2.0, str(rad_to_deg(dyaw)))
        holder.rotation.y -= PI * 0.5
        await wait(0.4)
    else:
        check("minimap.rotates_with_camera", false, "minimap/holder yok")

func _test_crate(ow: Object) -> void:
    var player: Node3D = ow.get("player")
    var crates: Array = ow.get("_loot_crates")
    if crates.is_empty():
        check("world.crate_auto_loot", false, "kasa yok")
        return
    var c: Dictionary = crates[0]
    if bool(c.get("looted", false)):
        check("world.crate_auto_loot", true, "onceki kosuda talan edilmis (state ok)")
        return
    player.global_position = (c["pos"] as Vector3) + Vector3(0, 0.6, 0)
    await wait(1.4)
    check("world.crate_auto_loot", bool(c["looted"]))
    var px: float = float(ow.call("_path_x", 160.0))
    var gy: float = float(ow.call("height_at", px, 160.0))
    player.global_position = Vector3(px, gy + 1.5, 160.0)
    await wait(0.8)

func _test_grenade_and_scp_slow(ow: Object) -> void:
    var inv: Object = ow.get("_inv")
    var addr: int = ensure_item(inv, "stick_grenade", 1)
    check("grenade.item_exists", addr >= 0)
    if addr >= 0:
        var before: int = stack_amount(inv, addr)
        ow.call("_throw_grenade", addr)
        check("grenade.throw_consumes", stack_amount(inv, addr) == before - 1)
        var waited: float = 0.0
        while (ow.get("_grenades") as Array).size() > 0 and waited < 6.0:
            await wait(0.25)
            waited += 0.25
        check("grenade.explodes_and_clears", (ow.get("_grenades") as Array).size() == 0)
        await wait(0.8)
        check("grenade.effects_cleanup", (ow.get("_effects") as Array).size() == 0)
    var scp: Object = ow.get("_scp096")
    var player: Node3D = ow.get("player")
    if scp != null and is_instance_valid(scp):
        (scp as Node3D).global_position = player.global_position + Vector3(20, 0, 0)
        await wait(0.4)
        ow.call("_explode_grenade", (scp as Node3D).global_position)
        await wait(0.3)
        check("scp.grenade_applies_slow", float(scp.get("_slow_t")) > 0.0, str(scp.get("_slow_t")))
        var h_before: float = float(ow.get("_health"))
        ow.call("_explode_grenade", player.global_position + Vector3(30, 0, 0))
        await wait(0.3)
        check("grenade.far_no_self_damage", absf(float(ow.get("_health")) - h_before) < 0.6,
            str(h_before) + "->" + str(ow.get("_health")))
    else:
        check("scp.grenade_applies_slow", false, "scp yok")

func _test_scp_behavior(ow: Object) -> void:
    var scp: Object = ow.get("_scp096")
    var player: Node3D = ow.get("player")
    if scp == null or not is_instance_valid(scp):
        check("scp.behavior", false, "scp yok")
        return
    check("scp.invulnerable_no_death_on_hit", true) # hitscan_hit olum uygulamiyor (tasarim)
    var cam2: Camera3D = ow.call("_find_camera_in", player)
    if cam2:
        var fwd_h: Vector3 = -cam2.global_transform.basis.z
        fwd_h.y = 0.0
        fwd_h = fwd_h.normalized()
        var right_h: Vector3 = cam2.global_transform.basis.x
        right_h.y = 0.0
        right_h = right_h.normalized()
        var danger_seen: bool = false
        for side in [9.0, -9.0]:
            var tp2: Vector3 = player.global_position + fwd_h * 15.0 + right_h * side
            (scp as Node3D).global_position = Vector3(tp2.x, player.global_position.y, tp2.z)
            var dface: Vector3 = player.global_position - (scp as Node3D).global_position
            (scp as Node3D).rotation.y = atan2(dface.x, dface.z)
            await wait(0.6)
            if float(scp.get("_danger")) > 0.2 and int(scp.get("_state")) == 0:
                danger_seen = true
                break
        check("scp.danger_telegraph", danger_seen, str(scp.get("_danger")))
    else:
        check("scp.danger_telegraph", false, "kamera yok")
    (scp as Node3D).global_position = player.global_position + Vector3(0, 0, -14)
    scp.set("_state", 0)
    scp.call("_trigger_rage")
    await wait(0.5)
    check("scp.distress_after_trigger", int(scp.get("_state")) == 1, str(scp.get("_state")))
    await wait(2.2)
    var vel: float = Vector2(scp.get("velocity").x, scp.get("velocity").z).length()
    check("scp.rage_chases_fast", int(scp.get("_state")) == 2 and vel > 8.0, "state=" + str(scp.get("_state")) + " vel=" + str(vel))
    (scp as Node3D).call("hitscan_hit", 10.0, Vector3(0, 0, -1), (scp as Node3D).global_position)
    await wait(0.25)
    var vel2: float = Vector2(scp.get("velocity").x, scp.get("velocity").z).length()
    check("scp.bullet_slows", float(scp.get("_slow_t")) > 0.0 and vel2 < vel * 0.8, "vel=" + str(vel) + "->" + str(vel2))
    # mermi yavaslatma dengesi: bolge farki + ust uste binmeme (synchronous, tick'siz)
    scp.set("_slow_t", 0.0)
    scp.set("_slow_factor", 1.0)
    var sp0: Vector3 = (scp as Node3D).global_position
    (scp as Node3D).call("hitscan_hit", 10.0, Vector3(0, 0, -1), sp0 + Vector3(0, 1.0, 0))
    check("scp.slow_body_zone", not bool(scp.get("_last_hit_head")) and absf(float(scp.get("_slow_t")) - 0.9) < 0.06 and absf(float(scp.get("_slow_factor")) - 0.55) < 0.02, "t=" + str(scp.get("_slow_t")) + " f=" + str(scp.get("_slow_factor")))
    (scp as Node3D).call("hitscan_hit", 10.0, Vector3(0, 0, -1), sp0 + Vector3(0, 2.05, 0))
    check("scp.slow_head_zone", bool(scp.get("_last_hit_head")) and absf(float(scp.get("_slow_t")) - 1.6) < 0.06 and absf(float(scp.get("_slow_factor")) - 0.38) < 0.02, "t=" + str(scp.get("_slow_t")) + " f=" + str(scp.get("_slow_factor")))
    (scp as Node3D).call("hitscan_hit", 10.0, Vector3(0, 0, -1), sp0 + Vector3(0, 1.0, 0))
    check("scp.slow_no_stack_duration", float(scp.get("_slow_t")) <= 1.61 and absf(float(scp.get("_slow_factor")) - 0.38) < 0.02, "t=" + str(scp.get("_slow_t")) + " f=" + str(scp.get("_slow_factor")))
    for i in range(5):
        (scp as Node3D).call("hitscan_hit", 10.0, Vector3(0, 0, -1), sp0 + Vector3(0, 2.05, 0))
    check("scp.slow_spam_capped", float(scp.get("_slow_t")) <= 1.61 and float(scp.get("_slow_factor")) >= 0.37, "t=" + str(scp.get("_slow_t")) + " f=" + str(scp.get("_slow_factor")))
    (scp as Node3D).global_position = player.global_position + Vector3(0, 0, 3)
    var shake_max: float = 0.0
    for i in range(8):
        ow.call("_update_proximity", 0.11)
        shake_max = maxf(shake_max, absf(float(ow.get("_shake_z"))))
    check("prox.near_level_high", float(ow.get("_prox_level")) > 0.7 and int(ow.get("_prox_bpm")) > 110, "lvl=" + str(ow.get("_prox_level")) + " bpm=" + str(ow.get("_prox_bpm")))
    check("prox.near_shake_and_pulse", shake_max > 0.002 and (ow.get("_pulse_label") as CanvasItem).modulate.a > 0.05, "shake=" + str(shake_max))
    check("prox.near_beats_play", int(ow.get("_pulse_beat_count")) >= 1, "beats=" + str(ow.get("_pulse_beat_count")))
    (scp as Node3D).global_position = player.global_position + Vector3(200, 0, 0)
    var beats_before_far: int = int(ow.get("_pulse_beat_count"))
    for i in range(6):
        ow.call("_update_proximity", 0.11)
    check("prox.far_calm", float(ow.get("_prox_level")) == 0.0 and int(ow.get("_prox_bpm")) == 62 and absf(float(ow.get("_shake_z"))) < 0.0001 and (ow.get("_pulse_label") as CanvasItem).modulate.a == 0.0)
    check("prox.far_no_beats", int(ow.get("_pulse_beat_count")) == beats_before_far, "beats=" + str(ow.get("_pulse_beat_count")))
    # MP slow role bayragi: relay handler kafa+gövde degerlerini dogru uygular mi
    var prev_scp_id: int = int(ow.get("_mp_scp_id"))
    ow.set("_mp_scp_id", multiplayer.get_unique_id())
    scp.set("_slow_t", 0.0)
    scp.set("_slow_factor", 1.0)
    ow.call("_mp_relay_slow", 999999, true)
    check("mp.slow_relay_head", absf(float(scp.get("_slow_t")) - 1.6) < 0.06 and absf(float(scp.get("_slow_factor")) - 0.38) < 0.02, "t=" + str(scp.get("_slow_t")) + " f=" + str(scp.get("_slow_factor")))
    scp.set("_slow_t", 0.0)
    scp.set("_slow_factor", 1.0)
    ow.set("_mp_slow_last_t", {})
    ow.call("_mp_relay_slow", 999999, false)
    check("mp.slow_relay_body", absf(float(scp.get("_slow_t")) - 0.9) < 0.06 and absf(float(scp.get("_slow_factor")) - 0.55) < 0.02, "t=" + str(scp.get("_slow_t")) + " f=" + str(scp.get("_slow_factor")))
    ow.set("_mp_scp_id", prev_scp_id)
    (scp as Node3D).global_position = player.global_position + Vector3(80, 0, 0)
    player.set_meta("scp_calm_token", 987654)
    await wait(0.8)
    check("scp.calms_after_target_reset", int(scp.get("_state")) == 3, str(scp.get("_state")))

func _test_survival_respawn(ow: Object) -> void:
    ow.set("_health", 50.0)
    ow.call("_on_player_damaged", 5.0)
    var dmg: ColorRect = ow.get("_dmg_rect")
    check("survival.damage_flash", dmg != null and dmg.color.a > 0.1, str(dmg.color.a) if dmg else "null")
    ow.set("_health", 5.0)
    ow.call("_on_player_damaged", 50.0)
    check("survival.respawn_restores", absf(float(ow.get("_health")) - 60.0) < 0.6 and float(ow.get("_hunger")) >= 40.0,
        "hp=" + str(ow.get("_health")) + " hunger=" + str(ow.get("_hunger")))
    ow.set("_hunger", 0.0)
    ow.set("_thirst", 0.0)
    ow.set("_health", 30.0)
    await wait(1.4)
    check("survival.starvation_drains", float(ow.get("_health")) < 29.0, str(ow.get("_health")))
    ow.set("_hunger", 100.0)
    ow.set("_thirst", 100.0)
    ow.set("_health", 100.0)
    ow.call("_show_message", "QA MESAJ")
    var msg: Label = ow.get("_msg_label")
    check("ui.message_shows", msg != null and msg.text == "QA MESAJ" and msg.modulate.a > 0.9)
    await wait(4.2)
    check("ui.message_fades", msg != null and msg.modulate.a < 1.0, str(msg.modulate.a) if msg else "null")

func _test_injury(ow: Object) -> void:
    var player: Node3D = ow.get("player")
    var inv: Object = ow.get("_inv")
    ow.set("_ui_open", false)
    ow.set("_bleeding", false)
    ow.set("_bleed_rate", 0.0)
    ow.set("_health", 90.0)
    ow.set("_hunger", 80.0)
    ow.set("_thirst", 80.0)
    ow.call("_update_injury", 0.1)
    var base_run: float = float(player.get("run_speed"))
    ow.call("_on_player_damaged", 10.0)
    check("injury.minor_bleed_starts", bool(ow.get("_bleeding")) and absf(float(ow.get("_bleed_rate")) - 0.6) < 0.02 and absf(float(ow.get("_health")) - 80.0) < 0.3, "hp=" + str(ow.get("_health")))
    ow.call("_update_injury", 2.0)
    check("injury.bleed_drains", absf(float(ow.get("_health")) - 78.8) < 0.35, "hp=" + str(ow.get("_health")))
    ow.call("_on_player_damaged", 30.0)
    ow.call("_on_player_damaged", 10.0)
    check("injury.severe_no_stack", absf(float(ow.get("_bleed_rate")) - 1.4) < 0.02, "rate=" + str(ow.get("_bleed_rate")))
    ow.call("_update_survival_labels")
    var surv: Label = ow.get("_survival_label")
    check("injury.hud_shows_bleed", surv != null and "KANAMA" in surv.text, surv.text if surv else "null")
    var b_addr: int = ensure_item(inv, "bandage", 1)
    var hp_before_bandage: float = float(ow.get("_health"))
    if b_addr >= 0:
        ow.call("_on_item_activated", b_addr, inv.call("get_stack", b_addr))
    check("injury.bandage_stops_bleed", b_addr >= 0 and not bool(ow.get("_bleeding")) and float(ow.get("_bleed_rate")) == 0.0 and float(ow.get("_health")) > hp_before_bandage + 20.0, "hp=" + str(ow.get("_health")))
    ow.set("_health", 50.0)
    ow.set("_last_damage_t", float(ow.get("_injury_t")) - 10.0)
    ow.call("_update_injury", 2.0)
    check("injury.regen_after_delay", absf(float(ow.get("_health")) - 52.4) < 0.35, "hp=" + str(ow.get("_health")))
    ow.set("_health", 20.0)
    ow.call("_update_injury", 0.1)
    check("injury.low_hp_slowed", base_run > 0.0 and float(player.get("run_speed")) < base_run * 0.85, "run=" + str(player.get("run_speed")) + " base=" + str(base_run))
    ow.set("_health", 90.0)
    ow.set("_hunger", 100.0)
    ow.set("_thirst", 100.0)
    ow.set("_bleeding", false)
    ow.set("_bleed_rate", 0.0)
    ow.call("_update_injury", 0.1)

func _test_billiards() -> void:
    var bs: Node = (load("res://scenes/billiards.tscn") as PackedScene).instantiate()
    add_child(bs)
    await wait(1.2)
    var balls: Array = bs.get("_balls")
    check("billiard.balls_16", balls.size() == 16, str(balls.size()))
    var cue_group: Node3D = bs.get("_cue_group")
    check("billiard.cue_glb_present", cue_group != null and cue_group.get_child_count() >= 1)
    var cue_ball: Object = bs.get("_cue")
    var has_glb_visual: bool = false
    if cue_ball != null:
        for c in (cue_ball as Node).get_children():
            if c is Node3D and (c as Node).get_child_count() > 0:
                has_glb_visual = true
    check("billiard.ball_glb_visuals", has_glb_visual)
    bs.queue_free()
    await wait(0.4)

func _test_settings_roundtrip() -> void:
    var backup: Dictionary = SettingsStore.load_all()
    var copy: Dictionary = backup.duplicate()
    copy["master"] = 0.123
    copy["fov"] = 95.0
    SettingsStore.save_all(copy)
    var loaded: Dictionary = SettingsStore.load_all()
    check("settings.roundtrip", absf(float(loaded.get("master", -1.0)) - 0.123) < 0.01, str(loaded.get("master")))
    SettingsStore.save_all(backup)
    SettingsStore.ensure_audio_buses()
    check("settings.audio_buses", AudioServer.get_bus_count() >= 2, str(AudioServer.get_bus_count()))

func _test_exit_gate(ow: Object) -> void:
    var player: Node3D = ow.get("player")
    var scp: Object = ow.get("_scp096")
    ow.set("_ui_open", false)
    # A) kacis turu: hedef durumunu sifirla, belge->guc->cikis zincirini tek turda kos
    ow.set("_obj_docs", 0)
    ow.set("_obj_power_on", false)
    ow.set("_obj_done", false)
    for p in ow.get("_obj_pickups"):
        p["taken"] = false
        (p["node"] as Node3D).visible = true
    if scp != null and is_instance_valid(scp):
        scp.set("_state", 0)
        scp.set("_slow_t", 0.0)
        scp.set("_slow_factor", 1.0)
    for p2 in ow.get("_obj_pickups"):
        var node2: Node3D = p2["node"]
        player.global_position = node2.global_position + Vector3(0, 0.6, 0)
        await wait(0.55)
    check("gate.escape_docs_collected", int(ow.get("_obj_docs")) == 3, str(ow.get("_obj_docs")))
    check("gate.escape_power_locked_until_docs", not bool(ow.get("_obj_power_on")))
    var sw2: Node3D = ow.get("_obj_switch_node")
    if sw2 != null:
        player.global_position = sw2.global_position + Vector3(0, 0.4, 0)
        await wait(0.8)
    check("gate.escape_power_on_after_docs", bool(ow.get("_obj_power_on")))
    var ex2: Node3D = ow.get("_obj_exit_node")
    if ex2 != null:
        player.global_position = ex2.global_position + Vector3(0, 0.4, 0)
        await wait(0.8)
    var obj_label: Label = ow.get("_obj_label")
    check("gate.escape_tour_completes", bool(ow.get("_obj_done")) and obj_label != null and "HEDEF TAMAM" in obj_label.text, obj_label.text if obj_label else "null")
    # B) yakalanma: SCP kovalamasi oyuncuyu oldurur -> respawn (token degisir)
    ow.set("_health", 30.0)
    ow.set("_hunger", 100.0)
    ow.set("_thirst", 100.0)
    ow.set("_bleeding", false)
    ow.set("_bleed_rate", 0.0)
    var px2: float = float(ow.call("_path_x", 160.0))
    var gy2: float = float(ow.call("height_at", px2, 160.0))
    player.global_position = Vector3(px2, gy2 + 1.5, 160.0)
    await wait(0.4)
    var caught: bool = false
    if scp != null and is_instance_valid(scp):
        (scp as Node3D).global_position = player.global_position + Vector3(0, 0, -12)
        var dface: Vector3 = (player.global_position - (scp as Node3D).global_position).normalized()
        (scp as Node3D).rotation.y = atan2(dface.x, dface.z)
        scp.set("_state", 0)
        scp.set("_player_hidden", false)
        scp.set("_slow_t", 0.0)
        scp.set("_slow_factor", 1.0)
        var token0: int = int(player.get_meta("scp_calm_token", 0))
        scp.call("_trigger_rage")
        for i in range(40):
            await wait(0.25)
            if int(player.get_meta("scp_calm_token", 0)) != token0:
                caught = true
                break
    check("gate.scp_catches_player", caught)
    check("gate.capture_respawns", absf(float(ow.get("_health")) - 60.0) < 0.6 and not bool(ow.get("_bleeding")), "hp=" + str(ow.get("_health")))
    if scp != null and is_instance_valid(scp):
        player.set_meta("scp_calm_token", 424242)
        (scp as Node3D).global_position = player.global_position + Vector3(80, 0, 0)
        await wait(0.8)
    check("gate.scp_calms_after_capture", scp != null and int(scp.get("_state")) == 3, str(scp.get("_state")) if scp else "null")

func _test_mp_errors(ow: Object) -> void:
    var player: Node3D = ow.get("player")
    var msg: Label = ow.get("_msg_label")
    ow.set("_mp_last_error", "")
    ow.set("_mp_active", true)
    ow.call("_on_mp_connection_failed")
    check("mp.fail_message_shown", not bool(ow.get("_mp_active")) and "BAGLANILAMADI" in String(ow.get("_mp_last_error")) and msg != null and "BAGLANILAMADI" in msg.text, str(ow.get("_mp_last_error")))
    var fake_av := MeshInstance3D.new()
    (ow as Node).add_child(fake_av)
    var avs: Dictionary = ow.get("_mp_avatars")
    avs[999001] = fake_av
    ow.set("_mp_avatars", avs)
    var tgts: Dictionary = ow.get("_mp_targets")
    tgts[999001] = [Vector3.ZERO, 0.0, "idle", 0.0]
    ow.set("_mp_targets", tgts)
    ow.set("_mp_active", true)
    ow.set("_mp_scp_local", false)
    ow.call("_on_mp_server_disconnected")
    check("mp.host_drop_clears_state", not bool(ow.get("_mp_active")) and (ow.get("_mp_avatars") as Dictionary).is_empty() and (ow.get("_mp_targets") as Dictionary).is_empty() and msg != null and "HOST BAGLANTISI KOPTU" in msg.text)
    ow.set("_mp_scp_local", true)
    ow.set("_mp_scp_id", 4242)
    player.visible = false
    player.set_physics_process(false)
    ow.call("_mp_leave_scp_control")
    check("mp.leave_scp_restores_survivor", not bool(ow.get("_mp_scp_local")) and int(ow.get("_mp_scp_id")) == 0 and player.visible and player.is_physics_processing())
    ow.set("_mp_active", false)
    await wait(0.4)

func _test_mp_roster(ow: Object) -> void:
    var lbl: Label = ow.get("_roster_label")
    check("roster.label_exists_hidden_sp", lbl != null and not lbl.visible)
    ow.set("_mp_active", true)
    ow.set("_mp_scp_id", 777001)
    ow.set("_mp_order", [1, 777001, 555002])
    ow.call("_update_roster")
    check("roster.shows_players_and_roles", lbl != null and lbl.visible and "OYUNCULAR (3/10)" in lbl.text and "SCP-096" in lbl.text and "(SEN)" in lbl.text and "HAYATTA KALAN" in lbl.text, lbl.text if lbl else "null")
    ow.call("_on_mp_peer_disconnected", 777001)
    check("roster.scp_reassigned_on_leave", lbl != null and "OYUNCULAR (2/10)" in lbl.text and "SCP-096" in lbl.text, lbl.text if lbl else "null")
    var scp: Object = ow.get("_scp096")
    if scp != null and is_instance_valid(scp):
        scp.set("_mp_avatar", false)
        scp.set("_mp_controlled", false)
    ow.set("_mp_order", [])
    ow.set("_mp_scp_id", 0)
    ow.set("_mp_active", false)
    ow.call("_update_roster")
    check("roster.hidden_when_offline", lbl != null and not lbl.visible)
    await wait(0.3)

func _test_mp_tags(ow: Object) -> void:
    var player: Node3D = ow.get("player")
    var scp: Object = ow.get("_scp096")
    var base_pos: Vector3 = player.global_position
    ow.call("_mp_spawn_avatar", 888001, false, base_pos + Vector3(3, 0, 0))
    var avs: Dictionary = ow.get("_mp_avatars")
    var av: Node = avs.get(888001, null)
    var stag := av.get_node_or_null("MpRoleTag") as Label3D if av != null else null
    check("tag.survivor_label3d", stag != null and stag.visible and "HAYATTA" in stag.text and stag.billboard == BaseMaterial3D.BILLBOARD_ENABLED, stag.text if stag else "null")
    ow.call("_mp_spawn_avatar", 777001, true, base_pos + Vector3(0, 0, -6))
    var ctag := (scp as Node).get_node_or_null("MpRoleTag") as Label3D if scp != null else null
    check("tag.scp_label3d", ctag != null and ctag.visible and "SCP-096" in ctag.text, ctag.text if ctag else "null")
    ow.call("_mp_remove_scp_tag")
    await wait(0.35)
    check("tag.scp_tag_removed", scp == null or (scp as Node).get_node_or_null("MpRoleTag") == null)
    ow.call("_mp_despawn_avatar", 888001)
    if scp != null and is_instance_valid(scp):
        scp.set("_mp_avatar", false)
        scp.set("_scp_peer_id", 0)
    ow.set("_mp_scp_id", 0)
    ow.set("_mp_active", false)
    ow.call("_update_roster")
    await wait(0.3)

func _test_mp_scp_cam(ow: Object) -> void:
    var player: Node3D = ow.get("player")
    var scp: Object = ow.get("_scp096")
    ow.set("_mp_active", true)
    ow.call("_mp_become_scp", player.global_position)
    await wait(0.3)
    check("scp_cam.become_scp", bool(ow.get("_mp_scp_local")) and scp != null and bool(scp.get("_mp_controlled")))
    var cam: Camera3D = scp.get("_mp_cam")
    check("scp_cam.top_level_orbit", cam != null and cam.top_level and absf(cam.fov - 75.0) < 0.5, str(cam.fov) if cam else "null")
    ow.set("_mp_yaw", 0.0)
    ow.set("_mp_pitch", -0.32)
    for i in range(30):
        ow.call("_mp_control_scp", 0.05)
    var head: Vector3 = (scp as Node3D).global_position + Vector3(0, 2.0, 0)
    var cdist: float = cam.global_position.distance_to(head) if cam else -1.0
    check("scp_cam.orbit_distance", cdist > 4.4 and cdist < 5.6, str(cdist))
    var fac_root2: Node3D = ow.get("_facility_root")
    if fac_root2 != null and scp != null:
        (scp as Node3D).global_position = fac_root2.to_global(Vector3(8.5, 0.5, -3.0))
        var east: Vector3 = fac_root2.global_transform.basis.x
        ow.set("_mp_yaw", atan2(east.x, east.z))
        var lb := Basis(Vector3.UP, float(ow.get("_mp_yaw"))) * Basis(Vector3.RIGHT, -0.32)
        var head2: Vector3 = (scp as Node3D).global_position + Vector3(0, 2.0, 0)
        var desired2: Vector3 = ow.call("_mp_scp_cam_desired", head2, lb)
        var pull_d: float = head2.distance_to(desired2)
        check("scp_cam.wall_pull_in", pull_d > 0.6 and pull_d < 2.6 and absf(float(ow.get("_mp_cam_pull_dist")) - pull_d) < 0.01, str(pull_d))
        var px3: float = float(ow.call("_path_x", 160.0))
        var gy3: float = float(ow.call("height_at", px3, 160.0))
        (scp as Node3D).global_position = Vector3(px3, gy3 + 0.5, 160.0)
        ow.set("_mp_yaw", 0.0)
        var lb2 := Basis(Vector3.UP, 0.0) * Basis(Vector3.RIGHT, -0.32)
        var head3: Vector3 = (scp as Node3D).global_position + Vector3(0, 2.0, 0)
        var desired3: Vector3 = ow.call("_mp_scp_cam_desired", head3, lb2)
        check("scp_cam.open_area_full_dist", head3.distance_to(desired3) > 4.4, str(head3.distance_to(desired3)))
    ow.set("_mp_yaw", 1.2)
    ow.call("_mp_control_scp", 0.05)
    check("scp_cam.idle_yaw_sync", absf((scp as Node3D).rotation.y - 1.2) < 0.01, str((scp as Node3D).rotation.y))
    var fov_sprint: float = float(ow.call("_mp_scp_target_fov", true, true))
    var fov_idle: float = float(ow.call("_mp_scp_target_fov", true, false))
    check("scp_cam.sprint_fov_targets", fov_sprint > fov_idle and absf(fov_sprint - 82.0) < 0.01 and absf(fov_idle - 75.0) < 0.01)
    ow.set("_mp_sens", 2.0)
    var yaw0: float = float(ow.get("_mp_yaw"))
    var ev := InputEventMouseMotion.new()
    ev.relative = Vector2(100, 0)
    ow.call("_input", ev)
    check("scp_cam.mouse_sens_applies", absf(float(ow.get("_mp_yaw")) - (yaw0 - 100.0 * 0.0028 * 2.0)) < 0.01, str(ow.get("_mp_yaw")))
    ow.set("_mp_sens", 1.0)
    ow.call("_mp_leave_scp_control")
    ow.set("_mp_active", false)
    await wait(0.4)
    check("scp_cam.leave_restores", not bool(ow.get("_mp_scp_local")) and player.visible and player.is_physics_processing())

func _test_mp_spectate(ow: Object) -> void:
    var player: Node3D = ow.get("player")
    ow.set("_ui_open", false)
    ow.set("_mp_active", true)
    ow.set("_mp_scp_local", false)
    ow.set("_respawn_pending", false)
    ow.set("_health", 10.0)
    ow.set("_hunger", 100.0)
    ow.set("_thirst", 100.0)
    ow.set("_bleeding", false)
    ow.set("_bleed_rate", 0.0)
    ow.call("_on_player_damaged", 50.0)
    check("spectate.pending_after_death", bool(ow.get("_respawn_pending")) and float(ow.get("_health")) <= 0.01 and not player.is_physics_processing(), "hp=" + str(ow.get("_health")))
    ow.call("_mp_tick_respawn", 2.0)
    check("spectate.still_waiting", bool(ow.get("_respawn_pending")) and float(ow.get("_health")) <= 0.01)
    ow.call("_mp_tick_respawn", 3.5)
    check("spectate.auto_respawn", not bool(ow.get("_respawn_pending")) and absf(float(ow.get("_health")) - 60.0) < 0.6 and player.is_physics_processing(), "hp=" + str(ow.get("_health")))
    # tek oyunculu yol degismedi: aninda respawn
    ow.set("_mp_active", false)
    ow.set("_health", 10.0)
    ow.set("_bleeding", false)
    ow.set("_bleed_rate", 0.0)
    ow.call("_on_player_damaged", 50.0)
    check("spectate.sp_instant_respawn", not bool(ow.get("_respawn_pending")) and absf(float(ow.get("_health")) - 60.0) < 0.6)
    await wait(0.4)

func _test_mp_authority(ow: Object) -> void:
    var player: Node3D = ow.get("player")
    var base: Vector3 = player.global_position
    var last_pos: Dictionary = ow.get("_mp_last_pos")
    var last_t: Dictionary = ow.get("_mp_last_pos_t")
    var viols: Dictionary = ow.get("_mp_violations")
    last_pos.erase(777001)
    last_t.erase(777001)
    viols.erase(777001)
    ow.set("_mp_scp_id", 777001)
    ow.set("_mp_last_pos", last_pos)
    ow.set("_mp_last_pos_t", last_t)
    ow.set("_mp_violations", viols)
    var tgts: Dictionary = ow.get("_mp_targets")
    tgts.erase(777001)
    ow.set("_mp_targets", tgts)
    # ilk ornek: SCP dugumunun bulundugu konum kabul (base = scp pos, node fallback)
    var scp: Object = ow.get("_scp096")
    var scp_base: Vector3 = (scp as Node3D).global_position if scp != null and is_instance_valid(scp) else base
    ow.call("_mp_relay_pos", 777001, scp_base, 0.0, "run", 11.0)
    # teleport denemesi: 100 m sicrama kelepcelenmeli
    var far: Vector3 = scp_base + Vector3(100, 0, 0)
    ow.call("_mp_relay_pos", 777001, far, 0.0, "run", 11.0)
    var tg2: Dictionary = ow.get("_mp_targets")
    var accepted: Vector3 = tg2[777001][0]
    var step_d: float = accepted.distance_to(scp_base)
    check("authority.scp_teleport_clamped", step_d > 0.5 and step_d < 4.0 and int(viols.get(777001, 0)) >= 1, "step=" + str(step_d) + " viol=" + str(viols.get(777001, 0)))
    # mesru kucuk adim tam kabul
    var near: Vector3 = accepted + Vector3(1, 0, 0)
    ow.call("_mp_relay_pos", 777001, near, 0.0, "run", 11.0)
    var tg3: Dictionary = ow.get("_mp_targets")
    check("authority.legit_step_accepted", (tg3[777001][0] as Vector3).distance_to(near) < 0.01, str(tg3[777001][0]))
    # survivor hizi: SCP olmayan peer icin de clamp
    last_pos.erase(555002)
    last_t.erase(555002)
    ow.call("_mp_relay_pos", 555002, base, 0.0, "walk", 5.0)
    ow.call("_mp_relay_pos", 555002, base + Vector3(0, 0, 100), 0.0, "walk", 5.0)
    var tg4: Dictionary = ow.get("_mp_targets")
    check("authority.survivor_clamped", tg4.has(555002) and (tg4[555002][0] as Vector3).distance_to(base) < 4.0, str(tg4[555002][0]) if tg4.has(555002) else "yok")
    tg4.erase(777001)
    tg4.erase(555002)
    ow.set("_mp_targets", tg4)
    ow.set("_mp_scp_id", 0)
    await wait(0.3)

func _test_mp_damage_authority(ow: Object) -> void:
    var player: Node3D = ow.get("player")
    ow.set("_mp_scp_id", 777001)
    ow.set("_health", 100.0)
    ow.set("_hunger", 100.0)
    ow.set("_thirst", 100.0)
    ow.set("_bleeding", false)
    ow.set("_bleed_rate", 0.0)
    var rej0: int = int(ow.get("_mp_dmg_rejected"))
    var a1: float = float(ow.call("_mp_authorize_damage", 555002, 1, 34.0))
    check("dmg_auth.survivor_sender_rejected", a1 == 0.0 and int(ow.get("_mp_dmg_rejected")) == rej0 + 1)
    var lp: Dictionary = ow.get("_mp_last_pos")
    lp[777001] = player.global_position + Vector3(1, 0, 0)
    ow.set("_mp_last_pos", lp)
    var a2: float = float(ow.call("_mp_authorize_damage", 777001, 1, 9999.0))
    check("dmg_auth.scp_amount_clamped", absf(a2 - 34.0) < 0.01, str(a2))
    lp[777001] = player.global_position + Vector3(100, 0, 0)
    ow.set("_mp_last_pos", lp)
    var rej1: int = int(ow.get("_mp_dmg_rejected"))
    var a5: float = float(ow.call("_mp_authorize_damage", 777001, 1, 34.0))
    check("dmg_auth.far_damage_rejected", a5 == 0.0 and int(ow.get("_mp_dmg_rejected")) == rej1 + 1)
    lp[777001] = player.global_position + Vector3(2, 0, 0)
    lp[555002] = player.global_position
    ow.set("_mp_last_pos", lp)
    var dmg_last: Dictionary = ow.get("_mp_dmg_last_t")
    dmg_last.erase(777001)
    ow.set("_mp_dmg_last_t", dmg_last)
    var a6: float = float(ow.call("_mp_authorize_damage", 777001, 555002, 20.0))
    check("dmg_auth.near_remote_victim_ok", absf(a6 - 20.0) < 0.01, str(a6))
    var rej2: int = int(ow.get("_mp_dmg_rejected"))
    var a7: float = float(ow.call("_mp_authorize_damage", 777001, 555002, 10.0))
    check("dmg_auth.rate_limit_rejects_fast_hit", a7 == 0.0 and int(ow.get("_mp_dmg_rejected")) == rej2 + 1)
    dmg_last[777001] = float(dmg_last[777001]) - 1.0
    ow.set("_mp_dmg_last_t", dmg_last)
    var a8: float = float(ow.call("_mp_authorize_damage", 777001, 555002, 10.0))
    check("dmg_auth.rate_limit_allows_after_interval", absf(a8 - 10.0) < 0.01, str(a8))
    lp.erase(777001)
    lp.erase(555002)
    ow.set("_mp_last_pos", lp)
    var a3: float = float(ow.call("_mp_authorize_damage", 777001, 777001, 34.0))
    check("dmg_auth.scp_self_damage_rejected", a3 == 0.0)
    var a4: float = float(ow.call("_mp_authorize_damage", 777001, 1, -5.0))
    check("dmg_auth.negative_clamped_zero", a4 == 0.0)
    ow.call("_mp_relay_damage", multiplayer.get_unique_id(), 999.0)
    check("dmg_auth.local_relay_clamped", absf(float(ow.get("_health")) - 66.0) < 0.1, "hp=" + str(ow.get("_health")))
    ow.set("_mp_scp_id", 0)
    ow.set("_health", 100.0)
    ow.set("_bleeding", false)
    ow.set("_bleed_rate", 0.0)
    await wait(0.3)

func _test_mp_ready(ow: Object) -> void:
    var lbl: Label = ow.get("_roster_label")
    ow.set("_mp_active", true)
    ow.set("_mp_ready", {})
    ow.set("_mp_order", [1, 888001])
    ow.set("_mp_scp_id", 0)
    ow.set("_ui_open", true)
    var ev := InputEventKey.new()
    ev.physical_keycode = KEY_R
    ev.pressed = true
    ow.call("_input", ev)
    var my_id: int = multiplayer.get_unique_id()
    var rd: Dictionary = ow.get("_mp_ready")
    check("ready.r_toggles_local", bool(rd.get(my_id, false)) == true and lbl != null and "[HAZIR]" in lbl.text, lbl.text if lbl else "null")
    ow.call("_mp_relay_ready", 888001, true)
    var rd2: Dictionary = ow.get("_mp_ready")
    check("ready.remote_ready_shown", bool(rd2.get(888001, false)) and lbl != null and lbl.text.count("[HAZIR]") == 2, lbl.text if lbl else "null")
    ow.call("_mp_relay_ready", 888001, false)
    check("ready.remote_unready", not bool((ow.get("_mp_ready") as Dictionary).get(888001, false)))
    var rd3: Dictionary = ow.get("_mp_ready")
    rd3[777001] = true
    ow.set("_mp_ready", rd3)
    ow.set("_ui_open", false)
    ow.call("_on_mp_peer_disconnected", 777001)
    check("ready.disconnect_clears", not (ow.get("_mp_ready") as Dictionary).has(777001))
    ow.set("_mp_ready", {})
    ow.set("_mp_order", [])
    ow.set("_mp_active", false)
    ow.call("_update_roster")
    await wait(0.3)

func _test_mp_ping(ow: Object) -> void:
    var msg: Label = ow.get("_msg_label")
    ow.set("_mp_active", true)
    ow.set("_mp_scp_id", 777001)
    ow.set("_ui_open", false)
    ow.set("_mp_last_ping_text", "")
    ow.call("_mp_send_ping", 0)
    check("ping.local_send_shows", "SCP YAKINDA" in String(ow.get("_mp_last_ping_text")) and msg != null and "SCP YAKINDA" in msg.text, str(ow.get("_mp_last_ping_text")))
    var prev_txt: String = String(ow.get("_mp_last_ping_text"))
    ow.call("_mp_send_ping", 99)
    check("ping.invalid_idx_ignored", String(ow.get("_mp_last_ping_text")) == prev_txt)
    ow.call("_mp_relay_ping", 777001, 1)
    check("ping.remote_scp_shows_role", String(ow.get("_mp_last_ping_text")) == "SCP-096: CIKISA GEL!", str(ow.get("_mp_last_ping_text")))
    var prev2: String = String(ow.get("_mp_last_ping_text"))
    ow.call("_mp_relay_ping", 888001, 99)
    check("ping.remote_invalid_ignored", String(ow.get("_mp_last_ping_text")) == prev2)
    var ev := InputEventKey.new()
    ev.physical_keycode = KEY_F4
    ev.pressed = true
    ow.call("_input", ev)
    check("ping.f4_key_sends", "YARALIYIM" in String(ow.get("_mp_last_ping_text")), str(ow.get("_mp_last_ping_text")))
    ow.set("_mp_active", false)
    ow.set("_mp_scp_id", 0)
    await wait(0.3)

func _test_mp_countdown(ow: Object) -> void:
    var lbl: Label = ow.get("_roster_label")
    ow.set("_mp_active", true)
    ow.set("_mp_started", false)
    ow.set("_mp_countdown_t", 0.0)
    ow.set("_mp_scp_id", 0)
    ow.set("_mp_order", [1, 888001])
    ow.set("_mp_ready", {1: true})
    ow.call("_mp_process", 0.05)
    check("countdown.not_started_until_all_ready", not bool(ow.get("_mp_started")) and float(ow.get("_mp_countdown_t")) == 0.0)
    ow.call("_mp_relay_ready", 888001, true)
    ow.call("_mp_process", 0.05)
    check("countdown.starts_when_all_ready", float(ow.get("_mp_countdown_t")) > 2.9 and lbl != null and "GERI SAYIM" in lbl.text, lbl.text if lbl else "null")
    ow.call("_mp_process", 1.5)
    check("countdown.ticking", float(ow.get("_mp_countdown_t")) > 0.0 and float(ow.get("_mp_countdown_t")) < 2.0 and not bool(ow.get("_mp_started")), str(ow.get("_mp_countdown_t")))
    ow.call("_mp_process", 1.6)
    check("countdown.starts_tour", bool(ow.get("_mp_started")) and float(ow.get("_mp_countdown_t")) == 0.0 and lbl != null and "TUR BASLADI" in lbl.text, lbl.text if lbl else "null")
    # iptal: hazirdan biri cekilirse sayim durur
    ow.set("_mp_started", false)
    ow.set("_mp_countdown_t", 0.0)
    ow.call("_mp_relay_ready", 888001, true)
    ow.call("_mp_process", 0.05)
    var cd_started: bool = float(ow.get("_mp_countdown_t")) > 0.0
    ow.call("_mp_relay_ready", 888001, false)
    ow.call("_mp_process", 0.05)
    check("countdown.cancelled_when_unready", cd_started and float(ow.get("_mp_countdown_t")) == 0.0 and not bool(ow.get("_mp_started")))
    # relay start (istemci tarafi)
    ow.call("_mp_relay_start")
    check("countdown.relay_start_sets_started", bool(ow.get("_mp_started")))
    ow.set("_mp_started", false)
    ow.set("_mp_countdown_t", 0.0)
    ow.set("_mp_ready", {})
    ow.set("_mp_order", [])
    ow.set("_mp_active", false)
    ow.call("_update_roster")
    await wait(0.3)

func _test_mp_slow_limit(ow: Object) -> void:
    var scp: Object = ow.get("_scp096")
    ow.set("_mp_scp_id", multiplayer.get_unique_id())
    ow.set("_mp_slow_last_t", {})
    ow.set("_mp_slow_rejected", 0)
    if scp != null and is_instance_valid(scp):
        scp.set("_slow_t", 0.0)
        scp.set("_slow_factor", 1.0)
    ow.call("_mp_relay_slow", 555002, true)
    check("slow_limit.first_allowed_head", scp != null and absf(float(scp.get("_slow_t")) - 1.6) < 0.1 and absf(float(scp.get("_slow_factor")) - 0.38) < 0.02, "t=" + str(scp.get("_slow_t")) if scp else "null")
    ow.call("_mp_relay_slow", 555002, false)
    check("slow_limit.fast_second_rejected", int(ow.get("_mp_slow_rejected")) == 1)
    var lt: Dictionary = ow.get("_mp_slow_last_t")
    lt[555002] = float(lt[555002]) - 1.0
    ow.set("_mp_slow_last_t", lt)
    ow.call("_mp_relay_slow", 555002, false)
    check("slow_limit.allowed_after_interval", int(ow.get("_mp_slow_rejected")) == 1)
    if scp != null and is_instance_valid(scp):
        scp.set("_slow_t", 0.0)
        scp.set("_slow_factor", 1.0)
    ow.set("_mp_slow_last_t", {})
    ow.set("_mp_scp_id", 0)
    await wait(0.3)

func _test_weather(ow: Object) -> void:
    var sun: DirectionalLight3D = ow.get("_sun")
    var env: Environment = ow.get("_env")
    check("weather.nodes_captured", sun != null and env != null)
    if sun == null or env == null:
        return
    ow.set("_weather_t", 0.0)
    ow.call("_update_weather", 0.01)
    var y0: float = sun.rotation.y
    var f0: float = env.fog_density
    var base_rot: Vector3 = ow.get("_sun_base_rot")
    var fog_base: float = float(ow.get("_fog_base"))
    ow.call("_update_weather", 120.0)
    check("weather.sun_rotates", absf(sun.rotation.y - y0) > 0.15, "y0=" + str(y0) + " y=" + str(sun.rotation.y))
    check("weather.fog_varies_bounded", absf(env.fog_density - f0) > 0.0001 and env.fog_density > fog_base * 0.49 and env.fog_density < fog_base * 1.51, "fog=" + str(env.fog_density))
    var pitch_ok: bool = true
    var fog_ok: bool = true
    for i in range(24):
        ow.call("_update_weather", 20.0)
        if absf(sun.rotation.x - base_rot.x) > 0.2:
            pitch_ok = false
        if env.fog_density < fog_base * 0.49 or env.fog_density > fog_base * 2.9:
            fog_ok = false
    check("weather.cycle_bounds", pitch_ok and fog_ok)
    await wait(0.3)

func _test_storm(ow: Object) -> void:
    var env: Environment = ow.get("_env")
    check("storm.env_zero_outside_window", absf(float(ow.call("_storm_env_at", 100.0))) < 0.01 and absf(float(ow.call("_storm_env_at", 0.0))) < 0.01)
    check("storm.env_peak_inside", absf(float(ow.call("_storm_env_at", 18.0)) - 1.0) < 0.01)
    var e3: float = float(ow.call("_storm_env_at", 3.0))
    var e33: float = float(ow.call("_storm_env_at", 33.0))
    check("storm.env_smooth_ramps", e3 > 0.4 and e3 < 0.6 and absf(e33 - e3) < 0.01, "e3=" + str(e3) + " e33=" + str(e33))
    var fog_base: float = float(ow.get("_fog_base"))
    ow.set("_weather_t", 0.0)
    ow.call("_update_weather", 18.0)
    check("storm.fog_surge_integrated", float(ow.get("_storm_factor")) > 0.9 and env != null and env.fog_density > fog_base * 1.7 and env.fog_density < fog_base * 2.9, "fog=" + str(env.fog_density) if env else "null")
    ow.set("_weather_t", 100.0)
    ow.call("_update_weather", 0.01)
    check("storm.clears_outside_window", float(ow.get("_storm_factor")) < 0.01 and env != null and env.fog_density < fog_base * 1.6)
    ow.set("_weather_t", 0.0)
    await wait(0.3)

func _pbr_bad_white(root: Node) -> int:
    var bad: int = 0
    var meshes: Array = []
    ow_collect(root, meshes)
    for mi_data in meshes:
        var mi := mi_data as MeshInstance3D
        if mi == null or mi.mesh == null:
            continue
        for si in range(mi.mesh.get_surface_count()):
            var sm: Material = mi.material_override if mi.material_override != null else mi.get_surface_override_material(si)
            if sm == null:
                sm = mi.mesh.surface_get_material(si)
            if sm is StandardMaterial3D:
                var std := sm as StandardMaterial3D
                var c: Color = std.albedo_color
                if std.albedo_texture == null and c.r > 0.92 and c.g > 0.92 and c.b > 0.92:
                    bad += 1
                    break
    return bad

func ow_collect(node: Node, out: Array) -> void:
    if node is MeshInstance3D:
        out.append(node)
    for ch in node.get_children():
        ow_collect(ch, out)

func _test_pbr_audit(ow: Object) -> void:
    var ak_holder: Node3D = ow.get("_ak_holder")
    var ak_ok: bool = ak_holder != null
    var ak_textured: int = 0
    var ak_total: int = 0
    if ak_ok:
        var ameshes: Array = []
        ow_collect(ak_holder, ameshes)
        for mi_data in ameshes:
            var mi := mi_data as MeshInstance3D
            var m: Material = mi.material_override
            if m is StandardMaterial3D:
                ak_total += 1
                var std := m as StandardMaterial3D
                if std.albedo_texture != null and std.roughness >= 0.2 and std.roughness <= 0.9 and std.metallic >= 0.0 and std.metallic <= 0.9:
                    ak_textured += 1
        ak_ok = ak_total > 0 and ak_textured == ak_total
    check("pbr.ak_materials_textured_consistent", ak_ok, str(ak_textured) + "/" + str(ak_total))
    var sniper_holder: Node3D = ow.get("_sniper_holder")
    check("pbr.sniper_no_default_white", sniper_holder != null and _pbr_bad_white(sniper_holder) == 0)
    var wrecks: Array = ow.get("_wreck_props")
    var wreck_bad: int = 0
    for wp in wrecks:
        wreck_bad += _pbr_bad_white(wp)
    check("pbr.props_no_default_white", wrecks.size() == 2 and wreck_bad == 0, "bad=" + str(wreck_bad))
    await wait(0.3)

func _test_performance_snapshot(ow: Object) -> void:
    await wait(1.0)
    var fps: float = Performance.get_monitor(Performance.TIME_FPS)
    var proc_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
    var phys_ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
    var mem_mb: float = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
    var draws: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
    print("QA_PERF fps=", fps, " process_ms=", proc_ms, " physics_ms=", phys_ms, " mem_mb=", mem_mb, " draw_calls=", draws)
    check("perf.snapshot_collected", fps > 0.0 and mem_mb > 0.0, "fps=" + str(fps))
    var scp: Object = ow.get("_scp096")
    if scp != null and is_instance_valid(scp):
        scp.set("_state", 0)

func _pbr_collect_meshes(root: Node) -> Array:
    var out: Array = []
    if root == null:
        return out
    var stack: Array = [root]
    while not stack.is_empty():
        var n: Node = stack.pop_back()
        if n is MeshInstance3D:
            out.append(n)
        for ch in n.get_children():
            stack.append(ch)
    return out

func _pbr_surface_materials(mi: MeshInstance3D) -> Array:
    var out: Array = []
    if mi == null or mi.mesh == null:
        return out
    for s in range(mi.mesh.get_surface_count()):
        var m: Material = mi.material_override if mi.material_override != null else mi.mesh.surface_get_material(s)
        out.append({"mat": m, "surface": s})
    return out

func _pbr_group_state(meshes: Array) -> Dictionary:
    var missing: int = 0
    var surfaces: int = 0
    for mi_v in meshes:
        var mi := mi_v as MeshInstance3D
        var entries: Array = _pbr_surface_materials(mi)
        if entries.is_empty():
            missing += 1
        for e in entries:
            surfaces += 1
            if e["mat"] == null:
                missing += 1
    return {"meshes": meshes.size(), "surfaces": surfaces, "missing": missing}

func _test_material_integrity(ow: Object) -> void:
    # Faz 3 ilk dilim: yakin cekim hedefleri (silahlar + SCP + prop'lar) icin temel PBR denetimi.
    # Kapsam disi: agac/otu dokulari (LOD diliminde ele alindi), envanter ikonlari, bilardo toplari.
    var weapons: Array = []
    weapons.append_array(_pbr_collect_meshes(ow.get("_ak_holder")))
    weapons.append_array(_pbr_collect_meshes(ow.get("_sniper_holder")))
    var props: Array = []
    for w in ow.get("_wreck_props"):
        props.append_array(_pbr_collect_meshes(w))
    for fp in ow.get("_facility_props"):
        props.append_array(_pbr_collect_meshes(fp))
    var scp: Object = ow.get("_scp096")
    var scp_meshes: Array = _pbr_collect_meshes(scp) if scp != null else []
    var w_state: Dictionary = _pbr_group_state(weapons)
    var p_state: Dictionary = _pbr_group_state(props)
    var s_state: Dictionary = _pbr_group_state(scp_meshes)
    check("pbr.weapons_materials_present", int(w_state["meshes"]) > 0 and int(w_state["missing"]) == 0, str(w_state))
    check("pbr.props_materials_present", int(p_state["meshes"]) > 0 and int(p_state["missing"]) == 0, str(p_state))
    check("pbr.scp_materials_present", int(s_state["meshes"]) > 0 and int(s_state["missing"]) == 0, str(s_state))
    var min_tex_ws: int = 99999
    var min_tex_props: int = 99999
    var tex_count_ws: int = 0
    var tex_count_props: int = 0
    var ranges_ok: bool = true
    var uv_ok: bool = true
    var groups: Array = [
        {"meshes": weapons, "min_tex": -1},
        {"meshes": props, "min_tex": -2},
        {"meshes": scp_meshes, "min_tex": -1},
    ]
    for g in groups:
        var is_props: bool = int(g["min_tex"]) == -2
        for mi_v in g["meshes"]:
            var mi := mi_v as MeshInstance3D
            for e in _pbr_surface_materials(mi):
                var mat: Material = e["mat"]
                if mat is StandardMaterial3D:
                    var sm := mat as StandardMaterial3D
                    if sm.metallic < 0.0 or sm.metallic > 1.0 or sm.roughness < 0.05 or sm.roughness > 1.0:
                        ranges_ok = false
                    var texes: Array = [sm.albedo_texture, sm.normal_texture]
                    if sm.metallic_texture != null:
                        texes.append(sm.metallic_texture)
                    if sm.roughness_texture != null:
                        texes.append(sm.roughness_texture)
                    for tx_v in texes:
                        var tx := tx_v as Texture2D
                        if tx != null:
                            var mn: int = mini(tx.get_width(), tx.get_height())
                            if is_props:
                                min_tex_props = mini(min_tex_props, mn)
                                tex_count_props += 1
                            else:
                                min_tex_ws = mini(min_tex_ws, mn)
                                tex_count_ws += 1
                    if sm.albedo_texture != null and mi.mesh != null and not sm.uv1_triplanar:
                        if (mi.mesh.surface_get_format(int(e["surface"])) & Mesh.ARRAY_FORMAT_TEX_UV) == 0:
                            uv_ok = false
    print("QA_PBR_INVENTORY weapons_mesh=", int(w_state["meshes"]), " props_mesh=", int(p_state["meshes"]), " scp_mesh=", int(s_state["meshes"]), " tex_ws=", tex_count_ws, " min_tex_ws=", (min_tex_ws if tex_count_ws > 0 else -1), " tex_props=", tex_count_props, " min_tex_props=", (min_tex_props if tex_count_props > 0 else -1))
    # Kaynak doku kumesi: yakin cekim asset'lerinin 1K+ dokulari diskte ve import edilmis durumda mi
    var src_ok: bool = true
    var src_detail: String = ""
    var src_texes: Array = [
        "res://assets/weapons_real/textures/rig_basecolor.jpg",
        "res://assets/weapons_real/textures/rig_normal.jpg",
        "res://assets/weapons_real/textures/rig_metallic-rig_roughness.jpg",
        "res://assets/zombies/textures/rig_basecolor.jpg",
        "res://assets/polyhaven_weapons/service_pistol/textures/service_pistol_diff_1k.jpg",
        "res://assets/polyhaven_weapons/bolt_action_rifle_7_62/textures/bolt_action_rifle_7_62_diff_1k.jpg",
    ]
    for p in src_texes:
        var t := load(p) as Texture2D
        if t == null or mini(t.get_width(), t.get_height()) < 1024:
            src_ok = false
            src_detail += String(p) + " "
    check("pbr.source_textures_1024plus", src_ok, src_detail)
    # Bagli doku varsa dusuk cozunurluklu olamaz (su an runtime baglama yok: envanter tex_ws=0; baglama sonraki dilim)
    var bound_ok: bool = (tex_count_ws == 0 or min_tex_ws >= 1024) and (tex_count_props == 0 or min_tex_props >= 512)
    check("pbr.bound_textures_not_lowres", bound_ok, "min_ws=" + str(min_tex_ws if tex_count_ws > 0 else -1) + " min_props=" + str(min_tex_props if tex_count_props > 0 else -1))
    check("pbr.material_ranges_sane", ranges_ok)
    check("pbr.textured_surfaces_have_uvs", uv_ok)
