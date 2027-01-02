#!/usr/bin/env python3
"""iwd and systemd-networkd, as far as the network's service asks them, for tests of what
shows it: a home's network whose password is "correct horse", a neighbor's, a café's
that is open, and a cable."""
import json

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

IWD = "net.connman.iwd"
NETWORKS = [("Home", "psk", -5000, True), ("Harbor Café", "open", -6500, False), ("Next Door", "psk", -7200, False)]
on, scanning, joined, known, agent = False, False, "", {"Home"}, None
bus = Gio.bus_get_sync(Gio.BusType.SYSTEM)
loop = GLib.MainLoop()


def path(name):
    return "/net/n%d" % [network[0] for network in NETWORKS].index(name)


def objects():
    made = {"/phy": {IWD + ".Adapter": {"Powered": GLib.Variant("b", on)}}}
    if not on:
        return made
    made["/phy/0"] = {
        IWD + ".Device": {"Powered": GLib.Variant("b", True)},
        IWD + ".Station": {"Scanning": GLib.Variant("b", scanning)},
    }
    for name, kind, _, _ in NETWORKS:
        its = {"Name": GLib.Variant("s", name), "Type": GLib.Variant("s", kind), "Connected": GLib.Variant("b", name == joined)}
        if name in known:
            its["KnownNetwork"] = GLib.Variant("o", "/known" + path(name))
            made["/known" + path(name)] = {
                IWD + ".KnownNetwork": {"Name": GLib.Variant("s", name), "Type": GLib.Variant("s", kind), "AutoConnect": GLib.Variant("b", True)}
            }
        made[path(name)] = {IWD + ".Network": its}
    return made


def changed():
    bus.emit_signal(None, "/phy", "org.freedesktop.DBus.Properties", "PropertiesChanged", GLib.Variant("(sa{sv}as)", (IWD + ".Adapter", {}, [])))


def describe():
    wired = {
        "Name": "enp0s1", "Type": "ether", "AdministrativeState": "configured", "OperationalState": "routable",
        "Addresses": [{"Address": [192, 168, 1, 23], "PrefixLength": 24, "ScopeString": "global"}],
        "Routes": [{"DestinationPrefixLength": 0, "Gateway": [192, 168, 1, 1], "TypeString": "unicast"}],
        "DNS": [{"Address": [192, 168, 1, 1]}],
    }
    radio = {"Name": "wlan0", "Type": "wlan", "AdministrativeState": "configured", "OperationalState": "routable" if joined else "no-carrier"}
    if joined:
        radio |= {"Addresses": [{"Address": [192, 168, 7, 42], "PrefixLength": 24, "ScopeString": "global"}], "Routes": wired["Routes"]}
    return json.dumps({"Interfaces": [wired, radio] if on else [wired]})


def connected(name, call):
    global joined
    joined = name
    known.add(name)
    print("joined " + name, flush=True)
    changed()
    call.return_value(None)


def connect(name, call):
    if name in known or dict((n, k) for n, k, _, _ in NETWORKS)[name] == "open":
        connected(name, call)
        return

    def given(_, result):
        try:
            word = bus.call_finish(result).unpack()[0]
        except GLib.Error:
            word = ""
        if word == "correct horse":
            connected(name, call)
        else:
            call.return_dbus_error(IWD + ".Failed", "")

    bus.call(agent[0], agent[1], IWD + ".Agent", "RequestPassphrase", GLib.Variant("(o)", (path(name),)), None, Gio.DBusCallFlags.NONE, 5000, None, given)


def answer(_connection, sender, where, _interface, member, given, call):
    global on, joined, agent
    values = given.unpack()
    if member == "GetManagedObjects":
        call.return_value(GLib.Variant("(a{oa{sa{sv}}})", (objects(),)))
    elif member == "GetOrderedNetworks":
        call.return_value(GLib.Variant("(a(on))", ([(path(name), strength) for name, _, strength, _ in NETWORKS],)))
    elif member == "RegisterAgent":
        agent = (sender, values[0])
        call.return_value(None)
    elif member == "Describe":
        call.return_value(GLib.Variant("(s)", (describe(),)))
    elif member == "Set":
        if values[1] == "Powered":
            on, joined = values[2], "" if values[2] else ""
            print("on" if on else "off", flush=True)
        changed()
        call.return_value(None)
    elif member == "Connect":
        connect(NETWORKS[int(where[-1])][0], call)
    else:
        if member == "Disconnect":
            joined = ""
            print("left", flush=True)
        if member == "Forget":
            known.discard(NETWORKS[int(where[-1])][0])
        changed()
        call.return_value(None)


def serve(where, interface, methods):
    arguments = lambda types, way: "".join('<arg type="%s" direction="%s"/>' % (t, way) for t in types)  # noqa: E731
    xml = "".join('<method name="%s">%s%s</method>' % (name, arguments(takes, "in"), arguments(gives, "out")) for name, takes, gives in methods)
    node = Gio.DBusNodeInfo.new_for_xml('<node><interface name="%s">%s</interface></node>' % (interface, xml))
    bus.register_object(where, node.interfaces[0], answer, None, None)


properties = ("org.freedesktop.DBus.Properties", [("Set", ["s", "s", "v"], [])])
serve("/", "org.freedesktop.DBus.ObjectManager", [("GetManagedObjects", [], ["a{oa{sa{sv}}}"])])
serve("/net/connman/iwd", IWD + ".AgentManager", [("RegisterAgent", ["o"], [])])
serve("/phy/0", IWD + ".Station", [("GetOrderedNetworks", [], ["a(on)"]), ("Scan", [], []), ("Disconnect", [], [])])
serve("/phy", *properties)
serve("/phy/0", *properties)
for network in NETWORKS:
    serve(path(network[0]), IWD + ".Network", [("Connect", [], [])])
    serve("/known" + path(network[0]), IWD + ".KnownNetwork", [("Forget", [], [])])
    serve("/known" + path(network[0]), *properties)
serve("/org/freedesktop/network1", "org.freedesktop.network1.Manager", [("Describe", [], ["s"]), ("Reload", [], [])])
for name in (IWD, "org.freedesktop.network1"):
    Gio.bus_own_name_on_connection(bus, name, Gio.BusNameOwnerFlags.NONE, None, None)
print("there", flush=True)
loop.run()
