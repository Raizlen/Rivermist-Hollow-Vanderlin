/*
 * Firearm acoustic integration.
 * Uses the existing sound dispatcher until the dedicated acoustic
 * gunshot event dispatcher is wired into the shared sound layer.
 */

/obj/item/gun/proc/play_acoustic_gunshot(mob/living/user)
	if(!user)
		return

	return playsound(user, fire_sound, fire_sound_volume, vary_fire_sound)
