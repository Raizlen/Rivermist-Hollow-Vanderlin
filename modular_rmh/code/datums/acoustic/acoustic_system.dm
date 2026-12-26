/*
 * Shared acoustic-system state.
 *
 * This datum is the single cache owner for both direct and full-propagation
 * sound events. Playback and geometry invalidation must use this same datum.
 */

GLOBAL_DATUM_INIT(acoustic_system, /datum/acoustic_system, new)


/datum/acoustic_system
	var/list/room_profile_cache = list()
	var/list/event_profile_cache = list()	
	/// Cached immutable bank datums, keyed by their declared type path.
	var/list/ammunition_soundbank_cache = list()

	/// Compartment and portal topology.
	var/list/m2_compartment_by_turf = list()
	var/list/m2_portal_by_turf = list()	
	var/list/m2_dirty_turfs = list()
	/// Turfs in oversized regions that cannot be represented as complete compartments.
	/// Values are topology generations; entries are invalidated with topology.
	var/list/m2_unresolved_compartment_by_turf = list()

	var/m2_topology_generation = 1
	var/m2_compartment_scan_limit = 2048

	/// Route caches.
	var/list/m2_boundary_cache = list()
	var/list/m2_direct_cache = list()
	var/list/m2_propagation_cache = list()

	var/m2_direct_cache_tick = -1
	var/m2_route_cache_tick = -1

	/// Hard limits prevent one event from monopolizing a tick.
	var/m2_max_route_expansions = 2048
	/// Maximum nondominated distance/transmission labels retained per turf.
	var/m2_max_route_labels_per_turf = 6
	var/m2_route_labels_truncated = FALSE
	var/m2_max_route_cache_entries = 32
	var/m2_route_cache_hits = 0
	var/m2_route_cache_misses = 0
	var/m2_route_cache_evictions = 0
	var/m2_route_searches = 0
	var/m2_route_expansions_total = 0
	var/m2_route_searches_truncated = 0
	var/m2_route_search_time_ds_total = 0
	var/m2_route_search_time_ds_max = 0
	/// Geometry changes currently invalidate the global propagation cache.
	var/m2_geometry_invalidations = 0
	var/m2_route_cache_entries_cleared = 0
	var/m2_last_geometry_invalidation = "No geometry invalidation recorded."
	/// Strict musket magazine rejects generic same-caliber rounds.
	var/m2_musket_mag_rejected_casings = 0
	var/m2_last_musket_mag_rejection = "No incompatible casing rejected."

	/// Shot-tail diagnostics. These counters are intentionally cheap and inspectable.
	var/m2_tail_events_attempted = 0
	var/m2_tail_events_played = 0
	var/m2_tail_missing_bank = 0
	var/m2_tail_missing_room_key = 0
	var/m2_tail_missing_sound = 0
	var/m2_tail_no_channel = 0
	var/m2_tail_no_candidates = 0
	var/m2_tail_no_delivery = 0
	var/m2_tail_delivered = 0
	var/m2_last_tail_diagnostic = "No tail dispatch yet."

	var/debug_enabled = FALSE


/datum/acoustic_system/proc/get_room_profile(turf/source_turf)
	if(!source_turf)
		return null

	var/profile_type = source_turf.acoustic_room_profile

	if(!profile_type)
		var/area/source_area = get_area(source_turf)
		if(source_area)
			profile_type = source_area.acoustic_room_profile

	if(!profile_type)
		profile_type = /datum/acoustic_room_profile/default

	if(!ispath(profile_type, /datum/acoustic_room_profile))
		profile_type = /datum/acoustic_room_profile/default

	var/datum/acoustic_room_profile/cached_profile = room_profile_cache[profile_type]
	if(cached_profile)
		return cached_profile

	cached_profile = new profile_type
	room_profile_cache[profile_type] = cached_profile

	return cached_profile


/datum/acoustic_system/proc/get_event_profile(profile_type)
	if(!profile_type || !ispath(profile_type, /datum/acoustic_event_profile))
		return null

	var/datum/acoustic_event_profile/cached_profile = event_profile_cache[profile_type]
	if(cached_profile)
		return cached_profile

	cached_profile = new profile_type
	event_profile_cache[profile_type] = cached_profile

	return cached_profile


/// Accept an event profile datum or an event profile path.
/datum/acoustic_system/proc/resolve_event_profile(profile_or_type)
	if(istype(profile_or_type, /datum/acoustic_event_profile))
		return profile_or_type

	return get_event_profile(profile_or_type)


/datum/acoustic_system/proc/get_direct_room_gain(turf/source_turf, datum/acoustic_event_profile/event_profile)
	var/datum/acoustic_room_profile/room_profile = get_room_profile(source_turf)
	if(!room_profile)
		return 1

	var/gain = room_profile.room_level_gain

	if(event_profile)
		gain *= event_profile.room_gain_multiplier

	return max(gain, 0)


/**
 * playsound_local modifies sound datums during delivery.
 * Every listener must receive an independent sound datum.
 */
/datum/acoustic_system/proc/clone_sound(sound/original)
	if(!original)
		return null

	var/sound/copy = sound(original.file)

	copy.repeat = original.repeat
	copy.wait = original.wait
	copy.channel = original.channel
	copy.volume = original.volume
	copy.frequency = original.frequency
	copy.len = original.len
	copy.offset = original.offset
	copy.pan = original.pan
	copy.priority = original.priority
	copy.status = original.status
	copy.x = original.x
	copy.y = original.y
	copy.z = original.z
	copy.falloff = original.falloff
	copy.environment = original.environment
	copy.echo = original.echo
	copy.atom = original.atom
	copy.transform = original.transform
	copy.params = original.params

	return copy


/**
 * Resolves only the bank explicitly assigned to the fired casing.
 * There is deliberately no caliber, projectile, or weapon fallback.
 */
/datum/acoustic_system/proc/get_ammunition_soundbank(obj/item/ammo_casing/ammunition, was_suppressed = FALSE)
	if(!ammunition)
		return null

	var/bank_type = was_suppressed ? ammunition.acoustic_soundbank_suppressed : ammunition.acoustic_soundbank
	return get_ammunition_soundbank_type(bank_type)


/datum/acoustic_system/proc/get_ammunition_soundbank_type(bank_type)
	if(!ispath(bank_type, /datum/acoustic_soundbank))
		return null

	var/datum/acoustic_soundbank/cached_bank = ammunition_soundbank_cache[bank_type]
	if(cached_bank)
		return cached_bank

	cached_bank = new bank_type
	ammunition_soundbank_cache[bank_type] = cached_bank
	return cached_bank


/**
 * Exact room-tail lookup. Missing room keys intentionally produce no tail.
 */
/datum/acoustic_system/proc/get_ammunition_room_tail(obj/item/ammo_casing/ammunition, datum/acoustic_room_profile/room_profile, was_suppressed = FALSE)
	if(!room_profile || !room_profile.room_sound_tail)
		return null

	var/datum/acoustic_soundbank/bank = get_ammunition_soundbank(ammunition, was_suppressed)
	if(!bank || !islist(bank.room_tails))
		return null

	return bank.room_tails[room_profile.room_sound_tail]


/datum/acoustic_system/proc/clear_m2_route_caches()
	m2_boundary_cache.Cut()
	m2_direct_cache.Cut()
	m2_propagation_cache.Cut()
	m2_direct_cache_tick = world.time
	m2_route_cache_tick = world.time


/datum/acoustic_system/proc/reset_m2_topology()
	m2_topology_generation++

	for(var/turf/T as anything in m2_compartment_by_turf)
		var/datum/acoustic_compartment/C = m2_compartment_by_turf[T]
		if(C && !QDELETED(C))
			qdel(C)

	for(var/turf/P_turf as anything in m2_portal_by_turf)
		var/datum/acoustic_portal/P = m2_portal_by_turf[P_turf]
		if(P && !QDELETED(P))
			qdel(P)

	m2_compartment_by_turf.Cut()
	m2_portal_by_turf.Cut()
	m2_dirty_turfs.Cut()
	m2_unresolved_compartment_by_turf.Cut()

	clear_m2_route_caches()

