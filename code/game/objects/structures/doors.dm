#define DOOR_KICK_HARD 6
#define DOOR_KICK_STURDY 3
#define DOOR_KICK_MEDIUM 2
#define DOOR_KICK_WEAK 1

/obj/structure/door
	name = "wooden door"
	desc = "A door that can open and close."
	icon = 'icons/roguetown/misc/doors.dmi'
	icon_state = "woodhandle"
	density = TRUE
	anchored = TRUE
	opacity = TRUE
	layer = OPEN_DOOR_LAYER
	resistance_flags = FLAMMABLE
	pass_flags_self = PASSDOORS|PASSSTRUCTURE
	max_integrity = 1000
	integrity_failure = 0.5
	armor_type = /datum/armor/door
	damage_deflection = 10
	CanAtmosPass = ATMOS_PASS_DENSITY
	break_sound = 'sound/combat/hits/onwood/destroywalldoor.ogg'
	attacked_sound = list('sound/combat/hits/onwood/woodimpact (1).ogg', 'sound/combat/hits/onwood/woodimpact (2).ogg')
	lock = /datum/lock/key
	can_add_lock = TRUE

	var/omni_bolt = FALSE

	/// Can people riding go through without falling off their mount
	var/ridethrough = FALSE
	/// If TRUE when bumped open we callback close
	var/bump_closed = TRUE
	var/door_opened = FALSE
	/// If we are switching states
	var/switching_states = FALSE
	/// Delay of auto closing, values 0 or below do not auto close.
	var/close_delay = 0
	/// How long should it take for the door to change states? Ideally matches the icon's animation length
	var/animate_time = 1 SECONDS
	var/open_sound = 'sound/foley/doors/creak.ogg'
	var/close_sound = 'sound/foley/doors/shut.ogg'

	/// If we are windowed, to avoid setting opacity
	var/windowed = FALSE
	/// Last bump time
	var/last_bump = null
	/// Number of kicks before this door is forced open.
	var/kickthresh = DOOR_KICK_MEDIUM
	/// Can we knock on the door
	var/can_knock = TRUE
	/// Are ghosts prevented from passing through
	var/ghostproof = FALSE

	// See repairable component in repairable.dm for what these variables do
	var/list/repair_thresholds = list(/obj/item/grown/log/tree/small = 1)
	var/obj/item/broken_repair = /obj/item/grown/log/tree/small
	var/repair_skill = /datum/attribute/skill/craft/carpentry
	metalizer_result = /obj/structure/door/iron
	/// Handle bolting on right click
	var/has_bolt = FALSE
	/// Handle viewport toggle on right click
	var/has_viewport = FALSE
	/// Track the last mob that bumped the door for auto-re-locking
	var/datum/weakref/last_bumper = null

/obj/structure/door/Initialize()
	. = ..()
	if(has_bolt && has_viewport)
		warning("[src] at [AREACOORD(src)] has both a deadbolt and a viewport, these will conflict as they both use attack_hand_secondary.")
	if(has_bolt && lock?.uses_key)
		warning("[src] at [AREACOORD(src)] has both a deadbolt and a keylock, while this will work it may produce unintended behaviour.")
	set_init_layer()

	var/static/list/loc_connections = list(
		COMSIG_ATOM_MAGICALLY_UNLOCKED = PROC_REF(on_magic_unlock),
	)
	AddElement(/datum/element/connect_loc, loc_connections)

	if(repair_thresholds || broken_repair)
		AddComponent(/datum/component/repairable, repair_thresholds, broken_repair, 'sound/misc/wood_saw.ogg', repair_skill)

	// Click on the floor to close doors
	AddComponent(/datum/component/redirect_attack_hand_from_turf)

/obj/structure/door/get_explosion_resistance()
	if(!door_opened)
		return max_integrity
	else
		return 0

/obj/structure/door/proc/set_init_layer()
	if(density)
		layer = CLOSED_DOOR_LAYER
	else
		layer = initial(layer)

/obj/structure/door/update_icon_state()
	. = ..()
	if(obj_broken)
		icon_state = "[initial(icon_state)]br"
		return
	icon_state = "[initial(icon_state)][door_opened ? "open":""]"

/obj/structure/door/examine(mob/user)
	. = ..()
	if(has_viewport)
		. += span_info("It has a built-in viewport.")
	if(has_bolt)
		. += span_info("Its lock is a deadbolt.")
	if(lock?.uses_key)
		. += span_info("There is a keyhole below the handle.")

/obj/structure/door/onkick(mob/user)
	if(obj_broken || switching_states)
		return
	if(door_opened)
		playsound(src, pick(attacked_sound), 100)
		user.visible_message(span_warning("[user] kicks [src] shut!"), \
			span_notice("I kick [src] shut!"))
		force_closed()
		return
	if(!locked())
		playsound(src, pick(attacked_sound), 100)
		user.visible_message(span_warning("[user] kicks [src] open!"), \
			span_notice("I kick [src] open!"))
		force_open(user)
		return
	if(isliving(user))
		var/mob/living/L = user
		var/total_kicks = max(initial(kickthresh), 1)
		var/kick_progress = 1 - (max(kickthresh, 1) / total_kicks)
		var/integrity_bonus = (1 - clamp(get_integrity_percentage(), 0, 1)) * 50
		var/kick_chance = clamp((GET_MOB_ATTRIBUTE_VALUE(L, STAT_STRENGTH) * 0.5) + (kick_progress * 25) + integrity_bonus, 5, 95)
		if(prob(kick_chance) || kickthresh-- <= 1)
			playsound(src, pick(attacked_sound), 100)
			user.visible_message(span_warning("[user] kicks open [src]!"), \
				span_notice("I kick open [src]!"))
			leave_structure_clue(L, get_turf(L), "Someone kicked in a door here.", "boot marks")
			unlock()
			force_open(user)
			return
		playsound(src, pick(attacked_sound), 100)
		user.visible_message(span_warning("[user] kicks [src]!"), \
			span_notice("I kick [src]!"))

/obj/structure/door/attack_paw(mob/user)
	return attack_hand(user)

/obj/structure/door/attack_hand(mob/user)
	. = ..()
	if(.)
		return

	if(obj_broken || switching_states)
		return

	if(!locked())
		return TryToSwitchState(user)

	if(user.used_intent?.type == /datum/intent/unarmed/claw)
		user.changeNext_move(CLICK_CD_MELEE)
		to_chat(user, span_warning("I claw at [src]"))
		take_damage(40, BRUTE, BCLASS_CUT, TRUE)
		return

	if((isliving(user) || admin_ghost_has_hands(user)) && world.time > last_bump + 1 SECONDS)
		last_bump = world.time
		if(user.m_intent == MOVE_INTENT_SNEAK)
			to_chat(user, span_warning("This door is locked."))
			return
		if(can_knock)
			if(user.a_intent?.name == "punch")
				playsound(src, 'sound/foley/doors/knocking.ogg', 100)
				user.visible_message(span_warning("[user] knocks on [src]."), \
					span_notice("I knock on [src]."))
				return
			rattle()
			user.visible_message(span_warning("[user] tries the handle, but the door does not move."), \
				span_notice("I try the handle, but the door does not move."))

/obj/structure/door/pre_lock_interact(mob/living/user)
	if(switching_states)
		return FALSE
	if(door_opened)
		return FALSE
	return ..()

/// We failed to lock / unlock (signal handled it) so we try to close
/obj/structure/door/item_interaction(mob/living/user, obj/item/tool, list/modifiers)
	if(user.cmode)
		return NONE

	if(switching_states)
		return NONE

	if(!door_opened || obj_broken)
		return NONE

	attack_hand(user)

	return ITEM_INTERACT_SUCCESS

/obj/structure/door/attack_hand_secondary(mob/user, list/modifiers)
	. = ..()
	if(. == SECONDARY_ATTACK_CANCEL_ATTACK_CHAIN)
		return

	if(user.cmode)
		return SECONDARY_ATTACK_CALL_NORMAL

	user.changeNext_move(CLICK_CD_FAST)
	if(has_bolt)
		if(obj_broken)
			to_chat(user, span_warning("The bolt has nothing to latch to!"))
			return SECONDARY_ATTACK_CANCEL_ATTACK_CHAIN
		if((get_dir(src, user) == dir) || omni_bolt)
			lock?.toggle(user)
			return SECONDARY_ATTACK_CANCEL_ATTACK_CHAIN
		to_chat(user, span_notice("I can't reach the bolt from this side."))
		return SECONDARY_ATTACK_CANCEL_ATTACK_CHAIN

	if(has_viewport)
		if(obj_broken)
			to_chat(user, span_warning("The viewport is broken!"))
			return SECONDARY_ATTACK_CANCEL_ATTACK_CHAIN
		if(get_dir(src, user) == dir)
			viewport_toggle(user)
			return SECONDARY_ATTACK_CANCEL_ATTACK_CHAIN
		to_chat(user, span_notice("The viewport does not open from this side."))
		return SECONDARY_ATTACK_CANCEL_ATTACK_CHAIN

/obj/structure/door/attack_ghost(mob/dead/observer/user)	// lets ghosts click on windows to transport across
	if(!ghostproof)
		density = FALSE
		. = step(user, get_dir(user, loc))
		density = TRUE

/obj/structure/door/Bumped(atom/movable/AM)
	. = ..()
	if(obj_broken || switching_states)
		return
	if(world.time < last_bump + 1 SECONDS)
		return
	last_bump = world.time
	if(ismob(AM))
		var/mob/user = AM
		if(HAS_TRAIT(user, TRAIT_BASHDOORS))
			if(locked())
				user.visible_message(span_warning("[user] bashes into [src]!"))
				var/bash_old_integrity = get_integrity()
				var/bash_damage_done = take_damage(200, BRUTE, BCLASS_BLUNT, TRUE)
				log_game("[key_name(user)] bashed locked [src] ([type]) at [AREACOORD(src)] for [bash_damage_done || 0] damage ([bash_old_integrity] -> [get_integrity()]).")
			else
				playsound(src, 'sound/combat/hits/onwood/woodimpact (1).ogg', 100)
				force_open(AM)
				user.visible_message(span_warning("[user] smashes through [src]!"))
			return
		if(HAS_TRAIT(user, TRAIT_ROTMAN))
			if(locked())
				user.visible_message(span_warning("The deadite bashes into [src]!"))
				var/rotman_old_integrity = get_integrity()
				var/rotman_damage_done = take_damage(50, BRUTE, BCLASS_BLUNT, TRUE)
				log_game("[key_name(user)] bashed locked [src] ([type]) at [AREACOORD(src)] for [rotman_damage_done || 0] damage ([rotman_old_integrity] -> [get_integrity()]).")
			else
				playsound(src, 'sound/combat/hits/onwood/woodimpact (1).ogg', 90)
				force_open(AM)
				user.visible_message(span_warning("The deadite smashes through [src]!"))
			return
		if(locked())
			var/obj/item/key = find_bump_key(user)
			if(key && bump_unlock(user, key))
				return
			if(!key && bump_keyhole_blocked(user))
				to_chat(user, span_warning("Something is stuck in the keyhole. My key will not go in."))
			rattle()
			return
		if(TryToSwitchState(AM))
			if(isliving(AM))
				bump_close_later(AM)

/obj/structure/door/proc/bump_close_later(mob/user)
	if(!bump_closed)
		return
	var/delay = (close_delay > 0) ? close_delay : 2.5 SECONDS
	addtimer(CALLBACK(src, PROC_REF(bump_close), user.m_intent == MOVE_INTENT_SNEAK), delay)

/obj/structure/door/proc/bump_close(silent = FALSE)
	var/mob/bumper = last_bumper?.resolve()
	last_bumper = null
	if(obj_broken)
		return
	Close(silent)
	if(door_opened || locked() || !bumper || !bumper.Adjacent(src))
		return
	var/obj/item/key = find_bump_key(bumper)
	if(!key || !pre_lock_interact(bumper))
		return
	var/datum/lock/key/key_lock = lock
	key_lock.lock(bumper, key, silent)

/// Returns the active-hand item that fits this keylock, or null. A blocked keyhole takes no key.
/obj/structure/door/proc/find_bump_key(mob/user)
	if(!istype(lock, /datum/lock/key))
		return null
	var/datum/lock/key/key_lock = lock
	if(key_lock.keyhole_obstructed)
		return null
	var/obj/item/held = user.get_active_held_item()
	if(!istype(held) || !held.can_lock_interact() || !key_lock.check_access(held))
		return null
	return held

/// TRUE when the active-hand key fits but a broken pick blocks the keyhole.
/obj/structure/door/proc/bump_keyhole_blocked(mob/user)
	if(!istype(lock, /datum/lock/key))
		return FALSE
	var/datum/lock/key/key_lock = lock
	if(!key_lock.keyhole_obstructed)
		return FALSE
	var/obj/item/held = user.get_active_held_item()
	return istype(held) && held.can_lock_interact() && key_lock.check_access(held)

/obj/structure/door/proc/bump_unlock(mob/user, obj/item/key)
	if(QDELETED(src) || QDELETED(user) || QDELETED(key) || !user.Adjacent(src))
		return FALSE
	if(!locked() || !pre_lock_interact(user) || find_bump_key(user) != key)
		return FALSE
	var/datum/lock/key/key_lock = lock
	var/silent = user.m_intent == MOVE_INTENT_SNEAK
	key_lock.unlock(user, key, silent)
	if(!locked())
		last_bumper = WEAKREF(user)
		Open(silent, user)
		// Open() sleeps through the animation; the door or the walker may be gone by now.
		if(!QDELETED(src) && !QDELETED(user))
			bump_close_later(user)
	return TRUE

/obj/structure/door/CanAStarPass(ID, to_dir, datum/requester)
	. = ..()
	if(.) // we can already go through it
		return TRUE
	if(!anchored)
		return FALSE
	if(HAS_TRAIT(requester, TRAIT_BASHDOORS))
		return TRUE // bash into it!
	if(istype(requester, /mob/living/simple_animal/silverface_merchant))
		return TRUE
	// it's openable
	return ishuman(requester) && !locked()

/obj/structure/door/CanAllowThrough(atom/movable/mover, turf/target)
	. = ..()
	if(istype(mover, /obj/effect/beam))
		return !opacity

/obj/structure/door/setAnchored(anchorvalue) //called in default_unfasten_wrench() chain
	. = ..()
	set_opacity(anchored ? !door_opened : FALSE)

/obj/structure/door/atom_break(damage_flag, silent)
	. = ..()
	unlock()
	force_open()
	GLOB.acoustic_system?.m2_invalidate_geometry(get_turf(src))

/obj/structure/door/attacked_by(obj/item/attacking_item, mob/living/user)
	var/was_broken = obj_broken
	var/turf/user_turf = get_turf(user)
	. = ..()
	if(!was_broken && (obj_broken || QDELETED(src)))
		leave_structure_clue(user, user_turf, "Someone broke a door down here.", attacking_item.sharpness ? "the cuts of a blade" : "the dents of something heavy", attacking_item.name)

/obj/structure/door/picked(mob/living/user, obj/lockpick_used, skill_level, difficulty)
	var/turf/user_turf = get_turf(user)
	var/pick_name = lockpick_used?.name
	. = ..()
	leave_structure_clue(user, user_turf, "Someone picked the lock of a door here.", "the scratches of a lockpick", pick_name)

/obj/structure/door/atom_fix()
	. = ..()
	force_closed()
	GLOB.acoustic_system?.m2_invalidate_geometry(get_turf(src))

/obj/structure/door/OnCrafted(dirin, user)
	. = ..()
	if(has_bolt || has_viewport)
		dir = turn(dirin, 180)
	if(has_bolt)
		lock = new /datum/lock(src)
		can_add_lock = FALSE

/obj/structure/door/fire_act(added, maxstacks)
	if(!added)
		return FALSE
	if(added < 10)
		return FALSE
	..()

/obj/structure/door/proc/TryToSwitchState(atom/user)
	if(switching_states || !anchored)
		return FALSE
	if(HAS_TRAIT(user, TRAIT_HANDS_BLOCKED))
		return FALSE
	if(!isliving(user))
		if(admin_ghost_has_hands(user))
			SwitchState(user = user)
			return TRUE
		return FALSE
	var/mob/living/M = user
	if(!M.client)
		return FALSE
	if(!iscarbon(M))
		SwitchState(user = user)
		return FALSE
	var/mob/living/carbon/C = M
	if(!C.handcuffed)
		if(C.m_intent == MOVE_INTENT_SNEAK)
			SwitchState(TRUE, user)
		else
			SwitchState(user = user)
		return TRUE

/obj/structure/door/proc/SwitchState(silent = FALSE, mob/user)
	if(door_opened)
		Close(silent)
		return
	Open(silent, user)

/obj/structure/door/proc/Open(silent = FALSE, mob/user)
	switching_states = TRUE
	if(!silent)
		playsound(src, open_sound, 90)
	if(!windowed)
		set_opacity(FALSE)
	flick("[initial(icon_state)]opening",src)
	sleep(animate_time)
	density = FALSE
	door_opened = TRUE
	layer = OPEN_DOOR_LAYER
	update_appearance(UPDATE_ICON_STATE)
	switching_states = FALSE
	GLOB.acoustic_system?.m2_invalidate_geometry(get_turf(src))

	if(close_delay > 0)
		addtimer(CALLBACK(src, PROC_REF(Close), silent), close_delay)
	air_update_turf(TRUE)
	SEND_SIGNAL(src, COMSIG_DOOR_OPENED, user)

/obj/structure/door/proc/force_open(mob/user)
	switching_states = TRUE
	if(!windowed)
		set_opacity(FALSE)
	density = FALSE
	door_opened = TRUE
	layer = OPEN_DOOR_LAYER
	update_appearance(UPDATE_ICON_STATE)
	switching_states = FALSE
	air_update_turf(TRUE)
	SEND_SIGNAL(src, COMSIG_DOOR_OPENED, user)
	GLOB.acoustic_system?.m2_invalidate_geometry(get_turf(src))

/obj/structure/door/proc/Close(silent = FALSE)
	if(switching_states || !door_opened || obj_broken)
		return
	for(var/mob/living/L in get_turf(src))
		return
	switching_states = TRUE
	if(!silent)
		playsound(src, close_sound, 90)
	if(!windowed)
		set_opacity(TRUE)
	flick("[initial(icon_state)]closing", src)
	sleep(animate_time)
	density = TRUE
	door_opened = FALSE
	layer = CLOSED_DOOR_LAYER
	update_appearance(UPDATE_ICON_STATE)
	switching_states = FALSE
	air_update_turf(TRUE)
	GLOB.acoustic_system?.m2_invalidate_geometry(get_turf(src))

/obj/structure/door/proc/force_closed()
	switching_states = TRUE
	if(!windowed)
		set_opacity(TRUE)
	density = TRUE
	door_opened = FALSE
	layer = CLOSED_DOOR_LAYER
	update_appearance(UPDATE_ICON_STATE)
	switching_states = FALSE
	air_update_turf(TRUE)
	GLOB.acoustic_system?.m2_invalidate_geometry(get_turf(src))

/obj/structure/door/proc/viewport_toggle(mob/user)
	if(switching_states || door_opened)
		return
	if(!windowed)
		to_chat(user, span_info("I slide the viewport open."))
		windowed = TRUE
		set_opacity(FALSE)
		playsound(src, 'sound/foley/doors/windowup.ogg', 100)
		return
	to_chat(user, span_info("I slide the viewport closed."))
	windowed = FALSE
	set_opacity(TRUE)
	playsound(src, 'sound/foley/doors/windowup.ogg', 100)
	GLOB.acoustic_system?.m2_invalidate_geometry(get_turf(src))

/obj/structure/door/get_mechanics_examine(mob/user)
	. = ..()
	if(has_usable_keyhole())
		. += span_info("With no middle-click intent selected, stand directly beside the closed door and middle-click with an empty hand to count people up to ten paces away through the keyhole.")

/obj/structure/door/proc/has_usable_keyhole()
	return lock && !windowed

/obj/structure/door/proc/keyhole_direction(mob/user)
	if(!user.client || user.stat || user.is_blind() || user.get_active_held_item() || !has_usable_keyhole() || !density || door_opened )
		return 0
	var/turf/door_tile = get_turf(src)
	var/turf/user_tile = get_turf(user)
	if(!door_tile || !user_tile || !isturf(user.loc) || door_tile.z != user_tile.z || get_dist(door_tile, user_tile) != 1)
		return 0
	var/direction = get_dir(user_tile, door_tile)
	return ISDIAGONALDIR(direction) ? 0 : direction

/obj/structure/door/MiddleClick(mob/user, params)
	var/direction = keyhole_direction(user)
	if(!direction)
		return ..()
	if(!do_after(user, 1 SECONDS, target = src, extra_checks = CALLBACK(src, PROC_REF(keyhole_direction), user)))
		return
	if(QDELETED(src) || QDELETED(user) || keyhole_direction(user) != direction)
		return

	var/people = keyhole_headcount(direction, user)
	if(!people)
		to_chat(user, span_notice("I can’t see anyone through the keyhole."))
	else if(people == 1)
		to_chat(user, span_notice("I can see one person through the keyhole."))
	else
		to_chat(user, span_notice("I can see [people] people through the keyhole."))

/obj/structure/door/proc/keyhole_headcount(direction, mob/user)
	var/turf/door_tile = get_turf(src)
	var/turf/far_side = get_step(door_tile, direction)
	if(!far_side || far_side.opacity)
		return 0

	var/const/radius = 10
	var/list/nearby = view(radius, far_side)
	var/list/closed_door_tiles
	// BYOND view handles opacity. Closed doors also block the peek, even if transparent.
	for(var/obj/structure/door/door in nearby)
		if(door == src || door.door_opened || !door.density)
			continue
		LAZYSET(closed_door_tiles, get_turf(door), TRUE)

	var/people = 0
	var/list/blocked_by_turf
	for(var/mob/living/carbon/human/person in nearby)
		if(person.stat == DEAD || !person.alpha || person.invisibility > user.see_invisible)
			continue
		if(!isturf(person.loc))
			continue
		var/turf/person_tile = person.loc
		if(!(get_dir(door_tile, person_tile) & direction))
			continue
		var/dx = person_tile.x - door_tile.x
		var/dy = person_tile.y - door_tile.y
		if(dx * dx + dy * dy > radius * radius || (user.lighting_alpha >= LIGHTING_PLANE_ALPHA_VISIBLE && person_tile.is_softly_lit()))
			continue

		if(closed_door_tiles)
			var/blocked = LAZYACCESS(blocked_by_turf, person_tile)
			if(isnull(blocked))
				blocked = keyhole_path_blocked(far_side, person_tile, closed_door_tiles)
				LAZYSET(blocked_by_turf, person_tile, blocked)
			if(blocked)
				continue
		people++
	return people

/obj/structure/door/proc/keyhole_path_blocked(turf/start, turf/target, list/closed_door_tiles)
	for(var/turf/path_tile as anything in get_line(start, target))
		if(closed_door_tiles[path_tile])
			return TRUE
	return FALSE

/obj/structure/door/green
	icon_state = "wcg"

/obj/structure/door/red
	icon_state = "wcr"

/obj/structure/door/violet
	icon_state = "wcv"

/obj/structure/door/fancy
	icon_state = "fancy_wood"

/obj/structure/door/window
	icon_state = "woodwindow"
	opacity = FALSE
	windowed = TRUE

/obj/structure/door/viewport
	icon_state = MAP_SWITCH("donjon", "donjondir")
	max_integrity = 2000
	has_viewport = TRUE
	lock_sound = 'sound/foley/lockmetal.ogg'
	unlock_sound = 'sound/foley/lockmetal.ogg'
	rattle_sound = 'sound/foley/lockrattlemetal.ogg'
	attacked_sound = list("sound/combat/hits/onmetal/metalimpact (1).ogg", "sound/combat/hits/onmetal/metalimpact (2).ogg")
	broken_repair = /obj/item/ingot/iron
	metalizer_result = null

/obj/structure/door/swing
	name = "swing door"
	desc = "A door that swings."
	icon_state = "swing"
	windowed = TRUE
	opacity = FALSE
	lock = null
	metalizer_result = /obj/structure/door/iron/bars
	bump_closed = TRUE
	close_delay =  1 SECONDS
	animate_time = 0.4 SECONDS

/obj/structure/door/weak
	icon_state = "wood"
	max_integrity = 500
	kickthresh = DOOR_KICK_WEAK
	open_sound = 'sound/foley/doors/shittyopen.ogg'
	close_sound = 'sound/foley/doors/shittyclose.ogg'
	metalizer_result = null

/obj/structure/door/weak/bolt
	icon_state = MAP_SWITCH("wood", "wooddir")
	has_bolt = TRUE
	lock = /datum/lock

/obj/structure/door/weak/bolt/shutter
	name = "serving hatch"
	desc = "Can be locked from the inside."
	icon_state = "serving"
	max_integrity = 250
	open_sound = 'sound/foley/blindsopen.ogg'
	close_sound = 'sound/foley/blindsclose.ogg'
	dir = NORTH
	lock = /datum/lock/locked
	animate_time = 2.1 SECONDS
	omni_bolt = TRUE

/obj/structure/door/iron
	name = "iron door"
	icon_state = "donjon"
	armor_type = /datum/armor/door/heavy
	max_integrity = 2000
	kickthresh = DOOR_KICK_HARD
	damage_deflection = 15
	resistance_flags = FIRE_PROOF
	blade_dulling = DULLING_BASH
	open_sound = 'sound/foley/doors/ironopen.ogg'
	close_sound = 'sound/foley/doors/ironclose.ogg'
	lock_sound = 'sound/foley/lockmetal.ogg'
	unlock_sound = 'sound/foley/lockmetal.ogg'
	rattle_sound = 'sound/foley/lockrattlemetal.ogg'
	attacked_sound = list("sound/combat/hits/onmetal/metalimpact (1).ogg", "sound/combat/hits/onmetal/metalimpact (2).ogg")
	repair_thresholds = list(/obj/item/ingot/iron = 1)
	broken_repair = /obj/item/ingot/iron
	repair_skill = /datum/attribute/skill/craft/blacksmithing
	metalizer_result = null

/obj/structure/door/iron/bars
	icon_state = "bars"
	max_integrity = 1000
	kickthresh = DOOR_KICK_STURDY
	blade_dulling = DULLING_BASHCHOP
	windowed = TRUE
	opacity = FALSE
	ridethrough = TRUE
	animate_time = 0.6 SECONDS
	lock_sound = 'sound/foley/lock.ogg'
	unlock_sound = 'sound/foley/unlock.ogg'
	bump_closed = FALSE

/obj/structure/door/iron/bars/cell
	name = "cell door"
	kickthresh = DOOR_KICK_HARD

/obj/structure/door/stone
	name = "stone door"
	icon_state = "stone"
	kickthresh = DOOR_KICK_HARD
	armor_type = /datum/armor/door/heavy
	open_sound = 'sound/foley/doors/stoneopen.ogg'
	close_sound = 'sound/foley/doors/stoneclose.ogg'
	repair_thresholds = list(/obj/item/natural/stone = 1)
	broken_repair = /obj/item/natural/stone
	repair_skill = /datum/attribute/skill/craft/masonry
	smeltresult = null
	metalizer_result = null

/// Signal proc for [COMSIG_ATOM_MAGICALLY_UNLOCKED]. Open up when someone casts knock.
/obj/structure/door/proc/on_magic_unlock(datum/source, datum/action/cooldown/spell/aoe/knock, mob/living/caster)
	SIGNAL_HANDLER

	INVOKE_ASYNC(src, PROC_REF(unlock))
	INVOKE_ASYNC(src, PROC_REF(force_open))

/obj/structure/door/abyss
	name = "abyssal door"
	icon_state = "abyssdoor"
	icon = 'icons/delver/abyss_objects.dmi'
	armor_type = /datum/armor/door/heavy
	open_sound = 'sound/foley/doors/stoneopen.ogg'
	close_sound = 'sound/foley/doors/stoneclose.ogg'
	repair_thresholds = list(/obj/item/natural/stone = 1)
	broken_repair = /obj/item/natural/stone
	repair_skill = /datum/attribute/skill/craft/masonry
	smeltresult = null
	metalizer_result = null

/obj/structure/door/driftwood
	name = "driftwood door"
	icon_state = "driftwood_door"
	icon = 'icons/delver/abyss_objects.dmi'
	windowed = TRUE
	opacity = FALSE
	lock = null
	metalizer_result = /obj/structure/door/iron/bars
	bump_closed = TRUE
	close_delay =  1 SECONDS
	animate_time = 0.4 SECONDS
#undef DOOR_KICK_HARD
#undef DOOR_KICK_STURDY
#undef DOOR_KICK_MEDIUM
#undef DOOR_KICK_WEAK
