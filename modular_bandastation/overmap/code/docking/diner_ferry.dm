/// The public mining shuttle has its own landing area and does not use either ship berth.
/obj/docking_port/stationary/mining_diner
	name = /datum/roundstart_away_mission/diner::name
	shuttle_id = "mining_diner"
	width = 7
	dwidth = 3
	height = 5
	minimum_transit_time = 55 SECONDS

/obj/docking_port/stationary/mining_diner/proc/platform_shutter()
	RETURN_TYPE(/obj/machinery/door/poddoor/shuttledock/diner)
	return locate(/obj/machinery/door/poddoor/shuttledock/diner) in get_step(src, REVERSE_DIR(dir))

/obj/docking_port/stationary/mining_diner/accepts_mobile(obj/docking_port/mobile/ship)
	if(ship.shuttle_id != "mining_common")
		return FALSE
	var/obj/machinery/door/poddoor/shuttledock/diner/shutter = platform_shutter()
	if(!shutter?.density || shutter.operating)
		return FALSE
	var/list/footprint = return_turfs()
	if(length(footprint) != width * height)
		return FALSE
	for(var/turf/tile as anything in footprint)
		if(!istype(tile, /turf/open/space/diner_landing))
			return FALSE
		for(var/atom/movable/occupant in tile)
			if(isliving(occupant) || (occupant != src && isobj(occupant) && !iseffect(occupant)))
				return FALSE
	return TRUE

/obj/docking_port/stationary/mining_diner/proc/depart(obj/docking_port/mobile/ship, obj/docking_port/stationary/transit/target)
	var/obj/machinery/door/poddoor/shuttledock/diner/shutter = platform_shutter()
	if(!shutter?.prepare_departure())
		return DOCKING_BLOCKED
	. = ship.initiate_docking(target)
	if(!QDELETED(shutter))
		shutter.finish_departure()

/turf/open/space/diner_landing
	icon_state = /turf/open/space/basic::icon_state

/// Native preflight can yield and crush occupants before its last clearance check.
/turf/open/space/diner_landing/toShuttleMove(turf/old_turf, move_mode, obj/docking_port/mobile/shuttle)
	if(shuttle.shuttle_id == "mining_common")
		return move_mode
	return ..()

/obj/machinery/door/poddoor/shuttledock/diner
	name = "гермозатвор пассажирской площадки"
	checkdir = SOUTH
	can_crush = FALSE
	/// Keep the normal dock sensor from reopening the shutter while the shuttle is moving away.
	var/departure_active = FALSE

/obj/machinery/door/poddoor/shuttledock/diner/open(forced = DEFAULT_DOOR_CHECKS, mob/living/opener)
	var/turf/platform = get_step(src, checkdir)
	var/obj/docking_port/stationary/mining_diner/dock = locate() in platform
	var/obj/docking_port/mobile/ship = dock?.get_docked()
	if(departure_active || isspaceturf(platform) || ship?.shuttle_id != "mining_common")
		return FALSE
	return ..()

/obj/machinery/door/poddoor/shuttledock/diner/proc/prepare_departure()
	if(departure_active || operating || departure_blocked())
		return FALSE
	departure_active = TRUE
	if(close() && density && !operating && !departure_blocked())
		return TRUE
	finish_departure()
	return FALSE

/obj/machinery/door/poddoor/shuttledock/diner/proc/finish_departure()
	departure_active = FALSE
	check()

/// The vestibule's outer airlock shares this tile with the shutter.
/obj/machinery/door/poddoor/shuttledock/diner/proc/departure_blocked()
	for(var/atom/movable/occupant in loc)
		if(occupant != src && !istype(occupant, /obj/machinery/door/airlock) && (occupant.density || isliving(occupant)))
			return TRUE
	return FALSE
