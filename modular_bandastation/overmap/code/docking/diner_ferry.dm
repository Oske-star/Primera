/// Native shuttle anchor inside the diner's existing west M berth. The controller owns the reservation.
/obj/docking_port/stationary/mining_diner
	name = /datum/roundstart_away_mission/diner::name
	shuttle_id = "mining_diner"
	width = 7
	dwidth = 3
	height = 5
	minimum_transit_time = 55 SECONDS

/obj/docking_port/stationary/mining_diner/get_docked()
	return locate(/obj/docking_port/mobile/diner_ferry) in loc

/obj/docking_port/stationary/mining_diner/proc/traffic_site()
	RETURN_TYPE(/datum/overmap/site/space)
	var/datum/overmap/sector/space/sector = SSovermap.get_sector("epsilon_eridani")
	var/datum/overmap/site/space/site = sector?.sites["all_american_diner_m_1"]
	var/obj/docking_port/stationary/overmap_berth/standard/runtime/slot = site?.berth
	if(!istype(slot) || site.failed || slot.z != z || slot.retiring || slot.active_berth || !slot.controller_valid())
		return null
	if(!slot.contains_projection(slot.return_coords(), return_coords()))
		return null
	return site

/obj/docking_port/stationary/mining_diner/accepts_mobile(obj/docking_port/mobile/diner_ferry/ship)
	if(!istype(ship))
		return FALSE
	var/datum/overmap/site/space/site = traffic_site()
	return site && (!site.berth_reservation || site.berth_reservation.holder == ship) && !ferry_approach_problem(ship)

/obj/docking_port/stationary/mining_diner/Destroy(force)
	if(force)
		QDEL_NULL(ferry_gangway)
	return ..()

/obj/docking_port/mobile/diner_ferry
	/// Same M1 claim that ordinary overmap arrivals and ship orders compete for.
	var/datum/overmap/berth_reservation/diner_claim

/obj/docking_port/mobile/diner_ferry/proc/claim_diner(obj/docking_port/stationary/mining_diner/dock)
	if(!dock.accepts_mobile(src))
		return FALSE
	var/datum/overmap/site/space/site = dock.traffic_site()
	diner_claim = site.berth_reservation || site.reserve_berth(src)
	return diner_claim?.holder == src

/obj/docking_port/mobile/diner_ferry/proc/release_diner()
	if(!QDELETED(diner_claim))
		var/datum/overmap/site/space/site = diner_claim.site
		if(diner_claim.release(src) && site.failed && !site.berth)
			qdel(site)
	diner_claim = null

/obj/docking_port/mobile/diner_ferry/request(obj/docking_port/stationary/target)
	if(istype(target, /obj/docking_port/stationary/mining_diner) && !claim_diner(target))
		return DOCKING_BLOCKED
	. = ..()
	if(!istype(get_docked(), /obj/docking_port/stationary/mining_diner))
		if(!istype(destination, /obj/docking_port/stationary/mining_diner) || mode == SHUTTLE_IDLE)
			release_diner()
	if(destination != target || mode == SHUTTLE_IDLE)
		return DOCKING_BLOCKED

/obj/docking_port/mobile/diner_ferry/cancel()
	if(mode == SHUTTLE_CALL && istype(previous, /obj/docking_port/stationary/mining_diner) && !claim_diner(previous))
		return
	. = ..()
	if(mode == SHUTTLE_RECALL && !istype(previous, /obj/docking_port/stationary/mining_diner))
		release_diner()

/obj/docking_port/mobile/diner_ferry/enterTransit()
	var/obj/docking_port/stationary/origin = get_docked()
	. = ..()
	if(origin && get_docked() == origin)
		// A passenger on the gangway can veto takeoff even after ignition.
		mode = SHUTTLE_IDLE
		timer = 0
		destination = null
		if(!istype(origin, /obj/docking_port/stationary/mining_diner))
			release_diner()

/obj/docking_port/mobile/diner_ferry/initiate_docking(obj/docking_port/stationary/new_dock, movement_direction, force = FALSE, datum/callback/before_takeoff)
	var/obj/docking_port/stationary/mining_diner/origin = get_docked()
	var/obj/docking_port/stationary/mining_diner/target = new_dock
	if(istype(target) && origin != target)
		if(!claim_diner(target))
			return DOCKING_BLOCKED
		. = ..(new_dock, movement_direction, force, CALLBACK(src, PROC_REF(commit_diner_arrival), target, before_takeoff))
		if(. != DOCKING_SUCCESS)
			release_diner()
			return
		diner_claim.phase = "occupied"
		var/problem = target.deploy_ferry_gangway(src)
		if(problem)
			log_shuttle("Шлюз общего шаттла в закусочной остался закрыт: [problem].")
		return
	if(istype(origin) && origin != new_dock)
		if(origin.prepare_ferry_retraction(src))
			return DOCKING_BLOCKED
		. = ..(new_dock, movement_direction, force, CALLBACK(src, PROC_REF(commit_diner_departure), origin, before_takeoff))
		if(. == DOCKING_SUCCESS)
			release_diner()
		else
			origin.cancel_ferry_retraction()
		return
	if(istype(new_dock, /obj/docking_port/stationary/transit) && !prepare_native_hatch())
		return DOCKING_BLOCKED
	return ..()

/// Recheck the shared berth after native preflight, immediately before the hull moves.
/obj/docking_port/mobile/diner_ferry/proc/commit_diner_arrival(obj/docking_port/stationary/mining_diner/target, datum/callback/before_takeoff)
	if(before_takeoff && !before_takeoff.Invoke())
		return FALSE
	if(QDELETED(diner_claim) || target.traffic_site()?.berth_reservation != diner_claim || !target.accepts_mobile(src))
		return FALSE
	diner_claim.phase = "committed"
	return TRUE

/obj/docking_port/mobile/diner_ferry/proc/commit_diner_departure(obj/docking_port/stationary/mining_diner/origin, datum/callback/before_takeoff)
	return (!before_takeoff || before_takeoff.Invoke()) && origin.finish_ferry_retraction(src)

/// A lost clearance sends passengers back to the other end of the route on a full flight timer.
/obj/docking_port/mobile/diner_ferry/retry_docking(obj/docking_port/stationary/unavailable)
	if(!istype(unavailable, /obj/docking_port/stationary/mining_diner) || !istype(get_docked(), /obj/docking_port/stationary/transit))
		return ..()
	release_diner()
	if(mode == SHUTTLE_RECALL && destination)
		mode = SHUTTLE_CALL
	else if(previous && previous != unavailable)
		mode = SHUTTLE_RECALL
	else
		return ..()
	setTimer(get_transit_duration(unavailable))
