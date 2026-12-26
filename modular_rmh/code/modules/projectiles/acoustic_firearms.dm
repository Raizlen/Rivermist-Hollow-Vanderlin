/*
 * Firearm acoustic integration.
 *
 * Reports are emitted by the gun. Reflection tails are selected exclusively
 * from the exact casing that was fired. A multi-pellet casing reaches this
 * dispatch once because gun.process_fire() calls shoot_live_shot() once after
 * fire_casing() succeeds.
 */

/obj/item/gun
	/// Exact casing captured before fire_casing() consumes its loaded projectile.
	var/obj/item/ammo_casing/acoustic_firing_casing = null
	/// Type path snapshot for diagnostics after the casing is consumed.
	var/acoustic_firing_casing_type = null
	/// Soundbank type snapshotted before fire_casing() can delete the casing.
	var/acoustic_firing_soundbank_type = null
	/// One reusable playback channel per gun, avoiding channel churn during automatic fire.
	var/acoustic_tail_channel = null
	/// Timer that releases the reserved channel after the current tail has ended.
	var/acoustic_tail_timer = null


/// Plays the casing's exact room-tail entry. No bank or key means no tail.
/obj/item/gun/proc/play_fire_sound_tail(turf/firing_origin, was_suppressed = FALSE, obj/item/ammo_casing/fired_ammunition = null, fired_casing_type = null)
	if(!firing_origin)
		return FALSE

	var/datum/acoustic_system/acoustics = GLOB.acoustic_system
	if(!acoustics)
		return FALSE
	acoustics.m2_tail_events_attempted++
	acoustics.m2_last_tail_diagnostic = "Tail dispatch started."

	var/bank_type = acoustic_firing_soundbank_type
	if(!bank_type && fired_ammunition && !QDELETED(fired_ammunition))
		bank_type = was_suppressed ? fired_ammunition.acoustic_soundbank_suppressed : fired_ammunition.acoustic_soundbank
	if(!ispath(bank_type, /datum/acoustic_soundbank))
		var/casing_type_text = fired_casing_type || "deleted/none"
		if(fired_ammunition && !QDELETED(fired_ammunition))
			casing_type_text = "[fired_ammunition.type]"
		acoustics.m2_tail_missing_bank++
		acoustics.m2_last_tail_diagnostic = "Missing bank. Casing=[casing_type_text] bank=[bank_type]"
		return FALSE

	var/datum/acoustic_room_profile/source_room = acoustics.get_room_profile(firing_origin)
	if(!source_room)
		acoustics.m2_last_tail_diagnostic = "No source room profile."
		return FALSE

	var/datum/acoustic_soundbank/soundbank = acoustics.get_ammunition_soundbank_type(bank_type)
	if(!soundbank)
		acoustics.m2_last_tail_diagnostic = "Soundbank datum failed to resolve: [bank_type]."
		return FALSE

	var/tail_key = source_room.room_sound_tail
	if(!tail_key)
		acoustics.m2_tail_missing_room_key++
		acoustics.m2_last_tail_diagnostic = "Missing room key. bank=[bank_type] profile=[source_room.type] key=[tail_key]"
		return FALSE

	var/tail_sound = soundbank.room_tails[tail_key]
	if(!tail_sound)
		acoustics.m2_tail_missing_sound++
		acoustics.m2_last_tail_diagnostic = "Missing sound. bank=[bank_type] key=[tail_key] resource=[tail_sound]"
		return FALSE

	// This fork has no /turf/open/space type. Medium/pressure filtering belongs
	// in the acoustic propagation layer, not in a guessed turf-path check.

	// Keep one reserved channel for this gun; retriggering replaces its previous tail.
	if(!acoustic_tail_channel)
		acoustic_tail_channel = SSsounds.reserve_sound_channel(src)
	if(!acoustic_tail_channel)
		acoustics.m2_tail_no_channel++
		acoustics.m2_last_tail_diagnostic = "Unable to reserve playback channel."
		return FALSE

	if(acoustic_tail_timer)
		deltimer(acoustic_tail_timer)
		acoustic_tail_timer = null

	var/list/delivery_stats = list()
	playsound(
		firing_origin,
		tail_sound,
		soundbank.tail_volume,
		FALSE,
		soundbank.tail_range,
		channel = acoustic_tail_channel,
		acoustic_profile = soundbank.tail_acoustic_profile,
		acoustic_delivery_stats = delivery_stats,
	)

	// Subsystem sound lengths are deciseconds. Use a safe fallback when rust_g is absent.
	var/tail_lifetime = 30
	if(RUST_G)
		var/tail_duration = SSsounds.get_sound_length(tail_sound)
		if(tail_duration > 0)
			tail_lifetime = max(1, round(tail_duration) + 1)

	acoustic_tail_timer = addtimer(CALLBACK(src, PROC_REF(release_acoustic_tail_channel)), tail_lifetime, TIMER_STOPPABLE)
	var/candidate_count = delivery_stats["candidate_listeners"] || 0
	var/submitted_count = delivery_stats["submitted_listeners"] || 0
	if(!candidate_count)
		acoustics.m2_tail_no_candidates++
		acoustics.m2_last_tail_diagnostic = "Tail resolved ([tail_key] -> [tail_sound]) but no listeners passed propagation."
		return FALSE
	if(!submitted_count)
		acoustics.m2_tail_no_delivery++
		acoustics.m2_last_tail_diagnostic = "Tail resolved but no local playback was submitted. candidates=[candidate_count]"
		return FALSE
	acoustics.m2_tail_events_played++
	acoustics.m2_tail_delivered++
	acoustics.m2_last_tail_diagnostic = "Delivered [tail_sound] key=[tail_key] candidates=[candidate_count] submitted=[submitted_count] casing=[fired_casing_type] bank=[bank_type]"
	return TRUE


/obj/item/gun/proc/release_acoustic_tail_channel()
	acoustic_tail_timer = null
	if(acoustic_tail_channel)
		SSsounds.free_sound_channel(acoustic_tail_channel)
		acoustic_tail_channel = null


/// Displays acoustic firing, route-cache and tail-delivery diagnostics.
/client/verb/acoustic_debug_report()
	set name = "Acoustic Debug Report"
	set category = "Debug"
	if(!holder)
		return
	var/datum/acoustic_system/A = GLOB.acoustic_system
	if(!A)
		to_chat(src, span_warning("Acoustic system is unavailable."))
		return
	to_chat(src, span_admin("<b>Acoustic route cache</b>: hits=[A.m2_route_cache_hits], misses=[A.m2_route_cache_misses], evictions=[A.m2_route_cache_evictions], entries=[length(A.m2_propagation_cache)]"))
	to_chat(src, span_admin("<b>Route searches</b>: total=[A.m2_route_searches], expansions=[A.m2_route_expansions_total], truncated=[A.m2_route_searches_truncated], time_ds_total=[A.m2_route_search_time_ds_total], time_ds_max=[A.m2_route_search_time_ds_max], topology_generation=[A.m2_topology_generation]"))
	to_chat(src, span_admin("<b>Geometry invalidation</b>: count=[A.m2_geometry_invalidations], cache_entries_cleared=[A.m2_route_cache_entries_cleared], last=[A.m2_last_geometry_invalidation]"))
	to_chat(src, span_admin("<b>Musket magazine rejects</b>: count=[A.m2_musket_mag_rejected_casings], last_casing=[A.m2_last_musket_mag_rejection]"))
	to_chat(src, span_admin("<b>Tail dispatch</b>: attempted=[A.m2_tail_events_attempted], delivered=[A.m2_tail_delivered], missing_bank=[A.m2_tail_missing_bank], missing_key=[A.m2_tail_missing_room_key], missing_sound=[A.m2_tail_missing_sound], no_channel=[A.m2_tail_no_channel], no_candidates=[A.m2_tail_no_candidates], no_delivery=[A.m2_tail_no_delivery]"))
	to_chat(src, span_admin("<b>Last tail</b>: [A.m2_last_tail_diagnostic]"))

/// Resets acoustic diagnostics without changing propagation caches or topology.
/client/verb/acoustic_debug_reset()
	set name = "Acoustic Debug Reset"
	set category = "Debug"
	if(!holder)
		return
	var/datum/acoustic_system/A = GLOB.acoustic_system
	if(!A)
		return
	A.m2_route_cache_hits = 0
	A.m2_route_cache_misses = 0
	A.m2_route_cache_evictions = 0
	A.m2_route_searches = 0
	A.m2_route_expansions_total = 0
	A.m2_route_searches_truncated = 0
	A.m2_route_search_time_ds_total = 0
	A.m2_route_search_time_ds_max = 0
	A.m2_geometry_invalidations = 0
	A.m2_route_cache_entries_cleared = 0
	A.m2_last_geometry_invalidation = "Diagnostics reset."
	A.m2_musket_mag_rejected_casings = 0
	A.m2_last_musket_mag_rejection = "Diagnostics reset."
	A.m2_tail_events_attempted = 0
	A.m2_tail_events_played = 0
	A.m2_tail_delivered = 0
	A.m2_tail_missing_bank = 0
	A.m2_tail_missing_room_key = 0
	A.m2_tail_missing_sound = 0
	A.m2_tail_no_channel = 0
	A.m2_tail_no_candidates = 0
	A.m2_tail_no_delivery = 0
	A.m2_last_tail_diagnostic = "Diagnostics reset."
	to_chat(src, span_notice("Acoustic diagnostics reset; route caches preserved."))
