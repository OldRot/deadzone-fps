extends Node3D
## 100 km2 (10km x 10km) acik dunya: chunk'li prosedurel arazi akisi
## - Deterministik yukseklik: tepeler + vadiler + daglar (ridged noise)
## - Ana patika: yukseklik duzlesir, toprak rengi olur
## - Chunk'lar oyuncu cevresinde uretilir, uzaktakiler kaldirilir
## - 9 agac turuyle sik orman (spawn bolgesinde yogun), isik huzmeleri, toz parcaciklari

const WORLD_HALF := 5000.0
const CHUNK_SIZE := 128.0
const GRID := 32
const SPACING := CHUNK_SIZE / float(GRID)
const STREAM_RADIUS := 4
const COLLISION_RADIUS := 2
const SAVE_CELL_INTERVAL := 0.6

const TREE_FILES := {
    "Oak": "res://assets/trees/tree_oak.glb",
    "Pine": "res://assets/trees/tree_pine.glb",
    "Spruce": "res://assets/trees/tree_spruce.glb",
    "Beech": "res://assets/trees/tree_beech.glb",
    "Maple": "res://assets/trees/tree_maple.glb",
    "Birch": "res://assets/trees/tree_birch.glb",
    "Linden": "res://assets/trees/tree_linden.glb",
    "Poplar": "res://assets/trees/tree_poplar.glb",
    "Alder": "res://assets/trees/tree_alder.glb",
}
const TREE_WEIGHTS := [
    ["Oak", 0.20], ["Pine", 0.16], ["Spruce", 0.11], ["Beech", 0.14], ["Maple", 0.10],
    ["Birch", 0.09], ["Linden", 0.08], ["Poplar", 0.06], ["Alder", 0.06],
]
const BARK_COLORS := {
    "Oak": Color(0.36, 0.24, 0.15), "Pine": Color(0.45, 0.24, 0.12), "Spruce": Color(0.28, 0.22, 0.17),
    "Beech": Color(0.58, 0.56, 0.52), "Maple": Color(0.32, 0.21, 0.14), "Birch": Color(0.88, 0.86, 0.81),
    "Linden": Color(0.4, 0.28, 0.18), "Poplar": Color(0.5, 0.45, 0.38), "Alder": Color(0.26, 0.18, 0.13),
}
const PATH_POINTS := [
    Vector2(0.0, 3200.0), Vector2(70.0, 2200.0), Vector2(-80.0, 1300.0), Vector2(50.0, 500.0),
    Vector2(-60.0, -300.0), Vector2(80.0, -1100.0), Vector2(-40.0, -2000.0), Vector2(30.0, -3000.0),
    Vector2(-30.0, -4200.0),
]

var _n_base: FastNoiseLite
var _n_detail: FastNoiseLite
var _n_mask: FastNoiseLite
var _n_ridge: FastNoiseLite
var _n_forest: FastNoiseLite
var _terrain_mat: StandardMaterial3D
var _noise_tex: NoiseTexture2D
var _tree_scenes := {}
var _bark_mats := {}
var _chunks := {}
var _chunk_meshes := {}
var _collisions := {}
var _species_mesh_cache := {}
var _chunk_forest_nodes := {}
var _chunk_forest_full := {}
var _chunk_trees := {}
var _chunk_forest_collision := {}
var _queue: Array = []
var _queued := {}
var _stream_timer := 0.0
var _rng := RandomNumberGenerator.new()
var _ak_holder: Node3D = null
var _ak_anim: AnimationPlayer = null
var _ak_prev_shooting := false
var _ak_prev_reloading := false
var _ak_prev_ammo := -1
var _sniper_holder: Node3D = null
var _sniper_anim: AnimationPlayer = null
var _sniper_prev_ammo := -1
var _sniper_bolt_t := -1.0

func _ak_play_equip() -> void:
    if _ak_anim and _ak_anim.has_animation("equip"):
        _ak_anim.play("equip")

@onready var player: Node3D = $Player

func _ready() -> void:
    _rng.seed = 2026
    _make_noises()
    _make_materials()
    _load_trees()
    # ilk bolge senkron uretilir (spawn cevresinde yuruyebilmek icin)
    var pc := _player_cell()
    for cell in _cells_in_radius(pc, 3):
        _make_chunk(cell)
    _place_player()
    _place_shooting_range()
    _limit_ammo_reserves()
    _place_blender_props()
    _build_road_signs()
    _build_well_poi()
    _setup_weather()
    _build_containment_facility()
    _build_hiding_spots()
    _spawn_scp096()
    _add_weapon_attachments()
    _swap_realistic_weapons()
    _upgrade_weapon_materials()
    _update_desired()
    _scatter_undergrowth()
    _scatter_polyhaven_props()
    _setup_open_grass()
    _setup_inventory()
    _mp_setup()
    _setup_wind()
    _setup_pulse_audio()
    _add_light_shafts_and_dust()
    _update_desired()
    get_tree().create_timer(0.8).timeout.connect(_apply_saved_settings)
    if OS.get_cmdline_user_args().has("--grenade-test"):
        _grenade_test()
    if OS.get_cmdline_user_args().has("--world-shot"):
        _take_screenshot()
    if OS.get_cmdline_user_args().has("--bag-shot"):
        _take_bag_screenshot()

func _make_noises() -> void:
    _n_base = FastNoiseLite.new()
    _n_base.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
    _n_base.seed = 101
    _n_base.frequency = 1.0
    _n_base.fractal_type = FastNoiseLite.FRACTAL_FBM
    _n_base.fractal_octaves = 4
    _n_detail = FastNoiseLite.new()
    _n_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
    _n_detail.seed = 202
    _n_detail.frequency = 1.0
    _n_detail.fractal_octaves = 3
    _n_mask = FastNoiseLite.new()
    _n_mask.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
    _n_mask.seed = 303
    _n_mask.frequency = 1.0
    _n_mask.fractal_octaves = 3
    _n_ridge = FastNoiseLite.new()
    _n_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
    _n_ridge.seed = 404
    _n_ridge.frequency = 1.0
    _n_ridge.fractal_octaves = 4
    _n_forest = FastNoiseLite.new()
    _n_forest.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
    _n_forest.seed = 505
    _n_forest.frequency = 1.0
    _n_forest.fractal_octaves = 3

func _make_materials() -> void:
    _noise_tex = NoiseTexture2D.new()
    _noise_tex.width = 1024
    _noise_tex.height = 1024
    _noise_tex.seamless = true
    var fn := FastNoiseLite.new()
    fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
    fn.frequency = 0.08
    fn.fractal_octaves = 4
    _noise_tex.noise = fn
    var grad := Gradient.new()
    grad.offsets = PackedFloat32Array([0.2, 0.85])
    grad.colors = PackedColorArray([Color(0.55, 0.55, 0.55), Color(1.0, 1.0, 1.0)])
    _noise_tex.color_ramp = grad
    _terrain_mat = StandardMaterial3D.new()
    _terrain_mat.vertex_color_use_as_albedo = true
    _terrain_mat.albedo_texture = _noise_tex
    _terrain_mat.uv1_triplanar = true
    _terrain_mat.uv1_world_triplanar = true
    _terrain_mat.uv1_scale = Vector3(0.06, 0.06, 0.06)
    _terrain_mat.roughness = 1.0
    _terrain_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

func _load_trees() -> void:
    for key in TREE_FILES:
        var packed := load(TREE_FILES[key]) as PackedScene
        if packed:
            _tree_scenes[key] = packed
            var m := StandardMaterial3D.new()
            m.albedo_color = BARK_COLORS[key]
            m.albedo_texture = _noise_tex
            m.roughness = 1.0
            m.uv1_triplanar = true
            m.uv1_world_triplanar = true
            m.uv1_scale = Vector3(1.4, 1.4, 1.4)
            _bark_mats[key] = m
    print("TREES LOADED:", _tree_scenes.keys())

func _sstep(a: float, b: float, x: float) -> float:
    var t: float = clampf((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)

func _path_x(z: float) -> float:
    var pts := PATH_POINTS
    if z >= pts[0].y:
        return pts[0].x
    if z <= pts[pts.size() - 1].y:
        return pts[pts.size() - 1].x
    var i := 0
    while i < pts.size() - 1 and not (z <= pts[i].y and z >= pts[i + 1].y):
        i += 1
    var p1: Vector2 = pts[i]
    var p2: Vector2 = pts[i + 1]
    var p0: Vector2 = pts[maxi(i - 1, 0)]
    var p3: Vector2 = pts[mini(i + 2, pts.size() - 1)]
    var t: float = (p1.y - z) / maxf(p1.y - p2.y, 0.001)
    var t2 := t * t
    var t3 := t2 * t
    return 0.5 * ((2.0 * p1.x) + (-p0.x + p2.x) * t + (2.0 * p0.x - 5.0 * p1.x + 4.0 * p2.x - p3.x) * t2 + (-p0.x + 3.0 * p1.x - 3.0 * p2.x + p3.x) * t3)

func _raw_height(x: float, z: float, mountain_mul: float, detail_mul: float) -> float:
    var rolling: float = _n_base.get_noise_2d(x * 0.0012, z * 0.0012) * 9.0
    var detail: float = _n_detail.get_noise_2d(x * 0.02, z * 0.02) * 0.8 * detail_mul
    var mask: float = _sstep(0.18, 0.62, _n_mask.get_noise_2d(x * 0.00032, z * 0.00032))
    var r: float = 1.0 - absf(_n_ridge.get_noise_2d(x * 0.00085, z * 0.00085))
    var mountains: float = pow(maxf(r, 0.0), 2.2) * 170.0 * mask * mountain_mul
    var h: float = 6.0 + rolling + detail + mountains
    return maxf(h, 1.6)

func height_at(x: float, z: float) -> float:
    var h := _raw_height(x, z, 1.0, 1.0)
    var px := _path_x(z)
    var d := absf(x - px)
    if d < 16.0:
        var f := 1.0 - _sstep(4.0, 16.0, d)
        var ph := _raw_height(px, z, 0.12, 0.3)
        h = lerpf(h, ph, f)
    return h

func _vertex_color(x: float, z: float, h: float, ny: float) -> Color:
    var vary: float = _n_detail.get_noise_2d(x * 0.015, z * 0.015) * 0.5 + 0.5
    var col := Color(0.34, 0.55, 0.25).lerp(Color(0.42, 0.62, 0.29), vary)
    var dry: float = _sstep(0.25, 0.6, _n_forest.get_noise_2d(x * 0.003 + 500.0, z * 0.003))
    col = col.lerp(Color(0.56, 0.52, 0.30), dry * 0.45)
    if h < 4.5:
        col = col.lerp(Color(0.66, 0.58, 0.4), 0.5)
    var rock_f := 1.0 - _sstep(0.62, 0.85, ny)
    col = col.lerp(Color(0.45, 0.44, 0.43), rock_f)
    var snow_f := _sstep(95.0, 130.0, h) * _sstep(0.6, 0.85, ny)
    col = col.lerp(Color(0.95, 0.96, 0.98), snow_f)
    var px := _path_x(z)
    var d := absf(x - px)
    if d < 7.0:
        var dirt_f := 1.0 - _sstep(2.8, 6.0, d)
        col = col.lerp(Color(0.5, 0.38, 0.23), dirt_f)
    return col

func _player_cell() -> Vector2i:
    var p := player.global_position
    return Vector2i(floori(p.x / CHUNK_SIZE), floori(p.z / CHUNK_SIZE))

func _cells_in_radius(center: Vector2i, radius: int) -> Array:
    var out: Array = []
    var r2 := float(radius * radius) + radius * 0.5
    for dz in range(-radius, radius + 1):
        for dx in range(-radius, radius + 1):
            if float(dx * dx + dz * dz) <= r2:
                out.append(center + Vector2i(dx, dz))
    out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
        return a.distance_squared_to(center) < b.distance_squared_to(center))
    return out

func _make_chunk(cell: Vector2i) -> void:
    if _chunks.has(cell):
        return
    var origin_x := float(cell.x) * CHUNK_SIZE
    var origin_z := float(cell.y) * CHUNK_SIZE
    var n := GRID + 1
    var heights := PackedFloat32Array()
    heights.resize(n * n)
    for j in range(n):
        for i in range(n):
            heights[j * n + i] = height_at(origin_x + float(i) * SPACING, origin_z + float(j) * SPACING)
    var verts := PackedVector3Array()
    var normals := PackedVector3Array()
    var colors := PackedColorArray()
    verts.resize(n * n)
    normals.resize(n * n)
    colors.resize(n * n)
    for j in range(n):
        for i in range(n):
            var idx := j * n + i
            var hx1: float = heights[j * n + maxi(i - 1, 0)]
            var hx2: float = heights[j * n + mini(i + 1, GRID)]
            var hz1: float = heights[maxi(j - 1, 0) * n + i]
            var hz2: float = heights[mini(j + 1, GRID) * n + i]
            var dx := (hx2 - hx1) / (2.0 * SPACING)
            var dz := (hz2 - hz1) / (2.0 * SPACING)
            var nrm := Vector3(-dx, 1.0, -dz).normalized()
            var wx := origin_x + float(i) * SPACING
            var wz := origin_z + float(j) * SPACING
            verts[idx] = Vector3(float(i) * SPACING, heights[idx], float(j) * SPACING)
            normals[idx] = nrm
            colors[idx] = _vertex_color(wx, wz, heights[idx], nrm.y)
    var indices := PackedInt32Array()
    for j in range(GRID):
        for i in range(GRID):
            var a := j * n + i
            var b := a + 1
            var c := a + n
            var d := c + 1
            indices.append_array(PackedInt32Array([a, b, c, b, d, c]))
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = verts
    arrays[Mesh.ARRAY_NORMAL] = normals
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    var root_node := Node3D.new()
    root_node.name = "Chunk_%d_%d" % [cell.x, cell.y]
    root_node.position = Vector3(origin_x, 0.0, origin_z)
    var mi := MeshInstance3D.new()
    mi.mesh = mesh
    mi.material_override = _terrain_mat
    root_node.add_child(mi)
    add_child(root_node)
    _chunks[cell] = root_node
    _chunk_meshes[cell] = mesh
    _update_collision(cell)

func _update_collision(cell: Vector2i) -> void:
    if not _chunks.has(cell):
        return
    var root_node: Node3D = _chunks[cell]
    var pc := _player_cell()
    var dist := cell.distance_to(pc)
    var existing: Node = root_node.get_node_or_null("ChunkCollision")
    if dist <= COLLISION_RADIUS and existing == null:
        if not _chunk_meshes.has(cell):
            return
        var shape := ConcavePolygonShape3D.new()
        shape.set_faces((_chunk_meshes[cell] as ArrayMesh).get_faces())
        shape.backface_collision = true
        var body := StaticBody3D.new()
        body.name = "ChunkCollision"
        var cs := CollisionShape3D.new()
        cs.shape = shape
        body.add_child(cs)
        root_node.add_child(body)
        _collisions[cell] = body
    elif dist > COLLISION_RADIUS + 1 and existing != null:
        existing.queue_free()
        _collisions.erase(cell)

func _remove_chunk(cell: Vector2i) -> void:
    if _chunks.has(cell):
        var node: Node = _chunks[cell]
        node.queue_free()
        _chunks.erase(cell)
        _chunk_meshes.erase(cell)
        _collisions.erase(cell)
        _chunk_forest_nodes.erase(cell)
        _chunk_forest_full.erase(cell)
        if _chunk_trees.has(cell):
            for td0 in _chunk_trees[cell]:
                _tree_spots.erase((td0 as Dictionary)["pos"])
        _chunk_trees.erase(cell)
        _chunk_forest_collision.erase(cell)

func _update_desired() -> void:
    var pc := _player_cell()
    var desired := {}
    for cell in _cells_in_radius(pc, STREAM_RADIUS):
        desired[cell] = true
        if not _chunks.has(cell) and not _queued.has(cell):
            _queue.append(cell)
            _queued[cell] = true
    for cell in _chunks.keys():
        if cell.distance_to(pc) > STREAM_RADIUS + 1:
            _remove_chunk(cell)
    for cell in _chunks.keys():
        _update_collision(cell)
        _update_chunk_forest(cell)

func _process(delta: float) -> void:
    var sgs_open := false
    if _sgs_node == null or not is_instance_valid(_sgs_node):
        _sgs_node = get_tree().root.get_node_or_null("SmartGraphicsSettings")
    if _sgs_node != null:
        sgs_open = bool(_sgs_node.get("ui_visible"))
    var inv_open_now: bool = _backpack_panel != null and _backpack_panel.visible
    var ui_open_now: bool = inv_open_now or sgs_open
    if ui_open_now != _ui_open:
        _ui_open = ui_open_now
        player.set_physics_process(not _ui_open)
        # Jeheno kamera scripti her karede mouse_mode() cagirip fareyi CAPTURED yapiyor;
        # menu acikken onu da durdurup mouse_free'yi senkronluyoruz (yoksa imlec hic gorunmez).
        if _cam_holder:
            _cam_holder.set("mouse_free", _ui_open)
            _cam_holder.set_process(not _ui_open)
            _cam_holder.set_process_input(not _ui_open)
            _cam_holder.set_process_unhandled_input(not _ui_open)
        if _wm:
            _wm.set_process(not _ui_open)
            _wm.set_process_input(not _ui_open)
            _wm.set_process_unhandled_input(not _ui_open)
        if DisplayServer.get_name() != "headless":
            Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _ui_open else Input.MOUSE_MODE_CAPTURED
    elif ui_open_now:
        if _cam_holder:
            _cam_holder.set("mouse_free", true)
        if DisplayServer.get_name() != "headless" and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
            Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    _bodycam_lag *= exp(-7.0 * delta)
    _update_proximity(delta)
    if _cam_holder:
        _cam_holder.rotation.z = _bodycam_lag * 0.35 + _shake_z
    if _wm and _hotbar:
        var idx: int = int(_wm.get("weapon_index"))
        if idx != _last_wm_index:
            _last_wm_index = idx
            var slot_map := {0: 1, 1: 0, 2: 2, 3: 3, 4: 4}
            var slot: int = int(slot_map.get(idx, 0))
            if _hotbar.selected_index != slot:
                _syncing_hotbar = true
                _hotbar.selected_index = slot
                _syncing_hotbar = false
            if idx == 0 and _ak_anim and _ak_anim.has_animation("equip"):
                _ak_anim.play("equip")
    if _ak_anim and _wm:
        var cw: Object = _wm.get("current_weapon")
        if cw:
            var res: Object = cw.get("resources")
            if res and String(res.get("weapon_name")) == "AssaultRifle":
                var shooting_now: bool = bool(res.get("is_shooting"))
                var reloading_now: bool = bool(res.get("is_reloading"))
                var ammo_now: int = int(res.get("total_ammo_in_mag"))
                var ammo_fired: bool = _ak_prev_ammo >= 0 and ammo_now < _ak_prev_ammo
                if reloading_now and not _ak_prev_reloading and _ak_anim.has_animation("reload"):
                    _ak_anim.play("reload")
                    print("AK ANIM PLAY reload")
                elif (ammo_fired or (shooting_now and not _ak_prev_shooting)) and not reloading_now and _ak_anim.has_animation("fire"):
                    _ak_anim.play("fire", 0.05, 1.8)
                _ak_prev_shooting = shooting_now
                _ak_prev_reloading = reloading_now
                _ak_prev_ammo = ammo_now
    if _sniper_anim and _wm:
        var scw: Object = _wm.get("current_weapon")
        if scw:
            var sres: Object = scw.get("resources")
            if sres and String(sres.get("weapon_name")) == "SniperRifle":
                var sammo: int = int(sres.get("total_ammo_in_mag"))
                if _sniper_prev_ammo >= 0 and sammo < _sniper_prev_ammo and not bool(sres.get("is_reloading")):
                    if _sniper_anim.has_animation("bolt-open"):
                        _sniper_anim.play("bolt-open", 0.05, 1.4)
                        _sniper_bolt_t = 0.38
                        print("SNIPER BOLT OPEN")
                _sniper_prev_ammo = sammo
        if _sniper_bolt_t > 0.0:
            _sniper_bolt_t -= delta
            if _sniper_bolt_t <= 0.0 and _sniper_anim.has_animation("bolt-close"):
                _sniper_anim.play("bolt-close", 0.05, 1.4)
                print("SNIPER BOLT CLOSE")
    _mp_process(delta)
    _mp_tick_respawn(delta)
    _update_stamina(delta)
    _update_injury(delta)
    _update_facility_doors(delta)
    _update_objectives(delta)
    _elapsed_time += delta
    if not ui_open_now:
        _hunger = maxf(0.0, _hunger - delta * 0.14)
        _thirst = maxf(0.0, _thirst - delta * 0.18)
        var starve := 0.0
        if _hunger <= 0.0:
            starve += 1.1 * delta
        if _thirst <= 0.0:
            starve += 1.8 * delta
        if starve > 0.0:
            _health = maxf(0.0, _health - starve)
            if _health <= 0.0:
                print("STARVED/DEHYDRATED - respawn")
                _respawn_player()
                _show_message("BIR SEY OLDU. AMA HALA BURADASIN.")
        _hud_timer += delta
        if _hud_timer >= 0.25:
            _hud_timer = 0.0
            _update_hiding()
            _update_survival_labels()
            _check_loot_crates()
            if _scp_warn_label:
                var danger: float = 0.0
                if _scp096 != null and is_instance_valid(_scp096):
                    danger = float(_scp096.get("_danger"))
                if danger > 0.15:
                    if danger < 0.45:
                        _scp_warn_label.text = "YAKINLARDA BIR SEY VAR... ONA BAKMA"
                    elif danger < 0.75:
                        _scp_warn_label.text = "ONA BAKMA!"
                    else:
                        _scp_warn_label.text = "YUZUNU GORUYORSUN — CEVIR BAKISINI!"
                    _scp_warn_label.add_theme_color_override("font_color", Color(1.0, 1.0 - danger * 0.55, 1.0 - danger * 0.65))
                    _scp_warn_label.modulate.a = clampf(danger * 1.4, 0.0, 1.0)
                else:
                    _scp_warn_label.modulate.a = 0.0
            if _minimap:
                _minimap.queue_redraw()
            if _scp096 != null and is_instance_valid(_scp096) and not _scp_warned:
                if _scp096.global_position.distance_to(player.global_position) < 55.0:
                    _scp_warned = true
                    _show_message("YAKINLARDA BIR SEY VAR. YUZUNE BAKMA.")
    _update_grenades(delta)
    _update_effects(delta)
    if _dmg_rect and _dmg_rect.color.a > 0.0:
        _dmg_rect.color.a = maxf(0.0, _dmg_rect.color.a - delta * 1.3)
    if _msg_label and _msg_until > 0.0:
        var now_s := Time.get_ticks_msec() / 1000.0
        if now_s >= _msg_until:
            _msg_label.modulate.a = maxf(0.0, _msg_label.modulate.a - delta * 0.9)
            if _msg_label.modulate.a <= 0.0:
                _msg_until = -1.0
    if _campfire_light:
        _campfire_light.light_energy = 1.15 + sin(_elapsed_time * 11.0) * 0.12 + sin(_elapsed_time * 23.3) * 0.08
    if _control_led_mat:
        _control_led_mat.emission_energy_multiplier = 2.2 if sin(_elapsed_time * 4.0) > 0.0 else 0.25
    _update_weather(delta)
    _update_cell_warning(delta)
    if _wind_player:
        _wind_player.volume_db = -20.0 + sin(_elapsed_time * 0.13) * 1.8 + sin(_elapsed_time * 0.041) * 2.4 + _storm_factor * 7.0
    _stream_timer += delta
    if _stream_timer >= SAVE_CELL_INTERVAL:
        _stream_timer = 0.0
        _update_desired()
    if not _queue.is_empty():
        var cell: Vector2i = _queue.pop_front()
        _queued.erase(cell)
        _make_chunk(cell)

func _place_player() -> void:
    var px := _path_x(160.0)
    player.global_position = Vector3(px, height_at(px, 160.0) + 0.4, 160.0)
    player.rotation = Vector3.ZERO

func _pick_species() -> String:
    var r := _rng.randf()
    var acc := 0.0
    for pair in TREE_WEIGHTS:
        acc += float(pair[1])
        if r <= acc:
            return String(pair[0])
    return "Oak"

func _apply_bark(node: Node, mat: Material) -> void:
    if node is MeshInstance3D and "Trunk" in node.name:
        (node as MeshInstance3D).material_override = mat
    for child in node.get_children():
        _apply_bark(child, mat)

func _collect_mesh_instances(node: Node, arr: Array) -> void:
    if node is MeshInstance3D:
        arr.append(node)
    for child in node.get_children():
        _collect_mesh_instances(child, arr)

func _build_species_meshes(key: String) -> Dictionary:
    var temp := (_tree_scenes[key] as PackedScene).instantiate() as Node3D
    add_child(temp)
    var instances: Array = []
    _collect_mesh_instances(temp, instances)
    var result := {}
    for mi_data in instances:
        var mi := mi_data as MeshInstance3D
        if mi.mesh == null:
            continue
        var mesh_copy: ArrayMesh = mi.mesh.duplicate()
        if "Trunk" in mi.name:
            for s in range(mesh_copy.get_surface_count()):
                mesh_copy.surface_set_material(s, _bark_mats[key])
            result["trunk"] = mesh_copy
            result["trunk_xf"] = mi.transform
        else:
            result["foliage"] = mesh_copy
            result["foliage_xf"] = mi.transform
    remove_child(temp)
    temp.free()
    return result

func _species_mesh(key: String) -> Dictionary:
    if _species_mesh_cache.has(key):
        return _species_mesh_cache[key]
    var meshes := _build_species_meshes(key)
    _species_mesh_cache[key] = meshes
    return meshes

func _build_chunk_forest(cell: Vector2i, full: bool = true) -> void:
    if not _chunks.has(cell) or _chunk_forest_nodes.has(cell):
        return
    var root_node: Node3D = _chunks[cell]
    var origin_x := float(cell.x) * CHUNK_SIZE
    var origin_z := float(cell.y) * CHUNK_SIZE
    var center_x := origin_x + CHUNK_SIZE * 0.5
    var center_z := origin_z + CHUNK_SIZE * 0.5
    var fd: float = _n_forest.get_noise_2d(center_x * 0.004, center_z * 0.004)
    var target: int = int(round(lerpf(10.0, 46.0, clampf((fd + 0.6) / 1.4, 0.0, 1.0))))
    var rng := RandomNumberGenerator.new()
    var hash_seed: int = absi((cell.x * 73856093) ^ (cell.y * 19349663)) % 2147483647
    rng.seed = hash_seed
    var transforms_by_species := {}
    var trees_data: Array = []
    var attempts := 0
    while trees_data.size() < target and attempts < 260:
        attempts += 1
        var wx := origin_x + rng.randf_range(4.0, CHUNK_SIZE - 4.0)
        var wz := origin_z + rng.randf_range(4.0, CHUNK_SIZE - 4.0)
        if absf(wx - _path_x(wz)) < 7.0:
            continue
        var f: float = _n_forest.get_noise_2d(wx * 0.004, wz * 0.004)
        if f < -0.15 and rng.randf() > 0.35:
            continue
        var h := height_at(wx, wz)
        if h > 85.0:
            continue
        var slope: float = absf(height_at(wx + 2.0, wz) - h) + absf(height_at(wx, wz + 2.0) - h)
        if slope > 3.2:
            continue
        var key := _pick_species()
        if not _tree_scenes.has(key):
            continue
        var s := rng.randf_range(1.15, 1.9)
        var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * s)
        var local_pos := Vector3(wx - origin_x, h - 0.15, wz - origin_z)
        if not transforms_by_species.has(key):
            transforms_by_species[key] = []
        (transforms_by_species[key] as Array).append(Transform3D(basis, local_pos))
        trees_data.append({"pos": Vector3(wx, h, wz), "s": s, "key": key})
        _tree_spots.append(Vector3(wx, h, wz))
    var nodes: Array = []
    for key in transforms_by_species.keys():
        var list: Array = transforms_by_species[key]
        if list.is_empty():
            continue
        var meshes := _species_mesh(key)
        var parts: Array = ["trunk", "foliage"] if full else ["trunk"]
        for part in parts:
            if not meshes.has(part):
                continue
            var mm := MultiMesh.new()
            mm.transform_format = MultiMesh.TRANSFORM_3D
            mm.mesh = meshes[part]
            mm.instance_count = list.size()
            for i in range(list.size()):
                mm.set_instance_transform(i, list[i])
            var mmi := MultiMeshInstance3D.new()
            mmi.name = "Forest_" + key + "_" + part
            mmi.multimesh = mm
            if part == "foliage":
                mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            if meshes.has(part + "_xf"):
                mmi.transform = meshes[part + "_xf"]
            root_node.add_child(mmi)
            nodes.append(mmi)
    _chunk_forest_nodes[cell] = nodes
    _chunk_forest_full[cell] = full
    _chunk_trees[cell] = trees_data
    print("CHUNK FOREST ", cell, " trees=", trees_data.size(), " full=", full)

func _update_chunk_forest(cell: Vector2i) -> void:
    if not _chunks.has(cell):
        return
    var pc := _player_cell()
    var dist := cell.distance_to(pc)
    if dist <= 2.0 and not _chunk_forest_nodes.has(cell):
        _build_chunk_forest(cell, dist <= 1.0)
    elif dist <= 1.0 and _chunk_forest_nodes.has(cell) and not bool(_chunk_forest_full.get(cell, true)):
        for n in _chunk_forest_nodes[cell]:
            var node2 := n as Node
            if node2 and not node2.is_queued_for_deletion():
                node2.queue_free()
        _chunk_forest_nodes.erase(cell)
        if _chunk_trees.has(cell):
            for td1 in _chunk_trees[cell]:
                _tree_spots.erase((td1 as Dictionary)["pos"])
        _chunk_trees.erase(cell)
        _chunk_forest_full.erase(cell)
        _build_chunk_forest(cell, true)
    elif dist > 3.0 and _chunk_forest_nodes.has(cell):
        for n in _chunk_forest_nodes[cell]:
            var node := n as Node
            if node and not node.is_queued_for_deletion():
                node.queue_free()
        _chunk_forest_nodes.erase(cell)
        _chunk_forest_full.erase(cell)
        if _chunk_trees.has(cell):
            for td0 in _chunk_trees[cell]:
                _tree_spots.erase((td0 as Dictionary)["pos"])
        _chunk_trees.erase(cell)
    # yakin chunk'larda govde carpismasi
    var root_node: Node3D = _chunks[cell]
    var col_existing: Node = _chunk_forest_collision.get(cell, null)
    if dist <= 1.0 and _chunk_trees.has(cell) and col_existing == null:
        var body := StaticBody3D.new()
        body.name = "ForestCollision"
        for td in _chunk_trees[cell]:
            var d: Dictionary = td
            var pos: Vector3 = d["pos"]
            var s: float = float(d["s"])
            var cs := CollisionShape3D.new()
            var cyl := CylinderShape3D.new()
            cyl.radius = 0.38 * s
            cyl.height = 4.0 * s
            cs.shape = cyl
            cs.position = Vector3(pos.x - float(cell.x) * CHUNK_SIZE, pos.y + 1.8 * s, pos.z - float(cell.y) * CHUNK_SIZE)
            body.add_child(cs)
        root_node.add_child(body)
        _chunk_forest_collision[cell] = body
    elif dist > 1.5 and col_existing != null:
        col_existing.queue_free()
        _chunk_forest_collision.erase(cell)

func _grass_texture() -> ImageTexture:
    var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
    var r := RandomNumberGenerator.new()
    r.seed = 42
    for blade in range(16):
        var bx := 8.0 + float(blade) * 7.5 + r.randf_range(-2.0, 2.0)
        var bh := r.randf_range(0.55, 0.95)
        var lean := r.randf_range(-0.18, 0.18)
        var shade := r.randf_range(0.75, 1.15)
        for yy in range(128):
            var v := float(127 - yy) / 127.0
            if v > bh:
                continue
            var cx := bx + lean * v * 60.0
            var halfw := lerpf(2.6, 0.25, v / bh)
            for xx in range(maxi(int(cx - halfw - 1.0), 0), mini(int(cx + halfw + 1.0), 127)):
                if absf(float(xx) - cx) <= halfw:
                    var g := (0.40 + 0.34 * v) * shade
                    img.set_pixel(xx, yy, Color(0.22 * shade, g, 0.14 * shade, 1.0))
    return ImageTexture.create_from_image(img)

func _combined_aabb(root: Node) -> AABB:
    var result := AABB()
    var first := true
    var stack: Array = [{"n": root, "xf": Transform3D.IDENTITY}]
    while not stack.is_empty():
        var item: Dictionary = stack.pop_back()
        var node: Node = item["n"]
        var xf: Transform3D = item["xf"]
        if node is Node3D:
            xf = xf * (node as Node3D).transform
        if node is MeshInstance3D:
            var mi := node as MeshInstance3D
            if mi.mesh != null and mi.visible:
                var box: AABB = xf * mi.get_aabb()
                if first:
                    result = box
                    first = false
                else:
                    result = result.merge(box)
        for child in node.get_children():
            stack.append({"n": child, "xf": xf})
    return result

func _normalized_prop(packed: PackedScene, desired: float) -> Dictionary:
    var inst := packed.instantiate() as Node3D
    if inst == null:
        return {}
    var box := _combined_aabb(inst)
    var max_dim: float = maxf(box.size.x, maxf(box.size.y, box.size.z))
    if max_dim <= 0.001:
        inst.free()
        return {}
    return {"node": inst, "factor": desired / max_dim, "min_y": box.position.y, "size": box.size}

func _set_cast_shadow_off(node: Node) -> void:
    if node is GeometryInstance3D:
        (node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    for c in node.get_children():
        _set_cast_shadow_off(c)

func _scatter_ph(id: String, count: int, dmin: float, dmax: float, flat := 1.0, sink := 0.12, shadow := true) -> int:
    var path := "res://assets/polyhaven/" + id + "/" + id + "_1k.gltf"
    var packed := load(path) as PackedScene
    if packed == null:
        push_warning("PolyHaven scene missing: " + path)
        return 0
    var placed := 0
    var attempts := 0
    var spawn_pt := Vector2(_path_x(160.0), 160.0)
    var with_collision := id == "boulder_01" or id == "coast_rocks_01"
    while placed < count and attempts < count * 30 + 100:
        attempts += 1
        var x := _rng.randf_range(-300.0, 300.0)
        var z := _rng.randf_range(-850.0, 320.0)
        if absf(x - _path_x(z)) < 5.0:
            continue
        var h := height_at(x, z)
        if h > 100.0:
            continue
        var slope: float = absf(height_at(x + 2.0, z) - h) + absf(height_at(x, z + 2.0) - h)
        if slope > 3.5:
            continue
        var desired := _rng.randf_range(dmin, dmax)
        var data := _normalized_prop(packed, desired)
        if data.is_empty():
            continue
        var inst: Node3D = data["node"]
        var factor: float = float(data["factor"])
        var min_y: float = float(data["min_y"])
        var sz: Vector3 = data["size"]
        inst.scale = Vector3(factor, factor * flat, factor)
        inst.position = Vector3(x, h - min_y * factor * flat - sink, z)
        inst.rotation.y = _rng.randf_range(0.0, TAU)
        if not shadow:
            _set_cast_shadow_off(inst)
        add_child(inst)
        if with_collision and Vector2(x, z).distance_to(spawn_pt) < 130.0:
            var body := StaticBody3D.new()
            var cs := CollisionShape3D.new()
            var bs := BoxShape3D.new()
            bs.size = Vector3(sz.x * factor * 0.7, sz.y * factor * flat * 0.8, sz.z * factor * 0.7)
            cs.shape = bs
            cs.position = Vector3(x, h + sz.y * factor * flat * 0.32, z)
            body.add_child(cs)
            add_child(body)
        placed += 1
    print("POLYHAVEN ", id, " placed=", placed)
    return placed

func _scatter_polyhaven_props() -> void:
    _scatter_ph("boulder_01", 22, 1.2, 3.0)
    _scatter_ph("coast_rocks_01", 9, 6.0, 11.0)
    _scatter_ph("fern_02", 130, 0.8, 1.3, 1.0, 0.12, false)
    _scatter_ph("moss_01", 36, 1.6, 3.2, 0.35, 0.12, false)
    _scatter_ph("dead_tree_trunk", 7, 5.0, 7.5)
    _scatter_ph("dry_branches_medium_01", 22, 1.6, 3.0, 0.7)
    _scatter_ph("bark_debris_01", 22, 2.0, 3.5, 0.3, 0.12, false)
    _scatter_ph("fir_sapling", 12, 2.5, 4.5)

func _scatter_undergrowth() -> void:
    # Calilar: sikistirilmis kure MultiMesh
    var bush_mesh := SphereMesh.new()
    bush_mesh.radius = 0.8
    bush_mesh.height = 1.6
    bush_mesh.radial_segments = 10
    bush_mesh.rings = 6
    var bush_mat := StandardMaterial3D.new()
    bush_mat.albedo_color = Color(0.30, 0.48, 0.24)
    bush_mat.roughness = 1.0
    bush_mesh.material = bush_mat
    var bush_mm := MultiMesh.new()
    bush_mm.transform_format = MultiMesh.TRANSFORM_3D
    bush_mm.mesh = bush_mesh
    var bush_transforms: Array = []
    var guard := 0
    while bush_transforms.size() < 420 and guard < 3000:
        guard += 1
        var base: Vector3 = _tree_spots[_rng.randi_range(0, _tree_spots.size() - 1)] if not _tree_spots.is_empty() else Vector3.ZERO
        var ang := _rng.randf_range(0.0, TAU)
        var dist := _rng.randf_range(2.0, 10.0)
        var x: float = base.x + cos(ang) * dist
        var z: float = base.z + sin(ang) * dist
        if absf(x - _path_x(z)) < 5.0:
            continue
        var s := Vector3(_rng.randf_range(1.0, 2.4), _rng.randf_range(0.55, 1.05), _rng.randf_range(1.0, 2.4))
        var basis := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(s)
        bush_transforms.append(Transform3D(basis, Vector3(x, height_at(x, z) + 0.25, z)))
    bush_mm.instance_count = bush_transforms.size()
    for i in range(bush_transforms.size()):
        bush_mm.set_instance_transform(i, bush_transforms[i])
    var bush_mmi := MultiMeshInstance3D.new()
    bush_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    bush_mmi.name = "UndergrowthBushes"
    bush_mmi.multimesh = bush_mm
    add_child(bush_mmi)
    print("UNDERGROWTH bushes:", bush_transforms.size())

var _tree_spots: Array = []

func _add_light_shafts_and_dust() -> void:
    var count := 0
    for pos in _tree_spots:
        if count >= 10:
            break
        if absf(pos.x - _path_x(pos.z)) > 30.0:
            continue
        var holder := Node3D.new()
        holder.position = pos + Vector3(-1.0, 5.5, 1.0)
        holder.rotation_degrees = Vector3(0.0, _rng.randf_range(0.0, 360.0), -24.0)
        for k in range(2):
            var ray := SimplestGodRay3D.new()
            ray.width = _rng.randf_range(0.45, 0.9)
            ray.height = _rng.randf_range(9.0, 13.0)
            ray.spread = 1.35
            ray.intensity = _rng.randf_range(0.14, 0.27)
            ray.transparency = 0.85
            ray.fade_distance = 1.5
            ray.ray_color = Color(1.0, 0.95, 0.8, 1.0)
            ray.rotation_degrees.y = float(k) * 90.0
            holder.add_child(ray)
        add_child(holder)
        count += 1
    print("LIGHT SHAFTS (SimplestGodRay3D):", count)
    var particles := GPUParticles3D.new()
    particles.amount = 220
    particles.lifetime = 7.0
    var pm := ParticleProcessMaterial.new()
    pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
    pm.emission_box_extents = Vector3(70.0, 9.0, 110.0)
    pm.direction = Vector3(0.2, -1.0, 0.1)
    pm.initial_velocity_min = 0.15
    pm.initial_velocity_max = 0.5
    pm.gravity = Vector3.ZERO
    pm.scale_min = 0.5
    pm.scale_max = 1.4
    particles.process_material = pm
    var quad := QuadMesh.new()
    quad.size = Vector2(0.09, 0.09)
    var qmat := StandardMaterial3D.new()
    qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    qmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
    qmat.albedo_color = Color(1.0, 0.95, 0.78, 0.55)
    qmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
    quad.material = qmat
    particles.draw_pass_1 = quad
    particles.position = Vector3(_path_x(-80.0), height_at(_path_x(-80.0), -80.0) + 6.0, -80.0)
    add_child(particles)

func _setup_open_grass() -> void:
    var rect := Rect2(-400.0, -900.0, 800.0, 2300.0)
    var res_x := 160
    var res_z := 380
    var heights := PackedFloat32Array()
    heights.resize(res_x * res_z)
    var min_h := 1e9
    var max_h := -1e9
    for j in range(res_z):
        var wz: float = rect.position.y + (float(j) + 0.5) / float(res_z) * rect.size.y
        for i in range(res_x):
            var wx: float = rect.position.x + (float(i) + 0.5) / float(res_x) * rect.size.x
            var h := height_at(wx, wz)
            heights[j * res_x + i] = h
            min_h = minf(min_h, h)
            max_h = maxf(max_h, h)
    var range_h: float = maxf(max_h - min_h, 0.001)
    var himg := Image.create(res_x, res_z, false, Image.FORMAT_RGBA8)
    var mimg := Image.create(res_x, res_z, false, Image.FORMAT_RGBA8)
    for j in range(res_z):
        var wz2: float = rect.position.y + (float(j) + 0.5) / float(res_z) * rect.size.y
        var px := _path_x(wz2)
        for i in range(res_x):
            var wx2: float = rect.position.x + (float(i) + 0.5) / float(res_x) * rect.size.x
            var hn: float = (heights[j * res_x + i] - min_h) / range_h
            himg.set_pixel(i, j, Color(hn, 0.0, 0.0, 1.0))
            var d := absf(wx2 - px)
            var amount := _sstep(2.8, 7.0, d)
            var patch: float = 0.75 + 0.25 * (_n_forest.get_noise_2d(wx2 * 0.01, wz2 * 0.01) * 0.5 + 0.5)
            mimg.set_pixel(i, j, Color(clampf(amount * patch, 0.0, 1.0), 0.0, 0.0, 1.0))
    var grass := OpenGrass3D.new()
    grass.position = Vector3(0.0, min_h, 0.0)
    grass.terrain_rect = rect
    grass.height_scale = range_h
    grass.heightmap = ImageTexture.create_from_image(himg)
    grass.mask = ImageTexture.create_from_image(mimg)
    grass.mask_rect = rect
    add_child(grass)
    grass.apply_preset("meadow")
    grass.apply_quality("medium")
    # Tile birlestirme: 8m -> 16m tile, yaricap 65 -> 55m (shader kenari yumusatir).
    # Tile dugum sayisi ~209 -> ~40; toplam bicak yogunlugu ayni, gorunum korunur.
    grass.tile_size = 16.0
    grass.radius = 55.0
    _grass = grass
    var body := OpenGrassBody3D.new()
    body.radius = 0.9
    player.add_child(body)
    print("OPENGRASS SETUP min_h=", min_h, " max_h=", max_h)

var _bodycam_lag: float = 0.0
var _ui_open: bool = false
var _zombies: Array = []
var _scp096: SCP096Actor = null
var _scp_warned: bool = false
var _scp_warn_label: Label = null
var _pulse_label: Label = null
var _prox_level: float = 0.0
var _prox_bpm: int = 62
var _bleeding: bool = false
var _bleed_rate: float = 0.0
var _injury_t: float = 0.0
var _last_damage_t: float = -99.0
var _inj_hud_t: float = 0.0
var _base_walk_speed: float = -1.0
var _base_run_speed: float = -1.0
const BLEED_MINOR_RATE: float = 0.6
const BLEED_SEVERE_RATE: float = 1.4
const BLEED_MINOR_MIN: float = 8.0
const BLEED_SEVERE_MIN: float = 20.0
const REGEN_RATE: float = 1.2
const REGEN_DELAY: float = 5.0
const INJURED_HP: float = 35.0
var _pulse_phase: float = 0.0
var _pulse_player: AudioStreamPlayer = null
var _pulse_beat_count: int = 0
var _pulse_prev_cycle: int = 0
var _shake_z: float = 0.0
const PROX_RANGE: float = 30.0
var _obj_label: Label = null
var _obj_docs: int = 0
var _obj_docs_total: int = 3
var _obj_power_on: bool = false
var _obj_done: bool = false
var _obj_pickups: Array = []
var _obj_switch_node: Node3D = null
var _obj_exit_node: Node3D = null
var _obj_power_light: OmniLight3D = null
var _obj_exit_light: OmniLight3D = null
var _stamina: float = 100.0
var _stam_exhausted: bool = false
var _stam_delay: float = 0.0
var _stamina_bar: ProgressBar = null
var _stam_fill: StyleBoxFlat = null
var _run_action: StringName = &""
var _run_events_saved: Array = []
var _hide_spots: Array = []
var _player_hidden: bool = false
var _wave: int = 0
var _next_wave_at: float = 0.0
var _cam_holder: Node3D
var _wm: Node
var _sgs_node: Node = null
var _last_wm_index: int = -1
var _syncing_hotbar: bool = false
var _inv: SwiftInventory
var _hotbar: SwiftHotbar
var _backpack_panel: PanelContainer
var _health_bar: ProgressBar
var _health_fill: StyleBoxFlat = null
var _weight_label: Label
var _health: float = 100.0
var _hunger: float = 85.0
var _thirst: float = 85.0
var _survival_label: Label = null
var _compass_label: Label = null
var _msg_label: Label = null
var _msg_until: float = -1.0
var _dmg_rect: ColorRect = null
var _hud_timer: float = 0.0
var _elapsed_time: float = 0.0
var _grenades: Array = []
var _effects: Array = []
var _loot_crates: Array = []
var _campfire_light: OmniLight3D = null
var _campfire_pos: Vector3 = Vector3.ZERO
var _minimap: Minimap = null
var _wind_player: AudioStreamPlayer = null
var _grass: OpenGrass3D = null
const INV_WEIGHTS := {
    "pistol": 1.1, "custom_rifle": 4.2, "shotgun": 3.8, "sniper": 5.5, "rocket": 7.5,
    "bandage": 0.15, "canned_food": 0.4, "water_bottle": 0.6, "ammo_light": 0.02, "stick_grenade": 0.3,
}
const INV_CAPACITY := 28.0

func _place_shooting_range() -> void:
    var range_node := get_node_or_null("ShootingRange") as Node3D
    if range_node:
        range_node.position.y = height_at(range_node.position.x, range_node.position.z) - 0.15
    _cam_holder = player.get_node_or_null("CameraHolder") as Node3D
    _wm = player.get_node_or_null("WeaponManager")

func _input(event: InputEvent) -> void:
    if event is InputEventKey:
        var k := event as InputEventKey
        if k.pressed and not k.echo and (k.physical_keycode == KEY_I or k.physical_keycode == KEY_TAB):
            _toggle_backpack()
            return
    if event is InputEventKey:
        var fk := event as InputEventKey
        if fk.pressed and not fk.echo and _mp_active:
            match fk.physical_keycode:
                KEY_F1:
                    _mp_send_ping(0)
                    return
                KEY_F2:
                    _mp_send_ping(1)
                    return
                KEY_F3:
                    _mp_send_ping(2)
                    return
                KEY_F4:
                    _mp_send_ping(3)
                    return
                KEY_F5:
                    _mp_send_ping(4)
                    return
    if event is InputEventKey:
        var rk := event as InputEventKey
        if rk.pressed and not rk.echo and rk.physical_keycode == KEY_R and _mp_active and (_ui_open or _mp_scp_local):
            var my_r: int = multiplayer.get_unique_id()
            _mp_set_ready(not bool(_mp_ready.get(my_r, false)))
            return
    if event is InputEventKey:
        var mk := event as InputEventKey
        if mk.pressed and not mk.echo and mk.physical_keycode == KEY_M and _minimap:
            _minimap.visible = not _minimap.visible
            print("MINIMAP visible=", _minimap.visible)
            return
    if event is InputEventKey:
        var tk := event as InputEventKey
        if tk.pressed and not tk.echo and tk.physical_keycode == KEY_T and _ak_anim and _wm:
            var tcw: Object = _wm.get("current_weapon")
            if tcw:
                var tres: Object = tcw.get("resources")
                if tres and String(tres.get("weapon_name")) == "AssaultRifle" and _ak_anim.has_animation("inspect"):
                    _ak_anim.play("inspect")
                    print("AK ANIM PLAY inspect")
            return
    if event is InputEventMouseMotion and _mp_scp_local:
        var mm2 := event as InputEventMouseMotion
        _mp_yaw -= mm2.relative.x * 0.0028 * _mp_sens
        _mp_pitch = clampf(_mp_pitch - mm2.relative.y * 0.0028 * _mp_sens, -1.1, 0.6)
    if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        var mm := event as InputEventMouseMotion
        _bodycam_lag = clampf(_bodycam_lag + mm.relative.x * 0.0022, -0.3, 0.3)

func _attach_sight(mesh_inst: MeshInstance3D, kind: String) -> void:
    var box := mesh_inst.get_aabb()
    var top_z: float = box.position.z + box.size.z
    var front_x: float = box.position.x + box.size.x * 0.78
    var dark := StandardMaterial3D.new()
    dark.albedo_color = Color(0.08, 0.08, 0.09)
    dark.metallic = 0.6
    dark.roughness = 0.45
    var holder := Node3D.new()
    holder.position = Vector3(front_x, box.position.y + box.size.y * 0.5, top_z)
    mesh_inst.add_child(holder)
    if kind == "scope":
        var tube := MeshInstance3D.new()
        var cm := CylinderMesh.new()
        cm.top_radius = box.size.z * 0.16
        cm.bottom_radius = box.size.z * 0.16
        cm.height = box.size.x * 0.38
        cm.radial_segments = 12
        tube.mesh = cm
        tube.material_override = dark
        tube.rotation_degrees.z = 90.0
        tube.position = Vector3(0.0, 0.0, box.size.z * 0.32)
        holder.add_child(tube)
        var glass_mat := StandardMaterial3D.new()
        glass_mat.albedo_color = Color(0.35, 0.55, 0.6)
        glass_mat.metallic = 0.2
        glass_mat.roughness = 0.15
        glass_mat.emission_enabled = true
        glass_mat.emission = Color(0.25, 0.45, 0.5)
        glass_mat.emission_energy_multiplier = 0.7
        var glass := MeshInstance3D.new()
        var gm := CylinderMesh.new()
        gm.top_radius = box.size.z * 0.13
        gm.bottom_radius = box.size.z * 0.13
        gm.height = box.size.x * 0.02
        gm.radial_segments = 12
        glass.mesh = gm
        glass.material_override = glass_mat
        glass.rotation_degrees.z = 90.0
        glass.position = Vector3(box.size.x * 0.19, 0.0, box.size.z * 0.32)
        holder.add_child(glass)
    else:
        var mount := MeshInstance3D.new()
        var bm := BoxMesh.new()
        bm.size = Vector3(box.size.x * 0.13, box.size.y * 0.55, box.size.z * 0.22)
        mount.mesh = bm
        mount.material_override = dark
        mount.position = Vector3(0.0, 0.0, box.size.z * 0.18)
        holder.add_child(mount)
        var lens_mat := StandardMaterial3D.new()
        lens_mat.albedo_color = Color(0.4, 0.03, 0.03)
        lens_mat.emission_enabled = true
        lens_mat.emission = Color(1.0, 0.12, 0.08)
        lens_mat.emission_energy_multiplier = 3.0
        var lens := MeshInstance3D.new()
        var lm := BoxMesh.new()
        lm.size = Vector3(box.size.x * 0.02, box.size.y * 0.3, box.size.z * 0.12)
        lens.mesh = lm
        lens.material_override = lens_mat
        lens.position = Vector3(box.size.x * 0.07, 0.0, box.size.z * 0.18)
        holder.add_child(lens)

func _add_weapon_attachments() -> void:
    var paths := {
        "Player/WeaponManager/WeaponContainer/Pistol/PistolModel/Pistol": "reddot",
        "Player/WeaponManager/WeaponContainer/AssaultRifle/AssaultRifleModel/AssaultRifle": "reddot",
        "Player/WeaponManager/WeaponContainer/Shotgun/ShotgunModel/Shotgun": "reddot",
        "Player/WeaponManager/WeaponContainer/SniperRifle/SniperRifleModel/Sniper": "scope",
    }
    var added := 0
    for path in paths.keys():
        var mi := get_node_or_null(path) as MeshInstance3D
        if mi:
            _attach_sight(mi, String(paths[path]))
            added += 1
    print("WEAPON ATTACHMENTS ADDED:", added)

func _swap_one_weapon(path: String, ph_id: String, flip := false) -> void:
    var mi := get_node_or_null(path) as MeshInstance3D
    if mi == null or mi.mesh == null:
        return
    var packed := load("res://assets/polyhaven_weapons/" + ph_id + "/" + ph_id + "_1k.gltf") as PackedScene
    if packed == null:
        push_warning("Realistic weapon missing: " + ph_id)
        return
    var inst := packed.instantiate() as Node3D
    var ph_meshes: Array = []
    _collect_mesh_instances(inst, ph_meshes)
    for mi_data in ph_meshes:
        var ph_mi := mi_data as MeshInstance3D
        if "_b" in ph_mi.name or "magazine_empty" in ph_mi.name or "_slide_" in ph_mi.name or "magazine_loaded" in ph_mi.name or ph_mi.name.ends_with("_bullet"):
            ph_mi.visible = false
    var new_box := _combined_aabb(inst)
    var orig_box := mi.get_aabb()
    var factor: float = orig_box.size.x / maxf(new_box.size.x, 0.001)
    var rot_basis := Basis(Vector3.RIGHT, deg_to_rad(90.0))
    if flip:
        rot_basis = Basis.from_euler(Vector3(deg_to_rad(90.0), deg_to_rad(180.0), 0.0))
    var basis := rot_basis.scaled(Vector3.ONE * factor)
    var new_center: Vector3 = new_box.position + new_box.size * 0.5
    var orig_center: Vector3 = orig_box.position + orig_box.size * 0.5
    var target_center: Vector3 = mi.transform * orig_center
    var holder := Node3D.new()
    holder.transform = Transform3D(basis, target_center - basis * new_center)
    mi.visible = false
    mi.get_parent().add_child(holder)
    holder.add_child(inst)
    print("REALISTIC WEAPON SWAPPED: ", ph_id, " factor=", factor)

func _swap_realistic_weapons() -> void:
    _swap_one_weapon("Player/WeaponManager/WeaponContainer/Pistol/PistolModel/Pistol", "service_pistol")
    _swap_scoped_sniper()
    _swap_ak_rifle()

func _swap_ak_rifle() -> void:
    var mi := get_node_or_null("Player/WeaponManager/WeaponContainer/AssaultRifle/AssaultRifleModel/AssaultRifle") as MeshInstance3D
    if mi == null or mi.mesh == null:
        print("AK SWAP SKIPPED: orig mesh yok")
        return
    var packed := load("res://assets/weapons_real/ak_rifle.glb") as PackedScene
    if packed == null:
        push_warning("AK rifle GLB yuklenemedi")
        return
    var inst := packed.instantiate() as Node3D
    var ak_meshes: Array = []
    _collect_mesh_instances(inst, ak_meshes)
    for mi_data in ak_meshes:
        print("AK PART: ", (mi_data as MeshInstance3D).name)
    var anims: Array = []
    _collect_animation_players(inst, anims)
    for ap_data in anims:
        var ap := ap_data as AnimationPlayer
        _ak_anim = ap
        print("AK ANIMPLAYER: ", ap.name, " clips=", ap.get_animation_list())
    var new_box := _combined_aabb(inst)
    var orig_box := mi.get_aabb()
    var factor: float = orig_box.size.x / maxf(new_box.size.x, 0.001)
    var basis := Basis(Vector3.RIGHT, deg_to_rad(90.0)).scaled(Vector3.ONE * factor)
    var new_center: Vector3 = new_box.position + new_box.size * 0.5
    var orig_center: Vector3 = orig_box.position + orig_box.size * 0.5
    var target_center: Vector3 = mi.transform * orig_center
    var holder := Node3D.new()
    holder.name = "AKRifleHolder"
    holder.transform = Transform3D(basis, target_center - basis * new_center)
    mi.visible = false
    mi.get_parent().add_child(holder)
    holder.add_child(inst)
    _ak_holder = holder
    call_deferred("_ak_play_equip")
    print("AK RIFLE SWAPPED factor=", factor, " new_box=", new_box, " orig_box=", orig_box)

func _swap_scoped_sniper() -> void:
    var path := "Player/WeaponManager/WeaponContainer/SniperRifle/SniperRifleModel/Sniper"
    var mi := get_node_or_null(path) as MeshInstance3D
    if mi == null or mi.mesh == null:
        print("SCOPED SNIPER SKIPPED: orig mesh yok")
        return
    var packed := load("res://assets/weapons_real/scoped_chassis_sniper.glb") as PackedScene
    if packed == null:
        push_warning("Scoped sniper GLB yuklenemedi, PolyHaven'a dusuluyor")
        _swap_one_weapon(path, "bolt_action_rifle_7_62")
        return
    var inst := packed.instantiate() as Node3D
    var anims: Array = []
    _collect_animation_players(inst, anims)
    for ap_data in anims:
        var ap := ap_data as AnimationPlayer
        _sniper_anim = ap
        print("SNIPER ANIMPLAYER: ", ap.name, " clips=", ap.get_animation_list())
    var new_box := _combined_aabb(inst)
    var orig_box := mi.get_aabb()
    # Model: namlu +Z, yukseklik +Y. Jeheno yerel uzay: uzunluk X, yukseklik Z, kalinlik Y.
    var factor: float = orig_box.size.x / maxf(new_box.size.z, 0.001)
    var basis := Basis(Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)).scaled(Vector3.ONE * factor)
    var new_center: Vector3 = new_box.position + new_box.size * 0.5
    var orig_center: Vector3 = orig_box.position + orig_box.size * 0.5
    var target_center: Vector3 = mi.transform * orig_center
    var holder := Node3D.new()
    holder.name = "ScopedSniperHolder"
    holder.transform = Transform3D(basis, target_center - basis * new_center)
    mi.visible = false
    mi.get_parent().add_child(holder)
    holder.add_child(inst)
    _sniper_holder = holder
    print("SCOPED SNIPER SWAPPED factor=", factor, " new_box=", new_box, " orig_box=", orig_box)

func _collect_animation_players(node: Node, out: Array) -> void:
    if node is AnimationPlayer:
        out.append(node)
    for child in node.get_children():
        _collect_animation_players(child, out)

func _spawn_prop(file: String, pos: Vector3, rot_y: float, colliders: Array) -> Node3D:
    var packed := load("res://assets/props_blender/" + file) as PackedScene
    if packed == null:
        push_warning("Prop yuklenemedi: " + file)
        return null
    var inst := packed.instantiate() as Node3D
    inst.position = pos
    inst.rotation.y = rot_y
    add_child(inst)
    if not colliders.is_empty():
        var body := StaticBody3D.new()
        inst.add_child(body)
        for c in colliders:
            var shape := CollisionShape3D.new()
            var box := BoxShape3D.new()
            box.size = c[1]
            shape.shape = box
            shape.position = c[0]
            body.add_child(shape)
    return inst

func _place_blender_props() -> void:
    var tx := _path_x(300.0) + 15.0
    _spawn_prop("watchtower.glb", Vector3(tx, height_at(tx, 300.0) - 0.1, 300.0), 0.5,
        [[Vector3(0, 3.0, 0), Vector3(2.0, 6.0, 2.0)]])
    var cx := _path_x(520.0) - 11.0
    _spawn_prop("cabin.glb", Vector3(cx, height_at(cx, 520.0) - 0.08, 520.0), -0.3,
        [[Vector3(0, 1.2, -1.6), Vector3(4.4, 2.4, 0.25)], [Vector3(-2.1, 1.2, 0), Vector3(0.25, 3.4, 2.4)],
         [Vector3(2.1, 1.2, 0), Vector3(0.25, 3.4, 2.4)], [Vector3(-1.35, 1.2, 1.6), Vector3(1.7, 0.25, 2.4)],
         [Vector3(1.35, 1.2, 1.6), Vector3(1.7, 0.25, 2.4)]])
    var bx := _path_x(245.0)
    _spawn_prop("barricade.glb", Vector3(bx, height_at(bx, 245.0) - 0.05, 245.0), 0.12,
        [[Vector3(0, 0.55, 0.2), Vector3(3.6, 1.1, 1.0)]])
    var fx := _path_x(172.0) + 4.0
    var fire := _spawn_prop("campfire.glb", Vector3(fx, height_at(fx, 172.0), 172.0), 0.0, [])
    var w1x := _path_x(260.0) + 6.0
    var w1 := _spawn_prop("wreckcar.glb", Vector3(w1x, height_at(w1x, 260.0) - 0.06, 260.0), 0.5,
        [[Vector3(0, 0.7, 0), Vector3(4.3, 1.3, 1.7)]])
    if w1 != null:
        _wreck_props.append(w1)
    var w2x := _path_x(430.0) - 6.0
    var w2 := _spawn_prop("wreckcar.glb", Vector3(w2x, height_at(w2x, 430.0) - 0.06, 430.0), -2.75,
        [[Vector3(0, 0.7, 0), Vector3(4.3, 1.3, 1.7)]])
    if w2 != null:
        _wreck_props.append(w2)
    _campfire_pos = Vector3(fx, height_at(fx, 172.0), 172.0)
    if fire:
        var fl := OmniLight3D.new()
        fl.position = Vector3(0, 1.1, 0)
        fl.light_color = Color(1.0, 0.55, 0.25)
        fl.light_energy = 1.15
        fl.omni_range = 7.0
        fl.omni_attenuation = 1.3
        fl.shadow_enabled = false
        fire.add_child(fl)
        _campfire_light = fl
    var crate_spots := [
        Vector3(_path_x(168.0) + 2.5, 0, 168.0),
        Vector3(tx - 6.0, 0, 296.0),
        Vector3(bx + 3.2, 0, 248.0),
        Vector3(cx + 1.5, 0, 516.0),
        Vector3(_path_x(700.0) - 3.0, 0, 700.0),
        Vector3(_path_x(1050.0) + 3.5, 0, 1050.0),
    ]
    var ci := 0
    for spot in crate_spots:
        var sp: Vector3 = spot
        sp.y = height_at(sp.x, sp.z)
        _spawn_prop("lootcrate.glb", sp, float(ci) * 0.7, [[Vector3(0, 0.4, 0), Vector3(1.1, 0.8, 0.8)]])
        _loot_crates.append({"pos": sp + Vector3(0, 0.5, 0), "looted": false})
        ci += 1
    print("BLENDER PROPS PLACED count=", _loot_crates.size())

func _show_message(text: String) -> void:
    if _msg_label:
        _msg_label.text = text
        _msg_label.modulate.a = 1.0
        _msg_until = Time.get_ticks_msec() / 1000.0 + 3.4

func _find_camera_in(node: Node) -> Camera3D:
    if node is Camera3D:
        return node as Camera3D
    for c in node.get_children():
        var found := _find_camera_in(c)
        if found:
            return found
    return null

func _throw_grenade(address: int) -> void:
    if _inv == null or _inv.try_remove(address, 1) != OK:
        print("GRENADE: elde el bombasi yok")
        return
    var cam := _find_camera_in(player)
    if cam == null:
        print("GRENADE: kamera bulunamadi")
        return
    var holder := Node3D.new()
    var body_mi := MeshInstance3D.new()
    var sm := SphereMesh.new()
    sm.radius = 0.07
    sm.height = 0.14
    sm.radial_segments = 12
    sm.rings = 8
    body_mi.mesh = sm
    body_mi.material_override = _ak_plain_mat(Color(0.14, 0.16, 0.10), 0.3, 0.6)
    holder.add_child(body_mi)
    var stick_mi := MeshInstance3D.new()
    var cm := CylinderMesh.new()
    cm.top_radius = 0.025
    cm.bottom_radius = 0.025
    cm.height = 0.18
    stick_mi.mesh = cm
    stick_mi.position = Vector3(0, 0.12, 0)
    stick_mi.material_override = _ak_plain_mat(Color(0.10, 0.10, 0.10), 0.2, 0.7)
    holder.add_child(stick_mi)
    add_child(holder)
    holder.global_position = cam.global_position + cam.global_transform.basis * Vector3(0.18, -0.12, -0.4)
    var dir: Vector3 = (cam.global_transform.basis * Vector3(0, 0.25, -1)).normalized()
    _grenades.append({"node": holder, "vel": dir * 15.0 + Vector3.UP * 2.5, "fuse": 2.6})
    print("GRENADE THROWN from=", holder.global_position)
    _update_inventory_hud()

func _grenade_test() -> void:
    await get_tree().create_timer(1.5).timeout
    var addr := -1
    for i in range(_inv.size):
        if _inv.has_stack(i) and String(_inv.get_stack(i).item_data.id) == "stick_grenade":
            addr = i
            break
    print("GRENADE_TEST addr=", addr)
    if addr >= 0:
        _throw_grenade(addr)
    await get_tree().create_timer(4.0).timeout
    print("GRENADE_TEST_DONE active=", _grenades.size())
    get_tree().quit()

func _update_grenades(delta: float) -> void:
    for i in range(_grenades.size() - 1, -1, -1):
        var g: Dictionary = _grenades[i]
        var n := g["node"] as Node3D
        if n == null or not is_instance_valid(n):
            _grenades.remove_at(i)
            continue
        var vel: Vector3 = g["vel"]
        vel.y -= 14.0 * delta
        n.position += vel * delta
        n.rotate_x(9.0 * delta)
        n.rotate_z(7.0 * delta)
        g["vel"] = vel
        var fuse: float = float(g["fuse"]) - delta
        g["fuse"] = fuse
        var ground: float = height_at(n.position.x, n.position.z) + 0.12
        if n.position.y <= ground or fuse <= 0.0:
            _explode_grenade(n.position)
            n.queue_free()
            _grenades.remove_at(i)

func _explode_grenade(pos: Vector3) -> void:
    print("GRENADE EXPLODE at ", pos)
    var fx := Node3D.new()
    fx.position = pos + Vector3(0, 0.5, 0)
    add_child(fx)
    var light := OmniLight3D.new()
    light.light_color = Color(1.0, 0.75, 0.45)
    light.light_energy = 6.0
    light.omni_range = 9.0
    light.omni_attenuation = 1.2
    light.shadow_enabled = false
    fx.add_child(light)
    var ball := MeshInstance3D.new()
    var sm := SphereMesh.new()
    sm.radius = 0.5
    sm.height = 1.0
    sm.radial_segments = 16
    sm.rings = 12
    ball.mesh = sm
    var bm := StandardMaterial3D.new()
    bm.albedo_color = Color(1.0, 0.8, 0.5, 0.55)
    bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    ball.material_override = bm
    ball.scale = Vector3.ONE * 0.6
    fx.add_child(ball)
    _effects.append({"node": fx, "ttl": 0.35, "ball": ball, "light": light})
    _bodycam_lag += 0.22
    for z in _zombies:
        if not is_instance_valid(z):
            continue
        var zn := z as Node3D
        if zn == null or bool(z.get("_dead")):
            continue
        var d: float = pos.distance_to(zn.global_position)
        if d < 7.5:
            var dmg: float = 40.0 + 90.0 * (1.0 - d / 7.5)
            zn.call("hitscan_hit", dmg, (zn.global_position - pos).normalized(), zn.global_position)
    if _scp096 != null and is_instance_valid(_scp096):
        var sd: float = pos.distance_to(_scp096.global_position)
        if sd < 7.5:
            var sdmg: float = 40.0 + 90.0 * (1.0 - sd / 7.5)
            _scp096.call("hitscan_hit", sdmg, (_scp096.global_position - pos).normalized(), _scp096.global_position)
    var pd: float = pos.distance_to(player.global_position + Vector3(0, 1, 0))
    if pd < 5.0:
        _on_player_damaged(4.0 + 28.0 * (1.0 - pd / 5.0))

func _update_effects(delta: float) -> void:
    for i in range(_effects.size() - 1, -1, -1):
        var e: Dictionary = _effects[i]
        var ttl: float = float(e["ttl"]) - delta
        e["ttl"] = ttl
        var ball := e["ball"] as MeshInstance3D
        var light := e["light"] as OmniLight3D
        var t: float = clampf(1.0 - ttl / 0.35, 0.0, 1.0)
        if ball:
            ball.scale = Vector3.ONE * (0.6 + t * 9.0)
        if light:
            light.light_energy = 6.0 * (1.0 - t)
        if ttl <= 0.0:
            (e["node"] as Node).queue_free()
            _effects.remove_at(i)

func _respawn_player() -> void:
    player.set_meta("scp_calm_token", Time.get_ticks_msec())
    _bleeding = false
    _bleed_rate = 0.0
    _last_damage_t = _injury_t
    _health = 60.0
    _hunger = maxf(_hunger, 40.0)
    _thirst = maxf(_thirst, 40.0)
    var px := _path_x(160.0)
    player.global_position = Vector3(px, height_at(px, 160.0) + 1.0, 160.0)
    _update_inventory_hud()

func _update_survival_labels() -> void:
    if _survival_label:
        var warn := ""
        if _hunger < 25.0:
            warn += "  ACLIK!"
        if _thirst < 25.0:
            warn += "  SUSUZLUK!"
        var bleed_tag := "  [KANAMA!]" if _bleeding else ""
        if _health < INJURED_HP and not _bleeding:
            bleed_tag = "  [YARALI]"
        _survival_label.text = "Aclik: %d   Su: %d%s%s%s" % [int(_hunger), int(_thirst), warn, "  [SAKLANDIN]" if _player_hidden else "", bleed_tag]
        _survival_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4) if _bleeding else (Color(1, 1, 1) if warn != "" else Color(0.66, 0.66, 0.66)))
    if _compass_label:
        var deg: int = int(fposmod(rad_to_deg(-player.rotation.y), 360.0))
        var cam2 := _find_camera_in(player)
        if cam2:
            var fwd2: Vector3 = -cam2.global_transform.basis.z
            fwd2.y = 0.0
            if fwd2.length() > 0.001:
                deg = int(fposmod(rad_to_deg(atan2(fwd2.x, -fwd2.z)), 360.0))
        var dirs := ["KUZEY", "DOGU", "GUNEY", "BATI"]
        var idx: int = int(round(float(deg) / 90.0)) % 4
        _compass_label.text = "%s   %03d" % [dirs[idx], deg]

func _setup_pulse_audio() -> void:
    # Nabiz sesi: dosya yok, calisma aninda sentezlenen lub-dub vurusu (16-bit WAV veri).
    var rate: int = 22050
    var frames: int = int(rate * 0.28)
    var data := PackedByteArray()
    data.resize(frames * 2)
    for i in range(frames):
        var t: float = float(i) / float(rate)
        var v: float = exp(-t * 26.0) * sin(TAU * 52.0 * t)
        var t2: float = t - 0.11
        if t2 > 0.0:
            v += 0.55 * exp(-t2 * 30.0) * sin(TAU * 64.0 * t2)
        v = clampf(v * 0.9, -1.0, 1.0)
        data.encode_s16(i * 2, int(v * 32767.0))
    var stream := AudioStreamWAV.new()
    stream.format = AudioStreamWAV.FORMAT_16_BITS
    stream.mix_rate = rate
    stream.stereo = false
    stream.data = data
    _pulse_player = AudioStreamPlayer.new()
    _pulse_player.stream = stream
    _pulse_player.bus = "SFX"
    add_child(_pulse_player)
    print("PULSE AUDIO synthesized frames=", frames)

func _setup_wind() -> void:
    var stream := load("res://assets/audio/wind_loop.wav") as AudioStreamWAV
    if stream == null:
        push_warning("Wind loop yuklenemedi")
        return
    stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
    stream.loop_begin = 0
    stream.loop_end = int(stream.get_length() * float(stream.mix_rate))
    _wind_player = AudioStreamPlayer.new()
    _wind_player.stream = stream
    _wind_player.bus = "Music"
    _wind_player.volume_db = -19.0
    add_child(_wind_player)
    _wind_player.play()
    print("WIND LOOP started len=", stream.get_length())

func _add_reserve_ammo(amount: int) -> void:
    if _wm == null:
        return
    var am: Object = _wm.get("ammo_manager")
    if am == null:
        return
    var dict: Dictionary = am.get("ammo_dict")
    var maxd: Dictionary = am.get("max_nb_per_ammo_dict")
    var med: int = mini(amount, int(maxd.get(1, 240)) - int(dict.get(1, 0)))
    var lig: int = mini(amount / 2, int(maxd.get(0, 136)) - int(dict.get(0, 0)))
    if med > 0:
        dict[1] = int(dict.get(1, 0)) + med
    if lig > 0:
        dict[0] = int(dict.get(0, 0)) + lig
    am.set("ammo_dict", dict)
    print("RESERVE AMMO light+", lig, " medium+", med)

func _check_loot_crates() -> void:
    if _inv == null:
        return
    var pp: Vector3 = player.global_position
    for c in _loot_crates:
        if bool(c["looted"]):
            continue
        var cp: Vector3 = c["pos"]
        if pp.distance_squared_to(cp) < 5.3:
            c["looted"] = true
            var roll := _rng.randf()
            var got := ""
            if roll < 0.34:
                var bd := load("res://assets/inventory/items/bandage.tres") as SwiftItemData
                if bd and _inv.try_add(bd, 1) == 0:
                    got = "+1 sargi"
                var ad := load("res://assets/inventory/items/ammo_light.tres") as SwiftItemData
                if ad and _inv.try_add(ad, 12) == 0:
                    got += "  +12 cephane"
                    _add_reserve_ammo(12)
            elif roll < 0.67:
                var fd := load("res://assets/inventory/items/canned_food.tres") as SwiftItemData
                if fd and _inv.try_add(fd, 1) == 0:
                    got = "+1 konserve"
                var wd := load("res://assets/inventory/items/water_bottle.tres") as SwiftItemData
                if wd and _inv.try_add(wd, 1) == 0:
                    got += "  +1 su"
            else:
                var gd := load("res://assets/inventory/items/stick_grenade.tres") as SwiftItemData
                if gd and _inv.try_add(gd, 1) == 0:
                    got = "+1 el bombasi"
                var ad2 := load("res://assets/inventory/items/ammo_light.tres") as SwiftItemData
                if ad2 and _inv.try_add(ad2, 18) == 0:
                    got += "  +18 cephane"
                    _add_reserve_ammo(18)
            _show_message("KASA TALAN EDILDI  " + got)
            print("CRATE LOOT: ", got)
            _update_inventory_hud()

func _spawn_scp096() -> void:
    var ang := _rng.randf_range(0.0, TAU)
    var center: Vector3 = player.global_position
    var cx: float = center.x + cos(ang) * 38.0
    var cz: float = center.z + sin(ang) * 38.0
    var s := SCP096Actor.new()
    s.position = Vector3(cx, height_at(cx, cz) + 0.2, cz)
    s.target = player
    s.hit_player.connect(_on_player_damaged)
    add_child(s)
    _scp096 = s
    print("SCP096 SPAWNED at ", s.global_position)

func _limit_ammo_reserves() -> void:
    if _wm == null:
        return
    var am: Object = _wm.get("ammo_manager")
    if am == null:
        return
    var dict: Dictionary = am.get("ammo_dict")
    dict[0] = 34
    dict[1] = 30
    dict[2] = 5
    dict[3] = 24
    dict[4] = 2
    am.set("ammo_dict", dict)
    print("AMMO LIMITED light34 med30 heavy5 shell24 expl2")

var _mp_active: bool = false
var _mp_avatars: Dictionary = {}
var _mp_targets: Dictionary = {}
var _mp_scp_id: int = 0
var _mp_scp_local: bool = false
var _mp_sync_t: float = 0.0
var _mp_yaw: float = 0.0
var _mp_pitch: float = -0.32
var _mp_sens: float = 1.0
const SCP_CAM_DIST: float = 5.0
const SCP_FOV_BASE: float = 75.0
const SCP_FOV_SPRINT: float = 82.0
var _mp_attack_cd: float = 0.0
var _mp_order: Array = []
var _mp_last_error: String = ""
var _respawn_pending: bool = false
var _respawn_t: float = 0.0
const MP_SPECTATE_SECS: float = 5.0
const MP_SCP_MAX_SPEED: float = 11.0
const MP_SURV_MAX_SPEED: float = 10.0
const MP_SPEED_MARGIN: float = 1.35
const MP_POS_SLACK: float = 2.0
var _mp_last_pos: Dictionary = {}
var _mp_last_pos_t: Dictionary = {}
var _mp_violations: Dictionary = {}
var _roster_label: Label = null
var _mp_ready: Dictionary = {}
var _mp_spawned: bool = true
var _mp_started: bool = false
var _mp_countdown_t: float = 0.0
const MP_COUNTDOWN_SECS: float = 3.0

func _mp_setup() -> void:
    var args := OS.get_cmdline_user_args()
    var mode: int = MpState.mode
    if args.has("--mp-host"):
        mode = 1
        MpState.max_players = 10
    if args.has("--mp-join"):
        mode = 2
        var jidx: int = args.find("--mp-join")
        if jidx >= 0 and jidx + 1 < args.size():
            MpState.ip = String(args[jidx + 1])
    if mode == 0:
        return
    _mp_active = true
    var peer := ENetMultiplayerPeer.new()
    if mode == 1:
        var err: int = peer.create_server(MpState.port, maxi(MpState.max_players - 1, 1))
        if err != OK:
            _mp_active = false
            _mp_last_error = "SUNUCU ACILAMADI err=%d port=%d" % [err, MpState.port]
            print("MP HOST FAILED ", _mp_last_error)
            _show_message("SUNUCU ACILAMADI! PORT %d DOLU OLABILIR" % MpState.port)
            return
        multiplayer.multiplayer_peer = peer
        print("MP HOST server up port=", MpState.port, " err=", err, " max=", MpState.max_players)
        _mp_order.append(1)
    else:
        var err2: int = peer.create_client(MpState.ip, MpState.port)
        if err2 != OK:
            _mp_active = false
            _mp_last_error = "BAGLANTI BASLATILAMADI err=%d %s:%d" % [err2, MpState.ip, MpState.port]
            print("MP CLIENT FAILED ", _mp_last_error)
            _show_message("BAGLANTI BASLATILAMADI! IP VE PORTU KONTROL ET")
            return
        multiplayer.multiplayer_peer = peer
        _mp_spawned = false
        print("MP CLIENT connecting to ", MpState.ip, " err=", err2)
    multiplayer.peer_connected.connect(_on_mp_peer_connected)
    multiplayer.peer_disconnected.connect(_on_mp_peer_disconnected)
    multiplayer.server_disconnected.connect(_on_mp_server_disconnected)
    multiplayer.connected_to_server.connect(func() -> void: print("MP connected id=", multiplayer.get_unique_id()))
    multiplayer.connection_failed.connect(_on_mp_connection_failed)
    _update_roster()
    if args.has("--mp-quit-after"):
        var qi: int = args.find("--mp-quit-after")
        if qi >= 0 and qi + 1 < args.size():
            var secs: float = float(String(args[qi + 1]))
            get_tree().create_timer(secs).timeout.connect(get_tree().quit)
            print("MP quit-after ", secs)

func _update_roster() -> void:
    if _roster_label == null:
        return
    if not _mp_active:
        _roster_label.visible = false
        return
    var ids: Array = []
    var my_id: int = multiplayer.get_unique_id()
    if my_id > 0:
        ids.append(my_id)
    if multiplayer.is_server():
        for pidv in _mp_order:
            var pid0: int = int(pidv)
            if pid0 > 0 and not ids.has(pid0):
                ids.append(pid0)
    else:
        for pidv2 in _mp_avatars.keys():
            var pid1: int = int(pidv2)
            if not ids.has(pid1):
                ids.append(pid1)
        if _mp_scp_id > 0 and not ids.has(_mp_scp_id):
            ids.append(_mp_scp_id)
    var header: String
    if _mp_countdown_t > 0.0:
        header = "GERI SAYIM: %d" % int(ceil(_mp_countdown_t))
    elif _mp_started:
        header = "TUR BASLADI (%d/%d)" % [ids.size(), maxi(MpState.max_players, 1)]
    else:
        header = "OYUNCULAR (%d/%d)" % [ids.size(), maxi(MpState.max_players, 1)]
    var lines: Array = [header]
    var idx: int = 0
    for pidv3 in ids:
        var pid2: int = int(pidv3)
        var role: String = "SCP-096" if pid2 == _mp_scp_id else "HAYATTA KALAN"
        var me: String = " (SEN)" if pid2 == my_id else ""
        var rdy: String = " [HAZIR]" if bool(_mp_ready.get(pid2, false)) else ""
        lines.append("%d. Oyuncu%s - %s%s" % [idx + 1, me, role, rdy])
        idx += 1
    lines.append("[R] HAZIR")
    _roster_label.text = "\n".join(lines)
    _roster_label.visible = true

func _on_mp_connection_failed() -> void:
    _mp_active = false
    _mp_started = false
    _mp_countdown_t = 0.0
    _mp_last_error = "HOSTA BAGLANILAMADI %s:%d" % [MpState.ip, MpState.port]
    print("MP connection FAILED - ", _mp_last_error)
    _show_message("HOSTA BAGLANILAMADI! IP VE PORTU KONTROL ET")
    _update_roster()

func _on_mp_server_disconnected() -> void:
    _mp_active = false
    _mp_started = false
    _mp_countdown_t = 0.0
    _mp_last_error = "HOST BAGLANTISI KOPTU"
    print("MP server disconnected - ", _mp_last_error)
    for aid in _mp_avatars.keys():
        var avn := _mp_avatars[aid] as Node
        if avn != null and is_instance_valid(avn):
            avn.queue_free()
    _mp_avatars.clear()
    _mp_targets.clear()
    _mp_ready.clear()
    if _respawn_pending:
        _respawn_pending = false
        player.set_physics_process(true)
        if _wm:
            _wm.set_process(true)
            _wm.set_process_input(true)
            _wm.set_process_unhandled_input(true)
        _respawn_player()
    if _mp_scp_local:
        _mp_leave_scp_control()
    _mp_remove_scp_tag()
    _show_message("HOST BAGLANTISI KOPTU! TEK OYUNCULU DEVAM EDIYORSUN")
    _update_roster()

func _mp_leave_scp_control() -> void:
    if _scp096 != null and is_instance_valid(_scp096):
        var cam: Object = _scp096.get("_mp_cam")
        if cam != null and is_instance_valid(cam):
            (cam as Node).queue_free()
        _scp096.set("_mp_cam", null)
        _scp096.set("_mp_controlled", false)
        _scp096.set("_mp_avatar", false)
        _mp_remove_scp_tag()
        player.global_position = _scp096.global_position + Vector3(0, 1.0, 0)
    _mp_scp_local = false
    _mp_scp_id = 0
    player.visible = true
    player.set_physics_process(true)
    for c in player.get_children():
        if c is CollisionShape3D:
            (c as CollisionShape3D).set_deferred("disabled", false)
    if _wm:
        _wm.set_process(true)
        _wm.set_process_input(true)
        _wm.set_process_unhandled_input(true)
    print("MP left SCP control - survivor olarak devam")

func _mp_slot_pos(index: int) -> Vector3:
    var c := Vector3(_path_x(160.0), 0, 160.0)
    var ang: float = float(index) * 0.63
    var p: Vector3 = c + Vector3(cos(ang) * 3.0, 0, sin(ang) * 3.0)
    p.y = height_at(p.x, p.z) + 1.0
    return p

func _mp_scp_pos() -> Vector3:
    if _scp096 != null and is_instance_valid(_scp096):
        return _scp096.global_position
    var c: Vector3 = player.global_position
    var p: Vector3 = c + Vector3(38, 0, 0)
    p.y = height_at(p.x, p.z) + 1.0
    return p

func _on_mp_peer_connected(id: int) -> void:
    print("MP peer connected ", id)
    if not multiplayer.is_server():
        return
    if _mp_scp_id == 0:
        _mp_scp_id = id
        print("MP scp assigned to ", id)
    if not _mp_order.has(id):
        _mp_order.append(id)
    for pidv in _mp_order:
        var pid: int = int(pidv)
        var is_scp: bool = pid == _mp_scp_id
        var pos: Vector3 = _mp_scp_pos() if is_scp else _mp_slot_pos(_mp_order.find(pid))
        _mp_spawn_avatar(pid, is_scp, pos)
        _mp_last_pos[pid] = pos
        _mp_last_pos_t[pid] = Time.get_ticks_msec() / 1000.0
        rpc("_mp_spawn_avatar", pid, is_scp, pos)
    _update_roster()

func _mp_make_tag(text: String, color: Color) -> Label3D:
    var l := Label3D.new()
    l.name = "MpRoleTag"
    l.text = text
    l.font_size = 64
    l.pixel_size = 0.004
    l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    l.modulate = color
    l.outline_size = 8
    l.outline_modulate = Color(0, 0, 0, 0.85)
    return l

func _mp_ensure_scp_tag() -> void:
    if _scp096 == null or not is_instance_valid(_scp096):
        return
    var t := _scp096.get_node_or_null("MpRoleTag") as Label3D
    if t == null:
        t = _mp_make_tag("SCP-096", Color(1.0, 0.35, 0.3))
        t.position = Vector3(0, 2.75, 0)
        _scp096.add_child(t)
    t.visible = true

func _mp_remove_scp_tag() -> void:
    if _scp096 == null or not is_instance_valid(_scp096):
        return
    var t := _scp096.get_node_or_null("MpRoleTag") as Label3D
    if t != null:
        t.queue_free()

@rpc("authority", "call_remote", "reliable")
func _mp_spawn_avatar(peer_id: int, is_scp: bool, pos: Vector3) -> void:
    if peer_id == multiplayer.get_unique_id():
        if _mp_spawned and is_scp == _mp_scp_local:
            return # ayni rolun tekrar spawn yayini (idempotent)
        if is_scp:
            _mp_become_scp(pos)
        else:
            player.global_position = pos
        _mp_spawned = true
        return
    if is_scp:
        if _scp096 != null and is_instance_valid(_scp096):
            _scp096.set("_mp_avatar", true)
            _scp096.set("_scp_peer_id", peer_id)
            _scp096.global_position = pos
            _mp_ensure_scp_tag()
        _mp_scp_id = peer_id
        _update_roster()
        return
    if _mp_avatars.has(peer_id):
        return
    var av := MeshInstance3D.new()
    var cm := CapsuleMesh.new()
    cm.radius = 0.35
    cm.height = 1.8
    av.mesh = cm
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.62, 0.62, 0.62)
    av.material_override = mat
    var tag := _mp_make_tag("HAYATTA KALAN", Color(0.9, 0.9, 0.9))
    tag.position = Vector3(0, 2.15, 0)
    av.add_child(tag)
    add_child(av)
    av.global_position = pos
    _mp_avatars[peer_id] = av
    print("MP avatar spawned for ", peer_id)
    _update_roster()

func _mp_become_scp(pos: Vector3) -> void:
    if _mp_scp_local:
        return # zaten SCP (tekrar spawn yayini) - yeni kamera ekleme
    _mp_scp_local = true
    _mp_scp_id = multiplayer.get_unique_id()
    if _scp096 == null or not is_instance_valid(_scp096):
        _spawn_scp096()
    _scp096.set("_mp_controlled", true)
    _scp096.set("_mp_avatar", false)
    _mp_remove_scp_tag()
    _scp096.set("_scp_peer_id", multiplayer.get_unique_id())
    _scp096.global_position = pos
    _mp_yaw = _scp096.rotation.y
    player.visible = false
    player.set_physics_process(false)
    for c in player.get_children():
        if c is CollisionShape3D:
            (c as CollisionShape3D).set_deferred("disabled", true)
    if _wm:
        _wm.set_process(false)
        _wm.set_process_input(false)
        _wm.set_process_unhandled_input(false)
    var cam := Camera3D.new()
    cam.top_level = true
    cam.fov = SCP_FOV_BASE
    _scp096.add_child(cam)
    _scp096.set("_mp_cam", cam)
    cam.global_position = pos + Vector3(0, 2.1, 5.0)
    cam.current = true
    _show_message("ARTIK SCP-096 SENSIN. KACANLARI AVLA.")
    print("MP YOU ARE SCP-096")
    _update_roster()

func _on_mp_peer_disconnected(id: int) -> void:
    print("MP peer disconnected ", id)
    if not multiplayer.is_server():
        return
    if _mp_avatars.has(id):
        (_mp_avatars[id] as Node).queue_free()
        _mp_avatars.erase(id)
    _mp_order.erase(id)
    _mp_ready.erase(id)
    rpc("_mp_despawn_avatar", id)
    if id == _mp_scp_id:
        _mp_scp_id = 0
        for pidv in _mp_order:
            if int(pidv) != 1:
                _mp_scp_id = int(pidv)
                break
        if _mp_scp_id > 0:
            var pos2: Vector3 = _mp_scp_pos()
            _mp_spawn_avatar(_mp_scp_id, true, pos2)
            _mp_last_pos[_mp_scp_id] = pos2
            _mp_last_pos_t[_mp_scp_id] = Time.get_ticks_msec() / 1000.0
            rpc("_mp_spawn_avatar", _mp_scp_id, true, pos2)
            print("MP scp reassigned to ", _mp_scp_id)
    _update_roster()

@rpc("authority", "call_remote", "reliable")
func _mp_despawn_avatar(peer_id: int) -> void:
    if _mp_avatars.has(peer_id):
        (_mp_avatars[peer_id] as Node).queue_free()
        _mp_avatars.erase(peer_id)
    _update_roster()

func _mp_clamp_remote_pos(peer_id: int, pos: Vector3) -> Vector3:
    # Host otoritesi: son kabul edilen konumdan izin verilen adimdan buyuk sicramalar kelepcelenir.
    var now: float = Time.get_ticks_msec() / 1000.0
    var base: Vector3
    var have_base: bool = false
    if _mp_last_pos.has(peer_id):
        base = _mp_last_pos[peer_id]
        have_base = true
    elif peer_id == _mp_scp_id and _scp096 != null and is_instance_valid(_scp096):
        base = _scp096.global_position
        have_base = true
    elif _mp_avatars.has(peer_id):
        base = (_mp_avatars[peer_id] as Node3D).global_position
        have_base = true
    var eff: Vector3 = pos
    if have_base:
        var max_speed: float = MP_SCP_MAX_SPEED if peer_id == _mp_scp_id else MP_SURV_MAX_SPEED
        var last_t: float = float(_mp_last_pos_t.get(peer_id, now - 0.08))
        var dt: float = maxf(now - last_t, 0.05)
        var allowed: float = max_speed * MP_SPEED_MARGIN * dt + MP_POS_SLACK
        var delta_v: Vector3 = pos - base
        var d: float = delta_v.length()
        if d > allowed and d > 0.001:
            eff = base + delta_v / d * allowed
            var viol: int = int(_mp_violations.get(peer_id, 0)) + 1
            _mp_violations[peer_id] = viol
            if viol <= 3 or viol % 20 == 0:
                print("MP AUTHORITY clamp peer=", peer_id, " d=", d, " allowed=", allowed, " viol=", viol)
    _mp_last_pos[peer_id] = eff
    _mp_last_pos_t[peer_id] = now
    return eff

@rpc("any_peer", "call_remote", "unreliable")
func _mp_relay_pos(peer_id: int, pos: Vector3, yaw: float, pose: String, speed: float) -> void:
    var eff_pos: Vector3 = pos
    if multiplayer.is_server() and peer_id != multiplayer.get_unique_id():
        eff_pos = _mp_clamp_remote_pos(peer_id, pos)
        rpc("_mp_relay_pos", peer_id, eff_pos, yaw, pose, speed)
    _mp_apply_remote(peer_id, eff_pos, yaw, pose, speed)

func _mp_apply_remote(peer_id: int, pos: Vector3, yaw: float, pose: String, speed: float) -> void:
    if peer_id == multiplayer.get_unique_id():
        return
    _mp_targets[peer_id] = [pos, yaw, pose, speed]
    if peer_id == _mp_scp_id and _scp096 != null and is_instance_valid(_scp096):
        var prev: String = String(_scp096.get("_pose_name"))
        _scp096.set("_pose_name", pose)
        var ref: float = float(_scp096.get("run_ref_speed")) if pose == "run" else float(_scp096.get("walk_ref_speed"))
        _scp096.set("_pose_speed", clampf(speed / maxf(ref, 0.01), 0.35, 3.5))
        if pose == "scream" and prev != "scream":
            _scp096.set("_state_t", 0.0)

func _mp_send_pos(pos: Vector3, yaw: float, pose: String, speed: float) -> void:
    if multiplayer.multiplayer_peer == null or multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
        return
    var uid: int = multiplayer.get_unique_id()
    if multiplayer.is_server():
        rpc("_mp_relay_pos", uid, pos, yaw, pose, speed)
    else:
        rpc_id(1, "_mp_relay_pos", uid, pos, yaw, pose, speed)

const MP_MAX_DAMAGE: float = 34.0
const MP_MAX_HIT_DIST: float = 4.0
const MP_MIN_HIT_INTERVAL: float = 0.5
var _mp_dmg_last_t: Dictionary = {}
var _mp_dmg_rejected: int = 0

func _mp_authorize_damage(sender_id: int, victim_id: int, amount: float) -> float:
    # Host otoritesi: hasar yalnizca guncel SCP peer'inden kabul edilir, tutar MP_MAX_DAMAGE ile sinirli.
    if not multiplayer.is_server():
        return amount
    var my_id: int = multiplayer.get_unique_id()
    if sender_id == my_id:
        return clampf(amount, 0.0, MP_MAX_DAMAGE)
    if sender_id != _mp_scp_id or victim_id == sender_id:
        _mp_dmg_rejected += 1
        print("MP AUTHORITY damage rejected sender=", sender_id, " victim=", victim_id, " amount=", amount, " total=", _mp_dmg_rejected)
        return 0.0
    # Mesafe denetimi: SCP son konumu -> kurban son konumu menzil icinde olmali.
    var atk_pos: Vector3 = Vector3.ZERO
    var have_atk: bool = false
    if _mp_last_pos.has(sender_id):
        atk_pos = _mp_last_pos[sender_id]
        have_atk = true
    elif _scp096 != null and is_instance_valid(_scp096):
        atk_pos = _scp096.global_position
        have_atk = true
    var vic_pos: Vector3 = Vector3.ZERO
    var have_vic: bool = false
    if victim_id == my_id:
        vic_pos = player.global_position
        have_vic = true
    elif _mp_last_pos.has(victim_id):
        vic_pos = _mp_last_pos[victim_id]
        have_vic = true
    elif _mp_avatars.has(victim_id):
        vic_pos = (_mp_avatars[victim_id] as Node3D).global_position
        have_vic = true
    if not have_atk or not have_vic:
        _mp_dmg_rejected += 1
        print("MP AUTHORITY damage rejected (unknown pos) sender=", sender_id, " victim=", victim_id, " total=", _mp_dmg_rejected)
        return 0.0
    var hit_dist: float = atk_pos.distance_to(vic_pos)
    if hit_dist > MP_MAX_HIT_DIST:
        _mp_dmg_rejected += 1
        print("MP AUTHORITY damage rejected (dist=", hit_dist, ") sender=", sender_id, " victim=", victim_id, " total=", _mp_dmg_rejected)
        return 0.0
    var now_s: float = Time.get_ticks_msec() / 1000.0
    var last_hit: float = float(_mp_dmg_last_t.get(sender_id, -99.0))
    if now_s - last_hit < MP_MIN_HIT_INTERVAL:
        _mp_dmg_rejected += 1
        print("MP AUTHORITY damage rate-limited sender=", sender_id, " victim=", victim_id, " total=", _mp_dmg_rejected)
        return 0.0
    _mp_dmg_last_t[sender_id] = now_s
    return clampf(amount, 0.0, MP_MAX_DAMAGE)

@rpc("any_peer", "call_remote", "reliable")
func _mp_relay_damage(victim_id: int, amount: float) -> void:
    var eff: float = amount
    if multiplayer.is_server():
        var sender: int = multiplayer.get_remote_sender_id()
        if sender == 0:
            sender = multiplayer.get_unique_id()
        eff = _mp_authorize_damage(sender, victim_id, amount)
        if eff <= 0.0:
            return
    if multiplayer.is_server() and victim_id != multiplayer.get_unique_id():
        rpc_id(victim_id, "_mp_relay_damage", victim_id, eff)
    if victim_id == multiplayer.get_unique_id():
        _on_player_damaged(eff)

func _mp_send_damage(victim_id: int, amount: float) -> void:
    if multiplayer.is_server():
        var eff2: float = _mp_authorize_damage(multiplayer.get_unique_id(), victim_id, amount)
        if eff2 <= 0.0:
            return
        if victim_id == multiplayer.get_unique_id():
            _on_player_damaged(eff2)
        else:
            rpc_id(victim_id, "_mp_relay_damage", victim_id, eff2)
    else:
        rpc_id(1, "_mp_relay_damage", victim_id, amount)

const MP_PINGS: Array[String] = ["SCP YAKINDA!", "CIKISA GEL!", "BELGE BULUNDU", "YARALIYIM!", "BURAYA GEL!"]
var _mp_last_ping_text: String = ""

func _mp_apply_ping(peer_id: int, idx: int) -> void:
    if idx < 0 or idx >= MP_PINGS.size():
        return
    var who: String = "SCP-096" if peer_id == _mp_scp_id else "HAYATTA KALAN"
    _mp_last_ping_text = who + ": " + MP_PINGS[idx]
    _show_message(_mp_last_ping_text)
    print("MP PING ", _mp_last_ping_text)

func _mp_send_ping(idx: int) -> void:
    if not _mp_active or idx < 0 or idx >= MP_PINGS.size():
        return
    var my: int = multiplayer.get_unique_id()
    _mp_apply_ping(my, idx)
    if multiplayer.is_server():
        rpc("_mp_relay_ping", my, idx)
    else:
        rpc_id(1, "_mp_relay_ping", my, idx)

@rpc("any_peer", "call_remote", "reliable")
func _mp_relay_ping(peer_id: int, idx: int) -> void:
    if multiplayer.is_server():
        var sender: int = multiplayer.get_remote_sender_id()
        if sender != 0:
            peer_id = sender
        if peer_id != multiplayer.get_unique_id():
            rpc("_mp_relay_ping", peer_id, idx)
    _mp_apply_ping(peer_id, idx)

func _mp_set_ready(v: bool) -> void:
    if not _mp_active:
        return
    var my: int = multiplayer.get_unique_id()
    _mp_ready[my] = v
    if multiplayer.is_server():
        rpc("_mp_relay_ready", my, v)
    else:
        rpc_id(1, "_mp_relay_ready", my, v)
    _update_roster()

func _mp_all_ready() -> bool:
    if not multiplayer.is_server() or _mp_order.size() < 2:
        return false
    for pidv in _mp_order:
        if not bool(_mp_ready.get(int(pidv), false)):
            return false
    return true

@rpc("authority", "call_remote", "reliable")
func _mp_relay_start() -> void:
    _mp_started = true
    _mp_countdown_t = 0.0
    _show_message("TUR BASLADI!")
    print("MP TUR BASLADI (start relay)")
    _update_roster()

@rpc("any_peer", "call_remote", "reliable")
func _mp_relay_ready(peer_id: int, ready: bool) -> void:
    if multiplayer.is_server():
        var sender: int = multiplayer.get_remote_sender_id()
        if sender != 0:
            peer_id = sender
        if peer_id != multiplayer.get_unique_id():
            rpc("_mp_relay_ready", peer_id, ready)
    _mp_ready[peer_id] = ready
    _update_roster()

const MP_SLOW_MIN_INTERVAL: float = 0.25
var _mp_slow_last_t: Dictionary = {}
var _mp_slow_rejected: int = 0

func _mp_slow_allowed(sender_id: int) -> bool:
    var now_s: float = Time.get_ticks_msec() / 1000.0
    var last_t: float = float(_mp_slow_last_t.get(sender_id, -99.0))
    if now_s - last_t < MP_SLOW_MIN_INTERVAL:
        _mp_slow_rejected += 1
        print("MP AUTHORITY slow rate-limited sender=", sender_id, " total=", _mp_slow_rejected)
        return false
    _mp_slow_last_t[sender_id] = now_s
    return true

@rpc("any_peer", "call_remote", "unreliable")
func _mp_relay_slow(_from_id: int, head: bool = false) -> void:
    if multiplayer.is_server():
        var sender2: int = multiplayer.get_remote_sender_id()
        if sender2 != 0:
            _from_id = sender2
        if not _mp_slow_allowed(_from_id):
            return
        if _mp_scp_id > 0 and _mp_scp_id != 1:
            rpc_id(_mp_scp_id, "_mp_relay_slow", _from_id, head)
        elif _mp_scp_id == 1 and _scp096 != null:
            _scp096.call("_apply_slow", head)
    elif multiplayer.get_unique_id() == _mp_scp_id and _scp096 != null:
        _scp096.call("_apply_slow", head)

func _mp_send_slow(head: bool = false) -> void:
    if not _mp_active or _mp_scp_id == 0:
        return
    if multiplayer.is_server():
        if _mp_scp_id == 1:
            if _scp096:
                _scp096.call("_apply_slow", head)
        else:
            rpc_id(_mp_scp_id, "_mp_relay_slow", multiplayer.get_unique_id(), head)
    else:
        rpc_id(1, "_mp_relay_slow", multiplayer.get_unique_id(), head)

func _mp_process(delta: float) -> void:
    if not _mp_active:
        return
    for pidv in _mp_targets.keys():
        var data: Array = _mp_targets[pidv]
        var tpos: Vector3 = data[0]
        var tyaw: float = float(data[1])
        var node: Node3D = null
        if int(pidv) == _mp_scp_id:
            node = _scp096
        elif _mp_avatars.has(pidv):
            node = _mp_avatars[pidv]
        if node != null and is_instance_valid(node):
            node.global_position = node.global_position.lerp(tpos, clampf(delta * 12.0, 0.0, 1.0))
            node.rotation.y = tyaw
    if multiplayer.is_server() and not _mp_started:
        if _mp_countdown_t > 0.0:
            if not _mp_all_ready():
                _mp_countdown_t = 0.0
                print("MP countdown cancelled (not all ready)")
                _update_roster()
            else:
                _mp_countdown_t -= delta
                if _mp_countdown_t <= 0.0:
                    _mp_countdown_t = 0.0
                    _mp_started = true
                    rpc("_mp_relay_start")
                    _show_message("TUR BASLADI!")
                    print("MP TUR BASLADI (host countdown done)")
                _update_roster()
        elif _mp_all_ready():
            _mp_countdown_t = MP_COUNTDOWN_SECS
            print("MP countdown started (all ready)")
            _update_roster()
    _mp_sync_t -= delta
    if _mp_scp_local:
        _mp_control_scp(delta)
        if _mp_spawned and _mp_sync_t <= 0.0:
            _mp_sync_t = 0.08
            var v: Vector3 = _scp096.get("velocity")
            var spd: float = Vector2(v.x, v.z).length()
            _mp_send_pos(_scp096.global_position, _scp096.rotation.y, String(_scp096.get("_pose_name")), spd)
    elif _mp_spawned and _mp_sync_t <= 0.0:
        _mp_sync_t = 0.08
        var pv: Vector3 = player.get("velocity")
        var pspd: float = Vector2(pv.x, pv.z).length()
        _mp_send_pos(player.global_position, player.rotation.y, "walk" if pspd > 0.5 else "idle", pspd)

var _mp_cam_pull_dist: float = SCP_CAM_DIST

func _mp_scp_cam_desired(head: Vector3, look_basis: Basis) -> Vector3:
    # Kamera carpismasi: hedef noktaya giden isin duvar/tepeyle kesilirse mesafe kisaltilir.
    var dirv: Vector3 = look_basis.z
    var far_pos: Vector3 = head + dirv * SCP_CAM_DIST
    var dist: float = SCP_CAM_DIST
    var query := PhysicsRayQueryParameters3D.create(head, far_pos)
    if _scp096 != null and is_instance_valid(_scp096):
        var excl: Array[RID] = [_scp096.get_rid()]
        query.exclude = excl
    var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
    if not hit.is_empty():
        var hit_pos: Vector3 = hit["position"]
        dist = clampf(head.distance_to(hit_pos) - 0.35, 0.7, SCP_CAM_DIST)
    _mp_cam_pull_dist = dist
    return head + dirv * dist

func _mp_scp_target_fov(sprinting: bool, moving: bool) -> float:
    return SCP_FOV_SPRINT if (sprinting and moving) else SCP_FOV_BASE

func _mp_control_scp(delta: float) -> void:
    if _scp096 == null or not is_instance_valid(_scp096):
        return
    _mp_attack_cd -= delta
    var ix: float = (1.0 if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT) else 0.0)
    var iz: float = (1.0 if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP) else 0.0)
    var sprint: bool = Input.is_physical_key_pressed(KEY_SHIFT)
    var speed: float = 11.0 if sprint else 6.5
    var fwd := Vector3(sin(_mp_yaw), 0, cos(_mp_yaw))
    var right := Vector3(cos(_mp_yaw), 0, -sin(_mp_yaw))
    var dir: Vector3 = fwd * -iz + right * ix
    var moving: bool = dir.length() > 0.01
    if moving:
        dir = dir.normalized()
        _scp096.global_position += dir * speed * delta
    _scp096.rotation.y = _mp_yaw
    _scp096.call("_ground_snap", delta)
    var cam: Camera3D = _scp096.get("_mp_cam")
    if cam:
        var look_basis := Basis(Vector3.UP, _mp_yaw) * Basis(Vector3.RIGHT, _mp_pitch)
        var head: Vector3 = _scp096.global_position + Vector3(0, 2.0, 0)
        var desired: Vector3 = _mp_scp_cam_desired(head, look_basis)
        var cur_dist: float = cam.global_position.distance_to(head)
        var want_dist: float = desired.distance_to(head)
        var k: float = 1.0 if want_dist < cur_dist else clampf(delta * 10.0, 0.0, 1.0)
        cam.global_position = cam.global_position.lerp(desired, k)
        cam.global_transform = Transform3D(look_basis, cam.global_position)
        var target_fov: float = _mp_scp_target_fov(sprint, moving)
        cam.fov = lerpf(cam.fov, target_fov, clampf(delta * 6.0, 0.0, 1.0))
    var pose_name: String = "idle"
    if moving:
        pose_name = "run" if sprint else "walk"
    _scp096.set("_pose_name", pose_name)
    var ref: float = float(_scp096.get("run_ref_speed")) if pose_name == "run" else float(_scp096.get("walk_ref_speed"))
    _scp096.set("_pose_speed", clampf(speed / maxf(ref, 0.01), 0.35, 3.5) if moving else 1.0)
    _scp096.set("velocity", dir * (speed if moving else 0.0))
    if _mp_attack_cd <= 0.0:
        for pidv in _mp_avatars.keys():
            var av: Node3D = _mp_avatars[pidv]
            if av != null and is_instance_valid(av) and _scp096.global_position.distance_to(av.global_position) < 2.6:
                _mp_attack_cd = 1.0
                _scp096.set("_pose_name", "attack")
                _scp096.set("_attack_t", 0.4)
                _mp_send_damage(int(pidv), 34.0)
                print("MP SCP hit ", pidv)
                break

var _facility_root: Node3D = null
var _facility_props: Array = []
var _archive_shelves: Array = []
var _facility_doors: Array = []
var _facility_door_positions: Array = []

func _fac_mat(color: Color, rough: float = 0.95) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.roughness = rough
    return m

func _fac_box(parent: Node, body: StaticBody3D, loc: Vector3, size: Vector3, mat: Material) -> void:
    var mi := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = size
    mi.mesh = bm
    mi.position = loc
    mi.material_override = mat
    parent.add_child(mi)
    if body != null:
        var cs := CollisionShape3D.new()
        var bs := BoxShape3D.new()
        bs.size = size
        cs.shape = bs
        cs.position = loc
        body.add_child(cs)

func _fac_door(root_node: Node3D, body: StaticBody3D, gap_center: Vector3, slide_dir: Vector3, mat: Material, along_x: bool = false) -> void:
    var pivot := Node3D.new()
    pivot.position = gap_center
    body.add_child(pivot)
    var slab := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = Vector3(1.7, 2.5, 0.16) if along_x else Vector3(0.16, 2.5, 1.7)
    slab.mesh = bm
    slab.position = Vector3(0, 1.25, 0)
    slab.material_override = mat
    pivot.add_child(slab)
    var cs := CollisionShape3D.new()
    var bs := BoxShape3D.new()
    bs.size = Vector3(1.7, 2.5, 0.2) if along_x else Vector3(0.2, 2.5, 1.7)
    cs.shape = bs
    cs.position = Vector3(0, 1.25, 0)
    pivot.add_child(cs)
    _facility_doors.append({"pivot": pivot, "shape": cs, "closed": gap_center, "open_off": slide_dir * 1.9})
    _facility_door_positions.append(gap_center)

func _build_containment_facility() -> void:
    var cx: float = _path_x(210.0) + 18.0
    var cz: float = 210.0
    var root_node := Node3D.new()
    root_node.position = Vector3(cx, height_at(cx, cz) - 0.02, cz)
    root_node.rotation.y = -0.15
    add_child(root_node)
    _facility_root = root_node
    var body := StaticBody3D.new()
    body.name = "FacilityCollision"
    root_node.add_child(body)
    var wall_mat := _fac_mat(Color(0.30, 0.30, 0.31), 0.95)
    var wall_dark := _fac_mat(Color(0.16, 0.16, 0.17), 0.95)
    var floor_mat := _fac_mat(Color(0.20, 0.20, 0.21), 1.0)
    var door_mat := _fac_mat(Color(0.22, 0.24, 0.26), 0.5)
    door_mat.metallic = 0.6
    # zemin
    _fac_box(root_node, body, Vector3(0, -0.09, 0), Vector3(20.6, 0.18, 28.6), floor_mat)
    # dis duvarlar (bati giris boslugu z -1.1..1.1)
    _fac_box(root_node, body, Vector3(-10, 1.6, -7.55), Vector3(0.3, 3.2, 12.9), wall_mat)
    _fac_box(root_node, body, Vector3(-10, 1.6, 7.55), Vector3(0.3, 3.2, 12.9), wall_mat)
    # dogu duvar: jenerator cikisi boslugu z 5.9..8.1 + lento
    _fac_box(root_node, body, Vector3(10, 1.6, -4.05), Vector3(0.3, 3.2, 19.9), wall_mat)
    _fac_box(root_node, body, Vector3(10, 1.6, 11.05), Vector3(0.3, 3.2, 5.9), wall_mat)
    _fac_box(root_node, body, Vector3(10, 2.85, 7.0), Vector3(0.3, 0.7, 2.2), wall_dark)
    # kuzey duvar: hucre cikisi boslugu x 4.7..6.9 + lento
    _fac_box(root_node, body, Vector3(-2.725, 1.6, -14), Vector3(14.85, 3.2, 0.3), wall_mat)
    _fac_box(root_node, body, Vector3(8.525, 1.6, -14), Vector3(3.25, 3.2, 0.3), wall_mat)
    _fac_box(root_node, body, Vector3(5.8, 2.85, -14), Vector3(2.2, 0.7, 0.3), wall_dark)
    # guney duvar: ofis cikisi boslugu x -6.9..-4.7 + lento
    _fac_box(root_node, body, Vector3(-8.525, 1.6, 14), Vector3(3.25, 3.2, 0.3), wall_mat)
    _fac_box(root_node, body, Vector3(2.725, 1.6, 14), Vector3(14.85, 3.2, 0.3), wall_mat)
    _fac_box(root_node, body, Vector3(-5.8, 2.85, 14), Vector3(2.2, 0.7, 0.3), wall_dark)
    # ust lento (giriste)
    _fac_box(root_node, body, Vector3(-10, 2.85, 0), Vector3(0.3, 0.7, 2.2), wall_dark)
    # bati bolme x=-1.6 (depo/buro kapilari z=-8.1 ve 8.1)
    for seg in [[-14.0, -9.0], [-7.2, -2.0], [2.0, 7.2], [9.0, 14.0]]:
        var z0: float = seg[0]
        var z1: float = seg[1]
        _fac_box(root_node, body, Vector3(-1.6, 1.6, (z0 + z1) * 0.5), Vector3(0.3, 3.2, z1 - z0), wall_mat)
    # dogu bolme x=1.6 (hucre/jenerator kapilari z=-7 ve 7)
    for seg2 in [[-14.0, -7.9], [-6.1, 6.1], [7.9, 14.0]]:
        var zz0: float = seg2[0]
        var zz1: float = seg2[1]
        _fac_box(root_node, body, Vector3(1.6, 1.6, (zz0 + zz1) * 0.5), Vector3(0.3, 3.2, zz1 - zz0), wall_mat)
    # C/D ayirici duvar z=0 (x 1.6..10)
    _fac_box(root_node, body, Vector3(5.8, 1.6, 0), Vector3(8.4, 3.2, 0.3), wall_dark)
    # sutunlar (kose + kapi yanlari gorunumu)
    for pp in [Vector3(-10, 0, -14), Vector3(10, 0, -14), Vector3(-10, 0, 14), Vector3(10, 0, 14), Vector3(-1.6, 0, -2), Vector3(1.6, 0, 2)]:
        _fac_box(root_node, null, pp + Vector3(0, 1.6, 0), Vector3(0.45, 3.2, 0.45), wall_dark)
    # kapilar (pivot + surgu)
    _fac_door(root_node, body, Vector3(-10, 0, 0), Vector3(0, 0, -1), door_mat)
    _fac_door(root_node, body, Vector3(-1.6, 0, -8.1), Vector3(0, 0, 1), door_mat)
    _fac_door(root_node, body, Vector3(-1.6, 0, 8.1), Vector3(0, 0, -1), door_mat)
    _fac_door(root_node, body, Vector3(1.6, 0, -7.0), Vector3(0, 0, 1), door_mat)
    _fac_door(root_node, body, Vector3(1.6, 0, 7.0), Vector3(0, 0, -1), door_mat)
    # dis cikis kapilari (kacis rotalari): dogu/jenerator, kuzey/hucre, guney/ofis
    _fac_door(root_node, body, Vector3(10, 0, 7.0), Vector3(0, 0, 1), door_mat)
    _fac_door(root_node, body, Vector3(5.8, 0, -14), Vector3(1, 0, 0), door_mat, true)
    _fac_door(root_node, body, Vector3(-5.8, 0, 14), Vector3(-1, 0, 0), door_mat, true)
    # isiklar: koridor beyaz + hucre kirmizi + depo zayif beyaz
    var corr_light := OmniLight3D.new()
    corr_light.position = Vector3(0, 2.8, 0)
    corr_light.light_color = Color(0.9, 0.92, 0.95)
    corr_light.light_energy = 0.9
    corr_light.omni_range = 10.0
    corr_light.shadow_enabled = false
    root_node.add_child(corr_light)
    var cell_light := OmniLight3D.new()
    cell_light.position = Vector3(5.8, 2.4, -7)
    cell_light.light_color = Color(1.0, 0.32, 0.26)
    cell_light.light_energy = 0.7
    cell_light.omni_range = 9.0
    cell_light.shadow_enabled = false
    root_node.add_child(cell_light)
    _cell_light = cell_light
    var store_light := OmniLight3D.new()
    store_light.position = Vector3(-5.8, 2.6, -8)
    store_light.light_color = Color(0.9, 0.92, 0.95)
    store_light.light_energy = 0.5
    store_light.omni_range = 7.0
    store_light.shadow_enabled = false
    root_node.add_child(store_light)
    # tabelalar
    _fac_sign(root_node, Vector3(-10.3, 3.55, 0), -PI * 0.5, "SCP-096\nCONTAINMENT")
    _fac_sign(root_node, Vector3(1.35, 2.85, -7.0), -PI * 0.5, "HUCRE-01")
    _fac_sign(root_node, Vector3(-1.35, 2.85, -8.1), PI * 0.5, "DEPO")
    _fac_sign(root_node, Vector3(1.35, 2.85, 7.0), -PI * 0.5, "JENERATOR")
    # depo odasinda ganimet kasasi
    var crate_local := Vector3(-5.8, 0, -11.0)
    var crate_world: Vector3 = root_node.to_global(crate_local)
    _spawn_prop("lootcrate.glb", crate_world, 0.4, [[Vector3(0, 0.4, 0), Vector3(1.1, 0.8, 0.8)]])
    _loot_crates.append({"pos": crate_world + Vector3(0, 0.5, 0), "looted": false})
    _build_objective_props(root_node)
    # Ic donanim: Blender jenerator (dogu/guney oda) + belge kasasi (bati/depo kosesi)
    var gen_pos: Vector3 = root_node.to_global(Vector3(8.6, 0.0, 3.5))
    var gen := _spawn_prop("generator.glb", gen_pos, -0.15 + PI * 0.5,
        [[Vector3(0, 0.75, 0), Vector3(1.8, 1.5, 1.0)]])
    if gen != null:
        _facility_props.append(gen)
    var safe_pos: Vector3 = root_node.to_global(Vector3(-8.6, 0.0, -11.5))
    var safe := _spawn_prop("document_safe.glb", safe_pos, -0.15,
        [[Vector3(0, 0.6, 0), Vector3(1.0, 1.2, 0.8)]])
    if safe != null:
        _facility_props.append(safe)
    _build_archive_shelves(root_node, body)
    _build_control_room(root_node)
    _build_cell_window(root_node)
    print("CONTAINMENT FACILITY built at ", root_node.global_position, " doors=", _facility_doors.size())

var _road_signs: Array = []
var _wreck_props: Array = []

var _sun: DirectionalLight3D = null
var _env: Environment = null
var _weather_t: float = 0.0
var _sun_base_rot: Vector3 = Vector3.ZERO
var _sun_base_energy: float = 0.92
var _fog_base: float = 0.0042
var _vol_fog_base: float = 0.012
const WEATHER_CYCLE_SECS: float = 480.0
const STORM_PERIOD: float = 240.0
const STORM_DUR: float = 36.0
const STORM_RAMP: float = 6.0
var _storm_factor: float = 0.0

func _storm_env_at(t: float) -> float:
    var tc: float = fposmod(t, STORM_PERIOD)
    if tc >= STORM_DUR:
        return 0.0
    var e: float = minf(clampf(tc / STORM_RAMP, 0.0, 1.0), clampf((STORM_DUR - tc) / STORM_RAMP, 0.0, 1.0))
    return e * e * (3.0 - 2.0 * e)

func _setup_weather() -> void:
    _sun = get_node_or_null("Sun") as DirectionalLight3D
    var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
    if we != null and we.environment != null:
        _env = we.environment.duplicate() as Environment
        we.environment = _env
        _fog_base = _env.fog_density
        _vol_fog_base = _env.volumetric_fog_density
    if _sun != null:
        _sun_base_rot = _sun.rotation
        _sun_base_energy = _sun.light_energy
    print("WEATHER setup sun=", _sun != null, " env=", _env != null, " fog_base=", _fog_base)

func _update_weather(delta: float) -> void:
    if delta <= 0.0:
        return
    _weather_t += delta
    var phase: float = TAU * _weather_t / WEATHER_CYCLE_SECS
    _storm_factor = _storm_env_at(_weather_t)
    if _sun != null:
        _sun.rotation = _sun_base_rot + Vector3(sin(phase * 2.0 + 1.3) * 0.14, sin(phase) * 0.61, 0.0)
        _sun.light_energy = _sun_base_energy * (1.0 + 0.12 * sin(phase + 0.5)) * (1.0 - 0.35 * _storm_factor)
    if _env != null:
        _env.fog_density = clampf(_fog_base * clampf(1.0 + 0.35 * sin(phase * 2.0 + 0.7), 0.5, 1.5) * (1.0 + 1.1 * _storm_factor), _fog_base * 0.4, _fog_base * 2.8)
        _env.volumetric_fog_density = clampf(_vol_fog_base * clampf(1.0 + 0.4 * sin(phase * 3.0 + 2.1), 0.5, 1.6) * (1.0 + 1.3 * _storm_factor), _vol_fog_base * 0.4, _vol_fog_base * 3.0)

var _well_root: Node3D = null

func _build_well_poi() -> void:
    var wz: float = 700.0
    var wx: float = _path_x(wz) + 7.0
    var holder := Node3D.new()
    holder.position = Vector3(wx, height_at(wx, wz) - 0.05, wz)
    holder.rotation.y = 0.4
    add_child(holder)
    _well_root = holder
    var body := StaticBody3D.new()
    holder.add_child(body)
    var stone := _fac_mat(Color(0.32, 0.32, 0.33), 0.95)
    var stone2 := _fac_mat(Color(0.25, 0.25, 0.26), 0.95)
    var wood := _fac_mat(Color(0.16, 0.11, 0.06), 0.9)
    var dark := _fac_mat(Color(0.015, 0.015, 0.02), 1.0)
    var metal := _fac_mat(Color(0.3, 0.3, 0.32), 0.5)
    metal.metallic = 0.6
    # tas halka: 2 katman x 10 segment (carpismali)
    for layer in range(2):
        var ly: float = 0.28 + float(layer) * 0.55
        for i in range(10):
            var ang: float = TAU * float(i) / 10.0 + float(layer) * 0.31
            var seg_loc := Vector3(cos(ang) * 1.1, ly, sin(ang) * 1.1)
            var seg_rot: float = -ang - PI * 0.5
            var mi := MeshInstance3D.new()
            var bm := BoxMesh.new()
            bm.size = Vector3(0.72, 0.52, 0.34)
            mi.mesh = bm
            mi.material_override = stone if (i + layer) % 2 == 0 else stone2
            mi.position = seg_loc
            mi.rotation.y = seg_rot
            holder.add_child(mi)
            var cs := CollisionShape3D.new()
            var bs := BoxShape3D.new()
            bs.size = bm.size
            cs.shape = bs
            cs.position = seg_loc
            cs.rotation.y = seg_rot
            body.add_child(cs)
    # kuyu karanligi (gorunum)
    var disc := MeshInstance3D.new()
    var dm := CylinderMesh.new()
    dm.top_radius = 0.98
    dm.bottom_radius = 0.98
    dm.height = 0.08
    disc.mesh = dm
    disc.material_override = dark
    disc.position = Vector3(0, 0.35, 0)
    holder.add_child(disc)
    # vinc direkleri + tabla
    _fac_box(holder, body, Vector3(-1.25, 1.55, 0), Vector3(0.16, 2.6, 0.16), wood)
    _fac_box(holder, body, Vector3(1.25, 1.55, 0), Vector3(0.16, 2.6, 0.16), wood)
    _fac_box(holder, body, Vector3(0, 2.78, 0), Vector3(2.75, 0.16, 0.16), wood)
    # makara mili + ip + kova (gorunum)
    var drum := MeshInstance3D.new()
    var drm := CylinderMesh.new()
    drm.top_radius = 0.06
    drm.bottom_radius = 0.06
    drm.height = 2.2
    drum.mesh = drm
    drum.material_override = metal
    drum.position = Vector3(0, 2.55, 0)
    drum.rotation.z = PI * 0.5
    holder.add_child(drum)
    var rope := MeshInstance3D.new()
    var rm := CylinderMesh.new()
    rm.top_radius = 0.02
    rm.bottom_radius = 0.02
    rm.height = 1.3
    rope.mesh = rm
    rope.material_override = wood
    rope.position = Vector3(0, 1.9, 0)
    holder.add_child(rope)
    var bucket := MeshInstance3D.new()
    var bkm := CylinderMesh.new()
    bkm.top_radius = 0.24
    bkm.bottom_radius = 0.17
    bkm.height = 0.32
    bucket.mesh = bkm
    bucket.material_override = metal
    bucket.position = Vector3(0, 1.12, 0)
    holder.add_child(bucket)
    print("WELL POI built at ", holder.global_position)

var _control_room: Node3D = null
var _control_led_mat: StandardMaterial3D = null

var _cell_light: OmniLight3D = null
var _cell_window: Node3D = null
var _cell_warn_level: float = 0.12
var _cell_warn_t: float = 0.0

func _build_cell_window(root_node: Node3D) -> void:
    # Kilitli gozlem penceresi: hucre bolme duvarinda (x=1.6, z=-10.5), koridor yuzunde.
    var holder := Node3D.new()
    holder.position = Vector3(1.6, 0.0, -10.5)
    root_node.add_child(holder)
    _cell_window = holder
    var frame_mat := _fac_mat(Color(0.12, 0.12, 0.13), 0.55)
    frame_mat.metallic = 0.6
    var glass_mat := _fac_mat(Color(0.35, 0.08, 0.06), 0.25)
    glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    glass_mat.albedo_color.a = 0.72
    glass_mat.emission_enabled = true
    glass_mat.emission = Color(0.5, 0.08, 0.05)
    glass_mat.emission_energy_multiplier = 0.35
    _fac_box(holder, null, Vector3(-0.16, 2.22, 0), Vector3(0.1, 0.14, 1.44), frame_mat)
    _fac_box(holder, null, Vector3(-0.16, 1.18, 0), Vector3(0.1, 0.14, 1.44), frame_mat)
    _fac_box(holder, null, Vector3(-0.16, 1.7, -0.68), Vector3(0.1, 1.18, 0.14), frame_mat)
    _fac_box(holder, null, Vector3(-0.16, 1.7, 0.68), Vector3(0.1, 1.18, 0.14), frame_mat)
    _fac_box(holder, null, Vector3(-0.05, 1.7, 0), Vector3(0.05, 0.92, 1.24), glass_mat)
    for bz in [-0.41, 0.0, 0.41]:
        _fac_box(holder, null, Vector3(-0.24, 1.7, bz), Vector3(0.05, 1.0, 0.05), frame_mat)
    _fac_box(holder, null, Vector3(-0.26, 1.32, 0.85), Vector3(0.09, 0.2, 0.15), frame_mat)
    _fac_sign(root_node, Vector3(1.28, 2.5, -10.5), -PI * 0.5, "HUCRE-01\nKILITLI")

func _update_cell_warning(delta: float) -> void:
    _cell_warn_t += delta
    var lvl: float = 0.12
    if _scp096 != null and is_instance_valid(_scp096):
        var st: int = int(_scp096.get("_state"))
        if st == 2:
            lvl = 1.0
        elif st == 1:
            lvl = 0.6
        elif _facility_root != null and player != null:
            var door_w: Vector3 = _facility_root.to_global(Vector3(1.6, 0, -7.0))
            lvl = 0.45 if player.global_position.distance_to(door_w) < 12.0 else 0.12
    _cell_warn_level = lvl
    if _cell_light != null:
        var e: float = lerpf(0.5, 2.2, lvl)
        if lvl >= 0.99 and sin(_cell_warn_t * 10.0) <= 0.0:
            e *= 0.25
        _cell_light.light_energy = e

func _build_control_room(root_node: Node3D) -> void:
    # Kontrol konsolu: bati holu guneyi, bati duvari boyunca (guney kapisini kapatmaz).
    var holder := Node3D.new()
    holder.position = Vector3(-9.3, 0.0, 9.5)
    holder.rotation.y = -PI * 0.5
    root_node.add_child(holder)
    _control_room = holder
    var sbody := StaticBody3D.new()
    holder.add_child(sbody)
    var desk_mat := _fac_mat(Color(0.14, 0.15, 0.16), 0.6)
    var dark_mat := _fac_mat(Color(0.08, 0.09, 0.1), 0.7)
    var metal_mat := _fac_mat(Color(0.3, 0.3, 0.32), 0.5)
    metal_mat.metallic = 0.6
    _control_led_mat = _fac_mat(Color(0.4, 0.05, 0.04), 0.4)
    _control_led_mat.emission_enabled = true
    _control_led_mat.emission = Color(1.0, 0.15, 0.1)
    _control_led_mat.emission_energy_multiplier = 1.5
    var screen_cols: Array = [Color(0.08, 0.35, 0.18), Color(0.15, 0.28, 0.42), Color(0.45, 0.08, 0.06)]
    # masa
    _fac_box(holder, sbody, Vector3(0, 0.78, 0), Vector3(2.4, 0.08, 0.8), desk_mat)
    _fac_box(holder, sbody, Vector3(-1.1, 0.39, 0), Vector3(0.08, 0.78, 0.7), desk_mat)
    _fac_box(holder, sbody, Vector3(1.1, 0.39, 0), Vector3(0.08, 0.78, 0.7), desk_mat)
    # monitorler (ekranlar -z yonune bakar: holder rotasyonu east'e cevirir)
    for mi2 in range(3):
        var mx: float = -0.8 + float(mi2) * 0.8
        _fac_box(holder, null, Vector3(mx, 1.05, 0.18), Vector3(0.07, 0.5, 0.07), dark_mat)
        var mon := MeshInstance3D.new()
        var mm2 := BoxMesh.new()
        mm2.size = Vector3(0.72, 0.46, 0.05)
        mon.mesh = mm2
        mon.material_override = dark_mat
        mon.position = Vector3(mx, 1.42, 0.12)
        mon.rotation.x = -0.12
        holder.add_child(mon)
        var scr := MeshInstance3D.new()
        var sm2 := BoxMesh.new()
        sm2.size = Vector3(0.64, 0.38, 0.02)
        scr.mesh = sm2
        var smat := _fac_mat(screen_cols[mi2], 0.35)
        smat.emission_enabled = true
        smat.emission = screen_cols[mi2]
        smat.emission_energy_multiplier = 1.1
        scr.material_override = smat
        scr.position = Vector3(mx, 1.42, 0.085)
        scr.rotation.x = -0.12
        holder.add_child(scr)
        _fac_box(holder, null, Vector3(mx, 0.84, -0.18), Vector3(0.55, 0.03, 0.18), dark_mat)
    # sandalye
    _fac_box(holder, null, Vector3(0, 0.5, -0.95), Vector3(0.55, 0.07, 0.5), dark_mat)
    _fac_box(holder, null, Vector3(0, 0.98, -1.18), Vector3(0.55, 0.62, 0.06), dark_mat)
    _fac_box(holder, null, Vector3(0, 0.25, -0.95), Vector3(0.08, 0.5, 0.08), metal_mat)
    # server rafi + LED seridi
    _fac_box(holder, sbody, Vector3(1.75, 1.0, 0.1), Vector3(0.7, 2.0, 0.6), dark_mat)
    _fac_box(holder, null, Vector3(1.75, 1.72, -0.22), Vector3(0.5, 0.06, 0.03), _control_led_mat)
    _fac_box(holder, null, Vector3(1.75, 1.35, -0.22), Vector3(0.5, 0.04, 0.03), metal_mat)
    _fac_box(holder, null, Vector3(1.75, 0.95, -0.22), Vector3(0.5, 0.04, 0.03), metal_mat)
    print("CONTROL ROOM built")

func _build_archive_shelves(root_node: Node3D, body: StaticBody3D) -> void:
    # Arsiv raflari: bati holu kuzey duvari (x=-10) boyunca 3 unit, dosya kutulariyla dolu.
    var frame_mat := _fac_mat(Color(0.17, 0.21, 0.19), 0.6)
    frame_mat.metallic = 0.35
    var file_colors: Array = [Color(0.45, 0.38, 0.30), Color(0.30, 0.35, 0.42), Color(0.40, 0.30, 0.25), Color(0.35, 0.40, 0.35)]
    var file_mats: Array = []
    for fc in file_colors:
        file_mats.append(_fac_mat(fc, 0.9))
    for unit_z in [-11.0, -8.0, -5.0]:
        var holder := Node3D.new()
        holder.position = Vector3(-9.15, 0.0, unit_z)
        root_node.add_child(holder)
        var sbody := StaticBody3D.new()
        holder.add_child(sbody)
        _fac_box(holder, sbody, Vector3(0, 1.0, -1.2), Vector3(0.45, 2.0, 0.06), frame_mat)
        _fac_box(holder, sbody, Vector3(0, 1.0, 1.2), Vector3(0.45, 2.0, 0.06), frame_mat)
        _fac_box(holder, sbody, Vector3(-0.22, 1.0, 0), Vector3(0.04, 2.0, 2.4), frame_mat)
        var ui: int = _archive_shelves.size()
        for lvl in range(4):
            var ly: float = 0.25 + float(lvl) * 0.55
            _fac_box(holder, sbody, Vector3(0, ly, 0), Vector3(0.45, 0.05, 2.4), frame_mat)
            if lvl < 3:
                for fi in range(7):
                    if (fi + lvl + ui) % 5 == 4:
                        continue # bosluk
                    var fz: float = -0.95 + float(fi) * 0.32
                    var fmat: Material = file_mats[(fi + lvl * 2 + ui) % file_mats.size()]
                    _fac_box(holder, null, Vector3(0.02, ly + 0.19, fz), Vector3(0.3, 0.34, 0.09), fmat)
        _archive_shelves.append(holder)
    print("ARCHIVE SHELVES built ", _archive_shelves.size())

func _build_road_signs() -> void:
    # Patika boyunca yon tabelalari: spawn'dan yaklasan oyuncuya donuk yuzler.
    var defs: Array = [
        [168.0, 3.5, "ATES"],
        [188.0, 3.5, "TESIS"],
        [232.0, -3.5, "BARIYER"],
        [290.0, 3.5, "KULE"],
        [505.0, -3.5, "KULUBE"],
    ]
    var post_mat := _fac_mat(Color(0.16, 0.11, 0.06), 0.9)
    var board_mat := _fac_mat(Color(0.28, 0.22, 0.14), 0.85)
    for d in defs:
        var z: float = float(d[0])
        var off: float = float(d[1])
        var txt: String = String(d[2])
        var x: float = _path_x(z) + off
        var holder := Node3D.new()
        holder.position = Vector3(x, height_at(x, z) - 0.05, z)
        holder.rotation.y = PI + off * 0.01
        add_child(holder)
        var body := StaticBody3D.new()
        holder.add_child(body)
        _fac_box(holder, body, Vector3(0, 0.8, 0), Vector3(0.14, 1.6, 0.14), post_mat)
        _fac_box(holder, body, Vector3(0, 1.45, 0), Vector3(1.5, 0.55, 0.06), board_mat)
        var lab := Label3D.new()
        lab.text = txt
        lab.font_size = 48
        lab.pixel_size = 0.006
        lab.modulate = Color(0.92, 0.88, 0.78)
        lab.outline_size = 6
        lab.outline_modulate = Color(0, 0, 0, 0.8)
        lab.position = Vector3(0, 1.45, -0.06)
        holder.add_child(lab)
        _road_signs.append(holder)
    print("ROAD SIGNS built ", _road_signs.size())

func _fac_sign(parent: Node, loc: Vector3, yaw: float, text: String) -> void:
    var lab := Label3D.new()
    lab.text = text
    lab.font_size = 72
    lab.pixel_size = 0.008
    lab.modulate = Color(0.85, 0.85, 0.85)
    lab.outline_size = 8
    lab.outline_modulate = Color(0, 0, 0, 0.8)
    lab.position = loc
    lab.rotation.y = yaw
    parent.add_child(lab)

func _update_facility_doors(delta: float) -> void:
    if _facility_doors.is_empty():
        return
    var pp: Vector3 = player.global_position
    for d in _facility_doors:
        var pivot: Node3D = d["pivot"]
        var closed: Vector3 = d["closed"]
        var world_closed: Vector3 = _facility_root.to_global(closed)
        var open_amt: float = 0.0
        if pp.distance_to(world_closed) < 4.2:
            open_amt = 1.0
        var target_pos: Vector3 = closed + (d["open_off"] as Vector3) * open_amt
        pivot.position = pivot.position.lerp(target_pos, clampf(delta * 5.0, 0.0, 1.0))
        var shape: CollisionShape3D = d["shape"]
        shape.set_deferred("disabled", pivot.position.distance_to(closed) > 0.9)

func _build_objective_props(root_node: Node3D) -> void:
    var paper_mat := StandardMaterial3D.new()
    paper_mat.albedo_color = Color(0.85, 0.83, 0.75)
    paper_mat.emission_enabled = true
    paper_mat.emission = Color(0.85, 0.83, 0.75)
    paper_mat.emission_energy_multiplier = 0.35
    var doc_locals: Array = [Vector3(0, 1.0, -12.5), Vector3(-5.8, 1.0, -8.0), Vector3(5.8, 1.0, 10.0)]
    var di: int = 0
    for lpv in doc_locals:
        var lp: Vector3 = lpv
        var holder := Node3D.new()
        holder.position = lp
        root_node.add_child(holder)
        var paper := MeshInstance3D.new()
        var bm := BoxMesh.new()
        bm.size = Vector3(0.34, 0.03, 0.44)
        paper.mesh = bm
        paper.material_override = paper_mat
        paper.rotation.y = 0.4 + float(di) * 0.7
        paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        holder.add_child(paper)
        _obj_pickups.append({"node": holder, "base": lp, "taken": false, "phase": float(di) * 1.7})
        di += 1
    # guc anahtari (jenerator odasi)
    var sw := Node3D.new()
    sw.position = Vector3(8.8, 0, 12.5)
    root_node.add_child(sw)
    _obj_switch_node = sw
    _fac_box(sw, null, Vector3(0, 0.7, 0), Vector3(0.5, 1.4, 0.35), _fac_mat(Color(0.16, 0.16, 0.17), 0.8))
    var lever := MeshInstance3D.new()
    var lbm := BoxMesh.new()
    lbm.size = Vector3(0.08, 0.5, 0.08)
    lever.mesh = lbm
    lever.material_override = _fac_mat(Color(0.55, 0.08, 0.05), 0.5)
    lever.position = Vector3(0, 1.55, -0.22)
    lever.rotation.x = 0.4
    sw.add_child(lever)
    _obj_power_light = OmniLight3D.new()
    _obj_power_light.position = Vector3(8.8, 2.4, 12.5)
    _obj_power_light.light_color = Color(1.0, 0.3, 0.25)
    _obj_power_light.light_energy = 0.5
    _obj_power_light.omni_range = 6.0
    _obj_power_light.shadow_enabled = false
    root_node.add_child(_obj_power_light)
    # cikis noktasi (tesis disi batida)
    var ex := Node3D.new()
    ex.position = Vector3(-13.5, 0, 0)
    root_node.add_child(ex)
    _obj_exit_node = ex
    var post_mat := _fac_mat(Color(0.16, 0.16, 0.17), 0.8)
    _fac_box(ex, null, Vector3(0, 1.5, -1.1), Vector3(0.25, 3.0, 0.25), post_mat)
    _fac_box(ex, null, Vector3(0, 1.5, 1.1), Vector3(0.25, 3.0, 0.25), post_mat)
    _fac_box(ex, null, Vector3(0, 3.0, 0), Vector3(0.25, 0.3, 2.5), post_mat)
    _fac_sign(ex, Vector3(-0.2, 3.45, 0), -PI * 0.5, "CIKIS")
    _obj_exit_light = OmniLight3D.new()
    _obj_exit_light.position = Vector3(0, 2.2, 0)
    _obj_exit_light.light_color = Color(1.0, 0.3, 0.25)
    _obj_exit_light.light_energy = 0.6
    _obj_exit_light.omni_range = 7.0
    _obj_exit_light.shadow_enabled = false
    ex.add_child(_obj_exit_light)
    print("OBJECTIVE PROPS built docs=", _obj_pickups.size())

func _update_objective_label() -> void:
    if _obj_label == null:
        return
    if _obj_done:
        _obj_label.text = "HEDEF TAMAM — KACIS BASARILI"
    elif _obj_power_on:
        _obj_label.text = "HEDEF: CIKISA ULAS"
    elif _obj_docs >= _obj_docs_total:
        _obj_label.text = "HEDEF: Jeneratoru calistir"
    else:
        _obj_label.text = "HEDEF: Belgeler %d/%d" % [_obj_docs, _obj_docs_total]

func _update_objectives(delta: float) -> void:
    if _obj_done or player == null:
        return
    var pp: Vector3 = player.global_position
    for p in _obj_pickups:
        if bool(p.get("taken", false)):
            continue
        var node: Node3D = p["node"]
        var base: Vector3 = p["base"]
        node.rotation.y += delta * 1.5
        node.position = base + Vector3(0, sin(_elapsed_time * 2.0 + float(p["phase"])) * 0.06, 0)
        if pp.distance_to(node.global_position) < 2.2:
            p["taken"] = true
            node.visible = false
            _obj_docs += 1
            _update_objective_label()
            if _obj_docs >= _obj_docs_total:
                _show_message("TUM BELGELER TAMAM — JENERATORU CALISTIR")
            else:
                _show_message("BELGE TOPLANDI (%d/%d)" % [_obj_docs, _obj_docs_total])
            print("OBJECTIVE doc ", _obj_docs, "/", _obj_docs_total)
    if _obj_docs >= _obj_docs_total and not _obj_power_on and _obj_switch_node != null:
        if pp.distance_to(_obj_switch_node.global_position) < 2.4:
            _obj_power_on = true
            if _obj_power_light:
                _obj_power_light.light_color = Color(0.4, 1.0, 0.5)
                _obj_power_light.light_energy = 1.2
            if _obj_exit_light:
                _obj_exit_light.light_color = Color(0.4, 1.0, 0.5)
                _obj_exit_light.light_energy = 1.2
            _show_message("GUC ACILDI — CIKISA GIT")
            _update_objective_label()
            print("OBJECTIVE POWER ON")
    if _obj_power_on and _obj_exit_node != null and pp.distance_to(_obj_exit_node.global_position) < 2.6:
        _obj_done = true
        _show_message("KACIS BASARILI!")
        _update_objective_label()
        print("OBJECTIVE COMPLETE")

func _build_hiding_spots() -> void:
    var locker_mat := _fac_mat(Color(0.13, 0.14, 0.15), 0.6)
    var slit_mat := _fac_mat(Color(0.55, 0.55, 0.55), 0.4)
    if _facility_root != null:
        _fac_box(_facility_root, null, Vector3(-1.05, 1.1, -5.0), Vector3(0.9, 2.2, 0.9), locker_mat)
        _fac_box(_facility_root, null, Vector3(-0.58, 1.55, -5.0), Vector3(0.04, 0.06, 0.5), slit_mat)
        _hide_spots.append(_facility_root.to_global(Vector3(-1.05, 0, -5.0)))
    var ox: float = _path_x(185.0) - 6.0
    var oz: float = 185.0
    var holder := Node3D.new()
    holder.position = Vector3(ox, height_at(ox, oz), oz)
    holder.rotation.y = 0.4
    add_child(holder)
    _fac_box(holder, null, Vector3(0, 1.1, 0), Vector3(0.9, 2.2, 0.9), locker_mat)
    _fac_box(holder, null, Vector3(0, 1.55, 0.47), Vector3(0.5, 0.06, 0.04), slit_mat)
    _hide_spots.append(holder.global_position)
    print("HIDE SPOTS built ", _hide_spots.size())

func _update_hiding() -> void:
    _player_hidden = false
    for spv in _hide_spots:
        var wp: Vector3 = spv
        var d2: float = Vector2(player.global_position.x - wp.x, player.global_position.z - wp.z).length()
        if d2 < 1.7:
            _player_hidden = true
            break
    if _scp096 != null and is_instance_valid(_scp096):
        _scp096.set("_player_hidden", _player_hidden)

func _set_sprint_blocked(block: bool) -> void:
    if _run_action == &"":
        return
    if block:
        _run_events_saved = InputMap.action_get_events(_run_action)
        InputMap.action_erase_events(_run_action)
        print("SPRINT BLOCKED (stamina bitti)")
    else:
        InputMap.action_erase_events(_run_action)
        for e in _run_events_saved:
            InputMap.action_add_event(_run_action, e)
        print("SPRINT RESTORED")

func _update_stamina(delta: float) -> void:
    if _ui_open or player == null:
        return
    if _run_action == &"":
        var ra: Variant = player.get("run_action")
        if ra != null:
            _run_action = StringName(String(ra))
    var vel: Vector3 = player.get("velocity")
    var hspeed: float = Vector2(vel.x, vel.z).length()
    var sprinting: bool = hspeed > 7.5
    if not sprinting:
        var sm: Object = player.get("state_machine")
        if sm != null and String(sm.get("curr_state_name")) == "Run":
            sprinting = true
    if sprinting and hspeed > 1.0:
        _stamina = maxf(0.0, _stamina - delta * 20.0)
        _stam_delay = 0.9
        if _stamina <= 0.0 and not _stam_exhausted:
            _stam_exhausted = true
            _set_sprint_blocked(true)
    else:
        _stam_delay -= delta
        if _stam_delay <= 0.0:
            _stamina = minf(100.0, _stamina + delta * 14.0)
        if _stam_exhausted and _stamina >= 30.0:
            _stam_exhausted = false
            _set_sprint_blocked(false)
    if _stamina_bar:
        _stamina_bar.value = _stamina
    if _stam_fill:
        _stam_fill.bg_color = Color(0.35, 0.35, 0.35) if _stam_exhausted else Color(0.8, 0.8, 0.8)

func _update_proximity(delta: float) -> void:
    # SCP yakinlik geri bildirimi: nabiz UI + hafif ekran titremesi + BPM senkron sentez nabiz sesi.
    if player == null or _ui_open:
        _prox_level = 0.0
        _shake_z = 0.0
        if _pulse_label:
            _pulse_label.modulate.a = 0.0
        return
    var dist: float = 9999.0
    if _scp096 != null and is_instance_valid(_scp096):
        dist = player.global_position.distance_to(_scp096.global_position)
    _prox_level = clampf(1.0 - dist / PROX_RANGE, 0.0, 1.0) if dist < PROX_RANGE else 0.0
    _prox_bpm = int(round(lerpf(62.0, 145.0, _prox_level))) if _prox_level > 0.0 else 62
    _pulse_phase += delta * (float(_prox_bpm) / 60.0) * TAU
    var cycle: int = int(floor(_pulse_phase / TAU))
    if cycle > _pulse_prev_cycle:
        _pulse_prev_cycle = cycle
        if _prox_level > 0.05 and _pulse_player != null:
            _pulse_player.volume_db = lerpf(-22.0, -6.0, _prox_level)
            _pulse_player.pitch_scale = lerpf(0.9, 1.25, _prox_level)
            _pulse_player.play()
            _pulse_beat_count += 1
    var pulse: float = 0.5 + 0.5 * sin(_pulse_phase)
    if _pulse_label:
        if _prox_level > 0.01:
            _pulse_label.text = "NABIZ: %d" % _prox_bpm
            _pulse_label.modulate.a = _prox_level * (0.35 + 0.65 * pulse)
        else:
            _pulse_label.modulate.a = 0.0
    var amp: float = _prox_level * _prox_level * 0.012
    _shake_z = amp * (sin(_pulse_phase * 9.0) * 0.6 + sin(_pulse_phase * 5.3 + 1.7) * 0.4)

func _update_injury(delta: float) -> void:
    if delta <= 0.0 or player == null:
        return
    _injury_t += delta
    if _bleeding:
        _health = maxf(0.0, _health - _bleed_rate * delta)
        if _health <= 0.0 and not _respawn_pending:
            print("BLEED OUT - respawn")
            _respawn_player()
            _show_message("KAN KAYBINDAN OLDUN... HALA BURADASIN.")
    elif _health > 0.0 and _health < 100.0 and not _ui_open and _hunger > 20.0 and _thirst > 20.0 and (_injury_t - _last_damage_t) >= REGEN_DELAY:
        _health = minf(100.0, _health + REGEN_RATE * delta)
    # yarali hiz cezasi: dusuk saglikta yuruma/kosma hizlari kisilir
    if _base_walk_speed < 0.0:
        _base_walk_speed = float(player.get("walk_speed"))
        _base_run_speed = float(player.get("run_speed"))
    if _base_walk_speed > 0.0 and _base_run_speed > 0.0:
        var f: float = 0.75 if _health < INJURED_HP else 1.0
        player.set("walk_speed", _base_walk_speed * f)
        player.set("run_speed", _base_run_speed * f)
    _inj_hud_t += delta
    if _inj_hud_t >= 0.25:
        _inj_hud_t = 0.0
        _update_inventory_hud()
        _update_survival_labels()

func _setup_inventory() -> void:
    var slots: Array = [
        ["pistol", 1], ["custom_rifle", 1], ["shotgun", 1], ["sniper", 1], ["rocket", 1],
        ["bandage", 3], ["canned_food", 2], ["water_bottle", 2], ["ammo_light", 30], ["stick_grenade", 2],
    ]
    _inv = SwiftInventory.new()
    _inv.size = 30
    for i in range(slots.size()):
        var entry: Array = slots[i]
        var data := load("res://assets/inventory/items/" + String(entry[0]) + ".tres") as SwiftItemData
        if data:
            _inv.set_stack_from_data(i, data, int(entry[1]))
    _inv.on_change.connect(_update_inventory_hud)
    var layer := CanvasLayer.new()
    layer.name = "InventoryUI"
    add_child(layer)
    _dmg_rect = ColorRect.new()
    _dmg_rect.color = Color(0.92, 0.92, 0.92, 0.0)
    _dmg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
    _dmg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
    layer.add_child(_dmg_rect)
    # Ust sol: can + agirlik
    var hud := VBoxContainer.new()
    hud.position = Vector2(14, 12)
    hud.add_theme_constant_override("separation", 4)
    layer.add_child(hud)
    _health_bar = ProgressBar.new()
    _health_bar.custom_minimum_size = Vector2(220, 14)
    _health_bar.max_value = 100.0
    _health_bar.value = 100.0
    _health_bar.show_percentage = false
    var hb_bg := StyleBoxFlat.new()
    hb_bg.bg_color = Color(0.04, 0.04, 0.04, 0.85)
    hb_bg.border_color = Color(0.45, 0.45, 0.45)
    hb_bg.border_width_left = 1
    hb_bg.border_width_top = 1
    hb_bg.border_width_right = 1
    hb_bg.border_width_bottom = 1
    _health_fill = StyleBoxFlat.new()
    _health_fill.bg_color = Color(0.85, 0.85, 0.85)
    _health_bar.add_theme_stylebox_override("background", hb_bg)
    _health_bar.add_theme_stylebox_override("fill", _health_fill)
    hud.add_child(_health_bar)
    _weight_label = Label.new()
    _weight_label.add_theme_font_size_override("font_size", 15)
    _weight_label.add_theme_color_override("font_color", Color(0.72, 0.72, 0.72))
    _weight_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
    _weight_label.add_theme_constant_override("shadow_offset_x", 1)
    _weight_label.add_theme_constant_override("shadow_offset_y", 2)
    hud.add_child(_weight_label)
    _survival_label = Label.new()
    _survival_label.add_theme_font_size_override("font_size", 15)
    _survival_label.add_theme_color_override("font_color", Color(0.66, 0.66, 0.66))
    _survival_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
    _survival_label.add_theme_constant_override("shadow_offset_x", 1)
    _survival_label.add_theme_constant_override("shadow_offset_y", 2)
    hud.add_child(_survival_label)
    _obj_label = Label.new()
    _obj_label.add_theme_font_size_override("font_size", 15)
    _obj_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.85))
    _obj_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
    _obj_label.add_theme_constant_override("shadow_offset_x", 1)
    _obj_label.add_theme_constant_override("shadow_offset_y", 2)
    hud.add_child(_obj_label)
    _stamina_bar = ProgressBar.new()
    _stamina_bar.custom_minimum_size = Vector2(220, 8)
    _stamina_bar.max_value = 100.0
    _stamina_bar.value = 100.0
    _stamina_bar.show_percentage = false
    var sb_bg := StyleBoxFlat.new()
    sb_bg.bg_color = Color(0.04, 0.04, 0.04, 0.85)
    sb_bg.border_color = Color(0.45, 0.45, 0.45)
    sb_bg.border_width_left = 1
    sb_bg.border_width_top = 1
    sb_bg.border_width_right = 1
    sb_bg.border_width_bottom = 1
    _stam_fill = StyleBoxFlat.new()
    _stam_fill.bg_color = Color(0.8, 0.8, 0.8)
    _stamina_bar.add_theme_stylebox_override("background", sb_bg)
    _stamina_bar.add_theme_stylebox_override("fill", _stam_fill)
    hud.add_child(_stamina_bar)
    _roster_label = Label.new()
    _roster_label.add_theme_font_size_override("font_size", 15)
    _roster_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.85))
    _roster_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
    _roster_label.add_theme_constant_override("shadow_offset_x", 1)
    _roster_label.add_theme_constant_override("shadow_offset_y", 2)
    _roster_label.visible = false
    hud.add_child(_roster_label)
    _compass_label = Label.new()
    _compass_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
    _compass_label.offset_left = -170
    _compass_label.offset_right = 170
    _compass_label.offset_top = 10
    _compass_label.offset_bottom = 36
    _compass_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _compass_label.add_theme_font_size_override("font_size", 16)
    _compass_label.add_theme_color_override("font_color", Color(0.62, 0.62, 0.62))
    _compass_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
    _compass_label.add_theme_constant_override("shadow_offset_x", 1)
    _compass_label.add_theme_constant_override("shadow_offset_y", 2)
    layer.add_child(_compass_label)
    _scp_warn_label = Label.new()
    _scp_warn_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
    _scp_warn_label.offset_left = -240
    _scp_warn_label.offset_right = 240
    _scp_warn_label.offset_top = 44
    _scp_warn_label.offset_bottom = 70
    _scp_warn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _scp_warn_label.add_theme_font_size_override("font_size", 17)
    _scp_warn_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
    _scp_warn_label.add_theme_constant_override("shadow_offset_x", 1)
    _scp_warn_label.add_theme_constant_override("shadow_offset_y", 2)
    _scp_warn_label.modulate.a = 0.0
    _scp_warn_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    layer.add_child(_scp_warn_label)
    _pulse_label = Label.new()
    _pulse_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
    _pulse_label.offset_left = -240
    _pulse_label.offset_right = 240
    _pulse_label.offset_top = 72
    _pulse_label.offset_bottom = 94
    _pulse_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _pulse_label.add_theme_font_size_override("font_size", 15)
    _pulse_label.add_theme_color_override("font_color", Color(0.95, 0.55, 0.5))
    _pulse_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
    _pulse_label.add_theme_constant_override("shadow_offset_x", 1)
    _pulse_label.add_theme_constant_override("shadow_offset_y", 2)
    _pulse_label.modulate.a = 0.0
    _pulse_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    layer.add_child(_pulse_label)
    _minimap = Minimap.new()
    _minimap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
    _minimap.offset_left = -148
    _minimap.offset_right = -16
    _minimap.offset_top = 12
    _minimap.offset_bottom = 144
    _minimap.player = player
    _minimap.cam = _find_camera_in(player)
    _minimap.zombies = _zombies
    _minimap.crates = _loot_crates
    _minimap.campfire_pos = _campfire_pos
    _minimap.has_campfire = true
    _minimap.scp = _scp096
    layer.add_child(_minimap)
    _msg_label = Label.new()
    _msg_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
    _msg_label.offset_left = -320
    _msg_label.offset_right = 320
    _msg_label.offset_top = -152
    _msg_label.offset_bottom = -120
    _msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _msg_label.add_theme_font_size_override("font_size", 20)
    _msg_label.add_theme_color_override("font_color", Color(0.92, 0.92, 0.92))
    _msg_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
    _msg_label.add_theme_constant_override("shadow_offset_x", 2)
    _msg_label.add_theme_constant_override("shadow_offset_y", 3)
    _msg_label.modulate.a = 0.0
    _msg_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    layer.add_child(_msg_label)
    # Hotbar (alt orta)
    _hotbar = SwiftHotbar.new()
    _hotbar.swift_inventory = _inv
    _hotbar.inventory_size = 30
    _hotbar.start_address = 0
    _hotbar.slot_count = 10
    _hotbar.slot_size = Vector2i(64, 64)
    _hotbar.separation = Vector2i(6, 6)
    var acts: Array[StringName] = []
    for n in range(1, 10):
        acts.append(StringName("hotbar_" + str(n)))
    acts.append(&"hotbar_0")
    _hotbar.selection_actions = acts
    _hotbar.next_action = &""
    _hotbar.previous_action = &""
    _hotbar.auto_persist = true
    _hotbar.save_path = "user://saves/player_inv.tres"
    _hotbar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
    _hotbar.offset_left = -340.0
    _hotbar.offset_right = 340.0
    _hotbar.offset_top = -82.0
    _hotbar.offset_bottom = -12.0
    layer.add_child(_hotbar)
    _hotbar.selection_changed.connect(_on_hotbar_selection_changed)
    _hotbar.item_activated.connect(_on_item_activated)
    # Sirt cantasi paneli (I)
    _backpack_panel = PanelContainer.new()
    var bag_style := StyleBoxFlat.new()
    bag_style.bg_color = Color(0.03, 0.03, 0.03, 0.96)
    bag_style.border_color = Color(0.48, 0.48, 0.48)
    bag_style.border_width_left = 1
    bag_style.border_width_top = 1
    bag_style.border_width_right = 1
    bag_style.border_width_bottom = 1
    bag_style.content_margin_left = 14
    bag_style.content_margin_right = 14
    bag_style.content_margin_top = 12
    bag_style.content_margin_bottom = 12
    _backpack_panel.add_theme_stylebox_override("panel", bag_style)
    _backpack_panel.set_anchors_preset(Control.PRESET_CENTER)
    _backpack_panel.offset_left = -330.0
    _backpack_panel.offset_right = 330.0
    _backpack_panel.offset_top = -250.0
    _backpack_panel.offset_bottom = 250.0
    _backpack_panel.visible = false
    var vb := VBoxContainer.new()
    vb.add_theme_constant_override("separation", 8)
    _backpack_panel.add_child(vb)
    var title := Label.new()
    title.text = "CANTA  (I / TAB ile kapat)"
    title.add_theme_font_size_override("font_size", 20)
    title.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    vb.add_child(title)
    var grid := SwiftGrid.new()
    grid.swift_inventory = _inv
    grid.inventory_size = 30
    grid.slot_size = Vector2i(64, 64)
    grid.separation = Vector2i(6, 6)
    grid.max_columns = 10
    vb.add_child(grid)
    layer.add_child(_backpack_panel)
    _update_inventory_hud()
    print("INVENTORY SETUP done")

func _toggle_backpack() -> void:
    if _backpack_panel == null:
        return
    _backpack_panel.visible = not _backpack_panel.visible

func _update_inventory_hud(_t: int = 0, _f: int = -1, _to: int = -1) -> void:
    if _health_bar:
        _health_bar.value = _health
        if _health_fill:
            if _health > 35.0:
                _health_fill.bg_color = Color(0.85, 0.85, 0.85)
            elif _health > 15.0:
                _health_fill.bg_color = Color(0.5, 0.5, 0.5)
            else:
                _health_fill.bg_color = Color(0.28, 0.28, 0.28)
    if _weight_label and _inv:
        var total := 0.0
        for address in range(_inv.size):
            if _inv.has_stack(address):
                var stack := _inv.get_stack(address)
                var w: float = float(INV_WEIGHTS.get(String(stack.item_data.id), 0.5))
                total += w * float(stack.amount)
        var over := total > INV_CAPACITY
        _weight_label.text = "Agirlik: %.1f / %.0f kg%s" % [total, INV_CAPACITY, "  —  ASIRI YUK" if over else ""]
        _weight_label.add_theme_color_override("font_color", Color(1, 1, 1) if over else Color(0.72, 0.72, 0.72))
    _update_survival_labels()
    _update_objective_label()

func _on_hotbar_selection_changed(_index: int, address: int) -> void:
    if _syncing_hotbar:
        return
    if address < 0 or address > 4:
        return
    var wm := player.get_node_or_null("WeaponManager")
    if wm:
        # Jeheno API: silah ID'leri 1..5 (pistol=1, rifle=2, shotgun=3, sniper=4, rocket=5)
        # exit_weapon eski silahi gizler + yeni silahi acar (enter tek basina gizlemez)
        # weapon_index de senkron tutulur (tekerlek gecisi goreceli calissin)
        var stack_map := {0: 1, 1: 0, 2: 2, 3: 3, 4: 4}
        wm.set("weapon_index", int(stack_map[address]))
        _last_wm_index = int(stack_map[address])
        if wm.get("current_weapon") == null:
            wm.call("enter_weapon", address + 1)
        else:
            wm.call("exit_weapon", address + 1)

func _on_item_activated(address: int, stack: SwiftItemStack) -> void:
    var id := String(stack.item_data.id)
    match id:
        "bandage":
            if _health >= 100.0:
                print("CAN DOLU - sargi kullanilmadi")
                return
            if _inv.try_remove(address, 1) == OK:
                _health = minf(100.0, _health + 35.0)
                if _bleeding:
                    _bleeding = false
                    _bleed_rate = 0.0
                    _show_message("KANAMA DURDU")
                print("BANDAGE used, health=", _health)
        "canned_food":
            if _hunger >= 98.0 and _health >= 100.0:
                print("TOK - yemek kullanilmadi")
                _update_inventory_hud()
                return
            if _inv.try_remove(address, 1) == OK:
                _hunger = minf(100.0, _hunger + 45.0)
                _health = minf(100.0, _health + 8.0)
                print("FOOD used, hunger=", _hunger, " health=", _health)
        "water_bottle":
            if _thirst >= 98.0 and _health >= 100.0:
                print("SUSUZLUK YOK - su kullanilmadi")
                _update_inventory_hud()
                return
            if _inv.try_remove(address, 1) == OK:
                _thirst = minf(100.0, _thirst + 50.0)
                _health = minf(100.0, _health + 3.0)
                print("WATER used, thirst=", _thirst, " health=", _health)
        "stick_grenade":
            _throw_grenade(address)
        "pistol", "custom_rifle", "shotgun", "sniper", "rocket":
            _on_hotbar_selection_changed(address, address)
        _:
            print("ITEM ACTIVATED: ", id)
    _update_inventory_hud()

func _take_bag_screenshot() -> void:
    _backpack_panel.visible = true
    await get_tree().create_timer(2.0).timeout
    var img := get_viewport().get_texture().get_image()
    var path := ProjectSettings.globalize_path("user://bag_shot.png")
    img.save_png(path)
    print("BAG_SHOT_SAVED:", path)
    get_tree().quit()

func _apply_saved_settings() -> void:
    var d := SettingsStore.load_all()
    SettingsStore.apply_graphics_preset(int(d.get("graphics_preset", 3)))
    SettingsStore.set_adaptive(bool(d.get("adaptive", false)))
    SettingsStore.apply_audio(d)
    SettingsStore.apply_window(d)
    var holder := player.get_node_or_null("CameraHolder")
    if holder:
        var sens: float = float(d.get("mouse_sens", 1.0))
        _mp_sens = sens
        holder.set("x_axis_sensibility", 0.05 * sens)
        holder.set("y_axis_sensibility", 0.05 * sens)
    var cam := _find_camera_in(player)
    if cam:
        cam.fov = clampf(float(d.get("fov", 102.0)), 70.0, 120.0)
        print("FOV APPLIED ", cam.fov)
    var rect := player.get_node_or_null("BodycamLayer/BodycamRect") as ColorRect
    if rect and rect.material is ShaderMaterial:
        var v: float = float(d.get("bodycam", 0.7))
        var m := rect.material as ShaderMaterial
        m.set_shader_parameter("fisheye_strength", 0.55 * v)
        m.set_shader_parameter("noise_intensity", 0.09 * v)
        m.set_shader_parameter("chroma_strength", 0.008 * v)
        m.set_shader_parameter("scanline_intensity", 0.015 * v)
    print("SETTINGS APPLIED preset=", d.get("graphics_preset"))

func _mp_tick_respawn(delta: float) -> void:
    if not _respawn_pending:
        return
    _respawn_t -= delta
    if _respawn_t > 0.0:
        return
    _respawn_pending = false
    player.set_physics_process(true)
    if _wm:
        _wm.set_process(true)
        _wm.set_process_input(true)
        _wm.set_process_unhandled_input(true)
    _respawn_player()
    _respawn_pending = false
    _show_message("YENIDEN DOGDUN!")
    print("MP spectate done - respawned")

func _on_player_damaged(amount: float) -> void:
    _health = maxf(0.0, _health - amount)
    _last_damage_t = _injury_t
    if amount >= BLEED_MINOR_MIN:
        var new_rate: float = BLEED_SEVERE_RATE if amount >= BLEED_SEVERE_MIN else BLEED_MINOR_RATE
        var was_bleeding: bool = _bleeding
        _bleeding = true
        _bleed_rate = maxf(_bleed_rate, new_rate) # kanama ust uste binmez: en guclu oran kalir
        if not was_bleeding:
            _show_message("KANAMA BASLADI! SARGI KULLAN")
        print("INJURY bleed rate=", _bleed_rate, " from amount=", amount)
    if _dmg_rect:
        _dmg_rect.color.a = 0.22
    _bodycam_lag += 0.12
    _update_inventory_hud()
    print("PLAYER DAMAGED amount=", amount, " health=", _health)
    if _health <= 0.0 and not _respawn_pending:
        if _mp_active and not _mp_scp_local:
            _respawn_pending = true
            _respawn_t = MP_SPECTATE_SECS
            player.set_physics_process(false)
            if _wm:
                _wm.set_process(false)
                _wm.set_process_input(false)
                _wm.set_process_unhandled_input(false)
            print("PLAYER DEAD (MP) - spectate ", MP_SPECTATE_SECS, "s")
            _show_message("OLDUN! IZLEYICI MODU... YENIDEN DOGUS YAKINDA")
        else:
            print("PLAYER DEAD - respawn")
            _respawn_player()
            _show_message("OLDU... AMA HALA BURADASIN.")

func _on_zombie_died(pos: Vector3) -> void:
    print("ZOMBIE DIED at ", pos)
    var roll := _rng.randf()
    if roll < 0.4:
        var bd := load("res://assets/inventory/items/bandage.tres") as SwiftItemData
        if bd and _inv.try_add(bd, 1) == 0:
            print("LOOT: +1 bandage")
    elif roll < 0.68:
        var ad := load("res://assets/inventory/items/ammo_light.tres") as SwiftItemData
        if ad and _inv.try_add(ad, 12) == 0:
            print("LOOT: +12 ammo")
            _add_reserve_ammo(12)
    elif roll < 0.80:
        var fd := load("res://assets/inventory/items/canned_food.tres") as SwiftItemData
        if fd and _inv.try_add(fd, 1) == 0:
            print("LOOT: +1 canned food")
    _update_inventory_hud()
    var alive := 0
    for z in _zombies:
        if is_instance_valid(z) and not bool(z.get("_dead")):
            alive += 1
    if alive <= 0:
        _next_wave_at = Time.get_ticks_msec() / 1000.0 + 5.0
        print("WAVE CLEARED - next wave in 5s")

func _weapon_mat(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.albedo_texture = _noise_tex
    m.roughness = roughness
    m.metallic = metallic
    m.uv1_triplanar = true
    m.uv1_world_triplanar = true
    m.uv1_scale = Vector3(2.5, 2.5, 2.5)
    return m

func _ak_plain_mat(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.albedo_texture = _noise_tex
    m.uv1_triplanar = true
    m.uv1_world_triplanar = true
    m.uv1_scale = Vector3(2.5, 2.5, 2.5)
    m.metallic = metallic
    m.roughness = roughness
    m.emission_enabled = true
    m.emission = color
    m.emission_energy_multiplier = 0.22
    return m

func _polish_white_materials(root: Node, fallback: Material) -> int:
    # Doku'suz varsayilan-beyaz yuzeyleri dokulu fallback ile degistirir (yakin cekim tutarliligi).
    var fixed: int = 0
    var meshes: Array = []
    _collect_mesh_instances(root, meshes)
    for mi_data in meshes:
        var mi := mi_data as MeshInstance3D
        if mi == null or mi.mesh == null:
            continue
        var bad: bool = false
        for si in range(mi.mesh.get_surface_count()):
            var sm: Material = mi.material_override if mi.material_override != null else mi.get_surface_override_material(si)
            if sm == null:
                sm = mi.mesh.surface_get_material(si)
            if sm is StandardMaterial3D:
                var std := sm as StandardMaterial3D
                var c: Color = std.albedo_color
                if std.albedo_texture == null and c.r > 0.92 and c.g > 0.92 and c.b > 0.92:
                    bad = true
                    break
        if bad:
            mi.material_override = fallback
            fixed += 1
    return fixed

func _upgrade_weapon_materials() -> void:
    var gunmetal := _weapon_mat(Color(0.13, 0.13, 0.14), 0.85, 0.38)
    var woodmetal := _weapon_mat(Color(0.36, 0.22, 0.12), 0.25, 0.55)
    var olive := _weapon_mat(Color(0.2, 0.22, 0.16), 0.5, 0.5)
    var jobs: Array = [
        ["Player/WeaponManager/WeaponContainer/AssaultRifle/AssaultRifleModel/AssaultRifle", gunmetal],
        ["Player/WeaponManager/WeaponContainer/Shotgun/ShotgunModel/Shotgun", woodmetal],
    ]
    for job in jobs:
        var mi := get_node_or_null(String(job[0])) as MeshInstance3D
        if mi:
            mi.material_override = job[1]
    var rocket_model := get_node_or_null("Player/WeaponManager/WeaponContainer/RocketLauncher/RockerLauncherModel")
    if rocket_model:
        var meshes: Array = []
        _collect_mesh_instances(rocket_model, meshes)
        for mi_data in meshes:
            (mi_data as MeshInstance3D).material_override = olive
    if _ak_holder:
        var ak_wood := _ak_plain_mat(Color(0.56, 0.33, 0.16), 0.0, 0.62)
        var ak_poly := _ak_plain_mat(Color(0.24, 0.24, 0.24), 0.1, 0.75)
        var ak_steel := _ak_plain_mat(Color(0.58, 0.58, 0.60), 0.5, 0.35)
        var ak_mag := _ak_plain_mat(Color(0.44, 0.44, 0.45), 0.35, 0.45)
        var ak_dark := _ak_plain_mat(Color(0.33, 0.33, 0.34), 0.3, 0.52)
        var ak_meshes: Array = []
        _collect_mesh_instances(_ak_holder, ak_meshes)
        for mi_data in ak_meshes:
            var ak_mi := mi_data as MeshInstance3D
            var n := String(ak_mi.name)
            if "Stock" in n or "Handguard" in n:
                ak_mi.material_override = ak_wood
            elif "Grip" in n:
                ak_mi.material_override = ak_poly
            elif "Bolt" in n:
                ak_mi.material_override = ak_steel
            elif "Magazine" in n:
                ak_mi.material_override = ak_mag
            else:
                ak_mi.material_override = ak_dark
        print("AK MATERIALS APPLIED count=", ak_meshes.size())
    var polished: int = 0
    if _sniper_holder:
        polished += _polish_white_materials(_sniper_holder, gunmetal)
    var rust_fallback := _weapon_mat(Color(0.30, 0.22, 0.16), 0.05, 0.85)
    for wp in _wreck_props:
        polished += _polish_white_materials(wp, rust_fallback)
    if polished > 0:
        print("PBR POLISH fixed white materials count=", polished)
    print("WEAPON MATERIALS UPGRADED")

func _take_screenshot() -> void:
    player.rotation.y = 2.53
    var head_node := player.get_node_or_null("Head") as Node3D
    if head_node:
        head_node.rotation.x = -0.85
    await get_tree().create_timer(4.0).timeout
    var body := player as CharacterBody3D
    print("DEBUG player_pos=", player.global_position, " expected_h=", height_at(player.global_position.x, player.global_position.z), " on_floor=", body.is_on_floor() if body else "no-body", " chunks=", _chunks.size(), " collisions=", _collisions.size(), " player_cell=", _player_cell())
    var img := get_viewport().get_texture().get_image()
    var path := ProjectSettings.globalize_path("user://world_shot.png")
    img.save_png(path)
    print("WORLD_SHOT_SAVED:", path)
    get_tree().quit()
