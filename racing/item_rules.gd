extends RefCounted

const Catalog = preload("res://racing/item_catalog.gd")
const Field = preload("res://racing/item_field.gd")
const ROLE = Catalog.Role
const KIND = Field.Kind
const SOOT_EARLIEST_USE := 10.0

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


static func protects_on_release(item: String, charges: int) -> bool:
	return _release_role(item, charges) in [ROLE.IMMUNITY, ROLE.AUTOPILOT, ROLE.SWEEP, ROLE.HOP]


static func _release_role(item: String, charges: int) -> int:
	var role := Catalog.get_role(item)
	if role == ROLE.KIT:
		return Catalog.get_role(Catalog.kit_item(Catalog.get_charges(item) - charges))
	return role


static func release(field: Node3D, karts: Array, slot: int, on_hit: Callable, rearward := false) -> bool:
	var kart = karts[slot]
	var role := _release_role(kart.item_name, kart.item_charges)
	if PROJECTILES.has(role):
		var kind: int = PROJECTILES[role]
		var forward := Vector3(sin(kart.heading), 0.0, cos(kart.heading))
		if rearward and role in Catalog.REAR_AIM_ROLES:
			forward = -forward
		var at: Vector3 = kart.global_position
		if kind in [KIND.TRAP, KIND.TIMED_BLAST]:
			at = field.clamp_release_point(at, at - forward * 2.1)
			if kart._airborne():
				var surface: Vector4 = kart._track_projection(at, kart.progress)
				var lateral := Vector3(at.x - surface.x, 0.0, at.z - surface.z)
				at.y = surface.y + kart._bank_height(surface.w, lateral)
		elif kind != KIND.RADIUS_SWEEP:
			at = field.clamp_release_point(at, at + forward * 1.8)
		var id: int = field.spawn_sweep(slot, at) if kind == KIND.RADIUS_SWEEP else field.spawn(kind, slot, at, forward)
		if id == 0:
			return false
		kart.item_cooldown = 0.36 if role == ROLE.RAPID_FIRE else 0.6
	else:
		match role:
			ROLE.BOOST, ROLE.BOOST_RELAY:
				kart.boost_time = maxf(kart.boost_time, 1.15 if role == ROLE.BOOST_RELAY else 1.55)
				kart.item_cooldown = 0.85
			ROLE.AUTOPILOT:
				kart.item_autopilot = 3.6
				kart.item_guard = maxf(kart.item_guard, 3.6)
				kart.boost_time = maxf(kart.boost_time, 3.6)
				kart.item_cooldown = 3.6
			ROLE.IMMUNITY:
				kart.item_guard = maxf(kart.item_guard, 3.4)
				kart.boost_time = maxf(kart.boost_time, 0.85)
			ROLE.OBSCURE:
				if not kart._bot or kart.total_time < SOOT_EARLIEST_USE or kart.progress < 0.0:
					return false
				if Catalog.get_role(kart.item_name) != ROLE.OBSCURE or kart.item_charges <= 0:
					return false
				for i in karts.size():
					if i != slot:
						karts[i].receive_soot()
			ROLE.GLOBAL_SLOW:
				for i in karts.size():
					if i != slot:
						on_hit.call(slot, i, 1.8, 0.58)
			ROLE.BITE:
				var target := _nearest_rival(karts, slot, 7.0, true, false)
				if target < 0:
					return false
				on_hit.call(slot, target, 1.25, 0.42)
				kart.boost_time = maxf(kart.boost_time, 0.6)
			ROLE.STEAL:
				var target := _nearest_rival(karts, slot, 30.0, false, true)
				if target < 0:
					return false
				var rival = karts[target]
				var stolen: String = rival.item_name
				var charges: int = rival.item_charges
				rival.consume_item()
				rival.item_requested = false
				kart.item_name = stolen
				kart.item_charges = maxi(1, charges)
				kart.item_guard = maxf(kart.item_guard, 0.9)
				kart.item_cooldown = 0.55
				return true
			ROLE.TOKEN:
				kart.add_coins(1 if kart.battle_mode else 2)
				kart.boost_time = maxf(kart.boost_time, 0.35)
			ROLE.HOP:
				if not kart.battle_mode:
					return false
				kart.item_hop = 0.65
				kart.item_guard = maxf(kart.item_guard, 0.65)
			_:
				return false
	kart.use_item_charge()
	return true


static func _nearest_rival(karts: Array, slot: int, max_distance: float, ahead: bool, holding: bool) -> int:
	var kart = karts[slot]
	var forward := Vector3(sin(kart.heading), 0.0, cos(kart.heading))
	var nearest := max_distance * max_distance
	var selected := -1
	for index in karts.size():
		var rival = karts[index]
		if index == slot or rival.finished or rival.item_guard > 0.0 or (holding and rival.item_name.is_empty()):
			continue
		if holding and not kart._bot and Catalog.get_role(rival.item_name) == ROLE.OBSCURE:
			continue
		var offset: Vector3 = rival.position - kart.position
		var distance := offset.length_squared()
		if distance < nearest and (not ahead or offset.dot(forward) > 0.0):
			selected = index
			nearest = distance
	return selected
