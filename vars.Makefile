ecdis_opencpn_pod_opencpn_extra_vars += \
	opencpn_name \
	vnc_host \
	asterix_host \
	asterix_port \
	nmea_host \
	nmea_port 

ecdis_opencpn_pod_opencpn_extra_var_opencpn_name = ecdis
ecdis_opencpn_pod_opencpn_extra_var_vnc_host = $(ecdis_opencpn_pod_opencpn_mgmt0_ip)
ecdis_opencpn_pod_opencpn_extra_var_asterix_host = $(asterix_multicast_ip)
ecdis_opencpn_pod_opencpn_extra_var_asterix_port = $(asterix_multicast_port)
ecdis_opencpn_pod_opencpn_extra_var_nmea_host = $(nmea_multicast_ip)
ecdis_opencpn_pod_opencpn_extra_var_nmea_port = $(nmea_multicast_port)
