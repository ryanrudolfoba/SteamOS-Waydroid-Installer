#!/bin/bash

# Android version profiles - keep Android 13 and Android 17 side by side and switch between them.
# the installer always installs Android 13, Android 17 is added with the Waydroid Toolbox.
# sourced by the installer and the Waydroid Toolbox, this does nothing when executed on its own.
#
# each profile is one waydroid.img plus its Android user data.
# the active profile always sits in the normal locations (~/Android_Waydroid/waydroid.img and ~/.local/share/waydroid/data),
# so the launcher and waydroid-mount work without changes. the other profiles are parked in PROFILE_STORE.
# switching only renames files. the store is outside ~/Android_Waydroid because UNINSTALL deletes that folder.

# define variables here - the paths can be overridden for testing
PROFILE_STORE=${PROFILE_STORE:-$HOME/.local/share/waydroid-profiles}
PROFILE_IMG=${PROFILE_IMG:-$HOME/Android_Waydroid/waydroid.img}
PROFILE_DATA=${PROFILE_DATA:-$HOME/.local/share/waydroid/data}
PROFILE_EXTRAS=${PROFILE_EXTRAS:-$HOME/Android_Waydroid}
PROFILE_MOUNT=${PROFILE_MOUNT:-/var/lib/waydroid}
PROFILE_LINK=${PROFILE_LINK:-/etc/waydroid-extra/images}
PROFILE_JOURNAL=$PROFILE_STORE/.journal
PROFILE_LOCK=$PROFILE_STORE/.lock

# WayDroid-ATV builds. files are on GitHub, with a copy on SourceForge
ATV_GITHUB=https://github.com/WayDroid-ATV/waydroid-builds/releases/download
ATV_SOURCEFORGE=https://downloads.sourceforge.net/project/waydroid-atv/images

# android TV builds
ANDROID13_TV_OTA=https://ota.supechicken666.dev

# Android versions - to add another one only add its lines here, the menus and the install read this list.
#   desc       text in the menus
#   add        yes - can be installed with the Toolbox
#   base       yes - the installer can install it
#   init       extra parameters for waydroid init
#   images     files to download - github path, sha256, sourceforge folder. none means waydroid init downloads Android
#   script     parameters for waydroid_script - github owner, android version, apps
#   spoof      fingerprint spoof from the props folder
declare -A ANDROID=(
	[A13_GAPPS,desc]="Official Android 13 with Google Play Store"
	[A13_GAPPS,add]=yes
	[A13_GAPPS,base]=yes
	[A13_GAPPS,init]="-s GAPPS"
	[A13_GAPPS,script]="casualsnek 13 libhoudini widevine"
	[A13_GAPPS,spoof]=android13_spoof.prop

	[A13_NO_GAPPS,desc]="Official Android 13 without Google Play Store"
	[A13_NO_GAPPS,add]=yes
	[A13_NO_GAPPS,base]=yes
	[A13_NO_GAPPS,script]="casualsnek 13 libhoudini widevine"
	[A13_NO_GAPPS,spoof]=android13_spoof.prop

	[A17_GAPPS,desc]="Unofficial Android 17 with Google Play Store (WayDroid-ATV)"
	[A17_GAPPS,add]=yes
	[A17_GAPPS,spoof]=android17_spoof.prop
	[A17_GAPPS,images]="
		20261017/lineage-24.0-20261017-GAPPS-waydroid_x86_64-system.zip f85e8c795757c12bab0430ff798b1ebaaae4e1bb95f38e496d135e0c669f059e system/waydroid_x86_64
		20261017/lineage-24.0-20261017-MAINLINE-waydroid_x86_64-vendor.zip bf96441172f1fb3c43e62c72d074fa856b8bafc35737ff9f143dbad5d545c7fc vendor/waydroid_x86_64"

	[A17_NO_GAPPS,desc]="Unofficial Android 17 without Google Play Store (WayDroid-ATV)"
	[A17_NO_GAPPS,add]=yes
	[A17_NO_GAPPS,spoof]=android17_spoof.prop
	[A17_NO_GAPPS,images]="
		20261017/lineage-24.0-20261017-VANILLA-waydroid_x86_64-system.zip 4c7e13a39bcbecc598726c959c6f4eb2aa8a89e67f2902581ab250ec6a75184b system/waydroid_x86_64
		20261017/lineage-24.0-20261017-MAINLINE-waydroid_x86_64-vendor.zip bf96441172f1fb3c43e62c72d074fa856b8bafc35737ff9f143dbad5d545c7fc vendor/waydroid_x86_64"

	[TV13_GAPPS,desc]="Unofficial Android 13 TV with Google Play Store - thanks SupeChicken666 for the image!"
	[TV13_GAPPS,base]=yes
	[TV13_GAPPS,init]="-c $ANDROID13_TV_OTA/system -v $ANDROID13_TV_OTA/vendor -s GAPPS"
	[TV13_GAPPS,spoof]=androidtv_spoof.prop

	[TV13_NO_GAPPS,desc]="Unofficial Android 13 TV without Google Play Store - thanks SupeChicken666 for the image!"
	[TV13_NO_GAPPS,base]=yes
	[TV13_NO_GAPPS,init]="-c $ANDROID13_TV_OTA/system -v $ANDROID13_TV_OTA/vendor"
	[TV13_NO_GAPPS,spoof]=androidtv_spoof.prop
)

# define functions here
profile_root () {
	# run a command as root. PROFILE_NO_SUDO=1 runs it as the current user
	if [ -n "$PROFILE_NO_SUDO" ]
	then
		"$@"
	else
		echo -e "$PASSWORD\n" | sudo -S -p "" "$@"
	fi
}

profile_active () {
	cat "$PROFILE_STORE/active" 2> /dev/null
}

profile_choice () {
	# profile_choice <name> - which Android version the profile is
	sed -n "s/^CHOICE=//p" "$PROFILE_STORE/$1/profile.conf" 2> /dev/null
}

profile_parked () {
	# list the profiles that can be switched to
	local dir
	for dir in "$PROFILE_STORE"/*/
	do
		[ -f "$dir/profile.conf" ] && [ -f "$dir/waydroid.img" ] && basename "$dir"
	done
	return 0
}

profile_desc () {
	echo "${ANDROID[$1,desc]}"
}

profile_choice_list () {
	# profile_choice_list <add|base> - radiolist rows of the Android versions that have this set to yes, the first one is selected
	local choice selected=TRUE
	for choice in $(printf '%s\n' "${!ANDROID[@]}" | sed -n "s/,$1$//p" | sort)
	do
		[ "${ANDROID[$choice,$1]}" == "yes" ] || continue
		printf '%s\n' $selected $choice "$(profile_desc $choice)"
		selected=FALSE
	done
}

profile_new_name () {
	# profile_new_name <choice> - a13-gapps, a13-gapps-2 and so on
	local base name n=2
	base=$(echo "$1" | tr 'A-Z_' 'a-z-')
	name=$base
	while [ -e "$PROFILE_STORE/$name" ]
	do
		name=$base-$n
		n=$((n + 1))
	done
	echo "$name"
}

profile_write () {
	# profile_write <name> <choice>
	mkdir -p "$PROFILE_STORE/$1" && printf 'CHOICE=%s\n' "$2" > "$PROFILE_STORE/$1/profile.conf"
}

profile_register () {
	# profile_register <choice> - give the Android version that is installed right now a name
	local name
	name=$(profile_new_name "$1")
	profile_write "$name" "$1" && echo "$name" > "$PROFILE_STORE/active"
}

profile_forget_active () {
	# used by UNINSTALL - the active waydroid.img is gone, the parked profiles stay
	local name
	name=$(profile_active)
	[ -n "$name" ] || return 0
	rm -f "$PROFILE_STORE/$name/profile.conf" "$PROFILE_STORE/active"
	rmdir "$PROFILE_STORE/$name" 2> /dev/null
	return 0
}

profile_locked () {
	# profile_locked <command> - only one change at a time, the launcher checks the same lock
	mkdir -p "$PROFILE_STORE"
	(
		if ! flock -n 9
		then
			echo Another Android version change is still running.
			exit 1
		fi
		"$@"
	) 9> "$PROFILE_LOCK"
}

profile_detach () {
	# make sure nothing uses waydroid.img, nothing may be moved until Waydroid is fully closed
	local dev
	[ -n "$PROFILE_NO_SUDO" ] && return 0
	if [ -L "$PROFILE_MOUNT" ]
	then
		echo "$PROFILE_MOUNT is a symbolic link, this is not a waydroid.img install."
		return 1
	fi
	if pgrep -x cage > /dev/null || pgrep -f Android_Waydroid_Cage.sh > /dev/null || pgrep -f waydroid-shutdown-scripts > /dev/null
	then
		echo Waydroid is still open. Close it, wait 10 seconds and try again.
		return 1
	fi
	waydroid session stop &> /dev/null
	profile_root systemctl stop waydroid-container.service
	if mountpoint -q "$PROFILE_MOUNT"
	then
		profile_root umount "$PROFILE_MOUNT" || return 1
	fi
	for dev in $(losetup -nO NAME -j "$PROFILE_IMG")
	do
		profile_root losetup -d "$dev" || return 1
	done
	return 0
}

profile_mv () {
	# rename one item and write it to the journal first, so an interrupted switch can be reversed. never overwrites
	[ -e "$1" ] || return 0
	if [ -e "$2" ]
	then
		echo "Refusing to overwrite $2"
		return 1
	fi
	printf '%s\t%s\n' "$1" "$2" >> "$PROFILE_JOURNAL"
	profile_root mv -T "$1" "$2"
}

profile_rollback () {
	# undo the renames in the journal, newest first. the journal is kept if something could not be put back
	local src dst failed=0
	[ -f "$PROFILE_JOURNAL" ] || return 0
	profile_detach || return 1
	echo Putting the previous Android version back.
	while IFS=$'\t' read -r src dst
	do
		if [ -e "$dst" ] && [ ! -e "$src" ]
		then
			profile_root mv -T "$dst" "$src" || failed=1
		elif [ -e "$dst" ]
		then
			echo "Both $src and $dst exist."
			failed=1
		fi
	done < <(tac "$PROFILE_JOURNAL")
	if [ $failed -ne 0 ]
	then
		echo "Could not put everything back, the list is in $PROFILE_JOURNAL"
		return 1
	fi
	rm -f "$PROFILE_JOURNAL"
}

profile_link () {
	# downloaded images boot from /etc/waydroid-extra/images, which points inside the mounted waydroid.img.
	# it dangles on a waydroid.img that has none, so waydroid init ignores it there
	[ "$(readlink "$PROFILE_LINK")" == "$PROFILE_MOUNT/custom" ] && return 0
	if [ -e "$PROFILE_LINK" ] && [ ! -L "$PROFILE_LINK" ]
	then
		echo "$PROFILE_LINK is not a symbolic link, remove it first."
		return 1
	fi
	profile_root mkdir -p "$(dirname "$PROFILE_LINK")" && profile_root ln -sfn "$PROFILE_MOUNT/custom" "$PROFILE_LINK"
}

profile_switch () {
	# profile_switch <name> - make another profile the active Android version
	local target=$1 current dev path
	current=$(profile_active)

	if [ -f "$PROFILE_JOURNAL" ]
	then
		echo The previous switch did not finish. Repair it first.
		return 1
	elif [ -z "$current" ] || [ ! -f "$PROFILE_IMG" ] || [ ! -f "$PROFILE_STORE/$target/waydroid.img" ]
	then
		echo "Cannot switch from '$current' to '$target'."
		return 1
	fi

	# files are renamed and never copied, so everything has to be on the same drive
	dev=$(stat -c %d "$PROFILE_STORE")
	for path in "$(dirname "$PROFILE_IMG")" "$(dirname "$PROFILE_DATA")"
	do
		if [ -e "$path" ] && [ "$(stat -c %d "$path")" != "$dev" ]
		then
			echo "$path is on a different drive."
			return 1
		fi
	done

	profile_detach && profile_link || return 1
	mkdir -p "$(dirname "$PROFILE_DATA")"

	echo "Switching from $current to $target."
	if profile_mv "$PROFILE_IMG" "$PROFILE_STORE/$current/waydroid.img" && \
		profile_mv "$PROFILE_DATA" "$PROFILE_STORE/$current/data" && \
		profile_mv "$PROFILE_STORE/$target/waydroid.img" "$PROFILE_IMG" && \
		profile_mv "$PROFILE_STORE/$target/data" "$PROFILE_DATA" && \
		echo "$target" > "$PROFILE_STORE/active.new" && \
		mv -f "$PROFILE_STORE/active.new" "$PROFILE_STORE/active"
	then
		rm -f "$PROFILE_JOURNAL"
		echo "$target is now the active Android version."
	else
		profile_rollback
		return 1
	fi
}

profile_repair () {
	# finish or undo a switch that was killed. active is written last, so if it already names the new
	# Android version then every rename was done and only the journal is left
	[ -f "$PROFILE_JOURNAL" ] || return 0
	if grep -qF "$PROFILE_STORE/$(profile_active)/waydroid.img	" "$PROFILE_JOURNAL"
	then
		rm -f "$PROFILE_JOURNAL"
	else
		profile_rollback
	fi
}

profile_delete () {
	# profile_delete <name> - permanently delete a parked profile and its apps
	if [ -z "$1" ] || [ "$1" == "$(profile_active)" ] || [ ! -f "$PROFILE_STORE/$1/waydroid.img" ] || [ -f "$PROFILE_JOURNAL" ]
	then
		echo "'$1' cannot be deleted."
		return 1
	fi
	profile_root rm -rf --one-file-system "${PROFILE_STORE:?}/$1"
}

profile_fetch () {
	# profile_fetch <github path> <sha256> <sourceforge folder> - download into the mounted waydroid.img.
	# GitHub first, SourceForge if GitHub fails or stays under 100 KB/s for 30 seconds
	local file=${1##*/}
	local zip=$PROFILE_MOUNT/$file
	echo "Downloading $file"
	profile_root curl -fsSL --speed-limit 102400 --speed-time 30 -o "$zip" "$ATV_GITHUB/$1" && \
		[ "$(sha256sum "$zip" | cut -d " " -f1)" == "$2" ] || {
		echo GitHub download failed, trying SourceForge.
		profile_root curl -fsSL -o "$zip" "$ATV_SOURCEFORGE/$3/$file" && \
			[ "$(sha256sum "$zip" | cut -d " " -f1)" == "$2" ]
	} || {
		echo Download failed or the file is corrupted. Try again.
		return 1
	}
	echo Extracting archive.
	profile_root unzip -qo "$zip" -d "$PROFILE_MOUNT/custom" && profile_root rm -f "$zip"
}

profile_append () {
	# profile_append <prop file> - add custom props to waydroid_base.prop
	profile_root sh -c 'echo >> "$2" && cat "$1" >> "$2"' sh "$PROFILE_EXTRAS/props/$1" "$PROFILE_MOUNT/waydroid_base.prop"
}

profile_script () {
	# profile_script <github owner> <android version> <apps> - run waydroid_script
	local dir rc owner=$1 version=$2
	shift 2
	dir=$(mktemp -d)
	git clone --depth=1 https://github.com/$owner/waydroid_script.git "$dir/waydroid_script" &> /dev/null && \
		python3 -m venv "$dir/venv" && \
		"$dir/venv/bin/pip" install -r "$dir/waydroid_script/requirements.txt" &> /dev/null && \
		profile_root "$dir/venv/bin/python3" "$dir/waydroid_script/main.py" -a $version install "$@"
	rc=$?
	profile_root rm -rf "$dir"
	return $rc
}

profile_install () {
	# profile_install <choice> - set up Android in the empty waydroid.img that is mounted right now
	local choice=$1 images=$PROFILE_MOUNT/images file hash folder

	if [ -n "${ANDROID[$choice,images]}" ]
	then
		images=$PROFILE_MOUNT/custom
		profile_root mkdir -p "$images" || return 1
		# read from fd 3 so sudo does not eat the list
		while read -r file hash folder <&3
		do
			[ -n "$file" ] || continue
			profile_fetch $file $hash $folder || return 1
		done 3<<< "${ANDROID[$choice,images]}"
	fi

	echo Initializing Waydroid. This can take a while.
	profile_root waydroid init ${ANDROID[$choice,init]}

	# waydroid init can fail without an error code, so check that the images that were asked for are in use
	if [ ! -f "$images/system.img" ] || [ ! -f "$images/vendor.img" ] || [ ! -f "$PROFILE_MOUNT/waydroid_base.prop" ]
	then
		echo Waydroid did not initialize correctly.
		return 1
	fi
	if [ -n "${ANDROID[$choice,images]}" ] && ! grep -q "^images_path *= *$PROFILE_LINK$" "$PROFILE_MOUNT/waydroid.cfg"
	then
		echo Waydroid did not use the downloaded images.
		return 1
	fi

	# same custom overlay files as the installer
	profile_root mkdir -p "$PROFILE_MOUNT/overlay/system/usr/keylayout" "$PROFILE_MOUNT/overlay/system/etc/init" && \
		profile_root cp "$PROFILE_EXTRAS/fixes/Vendor_28de_Product_11ff.kl" "$PROFILE_MOUNT/overlay/system/usr/keylayout/" && \
		profile_root cp "$PROFILE_EXTRAS/fixes/audio.rc" "$PROFILE_MOUNT/overlay/system/etc/init/" || return 1
	profile_root wget -q https://raw.githubusercontent.com/StevenBlack/hosts/master/alternates/fakenews-gambling-porn/hosts \
		-O "$PROFILE_MOUNT/overlay/system/etc/hosts" || profile_root rm -f "$PROFILE_MOUNT/overlay/system/etc/hosts"

	# arm translation and so on, this has to be done before the custom props because waydroid_script rewrites waydroid_base.prop
	if [ -n "${ANDROID[$choice,script]}" ]
	then
		profile_script ${ANDROID[$choice,script]} || { echo Error running waydroid_script.; return 1; }
	fi

	# controller config and disable root, then the fingerprint spoof
	profile_append waydroid_base.prop || return 1
	if [ -n "${ANDROID[$choice,spoof]}" ]
	then
		profile_append ${ANDROID[$choice,spoof]} || return 1
	fi
	profile_root sed -i "s/ro.hardware.gralloc=.*/ro.hardware.gralloc=minigbm_gbm_mesa/g" "$PROFILE_MOUNT/waydroid_base.prop" || return 1

	# the installer looks for this so it does not install over an Android version that has no spoof
	profile_root touch "$PROFILE_MOUNT/.android-profile"
}

profile_add () {
	# profile_add <choice> - install another Android version. it is made in its own waydroid.img,
	# the active Android version is not touched
	local choice=$1 name img rc file

	if [ -f "$PROFILE_JOURNAL" ] || [ -z "$(profile_active)" ] || [ "${ANDROID[$choice,add]}" != "yes" ]
	then
		echo "Cannot install '$choice' right now."
		return 1
	elif [ "$(df "$HOME" --output=avail | tail -n1)" -lt 10000000 ]
	then
		echo Not enough space on the home partition! At least 10GB free space is needed.
		return 1
	fi
	for file in props/waydroid_base.prop ${ANDROID[$choice,spoof]:+props/${ANDROID[$choice,spoof]}} fixes/audio.rc fixes/Vendor_28de_Product_11ff.kl
	do
		if [ ! -f "$PROFILE_EXTRAS/$file" ]
		then
			echo "$PROFILE_EXTRAS/$file is missing. Run the installer again."
			return 1
		fi
	done

	# leftovers of an install that was killed are unmounted here
	profile_detach && profile_link || return 1
	for file in "$PROFILE_STORE"/*/waydroid.img.new
	do
		if [ -f "$file" ]
		then
			rm -f "$file" && rmdir "$(dirname "$file")"
		fi
	done
	name=$(profile_new_name "$choice")
	img=$PROFILE_STORE/$name/waydroid.img.new

	echo "Installing $name."
	# sparse file, only the space that is really used is taken
	mkdir -p "$PROFILE_STORE/$name" && truncate -s 8G "$img" && mkfs.ext4 -q -F "$img" && \
		profile_root mount -o loop "$img" "$PROFILE_MOUNT" && profile_install "$choice"
	rc=$?
	if mountpoint -q "$PROFILE_MOUNT" && ! profile_root umount "$PROFILE_MOUNT"
	then
		echo "Could not unmount $PROFILE_MOUNT, restart the Steam Deck."
		return 1
	fi
	if [ $rc -eq 0 ] && mv "$img" "$PROFILE_STORE/$name/waydroid.img" && profile_write "$name" "$choice"
	then
		echo "$name has been installed."
		PROFILE_NEW=$name
	else
		profile_root rm -rf --one-file-system "${PROFILE_STORE:?}/$name"
		echo "Installing $choice failed. $(profile_active) was not changed."
		return 1
	fi
}
