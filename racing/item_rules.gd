extends RefCounted

const Catalog = preload("res://racing/item_catalog.gd")
const Field = preload("res://racing/item_field.gd")
const ROLE = Catalog.Role
const KIND = Field.Kind
const SOOT_EARLIEST_USE := 10.0
## A forward toss lands this far ahead of where the thrower will be at touchdown.
const LOB_LEAD := 13.0
const LOB_MAX_REACH := 32.0

const PROJECTILES := {
	ROLE.TRAP: KIND.TRAP,
	ROLE.RICOCHET: KIND.RICOCHET,
	ROLE.SEEKER: KIND.FORWARD_SEEKER,
	ROLE.LEADER_SEEKER: KIND.LEADER_SEEKER,
	ROLE.BLAST: KIND.TIMED_BLAST,
	ROLE.RAPID_FIRE: KIND.STRAIGHT,
	ROLE.RETURN_THROW: KIND.RETURN_DISC,
	ROLE.SWEEP: KIND.RADIUS_SWEEP,
}


static func causes_spinout(kind: int) -> bool:
	return kind in [KIND.TRAP, KIND.RICOCHET, KIND.FORWARD_SEEKER, KIND.LEADER_SEEKER]


# Hits that throw the struck kart into an airborne tumble. The tumble is visual only; a fireball
# spins the kart out on the road instead.
static func causes_launch(kind: int) -> bool:
	return kind in [KIND.RICOCHET, KIND.FORWARD_SEEKER, KIND.LEADER_SEEKER, KIND.TIMED_BLAST,
		KIND.RADIUS_SWEEP, KIND.RETURN_DISC]


static func protects_on_release(item: String, charges: int) -> bool:
	return Catalog.active_role(item, charges) in [ROLE.IMMUNITY, ROLE.AUTOPILOT, ROLE.SWEEP, ROLE.HOP,
		ROLE.BOOST, ROLE.BOOST_RELAY, ROLE.STEAL]


static func apply_mushroom(kart: Node3D, relay := false) -> void:
	kart.boost_time = maxf(kart.boost_time, 1.15 if relay else 1.55)
	kart.mushroom_used = true


static func release(field: Node3D, karts: Array, slot: int, on_hit: Callable, rearward := false,
		throw_banana := false) -> bool:
	var kart = karts[slot]
	var item: String = kart.item_name
	var previous_charges: int = kart.item_charges
	var role := Catalog.active_role(item, previous_charges)
	if PROJECTILES.has(role):
		var kind: int = PROJECTILES[role]
		var forward := Vector3(sin(kart.heading), 0.0, cos(kart.heading))
		if rearward and role in Catalog.REAR_AIM_ROLES:
			forward = -forward
		var at: Vector3 = kart.global_position
		var lob := kind == KIND.TRAP and throw_banana and not rearward
		if kind in [KIND.TRAP, KIND.TIMED_BLAST]:
			var reach := clampf(maxf(kart.speed, 0.0) * Field.TRAP_LOB_TIME + LOB_LEAD, LOB_LEAD, LOB_MAX_REACH)
			at = field.clamp_release_point(at, at + forward * (reach if lob else -2.1))
			if kart._airborne() or lob:
				var surface: Vector4 = kart._track_projection(at, kart.progress)
				var lateral := Vector3(at.x - surface.x, 0.0, at.z - surface.z)
				at.y = surface.y + kart._bank_height(surface.w, lateral)
		elif kind != KIND.RADIUS_SWEEP:
			at = field.clamp_release_point(at, at + forward * 1.8)
		var id: int
		if lob:
			id = field.lob_trap(slot, kart.global_position + Vector3.UP * 0.65, at)
		elif kind == KIND.RADIUS_SWEEP:
			id = field.spawn_sweep(slot, at)
		else:
			id = field.spawn(kind, slot, at, forward)
		if id == 0:
			return false
		kart.item_cooldown = 0.36 if role == ROLE.RAPID_FIRE else 0.6
	else:
		match role:
			ROLE.BOOST, ROLE.BOOST_RELAY:
				apply_mushroom(kart, role == ROLE.BOOST_RELAY)
				kart.item_cooldown = 0.85
			ROLE.AUTOPILOT:
				kart.start_bullet_bill()
				kart.item_cooldown = 0.35
			ROLE.IMMUNITY:
				kart.star_time = 3.4
				kart.item_guard = maxf(kart.item_guard, kart.star_time)
				kart.boost_time = maxf(kart.boost_time, kart.star_time)
			ROLE.OBSCURE:
				if kart._bot and not kart.battle_mode and Catalog.get_role(kart.item_name) == ROLE.OBSCURE \
						and (kart.total_time < SOOT_EARLIEST_USE or kart.progress < 0.0):
					return false
				for i in karts.size():
					if i != slot and (kart.battle_mode or karts[i].progress > kart.progress):
						karts[i].receive_soot()
			ROLE.GLOBAL_SLOW:
				for i in karts.size():
					var rival = karts[i]
					if i != slot and not rival.finished and rival.item_guard <= 0.0:
						rival.reserve_item_name = ""
						rival.consume_item()
						rival.item_requested = false
						on_hit.call(slot, i, 1.8, 0.58, Field.LIGHTNING_HIT)
			ROLE.BITE:
				kart.plant_time = 3.0
				kart.plant_bite_cooldown = 0.0
				advance_plant(karts, slot, 0.0, on_hit)
			ROLE.STEAL:
				var target := _nearest_rival(karts, slot, INF, false, true)
				var stolen := "Turbo"
				var charges := 1
				var remaining := 0.0
				if target >= 0:
					var rival = karts[target]
					stolen = rival.item_name
					charges = rival.item_charges
					remaining = rival.item_use_time
					rival.consume_item()
					rival.item_requested = false
				kart.item_name = stolen
				kart.item_charges = maxi(1, charges)
				kart.item_use_time = remaining
				kart.item_guard = maxf(kart.item_guard, 2.0)
				kart.item_cooldown = 0.55
				# The HUD rolls a stolen item into the slot as it does a box prize, so it waits for the same reel.
				if stolen != item:
					kart.item_roulette = kart.ITEM_ROULETTE_TIME
				kart.item_activated.emit(item)
				return true
			ROLE.TOKEN:
				kart.add_coins(1)
				kart.boost_time = maxf(kart.boost_time, 0.35)
			ROLE.HOP:
				if not kart.battle_mode:
					return false
				kart.item_hop = 0.65
				kart.item_guard = maxf(kart.item_guard, 0.65)
			_:
				return false
	if kart.item_use_time <= 0.0:
		kart.item_use_time = Catalog.USE_WINDOWS.get(role, 0.0)
	if role != ROLE.BOOST_RELAY:
		kart.use_item_charge()
	var from_kit := Catalog.get_role(item) == ROLE.KIT
	var effect_item := Catalog.kit_item(Catalog.get_charges(item) - previous_charges) if from_kit else item
	if not kart.battle_mode:
		if Catalog.REPEAT_COOLDOWNS.has(effect_item):
			kart.pickup_item_ready_at[effect_item] = kart.pickup_elapsed + Catalog.REPEAT_COOLDOWNS[effect_item]
		if from_kit and previous_charges == 1:
			kart.pickup_item_ready_at[item] = kart.pickup_elapsed + Catalog.REPEAT_COOLDOWNS[item]
	kart.item_activated.emit(effect_item)
	return true


static func advance_plant(karts: Array, slot: int, dt: float, on_hit: Callable) -> void:
	var kart = karts[slot]
	kart.plant_time = maxf(0.0, kart.plant_time - dt)
	kart.plant_bite_cooldown -= dt
	if kart.plant_time <= 0.0 or kart.plant_bite_cooldown > 0.0:
		return
	kart.plant_bite_cooldown = 0.85
	kart.boost_time = maxf(kart.boost_time, 0.6)
	var target := _nearest_rival(karts, slot, 7.0, true, false)
	if target >= 0:
		on_hit.call(slot, target, 1.25, 0.42)


static func _nearest_rival(karts: Array, slot: int, max_distance: float, ahead: bool, holding: bool) -> int:
	var kart = karts[slot]
	var forward := Vector3(sin(kart.heading), 0.0, cos(kart.heading))
	var nearest := max_distance * max_distance
	var selected := -1
	for index in karts.size():
		var rival = karts[index]
		if index == slot or rival.finished or rival.item_guard > 0.0 or (holding and rival.item_name.is_empty()):
			continue
		if holding and Catalog.get_role(rival.item_name) == ROLE.KIT:
			continue
		var offset: Vector3 = rival.position - kart.position
		var distance := offset.length_squared()
		if distance < nearest and (not ahead or offset.dot(forward) > 0.0):
			selected = index
			nearest = distance
	return selected
