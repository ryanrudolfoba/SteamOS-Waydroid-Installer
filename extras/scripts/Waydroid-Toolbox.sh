#!/bin/bash

source ~/Android_Waydroid/android-profiles.sh

PASSWORD=$(zenity --password --title "sudo Password Authentication")
echo -e "$PASSWORD\n" | sudo -S ls &> /dev/null
if [ $? -ne 0 ]
then
	echo sudo password is wrong! | \
		zenity --text-info --title "Waydroid Toolbox" --width 400 --height 200
	exit
fi

while true
do
Choice=$(zenity --width 850 --height 400 --list --radiolist --multiple --title "Waydroid Toolbox for SteamOS Waydroid script  - https://github.com/ryanrudolfoba/steamos-waydroid-installer"\
	--column "Select One" \
	--column "Option" \
	--column="Description - Read this carefully!"\
	FALSE ADBLOCK "Disable or update the custom adblock hosts file."\
	FALSE ANDROID "Install, switch or delete Android versions - Android 13 and Android 17."\
	FALSE AUDIO "Enable or disable the custom audio fixes."\
	FALSE SERVICE "Start or Stop the Waydroid container service."\
	FALSE GPU "Change the GPU config - GBM or MINIGBM."\
	FALSE LAUNCHER "Add Android Waydroid Cage launcher to Game Mode."\
	FALSE NETWORK "Reinitialize firewall configuration - use this when WIFI is not working."\
	FALSE UNINSTALL "Choose this to uninstall Waydroid and revert any changes made."\
	TRUE EXIT "***** Exit the Waydroid Toolbox *****")

if [ $? -eq 1 ] || [ "$Choice" == "EXIT" ]
then
	echo User pressed CANCEL / EXIT.
	exit

elif [ "$Choice" == "ANDROID" ]
then
	PROFILE_LOG=~/Android_Waydroid/android-profiles.log

	# a switch was interrupted
	if [ -f "$PROFILE_JOURNAL" ]
	then
		zenity --question --title "Waydroid Toolbox" --width 450 --text "The last switch did not finish. Repair it now?" || continue
		profile_locked profile_repair &> "$PROFILE_LOG" || zenity --text-info --title "Waydroid Toolbox - repair failed" --width 600 --height 300 --filename "$PROFILE_LOG"
		continue
	fi

	# this needs a waydroid.img install
	if [ ! -f "$PROFILE_IMG" ]
	then
		zenity --warning --title "Waydroid Toolbox" --text "$PROFILE_IMG not found! Run the installer first." --width 450 --height 75
		continue
	fi

	# first use - ask which Android version is already installed
	if [ -z "$(profile_active)" ]
	then
		CURRENT_Choice=$(for c in A13_GAPPS A13_NO_GAPPS TV13_GAPPS TV13_NO_GAPPS
			do
				[ $c == A13_GAPPS ] && echo TRUE || echo FALSE
				echo $c
				profile_desc $c
			done | zenity --width 750 --height 300 --list --radiolist --title "Waydroid Toolbox" --text "Which Android version is installed right now?" \
			--column "Select One" --column "Option" --column "Description")
		[ -n "$CURRENT_Choice" ] || continue
		profile_register "$CURRENT_Choice"
	fi

ACTIVE_PROFILE=$(profile_active)
ANDROID_Choice=$(zenity --width 700 --height 270 --list --radiolist --multiple --title "Waydroid Toolbox" --text "Active now: $(profile_desc $(profile_choice $ACTIVE_PROFILE))" \
	--column "Select One" --column "Option" --column="Description - Read this carefully!"\
	FALSE SWITCH "Switch to another installed Android version. Apps and data of each version are kept."\
	FALSE ADD "Install another Android version next to this one."\
	FALSE DELETE "Delete an installed Android version including its apps and data."\
	TRUE MENU "***** Go back to Waydroid Toolbox Main Menu *****")
	if [ $? -eq 1 ] || [ "$ANDROID_Choice" == "MENU" ]
	then
		echo User pressed CANCEL. Going back to main menu.

	elif [ "$ANDROID_Choice" == "SWITCH" ] || [ "$ANDROID_Choice" == "DELETE" ]
	then
		LIST=()
		for p in $(profile_parked)
		do
			LIST+=(FALSE "$p" "$(profile_desc $(profile_choice $p))")
		done
		if [ ${#LIST[@]} -eq 0 ]
		then
			zenity --warning --title "Waydroid Toolbox" --text "No other Android version is installed. Use ADD first." --width 400 --height 75
			continue
		fi
		PROFILE_Choice=$(zenity --width 700 --height 270 --list --radiolist --title "Waydroid Toolbox - $ANDROID_Choice" \
			--column "Select One" --column "Option" --column "Description" "${LIST[@]}")
		[ -n "$PROFILE_Choice" ] || continue

		if [ "$ANDROID_Choice" == "DELETE" ]
		then
			zenity --question --title "Waydroid Toolbox" --width 450 --text "Delete $PROFILE_Choice with all its apps and data? This cannot be undone!" || continue
			profile_locked profile_delete "$PROFILE_Choice" &> "$PROFILE_LOG"
		else
			profile_locked profile_switch "$PROFILE_Choice" &> "$PROFILE_LOG"
		fi
		if [ $? -eq 0 ]
		then
			zenity --warning --title "Waydroid Toolbox" --text "$ANDROID_Choice $PROFILE_Choice completed!" --width 350 --height 75
		else
			zenity --text-info --title "Waydroid Toolbox - $ANDROID_Choice failed" --width 600 --height 300 --filename "$PROFILE_LOG"
		fi

	elif [ "$ANDROID_Choice" == "ADD" ]
	then
		ADD_Choice=$(for c in $PROFILE_CHOICES
			do
				[ $c == A17_GAPPS ] && echo TRUE || echo FALSE
				echo $c
				profile_desc $c
			done | zenity --width 750 --height 300 --list --radiolist --title "Waydroid Toolbox" --text "Which Android version do you want to install? This needs internet and 10GB free space." \
			--column "Select One" --column "Option" --column "Description")
		[ -n "$ADD_Choice" ] || continue

		# show the output while it is installing
		profile_locked profile_add "$ADD_Choice" 2>&1 | tee -p "$PROFILE_LOG" | \
			zenity --text-info --auto-scroll --title "Waydroid Toolbox - installing $ADD_Choice. Do not close this until it is done!" --width 800 --height 400
		if [ ${PIPESTATUS[0]} -eq 0 ]
		then
			zenity --warning --title "Waydroid Toolbox" --text "$ADD_Choice has been installed! Use SWITCH to activate it." --width 400 --height 75
		else
			zenity --text-info --title "Waydroid Toolbox - ADD failed" --width 600 --height 300 --filename "$PROFILE_LOG"
		fi
	fi

elif [ "$Choice" == "NETWORK" ]
then
	echo -e "$PASSWORD\n" | sudo -S systemctl start firewalld

# let's clear the existing config first
	echo -e "$PASSWORD\n" | sudo -S firewall-cmd --zone=trusted --remove-interface=waydroid0 &> /dev/null
	echo -e "$PASSWORD\n" | sudo -S firewall-cmd --zone=trusted --remove-port=53/udp &> /dev/null
	echo -e "$PASSWORD\n" | sudo -S firewall-cmd --zone=trusted --remove-port=67/udp &> /dev/null
	echo -e "$PASSWORD\n" | sudo -S firewall-cmd --zone=trusted --remove-forward &> /dev/null
	echo -e "$PASSWORD\n" | sudo -S firewall-cmd --runtime-to-permanent &> /dev/null

# firewall config for waydroid0 interface to forward packets for internet to work
	echo -e "$PASSWORD\n" | sudo -S firewall-cmd --zone=trusted --add-interface=waydroid0 &> /dev/null
	echo -e "$PASSWORD\n" | sudo -S firewall-cmd --zone=trusted --add-port=53/udp &> /dev/null
	echo -e "$PASSWORD\n" | sudo -S firewall-cmd --zone=trusted --add-port=67/udp &> /dev/null
	echo -e "$PASSWORD\n" | sudo -S firewall-cmd --zone=trusted --add-forward &> /dev/null
	echo -e "$PASSWORD\n" | sudo -S firewall-cmd --runtime-to-permanent &> /dev/null
	
	echo -e "$PASSWORD\n" | sudo -S systemctl stop firewalld

  	zenity --warning --title "Waydroid Toolbox" --text "Waydroid network configuration completed!" --width 350 --height 75

elif [ "$Choice" == "ADBLOCK" ]
then
ADBLOCK_Choice=$(zenity --width 600 --height 250 --list --radiolist --multiple --title "Waydroid Toolbox" --column "Select One" \
	--column "Option" --column="Description - Read this carefully!"\
	FALSE DISABLE "Disable the custom adblock hosts file."\
	FALSE ENABLE "Disable the custom adblock hosts file."\
	FALSE UPDATE "Update and enable the custom adblock hosts file."\
	TRUE MENU "***** Go back to Waydroid Toolbox Main Menu *****")

	if [ $? -eq 1 ] || [ "$ADBLOCK_Choice" == "MENU" ]
	then
		echo User pressed CANCEL. Going back to main menu.

	elif [ "$ADBLOCK_Choice" == "DISABLE" ]
	then
		# Disable the custom adblock hosts file
		echo -e "$PASSWORD\n" | sudo -S mv /var/lib/waydroid/overlay/system/etc/hosts /var/lib/waydroid/overlay/system/etc/hosts.disable &> /dev/null

		zenity --warning --title "Waydroid Toolbox" --text "Custom adblock hosts file has been disabled!" --width 350 --height 75

	elif [ "$ADBLOCK_Choice" == "ENABLE" ]
	then
		# Enable the custom adblock hosts file
		echo -e "$PASSWORD\n" | sudo -S mv /var/lib/waydroid/overlay/system/etc/hosts.disable /var/lib/waydroid/overlay/system/etc/hosts &> /dev/null

		zenity --warning --title "Waydroid Toolbox" --text "Custom adblock hosts file has been enabled!" --width 350 --height 75

	elif [ "$ADBLOCK_Choice" == "UPDATE" ]
	then
		# get the latest custom adblock hosts file from steven black github
		echo -e "$PASSWORD\n" | sudo -S rm /var/lib/waydroid/overlay/system/etc/hosts.disable &> /dev/null
		echo -e "$PASSWORD\n" | sudo -S wget https://raw.githubusercontent.com/StevenBlack/hosts/master/alternates/fakenews-gambling-porn/hosts \
		       -O /var/lib/waydroid/overlay/system/etc/hosts	

		zenity --warning --title "Waydroid Toolbox" --text "Custom adblock hosts file has been updated!" --width 350 --height 75
	fi

elif [ "$Choice" == "GPU" ]
then
GPU_Choice=$(zenity --width 600 --height 220 --list --radiolist --multiple --title "Waydroid Toolbox" --column "Select One" --column "Option" --column="Description - Read this carefully!"\
	FALSE GBM "Use gbm config for GPU."\
	FALSE MINIGBM "Use minigbm_gbm_mesa for GPU (default)."\
	TRUE MENU "***** Go back to Waydroid Toolbox Main Menu *****")
	if [ $? -eq 1 ] || [ "$GPU_Choice" == "MENU" ]
	then
		echo User pressed CANCEL. Going back to main menu.

	elif [ "$GPU_Choice" == "GBM" ]
	then
		# Edit waydroid prop file to use gbm
		echo -e "$PASSWORD\n" | sudo -S sed -i "s/ro.hardware.gralloc=.*/ro.hardware.gralloc=gbm/g" \
			/var/lib/waydroid/waydroid_base.prop 

		zenity --warning --title "Waydroid Toolbox" --text "gbm is now in use!" --width 350 --height 75

	elif [ "$GPU_Choice" == "MINIGBM" ]
	then
		# Edit waydroid prop file to use minigbm_gbm_mesa
		echo -e "$PASSWORD\n" | sudo -S sed -i "s/ro.hardware.gralloc=.*/ro.hardware.gralloc=minigbm_gbm_mesa/g" \
			/var/lib/waydroid/waydroid_base.prop

		zenity --warning --title "Waydroid Toolbox" --text "minigbm_gbm_mesa is now in use!" --width 350 --height 75
	fi

elif [ "$Choice" == "AUDIO" ]
then
AUDIO_Choice=$(zenity --width 600 --height 220 --list --radiolist --multiple --title "Waydroid Toolbox" --column "Select One" --column "Option" --column="Description - Read this carefully!"\
	FALSE DISABLE "Disable the custom audio config."\
	FALSE ENABLE "Enable the custom audio config to lower audio latency."\
	TRUE MENU "***** Go back to Waydroid Toolbox Main Menu *****")
	if [ $? -eq 1 ] || [ "$AUDIO_Choice" == "MENU" ]
	then
		echo User pressed CANCEL. Going back to main menu.

	elif [ "$AUDIO_Choice" == "DISABLE" ]
	then
		# Disable the custom audio config
		echo -e "$PASSWORD\n" | sudo -S mv /var/lib/waydroid/overlay/system/etc/init/audio.rc \
		       	/var/lib/waydroid/overlay/system/etc/init/audio.rc.disable &> /dev/null

		zenity --warning --title "Waydroid Toolbox" --text "Custom audio config has been disabled!" --width 350 --height 75

	elif [ "$AUDIO_Choice" == "ENABLE" ]
	then
		# Enable the custom audio config
		echo -e "$PASSWORD\n" | sudo -S mv /var/lib/waydroid/overlay/system/etc/init/audio.rc.disable \
		       	/var/lib/waydroid/overlay/system/etc/init/audio.rc &> /dev/null

		zenity --warning --title "Waydroid Toolbox" --text "Custom audio config has been enabled!" --width 350 --height 75
	fi

elif [ "$Choice" == "SERVICE" ]
then
SERVICE_Choice=$(zenity --width 600 --height 220 --list --radiolist --multiple --title "Waydroid Toolbox" --column "Select One" --column "Option" --column="Description - Read this carefully!"\
	FALSE START "Start the Waydroid container service."\
	FALSE STOP "Stop the Waydroid container service."\
	TRUE MENU "***** Go back to Waydroid Toolbox Main Menu *****")
	if [ $? -eq 1 ] || [ "$SERVICE_Choice" == "MENU" ]
	then
		echo User pressed CANCEL. Going back to main menu.

	elif [ "$SERVICE_Choice" == "START" ]
	then
		# start the waydroid container service
		echo -e "$PASSWORD\n" | sudo -S waydroid-container-start
		waydroid session start &
		sleep 5

		zenity --warning --title "Waydroid Toolbox" --text "Waydroid container service has been started!" --width 350 --height 75

	elif [ "$SERVICE_Choice" == "STOP" ]
	then
		# stop the waydroid container service
		waydroid session stop
		echo -e "$PASSWORD\n" | sudo -S waydroid-container-stop
		pkill kwallet

		zenity --warning --title "Waydroid Toolbox" --text "Waydroid container service has been stopped!" --width 350 --height 75
	fi

elif [ "$Choice" == "LAUNCHER" ]
then
	steamos-add-to-steam /home/deck/Android_Waydroid/Android_Waydroid_Cage.sh
	sleep 5
	zenity --warning --title "Waydroid Toolbox" --text "Android Waydroid Cage launcher has been added to Game Mode!" --width 450 --height 75

elif [ "$Choice" == "UNINSTALL" ]
then
UNINSTALL_Choice=$(zenity --width 600 --height 220 --list --radiolist --multiple --title "Waydroid Toolbox" --column "Select One" --column "Option" --column="Description - Read this carefully!"\
	FALSE WAYDROID "Uninstall Waydroid but keep the Android user data."\
	FALSE FULL "Uninstall Waydroid and delete the Android user data."\
	TRUE MENU "***** Go back to Waydroid Toolbox Main Menu *****")
	if [ $? -eq 1 ] || [ "$UNINSTALL_Choice" == "MENU" ]
	then
		echo User pressed CANCEL. Going back to main menu.

	elif [ "$UNINSTALL_Choice" == "WAYDROID" ] && [[ "$(profile_choice "$(profile_active)")" == A17_* ]]
	then
		# the installer only installs Android 13, it must not boot with user data of a newer Android
		zenity --warning --title "Waydroid Toolbox" --text "$(profile_desc $(profile_choice $(profile_active))) is active. Use ANDROID - SWITCH to go back to Android 13 first." --width 450 --height 75

	elif [ "$UNINSTALL_Choice" == "WAYDROID" ]
	then
		# the other installed Android versions are kept
		profile_forget_active

		# disable the steamos readonly
		echo -e $PASSWORD\n | sudo -S steamos-readonly disable
	
		# remove the kernel module and waydroid packages installed
		echo -e "$PASSWORD\n" | sudo -S systemctl stop waydroid-container
		echo -e "$PASSWORD\n" | sudo -S pacman -R --noconfirm binder_linux-dkms fakeroot debugedit dkms plymouth libglibutil libgbinder python-gbinder waydroid wlroots cage wlr-randr
	
		# delete the waydroid directories and config
		echo -e "$PASSWORD\n" | sudo -S rm -rf ~/waydroid /var/lib/waydroid /usr/lib/waydroid /etc/waydroid-extra ~/AUR
	
		# delete waydroid config and scripts
		echo -e "$PASSWORD\n" | sudo -S rm /etc/sudoers.d/zzzzzzzz-waydroid /etc/modules-load.d/waydroid_binder.conf /etc/modprobe.d/waydroid_binder.conf \
			/usr/bin/waydroid-startup-scripts /usr/bin/waydroid-shutdown-scripts /usr/bin/waydroid-firewall /usr/bin/waydroid-mount /usr/bin/load-kernelsu
	
		# delete Waydroid Toolbox symlink
		rm ~/Desktop/Waydroid-Toolbox
	
		# delete contents of ~/Android_Waydroid
		rm -rf ~/Android_Waydroid/
	
		# re-enable the steamos readonly
		echo -e "$PASSWORD\n" | sudo -S steamos-readonly enable
	
		zenity --warning --title "Waydroid Toolbox" --text "Waydroid has been uninstalled! Goodbye!" --width 600 --height 75
		exit
		
	elif [ "$UNINSTALL_Choice" == "FULL" ]
	then
		# disable the steamos readonly
		echo -e "$PASSWORD\n" | sudo -S steamos-readonly disable
		
		# remove the kernel module and waydroid packages installed
		echo -e "$PASSWORD\n" | sudo -S systemctl stop waydroid-container
		echo -e "$PASSWORD\n" | sudo -S pacman -R --noconfirm binder_linux-dkms fakeroot debugedit dkms plymouth libglibutil libgbinder python-gbinder waydroid wlroots cage wlr-randr
			
		# delete the waydroid directories and config
		echo -e $PASSWORD\n | sudo -S rm -rf ~/waydroid /var/lib/waydroid /usr/lib/waydroid /etc/waydroid-extra ~/.local/share/waydroid ~/.local/share/applications/waydroid* ~/AUR
	
		# delete waydroid config and scripts
		echo -e "$PASSWORD\n" | sudo -S rm /etc/sudoers.d/zzzzzzzz-waydroid /etc/modules-load.d/waydroid_binder.conf /etc/modprobe.d/waydroid_binder.conf \
			/usr/bin/waydroid-startup-scripts /usr/bin/waydroid-shutdown-scripts /usr/bin/waydroid-firewall /usr/bin/waydroid-mount /usr/bin/load-kernelsu
	
		# delete the other installed Android versions
		echo -e "$PASSWORD\n" | sudo -S rm -rf ~/.local/share/waydroid-profiles

		# delete Waydroid Toolbox and Waydroid Updatersymlink
		rm ~/Desktop/Waydroid-Toolbox
		rm ~/Desktop/Waydroid-Updater
	
		# delete contents of ~/Android_Waydroid
		rm -rf ~/Android_Waydroid/
	
		# re-enable the steamos readonly
		echo -e "$PASSWORD\n" | sudo -S steamos-readonly enable
	
		zenity --warning --title "Waydroid Toolbox" --text "Waydroid and Android user data has been uninstalled! Goodbye!" --width 600 --height 75
		exit
	fi
fi
done
