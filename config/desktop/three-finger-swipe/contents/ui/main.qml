// Part of github.com/wmantly/asus-zenbook-a16 (MIT).
// 3-finger touchpad swipes trigger the same actions as KWin's built-in 4-finger ones:
// up = "Cycle Overview" (desktop -> Overview -> Grid), down = "Cycle Overview Opposite".
// They fire as soon as the swipe covers `triggerAt` of KWin's normal distance, instead of
// waiting for a full-length swipe and the fingers lifting.
// The built-in 4-finger gestures can't be remapped in KWin 6.3, so they keep working too.
import QtQuick
import org.kde.kwin

Item {
    id: root
    property real triggerAt: 0.05
    property bool debug: false

    DBusCall {
        id: invoke
        service: "org.kde.kglobalaccel"
        path: "/component/kwin"
        dbusInterface: "org.kde.kglobalaccel.Component"
        method: "invokeShortcut"
    }
    // debug: a no-op bus call whose argument shows up in dbus-monitor
    DBusCall {
        id: dbg
        service: "org.freedesktop.DBus"
        path: "/org/freedesktop/DBus"
        dbusInterface: "org.freedesktop.DBus"
        method: "NameHasOwner"
    }
    function log(msg) {
        if (!root.debug) return;
        dbg.arguments = ["dbg.threefinger." + msg];
        dbg.call();
    }
    function run(name) {
        invoke.arguments = [name];
        invoke.call();
    }
    function step(h, name) {
        root.log((name === "Cycle Overview" ? "up" : "down") + ".p" + Math.round(h.progress * 1000) + ".f" + (h.fired ? 1 : 0));
        if (!h.fired && h.progress >= root.triggerAt) {
            h.fired = true;
            root.run(name);
        }
    }
    function done(h, name) {
        root.log("activated.f" + (h.fired ? 1 : 0));
        if (!h.fired)
            root.run(name);
        h.fired = false;
    }

    SwipeGestureHandler {
        id: up
        property bool fired: false
        direction: SwipeGestureHandler.Direction.Up
        fingerCount: 3
        deviceType: SwipeGestureHandler.Device.Touchpad
        onProgressChanged: root.step(up, "Cycle Overview")
        onActivated: root.done(up, "Cycle Overview")
        onCancelled: up.fired = false
    }
    SwipeGestureHandler {
        id: down
        property bool fired: false
        direction: SwipeGestureHandler.Direction.Down
        fingerCount: 3
        deviceType: SwipeGestureHandler.Device.Touchpad
        onProgressChanged: root.step(down, "Cycle Overview Opposite")
        onActivated: root.done(down, "Cycle Overview Opposite")
        onCancelled: down.fired = false
    }

    Timer { interval: 500; running: true; onTriggered: root.log("loaded") }
}
