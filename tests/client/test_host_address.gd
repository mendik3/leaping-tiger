extends SceneTree
## The addresses a hosted Room shows (HostAddress): the right adapters, in
## order, and the row's buttons. Run with (fails on any SCRIPT ERROR too):
##   godot --headless --path . --script res://tests/client/test_host_address.gd

var _fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		printerr("FAIL: " + what)


func _adapter(friendly: String, ips: Array) -> Dictionary:
	return {"index": "1", "name": "{0}", "friendly": friendly, "addresses": ips}


func _run() -> void:
	var all: Array = [_adapter("Loopback Pseudo-Interface 1", ["127.0.0.1", "::1"]),
		_adapter("Hamachi", ["25.10.20.30", "fe80::1"]), _adapter("Ethernet", ["169.254.7.7"]),
		_adapter("vEthernet (WSL)", ["172.20.0.1"]), _adapter("VirtualBox Host-Only Network", ["192.168.99.1"]),
		_adapter("Ethernet 3", ["192.168.56.1"]), _adapter("Wi-Fi", ["fe80::2", "192.168.1.5"]),
		_adapter("Modem", ["80.1.2.3"])]
	var list := HostAddress.addresses(all, Rules.DEFAULT_PORT)
	_check(list == ([{"label": "Same network", "address": "192.168.1.5"},
		{"label": "Hamachi", "address": "25.10.20.30"}] as Array[Dictionary]), "the network, then the VPN: %s" % [list])
	_check(HostAddress.addresses(all, 7800)[0]["address"] == "192.168.1.5:7800", "another port is spelled out")
	for ip: String in ["10.0.0.4", "172.16.0.4", "172.31.9.9"]:
		_check(HostAddress.addresses([_adapter("eth0", [ip])], 7777).size() == 1, "%s is a private address" % ip)
	_check(HostAddress.addresses([_adapter("eth0", ["172.32.0.1"])], 7777).is_empty(), "172.32 is not")
	_check(HostAddress.addresses([_adapter("eth0", ["10.0.0.1", "10.0.0.2", "10.0.0.3", "10.0.0.4"])], 7777).size()
		== HostAddress.MOST, "never more than fit")
	var row := HostAddress.new()
	root.add_child(row)
	row.set_addresses(list, 7777)
	_check(row.get_child_count() == 3 and (row.get_child(1) as Button).text.contains("192.168.1.5"), "a button each")
	var first := row.get_child(1)
	row.set_addresses(HostAddress.addresses(all, Rules.DEFAULT_PORT), 7777)
	_check(row.get_child(1) == first, "the same addresses leave the buttons alone")
	_check((first as Button).tooltip_text.contains("UDP port 7777"), "the hint names the port")
	(first as Button).pressed.emit()
	_check((first as Button).text == "Copied!", "a press says it copied")
	row.set_addresses([] as Array[Dictionary], 7777)
	_check(row.get_child_count() == 1 and (row.get_child(0) as Label).text.contains("No network"), "no network says so")
	print("host address: %s" % ("ok" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)
