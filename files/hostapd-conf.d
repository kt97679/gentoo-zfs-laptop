# /etc/conf.d/hostapd - settings for hostapd's own OpenRC service, which this system does not use:
# wifi-hotspot starts hostapd itself, with a configuration of its own in /run/hotspot. The
# package's INTERFACES="wlan0" made OpenRC's dependency check complain at every rc-update and
# rc-service ("Service 'hostapd' needs non existent service 'net.wlan0'": NetworkManager, not
# net.* services, runs the network here); empty, the service needs no interface. Deployed by
# ./deploy (group base); otherwise as the package ships it.

# Space separated List of interfaces which needs to be started before
# hostapd
INTERFACES=""

# Space separated list of configuration files
CONFIGS="/etc/hostapd/hostapd.conf"

# Extra options to pass to hostapd, see hostapd(8)
OPTIONS=""
