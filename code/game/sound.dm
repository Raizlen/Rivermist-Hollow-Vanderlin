
/client
	var/list/played_loops = list() //uses dlink to link to the sound

/**
 * playsound is a proc used to play a 3D sound in a specific range. This uses SOUND_RANGE + extra_range to determine that.
 *
 * Arguments:
 * * source - Origin of sound.
 * * soundin - Either a file, or a string that can be used to get an SFX.
 * * vol - The volume of the sound, excluding falloff_exponent and pressure affection.
 * * vary - bool that determines if the sound changes pitch every time it plays.
 * * extrarange - modifier for sound range. This gets added on top of SOUND_RANGE.
 * * falloff_exponent - Rate of falloff_exponent for the audio. Higher means quicker drop to low volume. Should generally be over 1 to indicate a quick dive to 0 rather than a slow dive.
 * * frequency - playback speed of audio.
 * * channel - The channel the sound is played at.
 * * pressure_affected - Whether or not difference in pressure affects the sound (E.g. if you can hear in space).
 * * ignore_walls - Whether or not the sound can pass through walls.
 * * falloff_distance - Distance at which falloff_exponent begins. Sound is at peak volume (in regards to falloff_exponent) aslong as it is in this range.
 * * excluded_listeners - Mobs that do not hear this sound.
 */

/proc/playsound(atom/source, soundin, vol as num, vary, extrarange as num, falloff_exponent = SOUND_FALLOFF_EXPONENT, frequency = null, channel, pressure_affected = FALSE, ignore_walls = TRUE, falloff_distance = SOUND_DEFAULT_FALLOFF_DISTANCE, soundping = FALSE, repeat, list/excluded_listeners, acoustic_profile, list/acoustic_delivery_stats)
	if(isarea(source))
		CRASH("playsound(): source is an area")

	if(length(GLOB.sense_relay_mobs) && (source in GLOB.sense_relay_mobs))
		var/atom/movable/relay_source = source
		source = relay_source.get_voice_anchor(soundin)

	var/turf/turf_source = get_turf(source)
	if(!turf_source)
		return

	var/datum/acoustic_system/acoustics = GLOB.acoustic_system
	var/datum/acoustic_event_profile/resolved_profile = acoustics.resolve_event_profile(acoustic_profile)

	if(vol < SOUND_AUDIBLE_VOLUME_MIN)
		return

	// Resolve the sound once. Each listener receives a clone because
	// playsound_local() mutates its sound datum.
	var/sound/S = soundin
	if(!istype(S))
		S = sound(get_sfx(soundin))

	if(!istype(S))
		CRASH("playsound(): sound is still a list after get_sfx")

	channel = channel || SSsounds.random_available_channel()

	if(vary && !frequency)
		frequency = get_rand_frequency()

	var/maxdistance = SOUND_RANGE + extrarange
	if(resolved_profile)
		maxdistance *= resolved_profile.range_multiplier

	var/propagation_volume = vol
	if(resolved_profile && resolved_profile.propagation_reference_volume > 0)
		propagation_volume = resolved_profile.propagation_reference_volume
	var/audible_distance = CALCULATE_MAX_SOUND_AUDIBLE_DISTANCE(propagation_volume, maxdistance, falloff_distance, max(falloff_exponent, 1))
	if(acoustic_delivery_stats)
		acoustic_delivery_stats.Cut()
		acoustic_delivery_stats["candidate_listeners"] = 0
		acoustic_delivery_stats["submitted_listeners"] = 0
		acoustic_delivery_stats["audible_distance"] = audible_distance

	if(soundping)
		ping_sound(source)

	var/datum/acoustic_room_profile/source_room_profile = null
	var/acoustic_room_gain = 1

	if(resolved_profile)
		source_room_profile = acoustics.get_room_profile(turf_source)
		acoustic_room_gain = acoustics.get_direct_room_gain(turf_source, resolved_profile)

	var/list/listeners = list()
	var/list/full_transmission_map
	var/list/full_distance_map

	if(resolved_profile && resolved_profile.pipeline == ACOUSTIC_PIPELINE_FULL)
		/*
		 * Full propagation.
		 *
		 * The graph search decides which turfs are acoustically reachable.
		 * Candidate mobs are gathered from the world player list and retained
		 * only when their sense-anchor turf has a settled route.
		 */
		full_distance_map = list()
		full_transmission_map = acoustics.m2_get_full_transmission_map(turf_source, audible_distance, resolved_profile, full_distance_map)

		if(full_transmission_map)
			for(var/mob/listening_mob as anything in GLOB.player_list)
				if(!listening_mob || QDELETED(listening_mob) || !listening_mob.client)
					continue

				if(excluded_listeners && (listening_mob in excluded_listeners))
					continue

				var/turf/listener_turf = get_turf(listening_mob.get_sense_anchor())
				if(!listener_turf)
					continue

				if(isnull(full_transmission_map[listener_turf]))
					continue

				listeners |= listening_mob

	else
		/*
		 * Direct/limited propagation.
		 *
		 * Keep Vanderlin's native candidate discovery. The acoustic direct
		 * ray then attenuates each candidate according to the route geometry.
		 */
		var/turf/above_turf = GET_TURF_ABOVE(turf_source)
		var/turf/below_turf = GET_TURF_BELOW(turf_source)

		if(ignore_walls)
			listeners = get_hearers_in_range(audible_distance, turf_source, RECURSIVE_CONTENTS_CLIENT_MOBS)

			if(above_turf && istransparentturf(above_turf))
				listeners |= get_hearers_in_range(audible_distance, above_turf, RECURSIVE_CONTENTS_CLIENT_MOBS)

			if(below_turf && istransparentturf(turf_source))
				listeners |= get_hearers_in_range(audible_distance, below_turf, RECURSIVE_CONTENTS_CLIENT_MOBS)

		else
			listeners = get_hearers_in_view(audible_distance, turf_source, RECURSIVE_CONTENTS_CLIENT_MOBS)

			if(above_turf && istransparentturf(above_turf))
				listeners |= get_hearers_in_view(audible_distance, above_turf, RECURSIVE_CONTENTS_CLIENT_MOBS)

			if(below_turf && istransparentturf(turf_source))
				listeners |= get_hearers_in_view(audible_distance, below_turf, RECURSIVE_CONTENTS_CLIENT_MOBS)

			for(var/mob/listening_ghost as anything in SSmobs.dead_players_by_zlevel[turf_source.z])
				if(get_dist(listening_ghost, turf_source) <= audible_distance)
					listeners |= listening_ghost

		// Direct events do not cross Z-levels through global Z-web membership.
		// Their vertical candidate discovery remains the native local transparent
		// turf check above.

	// Sense relays are separate from ordinary player-list discovery.
	if(length(GLOB.sense_relay_mobs))
		for(var/mob/relay_mob as anything in GLOB.sense_relay_mobs)
			if(QDELETED(relay_mob))
				GLOB.sense_relay_mobs -= relay_mob
				continue

			var/turf/relay_turf = get_turf(relay_mob.get_sense_anchor())
			if(!relay_turf)
				continue

			if(resolved_profile && resolved_profile.pipeline == ACOUSTIC_PIPELINE_FULL)
				if(full_transmission_map && !isnull(full_transmission_map[relay_turf]))
					listeners |= relay_mob
			else if(relay_turf.z == turf_source.z && get_dist(relay_turf, turf_source) <= audible_distance)
				listeners |= relay_mob

	// Pocket dimensions share allocator space but are not acoustically joined.
	var/area/source_area = get_area(turf_source)
	if(istype(source_area, /area/pocket_dimension))
		var/datum/pocket_dimension/source_pocket = get_pocket_dimension_at(turf_source)
		if(source_pocket)
			filter_pocket_sound_listeners(source_pocket, listeners)

	for(var/mob/listening_mob in listeners)
		if(!listening_mob || QDELETED(listening_mob))
			continue

		if(excluded_listeners && (listening_mob in excluded_listeners))
			continue

		var/listener_gain = acoustic_room_gain
		var/listener_distance = null
		var/list/listener_transmission

		if(resolved_profile && resolved_profile.pipeline == ACOUSTIC_PIPELINE_FULL)
			var/turf/listener_turf = get_turf(listening_mob.get_sense_anchor())
			if(!listener_turf)
				continue

			listener_transmission = full_transmission_map ? full_transmission_map[listener_turf] : null
			var/route_distance = full_distance_map ? full_distance_map[listener_turf] : null

			if(!islist(listener_transmission) || isnull(route_distance))
				continue

			listener_gain *= acoustics.m2_get_event_gain(listener_transmission, resolved_profile)
			listener_distance = route_distance

		else if(resolved_profile)
			var/turf/listener_turf = get_turf(listening_mob.get_sense_anchor())
			if(!listener_turf)
				continue

			var/list/distance_out = list()
			listener_transmission = acoustics.m2_direct_transmission(turf_source, listener_turf, resolved_profile, distance_out)

			if(!islist(listener_transmission))
				continue

			var/direct_gain = acoustics.m2_get_event_gain(listener_transmission, resolved_profile)
			listener_gain *= direct_gain

			if(length(distance_out))
				listener_distance = distance_out[1]

		// Conditional variants are evaluated per listener because listeners can
		// hear the same event through different routes. Precedence is occlusion,
		// source environment, then distance tier.
		var/selected_sample = null
		var/tier_gain = 1
		if(resolved_profile && islist(listener_transmission))
			var/transmission_quality = acoustics.m2_get_weighted_quality(listener_transmission, resolved_profile)
			if(resolved_profile.occluded_sound && transmission_quality <= resolved_profile.occlusion_threshold)
				selected_sample = resolved_profile.occluded_sound

		if(!selected_sample && resolved_profile && source_room_profile)
			if(source_room_profile.is_outdoor && resolved_profile.outdoor_sound)
				selected_sample = resolved_profile.outdoor_sound
			else if(!source_room_profile.is_outdoor && resolved_profile.indoor_sound)
				selected_sample = resolved_profile.indoor_sound

		if(!selected_sample && resolved_profile && !isnull(listener_distance))
			if(listener_distance <= resolved_profile.near_distance)
				selected_sample = resolved_profile.near_sound
				tier_gain = resolved_profile.near_level_gain
			else if(listener_distance <= resolved_profile.mid_distance)
				selected_sample = resolved_profile.mid_sound
				tier_gain = resolved_profile.mid_level_gain
			else
				selected_sample = resolved_profile.far_sound
				tier_gain = resolved_profile.far_level_gain

		var/sound/source_sound = S
		if(selected_sample)
			var/sound/variant_sound
			if(istype(selected_sample, /sound))
				variant_sound = selected_sample
			else
				variant_sound = sound(get_sfx(selected_sample))
			if(istype(variant_sound))
				source_sound = variant_sound

		listener_gain *= tier_gain
		var/sound/listener_sound = acoustics.clone_sound(source_sound)

		var/local_playback_submitted = listening_mob.playsound_local(turf_source, soundin, vol * listener_gain, vary, frequency, falloff_exponent, channel, pressure_affected, listener_sound, max_distance = maxdistance, falloff_distance = falloff_distance, repeat = repeat, acoustic_room = source_room_profile, acoustic_room_gain = listener_gain, acoustic_distance = listener_distance)
		if(local_playback_submitted && acoustic_delivery_stats)
			acoustic_delivery_stats["submitted_listeners"]++

	if(acoustic_delivery_stats)
		acoustic_delivery_stats["candidate_listeners"] = length(listeners)
	return listeners

/proc/ping_sound(atom/A)
	var/image/I = image(icon = 'icons/effects/effects.dmi', loc = A, icon_state = "emote", layer = ABOVE_MOB_LAYER)
	if(!I)
		return
	I.pixel_y = 6
	I.mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	flick_overlay(I, GLOB.clients, 6)


/mob/proc/playsound_local(atom/turf_source, soundin, vol as num, vary, frequency, falloff_exponent = SOUND_FALLOFF_EXPONENT, channel, pressure_affected = TRUE, sound/S, max_distance, falloff_distance = SOUND_DEFAULT_FALLOFF_DISTANCE, distance_multiplier = 1, repeat, muffled, datum/acoustic_room_profile/acoustic_room, acoustic_room_gain = 1, acoustic_distance = null)

	if(!client || !can_hear())
		return FALSE

	if(!S)
		S = sound(get_sfx(soundin))

	if(!istype(S))
		CRASH("playsound_local(): sound is still a list after get_sfx")

	S.wait = 0 //No queue
	S.channel = channel || SSsounds.random_available_channel()

	if(muffled)
		S.environment = 11
		if(falloff_exponent)
			falloff_exponent *= 1.5
		else
			falloff_exponent = SOUND_FALLOFF_EXPONENT * 1.5
		vol *= acoustic_room_gain

	var/vol2use = vol
	if(client.prefs)
		vol2use = vol * (client.prefs.read_preference(/datum/preference/numeric/mastervol) * 0.01)
	vol2use = min(vol2use, 100)

	S.volume = vol2use

	var/area/A = get_area(src)
	if(A)
		if(A.soundenv != -1)
			S.environment = A.soundenv

	if(acoustic_room && !isnull(acoustic_room.sound_environment))
		S.environment = acoustic_room.sound_environment

	if(vary)
		S.frequency = get_rand_frequency()
	if(frequency)
		S.frequency = frequency

	var/distance = 0

	if(isturf(turf_source))
		var/turf/T = get_turf(get_sense_anchor())

		// Use the acoustic route distance when supplied by the dispatcher.
		// Otherwise preserve Vanderlin's native geometric distance.
		if(isnull(acoustic_distance))
			distance = max(get_dist(T, turf_source) * distance_multiplier, 0)
		else
			distance = max(acoustic_distance * distance_multiplier, 0)

		//sound volume falloff_exponent with distance
		if(max_distance && falloff_exponent) //If theres no max_distance we're not a 3D sound, so no falloff.
			S.volume -= CALCULATE_SOUND_VOLUME(vol2use, distance, max_distance, falloff_distance, falloff_exponent)

		if(S.volume < SOUND_AUDIBLE_VOLUME_MIN)
			return //No sound

		var/dx = turf_source.x - x
		if(dx <= 1 && dx >= -1)
			S.x = 0
		else
			S.x = dx
		var/dz = turf_source.y - y
		if(dz <= 1 && dz >= -1)
			S.z = 0
		else
			S.z = dz

		var/dy = turf_source.z - z
		S.y = dy

		S.falloff = max_distance || 0 //use max_distance, else just use 0 as we are a direct sound so falloff isnt relevant.

	if(repeat && istype(repeat, /datum/looping_sound))
		var/datum/looping_sound/D = repeat
		if(src in D.thingshearing) //we are already hearing this loop
			if(client.played_loops[D])
				var/sound/DS = client.played_loops[D]["SOUND"]
				if(DS)
					var/volly = client.played_loops[D]["VOL"]
					if(volly != S.volume)
						DS.x = S.x
						DS.y = S.y
						DS.z = S.z
						DS.falloff = S.falloff
						client.played_loops[D]["VOL"] = S.volume
						update_sound_volume(DS, S.volume)
						if(client.played_loops[D]["MUTESTATUS"]) //we have sound so turn this off
							client.played_loops[D]["MUTESTATUS"] = null
		else
			D.thingshearing += src
			client.played_loops[D] = list()
			client.played_loops[D]["SOUND"] = S
			client.played_loops[D]["VOL"] = S.volume
			client.played_loops[D]["MUTESTATUS"] = null
			S.repeat = 1

	if(HAS_TRAIT(src, TRAIT_SOUND_DEBUGGED))
		to_chat(src, span_admin("Max Range-[max_distance] Distance-[distance] Vol-[round(S.volume, 0.01)] Sound-[S.file]"))

	SEND_SOUND(src, S)

	return TRUE

/proc/sound_to_playing_players(soundin, volume = 100, vary = FALSE, frequency = 0, channel = 0, pressure_affected = FALSE, sound/S)
	if(!S)
		S = sound(get_sfx(soundin))
	for(var/m in GLOB.player_list)
		if(ismob(m) && !isnewplayer(m))
			var/mob/M = m
			M.playsound_local(M, null, volume, vary, frequency, null, channel, pressure_affected, S)

/mob/proc/stop_sound_channel(chan)
	SEND_SOUND(src, sound(null, repeat = 0, wait = 0, channel = chan))

/mob/proc/set_sound_channel_volume(channel, volume)
	var/sound/S = sound(null, FALSE, FALSE, channel, volume)
	S.status = SOUND_UPDATE
	SEND_SOUND(src, S)

/mob/proc/mute_sound_channel(chan)
	for(var/sound/S in client.SoundQuery())
		if(S.channel == chan)
			S.status |= SOUND_MUTE | SOUND_UPDATE
			SEND_SOUND(src, S)
			S.status &= ~SOUND_UPDATE

/mob/proc/unmute_sound_channel(chan)
	if(!client)
		return
	for(var/sound/S in client.SoundQuery())
		if(S.channel == chan)
			S.status |= SOUND_UPDATE
			S.status &= ~SOUND_MUTE
			SEND_SOUND(src, S)
			S.status &= ~SOUND_UPDATE

/mob/proc/mute_sound(sound/S)
	if(!client)
		return
	if(!S)
		return
	S.status |= SOUND_MUTE | SOUND_UPDATE
	SEND_SOUND(src, S)
	S.status &= ~SOUND_UPDATE

/mob/proc/unmute_sound(sound/S)
	if(!client)
		return
	if(!S)
		return
	S.status |= SOUND_UPDATE
	S.status &= ~SOUND_MUTE
	SEND_SOUND(src, S)
	S.status &= ~SOUND_UPDATE

/mob/proc/update_sound_volume(sound/S, vol)
	if(!client)
		return
	if(!S)
		return
	if(vol)
		S.volume = vol
		S.status |= SOUND_UPDATE
		S.status &= ~SOUND_MUTE
		SEND_SOUND(src, S)
		S.status &= ~SOUND_UPDATE

/mob/proc/update_music_volume(chan, vol)
	if(client)
		if(client.musicfading)
			if(vol > client.musicfading)
				return
	if(vol)
		for(var/sound/S in client.SoundQuery())
			if(S.channel == chan)
				unmute_sound_channel(chan)
				S.volume = vol
				S.status |= SOUND_UPDATE
				SEND_SOUND(src, S)
				S.status &= ~SOUND_UPDATE
	else
		mute_sound_channel(chan)

/mob/proc/update_channel_volume(chan, vol)
	if(vol)
		for(var/sound/S in client.SoundQuery())
			if(S.channel == chan)
				unmute_sound_channel(chan)
				S.volume = vol
				S.status |= SOUND_UPDATE
				SEND_SOUND(src, S)
				S.status &= ~SOUND_UPDATE

/// Settings of this mob's player, found by ckey while no client is attached; null if none.
/mob/proc/get_player_prefs()
	if(client?.prefs)
		return client.prefs
	return ckey ? GLOB.preferences_datums[ckey] : null

/// Multiplier this mob's player applies to music devices: master volume times the music devices slider.
/mob/proc/music_device_volume_scale()
	var/datum/preferences/prefs = get_player_prefs()
	if(!prefs)
		return 0
	return prefs.read_preference(/datum/preference/numeric/mastervol) * prefs.read_preference(/datum/preference/numeric/music_device_volume) / 10000

/client/proc/playtitlemusic()
	set waitfor = FALSE
	UNTIL(SSticker.login_music) //wait for SSticker init to set the login music

	if(prefs && (prefs.read_preference(/datum/preference/bitwise/toggles) & SOUND_LOBBY))
		SEND_SOUND(src, sound(SSticker.login_music, repeat = 1, wait = 0, volume = prefs.read_preference(/datum/preference/numeric/musicvol), channel = CHANNEL_LOBBYMUSIC)) // MAD JAMS

/proc/get_rand_frequency()
	return rand(43100, 45100) //Frequency stuff only works with 45kbps oggs.

/proc/get_rand_frequency_higher_range()
	return rand(40000, 48100)

/proc/get_sfx(soundin)
	if(islist(soundin))
		soundin = pick(soundin)
	if(istext(soundin))
		switch(soundin)
			if (SFX_SPARKS)
				soundin = pick('sound/effects/sparks1.ogg','sound/effects/sparks2.ogg','sound/effects/sparks3.ogg','sound/effects/sparks4.ogg')
			if ("rustle")
				soundin = pick('sound/foley/equip/rummaging-01.ogg','sound/foley/equip/rummaging-02.ogg','sound/foley/equip/rummaging-03.ogg')
			if ("bodyfall")
				soundin = pick('sound/foley/bodyfall (1).ogg','sound/foley/bodyfall (2).ogg','sound/foley/bodyfall (3).ogg','sound/foley/bodyfall (4).ogg')
			if ("clothwipe")
				soundin = pick('sound/foley/cloth_wipe (1).ogg','sound/foley/cloth_wipe (2).ogg','sound/foley/cloth_wipe (3).ogg')
			if ("glassbreak")
				soundin = pick('sound/combat/hits/onglass/glassbreak (1).ogg','sound/combat/hits/onglass/glassbreak (2).ogg','sound/combat/hits/onglass/glassbreak (3).ogg')
			if ("parrywood")
				soundin = pick('sound/combat/parry/wood/parrywood (1).ogg', 'sound/combat/parry/wood/parrywood (2).ogg', 'sound/combat/parry/wood/parrywood (3).ogg')
			if ("unarmparry")
				soundin = pick('sound/combat/parry/pugilism/unarmparry (1).ogg','sound/combat/parry/pugilism/unarmparry (2).ogg','sound/combat/parry/pugilism/unarmparry (3).ogg')
			if ("dagger")
				soundin = pick('sound/combat/parry/bladed/bladedsmall (1).ogg', 'sound/combat/parry/bladed/bladedsmall (2).ogg', 'sound/combat/parry/bladed/bladedsmall (3).ogg')
			if ("rapier")
				soundin = pick('sound/combat/parry/bladed/bladedthin (1).ogg', 'sound/combat/parry/bladed/bladedthin (2).ogg', 'sound/combat/parry/bladed/bladedthin (3).ogg')
			if ("sword")
				soundin = pick('sound/combat/parry/bladed/bladedmedium (1).ogg', 'sound/combat/parry/bladed/bladedmedium (2).ogg', 'sound/combat/parry/bladed/bladedmedium (3).ogg')
			if ("largeblade")
				soundin = pick('sound/combat/parry/bladed/bladedlarge (1).ogg', 'sound/combat/parry/bladed/bladedlarge (2).ogg', 'sound/combat/parry/bladed/bladedlarge (3).ogg')
			if ("unsheathe_sword")
				soundin = pick('sound/foley/equip/swordsmall1.ogg', 'sound/foley/equip/swordsmall2.ogg')
			if ("brandish_blade")
				soundin = pick('sound/foley/equip/swordlarge1.ogg', 'sound/foley/equip/swordlarge2.ogg')
			if ("burn")
				soundin = pick('sound/combat/hits/burn (1).ogg','sound/combat/hits/burn (2).ogg')
			if ("nodmg")
				soundin = pick('sound/combat/hits/nodmg (1).ogg','sound/combat/hits/nodmg (2).ogg')
			if ("plantcross")
				soundin = pick('sound/foley/plantcross1.ogg','sound/foley/plantcross2.ogg','sound/foley/plantcross3.ogg','sound/foley/plantcross4.ogg')
			if ("smashlimb")
				soundin = pick('sound/combat/hits/smashlimb (1).ogg','sound/combat/hits/smashlimb (2).ogg','sound/combat/hits/smashlimb (3).ogg')
			if("genblunt")
				soundin = pick('sound/combat/hits/blunt/genblunt (1).ogg','sound/combat/hits/blunt/genblunt (2).ogg','sound/combat/hits/blunt/genblunt (3).ogg')
			if("wetbreak")
				soundin = pick('sound/combat/fracture/fracturewet (1).ogg',
'sound/combat/fracture/fracturewet (2).ogg',
'sound/combat/fracture/fracturewet (3).ogg')
			if("fracturedry")
				soundin = pick('sound/combat/fracture/fracturedry (1).ogg',
'sound/combat/fracture/fracturedry (2).ogg',
'sound/combat/fracture/fracturedry (3).ogg')
			if("headcrush")
				soundin = pick('sound/combat/fracture/headcrush (1).ogg',
'sound/combat/fracture/headcrush (2).ogg',
'sound/combat/fracture/headcrush (3).ogg',
'sound/combat/fracture/headcrush (4).ogg')
			if("punch")
				soundin = pick('sound/combat/hits/punch/punch (1).ogg','sound/combat/hits/punch/punch (2).ogg','sound/combat/hits/punch/punch (3).ogg')
			if("punch_hard")
				soundin = pick('sound/combat/hits/punch/punch_hard (1).ogg','sound/combat/hits/punch/punch_hard (2).ogg','sound/combat/hits/punch/punch_hard (3).ogg')
			if("smallslash")
				soundin = pick('sound/combat/hits/bladed/smallslash (1).ogg', 'sound/combat/hits/bladed/smallslash (2).ogg', 'sound/combat/hits/bladed/smallslash (3).ogg')
			//if("fart")
			//	soundin = pick('sound/vo/fart1.ogg','sound/vo/fart2.ogg','sound/vo/fart3.ogg')
			if("woodimpact")
				soundin = pick('sound/combat/hits/onwood/woodimpact (1).ogg','sound/combat/hits/onwood/woodimpact (2).ogg')
			if("bubbles")
				soundin = pick('sound/foley/bubb (1).ogg','sound/foley/bubb (2).ogg','sound/foley/bubb (3).ogg','sound/foley/bubb (4).ogg','sound/foley/bubb (5).ogg')
			if("parrywood")
				soundin = pick('sound/combat/parry/wood/parrywood (1).ogg','sound/combat/parry/wood/parrywood (2).ogg','sound/combat/parry/wood/parrywood (3).ogg')
			if("whiz")
				soundin = pick('sound/foley/whiz (1).ogg','sound/foley/whiz (2).ogg','sound/foley/whiz (3).ogg','sound/foley/whiz (4).ogg')
			if("genslash")
				soundin = pick('sound/combat/hits/bladed/genslash (1).ogg','sound/combat/hits/bladed/genslash (2).ogg','sound/combat/hits/bladed/genslash (3).ogg')
			if("bladewooshsmall")
				soundin = pick('sound/combat/wooshes/bladed/wooshsmall (1).ogg','sound/combat/wooshes/bladed/wooshsmall (2).ogg','sound/combat/wooshes/bladed/wooshsmall (3).ogg')
			if("bluntwooshmed")
				soundin = pick('sound/combat/wooshes/blunt/wooshmed (1).ogg','sound/combat/wooshes/blunt/wooshmed (2).ogg','sound/combat/wooshes/blunt/wooshmed (3).ogg')
			if("bluntwooshlarge")
				soundin = pick('sound/combat/wooshes/blunt/wooshlarge (1).ogg','sound/combat/wooshes/blunt/wooshlarge (2).ogg','sound/combat/wooshes/blunt/wooshlarge (3).ogg')
			if("punchwoosh")
				soundin = pick('sound/combat/wooshes/punch/punchwoosh (1).ogg','sound/combat/wooshes/punch/punchwoosh (2).ogg','sound/combat/wooshes/punch/punchwoosh (3).ogg')
			if("changeling_absorb") // turn these into defines
				soundin = pick(
					'sound/surgery/changeling_absorb/changeling_absorb1.ogg',
					'sound/surgery/changeling_absorb/changeling_absorb2.ogg',
					'sound/surgery/changeling_absorb/changeling_absorb3.ogg',
					'sound/surgery/changeling_absorb/changeling_absorb4.ogg',
					'sound/surgery/changeling_absorb/changeling_absorb5.ogg',
				)
			if(SFX_CHAIN_STEP)
				soundin = pick('sound/foley/footsteps/armor/chain (1).ogg',\
							'sound/foley/footsteps/armor/chain (2).ogg',\
							'sound/foley/footsteps/armor/chain (3).ogg',\
							)
			if(SFX_PLATE_STEP)
				soundin = pick('sound/foley/footsteps/armor/plate (1).ogg',\
							'sound/foley/footsteps/armor/plate (2).ogg',\
							'sound/foley/footsteps/armor/plate (3).ogg',\
							)
			if(SFX_PLATE_COAT_STEP)
				soundin = pick('sound/foley/footsteps/armor/coatplates (1).ogg',\
							'sound/foley/footsteps/armor/coatplates (2).ogg',\
							'sound/foley/footsteps/armor/coatplates (3).ogg',\
							)
			if(SFX_JINGLE_BELLS)
				soundin = pick('sound/items/jinglebell (1).ogg',\
							'sound/items/jinglebell (2).ogg',\
							'sound/items/jinglebell (3).ogg',\
							'sound/items/jinglebell (4).ogg',\
							)
			if(SFX_COLLARJINGLE)
				soundin = pick('sound/items/jinglebell (1).ogg',\
							'sound/items/jinglebell (2).ogg',\
							'sound/items/jinglebell (3).ogg',\
							'sound/items/jinglebell (4).ogg',\
							)
			if(SFX_INQUIS_BOOT_STEP)
				soundin = pick('sound/foley/footsteps/armor/inquisitorboot (1).ogg',\
							'sound/foley/footsteps/armor/inquisitorboot (2).ogg',\
							'sound/foley/footsteps/armor/inquisitorboot (3).ogg',\
							'sound/foley/footsteps/armor/inquisitorboot (4).ogg'\
							)
			if(SFX_POWER_ARMOR_STEP)
				soundin = pick('sound/foley/footsteps/armor/powerarmor (1).ogg',\
							'sound/foley/footsteps/armor/powerarmor (2).ogg',\
							'sound/foley/footsteps/armor/powerarmor (3).ogg',\
							)
			if(SFX_WATCH_BOOT_STEP)
				soundin = pick('sound/foley/footsteps/armor/heavy-footstep (1).ogg',\
							'sound/foley/footsteps/armor/heavy-footstep (2).ogg',\
							'sound/foley/footsteps/armor/heavy-footstep (3).ogg',\
							'sound/foley/footsteps/armor/heavy-footstep (4).ogg',\
							'sound/foley/footsteps/armor/heavy-footstep (5).ogg'\
							)
			if(SFX_CAT_MEOW)
				soundin = pickweight(list(
					'sound/vo/cat/cat_meow1.ogg' = 33,
					'sound/vo/cat/cat_meow2.ogg' = 33,
					'sound/vo/cat/cat_meow3.ogg' = 33,
					'sound/vo/cat/oranges_meow1.ogg' = 1,
				))
			if(SFX_CAT_PURR)
				soundin = pick(
					'sound/vo/cat/cat_purr1.ogg',
					'sound/vo/cat/cat_purr2.ogg',
					'sound/vo/cat/cat_purr3.ogg',
					'sound/vo/cat/cat_purr4.ogg',
				)
			if(SFX_EGG_HATCHING)
				soundin = pick(
					'sound/foley/egg_hatching/egghatching1.ogg',
					'sound/foley/egg_hatching/egghatching2.ogg',
					'sound/foley/egg_hatching/egghatching3.ogg',
				)
			if(SFX_DEFAULT_FISH_SLAP)
				soundin = pick(
					'sound/mobs/non-humanoids/fish/fish_slap1.ogg',
				)

			if(SFX_ALT_FISH_SLAP)
				soundin = pick(
					'sound/mobs/non-humanoids/fish/fish_slap2.ogg',
				)
			if(SFX_REEL)
				soundin = pick(
					'sound/items/reel/reel1.ogg',
					'sound/items/reel/reel2.ogg',
					'sound/items/reel/reel3.ogg',
					'sound/items/reel/reel4.ogg',
					'sound/items/reel/reel5.ogg',
				)
	return soundin
