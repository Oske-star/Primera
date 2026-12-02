/// Works as an ordinary shuttle airlock at the mining stops and as a docking hatch at the diner.
/obj/machinery/door/airlock/overmap_docking/ship/diner_ferry
	icon = 'icons/obj/doors/airlocks/shuttle/shuttle.dmi'
	overlays_file = 'icons/obj/doors/airlocks/shuttle/overlays.dmi'
	assemblytype = /obj/structure/door_assembly/door_assembly_titanium/diner_ferry
	normal_integrity = 400

/obj/machinery/door/airlock/overmap_docking/ship/diner_ferry/open(forced = DEFAULT_DOOR_CHECKS, mob/living/opener)
	autoclose = !gangway
	return ..()

/obj/machinery/door/airlock/overmap_docking/ship/diner_ferry/allows_native_dock_open()
	var/obj/docking_port/mobile/diner_ferry/ferry = locate() in loc
	if(QDELETED(ferry) || ferry.in_flight())
		return FALSE
	var/obj/docking_port/stationary/dock = ferry?.get_docked()
	return !QDELETED(dock) && !istype(dock, /obj/docking_port/stationary/transit) && !istype(dock, /obj/docking_port/stationary/mining_diner)

/obj/structure/door_assembly/door_assembly_titanium/diner_ferry
	name = "docking hatch assembly"
	base_name = "docking hatch"
	airlock_type = /obj/machinery/door/airlock/overmap_docking/ship/diner_ferry
	noglass = TRUE

/obj/structure/door_assembly/door_assembly_titanium/diner_ferry/Initialize(mapload)
	. = ..()
	AddElement(/datum/element/simple_rotation, ROTATION_REQUIRE_WRENCH)

/// Seal an ordinary boarding hatch before native takeoff. This can yield to its closing animation.
/obj/docking_port/mobile/diner_ferry/proc/prepare_native_hatch()
	var/obj/machinery/door/airlock/overmap_docking/ship/diner_ferry/hatch = locate() in loc
	if(QDELETED(hatch) || hatch.operating)
		return FALSE
	if(hatch.density)
		return TRUE
	var/mob/living/blocking_passenger = locate() in loc
	if(blocking_passenger || !hatch.safe || !hatch.close())
		return FALSE
	return !QDELETED(src) && !QDELETED(hatch) && hatch.loc == loc && hatch.density && !hatch.operating

/obj/docking_port/stationary/mining_diner
	/// Single pressure-sealed passage to the existing M berth wall.
	var/datum/overmap/dock_gangway/ferry_gangway
	/// The doors belong to a departure and may be reopened only if that departure stops.
	var/ferry_retraction_prepared = FALSE

/// Find the docking wall two tiles inward from the shuttle's native anchor.
/obj/docking_port/stationary/mining_diner/proc/ferry_wall()
	RETURN_TYPE(/obj/machinery/door/airlock/overmap_docking/wall)
	var/inward = REVERSE_DIR(dir)
	return locate(/obj/machinery/door/airlock/overmap_docking/wall) in get_step(get_step(src, inward), inward)

/// Validate the hull footprint and the one-cell approach without moving the shuttle.
/obj/docking_port/stationary/mining_diner/proc/ferry_approach_problem(obj/docking_port/mobile/diner_ferry/ferry)
	var/obj/machinery/door/airlock/overmap_docking/ship/diner_ferry/hatch = locate() in get_turf(ferry)
	var/expected_heading = REVERSE_DIR(dir)
	if(QDELETED(hatch) || hatch.gangway || angle2dir(dir2angle(hatch.dir) + dir2angle(dir) - dir2angle(ferry.dir)) != expected_heading)
		return "корабельный шлюз недоступен или развёрнут неверно"
	var/obj/machinery/door/airlock/overmap_docking/wall/wall = ferry_wall()
	if(QDELETED(wall) || wall.gangway || wall.dir != dir || !wall.density || wall.operating || !isfloorturf(get_turf(wall)))
		return "секция стыковочной стены недоступна"
	var/turf/hall = get_step(wall, expected_heading)
	if(!isfloorturf(hall) || hall.is_blocked_turf(exclude_mobs = TRUE))
		return "проход за стыковочной стеной перекрыт"
	if(!overmap_standard_dock_clear_space(get_step(src, expected_heading)))
		return "полоса трапа перекрыта"
	var/list/footprint = return_turfs()
	if(length(footprint) != width * height)
		return "площадка причала выходит за границы карты"
	for(var/turf/tile as anything in footprint)
		if(!overmap_standard_dock_clear_space(tile))
			return "площадка причала перекрыта"
	return null

/// Attach one ordinary overmap gangway after the shuttle arrives at the anchor.
/obj/docking_port/stationary/mining_diner/proc/deploy_ferry_gangway(obj/docking_port/mobile/diner_ferry/ferry)
	if(QDELETED(ferry) || get_docked() != ferry || !QDELETED(ferry_gangway))
		return "швартовочное место недоступно"
	var/obj/machinery/door/airlock/overmap_docking/ship/diner_ferry/hatch = locate() in get_turf(ferry)
	var/datum/overmap/dock_gangway/passage = new
	var/problem = passage.deploy(hatch, ferry_wall(), list(get_step(src, REVERSE_DIR(dir))), dir)
	if(problem)
		qdel(passage)
		return problem
	ferry_gangway = passage
	INVOKE_ASYNC(passage, TYPE_PROC_REF(/datum/overmap/dock_gangway, open_on_arrival))
	return null

/// Safely close the passage before moving. This can yield to the door animations.
/obj/docking_port/stationary/mining_diner/proc/prepare_ferry_retraction(obj/docking_port/mobile/diner_ferry/ferry, instant = FALSE)
	if(QDELETED(ferry) || get_docked() != ferry || ferry_retraction_prepared)
		return "расстыковка уже началась или шаттл недоступен"
	var/datum/overmap/dock_gangway/passage = ferry_gangway
	if(QDELETED(passage))
		return null
	var/problem = passage.prepare_retraction(instant)
	if(problem)
		return problem
	if(QDELETED(src) || QDELETED(ferry) || get_docked() != ferry || passage != ferry_gangway)
		if(!QDELETED(passage))
			passage.cancel_retraction()
		return "состояние причала изменилось"
	ferry_retraction_prepared = TRUE
	return null

/// Fold only at native movement commit, with the doors closed and the passage clear.
/obj/docking_port/stationary/mining_diner/proc/finish_ferry_retraction(obj/docking_port/mobile/diner_ferry/ferry)
	if(QDELETED(ferry) || get_docked() != ferry)
		return FALSE
	var/datum/overmap/dock_gangway/passage = ferry_gangway
	if(QDELETED(passage))
		ferry_retraction_prepared = FALSE
		var/obj/machinery/door/airlock/overmap_docking/ship/diner_ferry/hatch = locate() in get_turf(ferry)
		return QDELETED(hatch) || (hatch.density && !hatch.operating)
	if(!ferry_retraction_prepared || !passage.can_fold_for_departure())
		return FALSE
	for(var/turf/tile as anything in passage.floors)
		if(passage.tile_obstruction(tile))
			return FALSE
	passage.fold_for_departure()
	passage.finish_retraction()
	ferry_retraction_prepared = FALSE
	QDEL_NULL(ferry_gangway)
	return TRUE

/// Restore the same passage if native movement aborts before takeoff.
/obj/docking_port/stationary/mining_diner/proc/cancel_ferry_retraction()
	if(!ferry_retraction_prepared)
		return
	ferry_retraction_prepared = FALSE
	if(!QDELETED(ferry_gangway))
		ferry_gangway.cancel_retraction()
