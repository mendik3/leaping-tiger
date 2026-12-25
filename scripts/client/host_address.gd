class_name HostAddress
extends HBoxContainer
## The row under the Room's title in the game that hosts it: the addresses
## friends type into Join, each a button that copies it. Only this machine's own
## network adapters are asked, never an outside service, so an internet address
## (the router's) is not among them.

const MOST := 3  ## buttons at most, so the row stays inside the panel
const COPIED_TIME := 1.6  ## seconds a button says it copied
## VPNs friends share, by a word in the adapter's name: joined without opening a port.
const VPNS := {"hamachi": "Hamachi", "tailscale": "Tailscale", "zerotier": "ZeroTier", "radmin": "Radmin VPN"}
## Adapters no friend can reach: virtual machines and containers.
const VIRTUAL: Array[String] = ["vethernet", "virtualbox", "vmware", "vmnet", "docker", "wsl", "hyper-v", "virbr",
	"bridge1", "br-", "veth"]

var _shown: Array[Dictionary] = []


## The addresses to give friends, from IP.get_local_interfaces(): the local
## network's first, then the VPNs'. Each {"label", "address"}, with ":port"
## unless it is the one Join assumes.
static func addresses(interfaces: Array, port: int) -> Array[Dictionary]:
	var lan: Array[Dictionary] = []
	var vpn: Array[Dictionary] = []
	for i: Dictionary in interfaces:
		var adapter := ("%s %s" % [i.get("friendly", ""), i.get("name", "")]).to_lower()
		if VIRTUAL.any(func(word: String) -> bool: return adapter.contains(word)):
			continue
		var service := ""
		for word: String in VPNS:
			if adapter.contains(word):
				service = VPNS[word]
		for ip: String in i.get("addresses", []):
			if not _is_ipv4(ip) or ip.begins_with("127.") or ip.begins_with("169.254."):
				continue
			var entry := {"label": service if service != "" else "Same network",
				"address": ip if port == Rules.DEFAULT_PORT else "%s:%d" % [ip, port]}
			if service != "":
				vpn.append(entry)
			elif _is_private(ip):
				lan.append(entry)
	return (lan + vpn).slice(0, MOST) as Array[Dictionary]


static func _is_ipv4(ip: String) -> bool:
	return ip.is_valid_ip_address() and not ip.contains(":")


## A home or office network's own ranges (RFC 1918), but not VirtualBox's.
static func _is_private(ip: String) -> bool:
	var second := int(ip.get_slice(".", 1))
	return ip.begins_with("10.") or (ip.begins_with("192.168.") and not ip.begins_with("192.168.56.")) \
		or (ip.begins_with("172.") and second >= 16 and second <= 31)


func _init() -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 10)


## Shows these addresses (as addresses() gives them) of a Room on this port.
func set_addresses(list: Array[Dictionary], port: int) -> void:
	if list == _shown and get_child_count() > 0:
		return  # a button pressed or in focus stays as it is
	_shown = list.duplicate(true)
	for c in get_children():
		remove_child(c)
		c.queue_free()
	MenuKit.label(self, "Friends join at" if not list.is_empty() else "No network found: friends can't join yet", 17,
		Color(UiStyle.INK, 0.72))
	for entry in list:
		var text := "%s   %s" % [entry["label"], entry["address"]]
		var b := MenuKit.button(self, text, Callable(), 17)
		b.custom_minimum_size.y = 30
		UiStyle.style_quiet_button(b)
		b.add_theme_font_override("font", UiStyle.body_font())  # plain digits, easy to read out
		MenuKit.focus_ring(b, 20)  # the quiet style takes the ring off
		b.tooltip_text = "Copy this address. Friends choose Play, then Join, and type it.\n" \
			+ ("They need to be on your %s network." % entry["label"] if entry["label"] != "Same network" \
			else "It works on your own network; over the internet, UDP port %d\nhas to be open on your router." % port)
		b.pressed.connect(_copy.bind(b, String(entry["address"]), text))


func _copy(b: Button, address: String, text: String) -> void:
	DisplayServer.clipboard_set(address)
	b.custom_minimum_size.x = b.size.x  # keeps its width while it says so
	b.text = "Copied!"
	await get_tree().create_timer(COPIED_TIME).timeout
	if is_instance_valid(b):
		b.text = text
