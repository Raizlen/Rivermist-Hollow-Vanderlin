GLOBAL_DATUM_INIT(acoustic_system, /datum/acoustic_system, new)


/datum/acoustic_system
	var/static/list/room_profile_cache = list()
	var/static/list/event_profile_cache = list()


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

	var/datum/acoustic_room_profile/cached_profile = room_profile_cache[profile_type]

	if(cached_profile)
		return cached_profile

	if(!ispath(profile_type, /datum/acoustic_room_profile))
		profile_type = /datum/acoustic_room_profile/default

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


/// Accept either an event profile datum or an event profile type path.
/datum/acoustic_system/proc/resolve_event_profile(profile_or_type)
	if(istype(profile_or_type, /datum/acoustic_event_profile))
		return profile_or_type

	return get_event_profile(profile_or_type)


/**
 * Create a listener-owned sound datum.
 *
 * playsound_local() modifies sound properties during playback.
 * Sharing one sound datum among multiple listeners can therefore cause
 * listener-specific state to leak between deliveries.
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


/// Direct-route source-room gain. Does not perform obstruction or graph search.
/datum/acoustic_system/proc/get_direct_room_gain(turf/source_turf, datum/acoustic_event_profile/event_profile)
	var/datum/acoustic_room_profile/room_profile = get_room_profile(source_turf)

	if(!room_profile)
		return 1

	var/gain = room_profile.room_level_gain

	if(event_profile)
		gain *= event_profile.room_gain_multiplier

	return max(gain, 0)
