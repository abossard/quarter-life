extends RefCounted
## The shelves of build mode: which props there are, what they are called, and what they hang or stand on.
## The catalogue knows sizes only.

enum Mount { FLOOR, TOP, WALL, CEILING }

## Shelf -> props, the most useful first. What is missing here is too large for a room or only a part of something.
const SHELVES := {
	"SEATS AND TABLES": ["armchair_01", "sofa_01", "greenchair_01", "modern_arm_chair_01", "metal_stool_01", "schoolchair_01", "coffee_table_round_01", "gothic_coffee_table", "wooden_table_02", "woodentable_01", "schooldesk_01", "metal_office_desk"],
	"LAMPS AND FIRE": ["wooden_lantern_01", "wooden_candlestick", "brass_candleholders", "desk_lamp_arm_01", "industrial_pipe_lamp", "portable_searchlight", "stone_fire_pit", "barrel_stove", "chandelier_01", "lantern_chandelier_01", "caged_hanging_light", "hanging_industrial_lamp", "mounted_fluorescent_lights", "industrial_wall_lamp", "industrial_wall_sconce", "industrial_caged_sconce", "security_light"],
	"GREEN": ["potted_plant_01", "potted_plant_02", "potted_plant_04", "planter_box_01", "fern_02", "calathea_orbifolia_01", "anthurium_botany_01", "seeding_tray_01", "watering_can_metal_01"],
	"CURIOS": ["rubber_duck_toy", "garden_gnome", "concrete_cat_statue", "treasure_chest", "chess_set", "marble_bust_01", "gothic_statue", "bull_head", "lion_head", "cannon_01", "vintage_spacecraft_instrument", "street_rat"],
	"ON THE WALL": ["wall_clock", "ornate_mirror_01", "fancy_picture_frame_01", "fancy_picture_frame_02", "dartboard", "vintage_telephone_wall_clock", "kite_shield", "antique_estoc", "ornate_war_hammer", "ornate_medieval_mace", "old_gas_mask", "security_camera_01", "fire_alarm", "power_box_01", "modular_industrial_pipes_01"],
	"MACHINES": ["boombox", "classicconsole_01", "coffeecart_01", "television_01", "television_02", "vintage_radio_transceiver", "korean_public_payphone_01", "classic_laptop", "filmstrip_projector_8mm", "retro_multimeter", "circuit_board", "portable_generator", "drill_press_01", "modular_electric_cables"],
	"LABORATORY": ["chemistry_set", "industrial_microscope", "vintage_microscope", "bunsen_burner", "vintage_binocular", "vintage_electric_kettle", "modified_thermos", "bench_vice_01", "propane_tank"],
	"STORAGE": ["wooden_bookshelf_worn", "drawer_cabinet", "gothiccabinet_01", "gothiccommode_01", "wooden_display_shelves_01", "steel_frame_shelves_03", "worn_metal_rack", "barrel_01", "wine_barrel_01", "barrel_03", "wooden_crate_01", "wooden_crate_02", "wooden_military_crate", "cardboard_box_01", "metal_tool_chest", "utility_box_01", "utility_box_02"],
	"ODDS AND ENDS": ["alarm_clock_01", "vintage_grandfather_clock_01", "standing_chalkboard_01", "book_encyclopedia_set_01", "clipboard", "office_notepads", "stationery_supplies", "megaphone_01", "wetfloorsign_01", "korean_fire_extinguisher_01", "metal_toolbox", "tool_cart", "hand_truck", "industrial_storage_cart", "ladder_sectioned_01", "wooden_ladder", "wooden_bucket_01", "metal_trash_can"],
}
const NAMES := {
	"anthurium_botany_01": "Anthurium bed", "antique_estoc": "Estoc", "barrel_03": "Steel drum", "book_encyclopedia_set_01": "Encyclopedia, most of it",
	"bull_head": "Bull, brass", "lion_head": "Lion, brass", "calathea_orbifolia_01": "Calathea bed", "cannon_01": "Cannon (not loaded)", "classicconsole_01": "Radio console",
	"coffeecart_01": "Coffee cart", "concrete_cat_statue": "Cat, concrete", "fancy_picture_frame_01": "Picture frame", "fancy_picture_frame_02": "Oval frame", "fern_02": "Fern bed",
	"filmstrip_projector_8mm": "8 mm projector", "garden_gnome": "Garden gnome", "greenchair_01": "Green chair", "industrial_caged_sconce": "Twin caged lamps",
	"korean_fire_extinguisher_01": "Fire extinguisher", "korean_public_payphone_01": "Payphone", "metal_trash_can": "Bins, a family of", "modern_arm_chair_01": "Lounge chair",
	"modular_electric_cables": "Coils of cable", "modular_industrial_pipes_01": "Pipework", "mounted_fluorescent_lights": "Office light", "old_gas_mask": "Gas mask",
	"rubber_duck_toy": "Rubber duck (senior reviewer)", "schoolchair_01": "School chair", "schooldesk_01": "School desk", "seeding_tray_01": "Seed tray", "standing_chalkboard_01": "Chalkboard",
	"steel_frame_shelves_03": "Steel shelves", "street_rat": "Rat (pet, vaccinated)", "utility_box_01": "Switch box", "utility_box_02": "Wide switch box", "vintage_grandfather_clock_01": "Grandfather clock",
	"vintage_spacecraft_instrument": "Spacecraft instrument", "vintage_telephone_wall_clock": "Clock with a phone in it", "wetfloorsign_01": "Wet floor sign", "wooden_bookshelf_worn": "Bookshelf",
	"woodentable_01": "Low table", "wooden_table_02": "Wooden table", "gothiccabinet_01": "Gothic cabinet", "gothiccommode_01": "Gothic commode", "portable_searchlight": "Searchlight", "hand_truck": "Hand truck",
	"brass_candleholders": "Brass candleholders", "lantern_chandelier_01": "Lantern chandelier", "wooden_military_crate": "Long crate", "office_notepads": "Notepads",
}
const NO_FLOOR := ["dartboard", "wall_clock", "fire_alarm", "ornate_mirror_01", "vintage_telephone_wall_clock", "fancy_picture_frame_01", "fancy_picture_frame_02", "kite_shield", "antique_estoc",
	"ornate_war_hammer", "ornate_medieval_mace", "old_gas_mask", "security_camera_01", "power_box_01", "modular_industrial_pipes_01", "industrial_wall_lamp", "industrial_wall_sconce", "industrial_caged_sconce",
	"security_light", "bull_head", "lion_head", "korean_public_payphone_01"]
const OVER_HEAD := ["chandelier_01", "lantern_chandelier_01", "caged_hanging_light", "hanging_industrial_lamp", "mounted_fluorescent_lights"]

static func title_of(id: String) -> String:
	if NAMES.has(id):
		return NAMES[id]
	var words := id.split("_", false)
	while words.size() > 1 and words[words.size() - 1].is_valid_int():
		words.remove_at(words.size() - 1)
	return " ".join(words).capitalize().to_lower().left(1).to_upper() + " ".join(words).to_lower().substr(1)

static func mount_of(id: String) -> Mount:
	if id in OVER_HEAD:
		return Mount.CEILING
	if id in NO_FLOOR:
		return Mount.WALL
	var s := Props.bounds(id).size
	return Mount.TOP if maxf(s.x, s.z) < 0.75 and s.y < 0.65 else Mount.FLOOR

static func shelf_of(id: String) -> int:
	var i := 0
	for name: String in SHELVES:
		if id in SHELVES[name]:
			return i
		i += 1
	return 0

## "0.96 x 0.52 m, 0.62 m high"
static func size_line(id: String, scale := 1.0) -> String:
	var s := Props.bounds(id).size * scale
	return "%.2f × %.2f m, %.2f m high" % [s.x, s.z, s.y]
