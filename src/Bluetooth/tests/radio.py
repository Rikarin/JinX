#!/usr/bin/env python3
"""BlueZ, as far as the Bluetooth service asks it, for tests of what shows it: a keyboard
and headphones that are paired, one with a nearly empty battery, and two that are near, of
which the keyboard has to be typed on and the telephone shows a number."""
import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

BLUEZ, RADIO = "org.bluez", "/org/bluez/hci0"
PROPERTIES = "org.freedesktop.DBus.Properties"
radio = {"Powered": False, "Discoverable": False, "Discovering": False, "Alias": "harbor"}
devices = {}
agent = None
bus = Gio.bus_get_sync(Gio.BusType.SYSTEM)


def device(at, name, icon, paired, battery=None):
    devices["%s/dev_%d" % (RADIO, at)] = {
        "Address": "AA:BB:CC:DD:EE:0%d" % at, "Alias": name, "Name": name, "Icon": icon, "Paired": paired, "Trusted": paired, "Connected": False, "battery": battery,
    }


device(1, "Keyboard", "input-keyboard", True, 80)
device(2, "Headphones", "audio-headphones", True, 8)
device(3, "Travel Keyboard", "input-keyboard", False, 60)
device(4, "Ada’s Phone", "phone", False)


def wrapped(its):
    kinds = {bool: "b", str: "s", int: "y"}
    return {name: GLib.Variant(kinds[type(value)], value) for name, value in its.items() if name != "battery"}


def objects():
    made = {RADIO: {BLUEZ + ".Adapter1": wrapped(radio)}}
    for where, its in devices.items():
        if its["Paired"] or radio["Discovering"]:
            made[where] = {BLUEZ + ".Device1": wrapped(its)}
            if its["Connected"] and its["battery"] is not None:
                made[where][BLUEZ + ".Battery1"] = {"Percentage": GLib.Variant("y", its["battery"])}
    return made


def changed():
    bus.emit_signal(None, RADIO, PROPERTIES, "PropertiesChanged", GLib.Variant("(sa{sv}as)", (BLUEZ + ".Adapter1", {}, [])))


def pair(where, call):
    its = devices[where]
    typed = its["Icon"] == "input-keyboard"

    def done():
        its["Paired"] = True
        print("paired " + its["Name"], flush=True)
        changed()
        call.return_value(None)
        return False

    def said(_, result):
        try:
            bus.call_finish(result)
        except GLib.Error:
            call.return_dbus_error(BLUEZ + ".Error.AuthenticationRejected", "")
            return
        if typed:
            # Whoever has the keyboard types for a moment.
            GLib.timeout_add(3000, done)
        else:
            done()

    question = ("DisplayPasskey", GLib.Variant("(ouq)", (where, 42137, 0))) if typed else ("RequestConfirmation", GLib.Variant("(ou)", (where, 260418)))
    bus.call(agent[0], agent[1], BLUEZ + ".Agent1", *question, None, Gio.DBusCallFlags.NONE, 60000, None, said)


def answer(_connection, sender, where, _interface, member, given, call):
    global agent
    values = given.unpack()
    if member == "GetManagedObjects":
        call.return_value(GLib.Variant("(a{oa{sa{sv}}})", (objects(),)))
        return
    if member == "Pair":
        pair(where, call)
        return
    if member == "RegisterAgent":
        agent = (sender, values[0])
    elif member == "Set":
        (radio if where == RADIO else devices[where])[values[1]] = values[2]
        if values[1] == "Powered":
            print("on" if values[2] else "off", flush=True)
            for its in devices.values():
                its["Connected"] = False
    elif member in ("StartDiscovery", "StopDiscovery"):
        radio["Discovering"] = member == "StartDiscovery"
    elif member in ("Connect", "Disconnect"):
        devices[where]["Connected"] = member == "Connect"
        print("%s %s" % ("connected" if member == "Connect" else "left", devices[where]["Name"]), flush=True)
    elif member == "RemoveDevice":
        devices[values[0]]["Paired"] = False
    if member not in ("RegisterAgent", "RequestDefaultAgent"):
        changed()
    call.return_value(None)


def serve(where, interface, methods):
    arguments = lambda types, way: "".join('<arg type="%s" direction="%s"/>' % (t, way) for t in types)  # noqa: E731
    xml = "".join('<method name="%s">%s%s</method>' % (name, arguments(takes, "in"), arguments(gives, "out")) for name, takes, gives in methods)
    node = Gio.DBusNodeInfo.new_for_xml('<node><interface name="%s">%s</interface></node>' % (interface, xml))
    bus.register_object(where, node.interfaces[0], answer, None, None)


serve("/", "org.freedesktop.DBus.ObjectManager", [("GetManagedObjects", [], ["a{oa{sa{sv}}}"])])
serve("/org/bluez", BLUEZ + ".AgentManager1", [("RegisterAgent", ["o", "s"], []), ("RequestDefaultAgent", ["o"], [])])
serve(RADIO, BLUEZ + ".Adapter1", [("StartDiscovery", [], []), ("StopDiscovery", [], []), ("RemoveDevice", ["o"], [])])
serve(RADIO, PROPERTIES, [("Set", ["s", "s", "v"], [])])
for one in devices:
    serve(one, BLUEZ + ".Device1", [("Pair", [], []), ("CancelPairing", [], []), ("Connect", [], []), ("Disconnect", [], [])])
    serve(one, PROPERTIES, [("Set", ["s", "s", "v"], [])])
Gio.bus_own_name_on_connection(bus, BLUEZ, Gio.BusNameOwnerFlags.NONE, None, None)
print("there", flush=True)
GLib.MainLoop().run()
