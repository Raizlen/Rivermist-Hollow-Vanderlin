
/*
 * Rivermist Hollow acoustic topology.
 *
 * A compartment is a connected region of acoustically traversable floor.
 * Doors and windows are portals, not compartment floor.
 *
 * Portal transmission is kept separate from room profiles:
 * - opening a door changes its aperture/transmission;
 * - closing a door does not rebuild the room as a different room;
 * - breaking a window changes its portal state;
 * - vertical connections require an explicit physical route.
 */

/datum/acoustic_system/proc/m2_invalidate_geometry(atom/changed_atom)
    if(!changed_atom)
        return

    var/turf/changed_turf = get_turf(changed_atom)
    if(!changed_turf)
        return

    m2_compartment_cache = list()
    m2_portal_cache = list()
    m2_topology_dirty = TRUE

/datum/acoustic_compartment
	var/list/m2_turfs = list()
	var/list/m2_portals = list()
	var/m2_complete = FALSE
	var/m2_generation = 0

/datum/acoustic_compartment/Destroy(force)
	m2_turfs = null
	m2_portals = null
	return ..()

/datum/acoustic_portal
	var/turf/m2_anchor
	var/list/m2_footprint = list()
	var/atom/movable/m2_structure
	var/datum/acoustic_compartment/m2_endpoint_a
	var/datum/acoustic_compartment/m2_endpoint_b

	/// Door, window, or explicit destroyed opening.
	var/m2_kind = "opening"

	/// Current physical state.
	var/m2_open = TRUE

	/// Low, mid, high transmission. Each value is normalized to 0..1.
	var/list/m2_transmission = list(1, 1, 1)

	var/m2_generation = 0

/datum/acoustic_portal/Destroy(force)
	m2_anchor = null
	m2_footprint = null
	m2_structure = null
	m2_endpoint_a = null
	m2_endpoint_b = null
	m2_transmission = null
	return ..()

/*
 * M2-owned state. These names are deliberately namespaced to avoid colliding
 * with fields in the existing M1 acoustic system.
 */

/datum/acoustic_system
	var/list/m2_compartment_by_turf = list()
	var/list/m2_portal_by_turf = list()
	var/list/m2_dirty_turfs = list()
	var/m2_topology_generation = 1

	/// A room flood fill is bounded to prevent pathological map regions
	/// from monopolizing a sound event.
	var/m2_compartment_scan_limit = 2048

/*
 * Host resolution.
 *
 * Vanderlin doors are /obj/structure/door.
 * Vanderlin windows are /obj/structure/window.
 * Do not infer door/window types from density alone: ordinary dense
 * machinery and furniture are not acoustic portals.
 */

/datum/acoustic_system/proc/m2_get_door(turf/T)
	if(!T)
		return null

	for(var/obj/structure/door/D in T)
		return D

	return null


/datum/acoustic_system/proc/m2_get_window(turf/T)
	if(!T)
		return null

	for(var/obj/structure/window/W in T)
		return W

	return null


/datum/acoustic_system/proc/m2_get_portal_structure(turf/T)
	var/obj/structure/door/D = m2_get_door(T)
	if(D)
		return D

	var/obj/structure/window/W = m2_get_window(T)
	if(W)
		return W

	return null


/datum/acoustic_system/proc/m2_is_portal_turf(turf/T)
	return !!m2_get_portal_structure(T)

/*
 * Door transmission.
 *
 * Closed doors remain acoustically transmissive. Their transmission is
 * frequency dependent. A map or object may override the defaults by setting
 * acoustic_transmission on the door.
 */

/datum/acoustic_system/proc/m2_get_door_transmission(obj/structure/door/D)
	if(!D)
		return list(1, 1, 1)

	if(!D.density || D.door_opened)
		return list(1, 1, 1)

	if(islist(D.acoustic_transmission) && length(D.acoustic_transmission) >= 3)
		return D.acoustic_transmission

	// Closed solid door: low frequencies pass more readily than high frequencies.
	return list(0.72, 0.46, 0.22)


/*
 * Window transmission.
 *
 * Open or broken openclose windows are treated as an open aperture.
 * Fixed glass remains a barrier with frequency-dependent attenuation.
 * Reinforced glass attenuates less than ordinary glass.
 */

/datum/acoustic_system/proc/m2_get_window_transmission(obj/structure/window/W)
	if(!W)
		return list(1, 1, 1)

	if(W.obj_broken)
		return list(1, 1, 1)

	if(istype(W, /obj/structure/window/openclose))
		var/obj/structure/window/openclose/OW = W
		if(OW.climbable)
			return list(1, 1, 1)

	if(islist(W.acoustic_transmission) && length(W.acoustic_transmission) >= 3)
		return W.acoustic_transmission

	if(istype(W, /obj/structure/window/openclose/reinforced))
		return list(0.82, 0.64, 0.42)

	return list(0.68, 0.42, 0.18)


/datum/acoustic_system/proc/m2_get_portal_transmission(atom/movable/structure)
	if(istype(structure, /obj/structure/door))
		return m2_get_door_transmission(structure)

	if(istype(structure, /obj/structure/window))
		return m2_get_window_transmission(structure)

	return list(1, 1, 1)


/datum/acoustic_system/proc/m2_portal_is_open(atom/movable/structure)
	if(!structure)
		return TRUE

	if(istype(structure, /obj/structure/door))
		var/obj/structure/door/D = structure
		return !D.density || D.door_opened

	if(istype(structure, /obj/structure/window))
		var/obj/structure/window/W = structure

		if(W.obj_broken)
			return TRUE

		if(istype(W, /obj/structure/window/openclose))
			var/obj/structure/window/openclose/OW = W
			return OW.climbable

	return FALSE

/*
 * Portal creation.
 *
 * The portal is anchored to the structure's turf. The endpoint compartments
 * are resolved from the traversable turfs around that anchor.
 */

/datum/acoustic_system/proc/m2_get_or_create_portal(turf/portal_turf)
	if(!portal_turf)
		return null

	var/datum/acoustic_portal/P = m2_portal_by_turf[portal_turf]
	if(P)
		return P

	var/atom/movable/structure = m2_get_portal_structure(portal_turf)
	if(!structure)
		return null

	P = new
	P.m2_anchor = portal_turf
	P.m2_footprint = list(portal_turf)
	P.m2_structure = structure
	P.m2_kind = istype(structure, /obj/structure/door) ? "door" : "window"
	P.m2_open = m2_portal_is_open(structure)
	P.m2_transmission = m2_get_portal_transmission(structure)
	P.m2_generation = m2_topology_generation

	m2_portal_by_turf[portal_turf] = P
	return P

/*
 * Compartment membership.
 *
 * Portal turfs are excluded from floor flood fill. Dense or opaque turfs are
 * also excluded. Structures which are not doors/windows do not automatically
 * become portals; their acoustic effect is handled by the boundary resolver.
 */

/datum/acoustic_system/proc/m2_is_compartment_floor(turf/T)
	if(!T)
		return FALSE

	if(T.density || T.opacity)
		return FALSE

	if(m2_is_portal_turf(T))
		return FALSE

	return TRUE

/datum/acoustic_system/proc/m2_get_or_create_compartment(turf/start_turf)
	if(!m2_is_compartment_floor(start_turf))
		return null

	var/datum/acoustic_compartment/existing = m2_compartment_by_turf[start_turf]
	if(existing && existing.m2_complete)
		return existing

	var/datum/acoustic_compartment/C = new
	var/list/frontier = list(start_turf)
	var/list/visited = list(start_turf)

	while(length(frontier))
		var/turf/current = frontier[1]
		frontier.Cut(1, 2)

		if(!current || !m2_is_compartment_floor(current))
			continue

		C.m2_turfs += current
		m2_compartment_by_turf[current] = C

		if(length(C.m2_turfs) >= m2_compartment_scan_limit)
			// Do not mark a truncated region complete. A later query may
			// rebuild it with a larger configured limit.
			C.m2_complete = FALSE
			return C

		for(var/direction in list(NORTH, EAST, SOUTH, WEST))
			var/turf/next_turf = get_step(current, direction)

			if(!next_turf || (next_turf in visited))
				continue

			if(!m2_is_compartment_floor(next_turf))
				continue

			visited += next_turf
			frontier += next_turf

	C.m2_complete = TRUE
	C.m2_generation = m2_topology_generation

	// Resolve portals on the boundary after the floor region is known.
	for(var/turf/room_turf as anything in C.m2_turfs)
		for(var/direction in list(NORTH, EAST, SOUTH, WEST))
			var/turf/neighbor = get_step(room_turf, direction)
			if(!neighbor || !m2_is_portal_turf(neighbor))
				continue

			var/datum/acoustic_portal/P = m2_get_or_create_portal(neighbor)
			if(P && !(P in C.m2_portals))
				C.m2_portals += P

	return C

/*
 * Resolve both sides of a portal. A portal can have only one endpoint at a
 * map edge, or more than two adjacent regions at a junction. This initial
 * implementation stores the first two endpoints; junction support is handled
 * by the route resolver in the next section.
 */

/datum/acoustic_system/proc/m2_refresh_portal_endpoints(datum/acoustic_portal/P)
	if(!P || !P.m2_anchor)
		return FALSE

	P.m2_endpoint_a = null
	P.m2_endpoint_b = null

	for(var/direction in list(NORTH, EAST, SOUTH, WEST))
		var/turf/neighbor = get_step(P.m2_anchor, direction)
		if(!m2_is_compartment_floor(neighbor))
			continue

		var/datum/acoustic_compartment/C = m2_get_or_create_compartment(neighbor)
		if(!C || !C.m2_complete)
			continue

		if(!P.m2_endpoint_a)
			P.m2_endpoint_a = C
		else if(C != P.m2_endpoint_a && !P.m2_endpoint_b)
			P.m2_endpoint_b = C

	P.m2_open = m2_portal_is_open(P.m2_structure)
	P.m2_transmission = m2_get_portal_transmission(P.m2_structure)
	P.m2_generation = m2_topology_generation

	return !!P.m2_endpoint_a

/*
 * Invalidation.
 *
 * A geometry mutation invalidates the changed turf and its cardinal
 * neighborhood. Compartments are discarded as a unit because their turf
 * membership and portal boundary lists are cached together.
 */

/datum/acoustic_system/proc/m2_invalidate_compartment(datum/acoustic_compartment/C)
	if(!C)
		return

	for(var/turf/T as anything in C.m2_turfs)
		if(m2_compartment_by_turf[T] == C)
			m2_compartment_by_turf -= T

	qdel(C)

/datum/acoustic_system/proc/m2_invalidate_geometry(turf/changed_turf)
	if(!changed_turf)
		return

	m2_topology_generation++

	var/list/affected = list(changed_turf)

	for(var/direction in list(NORTH, EAST, SOUTH, WEST))
		var/turf/neighbor = get_step(changed_turf, direction)
		if(neighbor)
			affected += neighbor

	for(var/turf/T as anything in affected)
		var/datum/acoustic_compartment/C = m2_compartment_by_turf[T]
		if(C)
			m2_invalidate_compartment(C)

		var/datum/acoustic_portal/P = m2_portal_by_turf[T]
		if(P)
			m2_portal_by_turf -= T
			qdel(P)

		m2_dirty_turfs[T] = m2_topology_generation

/datum/acoustic_system/proc/m2_refresh_portal(turf/portal_turf)
	if(!portal_turf)
		return

	m2_invalidate_geometry(portal_turf)

	var/datum/acoustic_portal/P = m2_get_or_create_portal(portal_turf)
	if(P)
		m2_refresh_portal_endpoints(P)
