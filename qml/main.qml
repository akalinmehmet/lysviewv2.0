// Lysview - the dashboard with the car, the setup, a browser, a game, and the place for the phone's picture.
//
// The window covers all 768 x 1024 pixels, see-through; view/shell.cpp sets the properties below. 748 x 856 of it are the app's in
// full view. view/screen.c draws the phone's picture over this page.
import QtQuick 2.0

Item {
    id: plane
    width: 768; height: 1024

    property int safeX: 0
    property int safeY: 0
    property int safeWidth: 0
    property int safeHeight: 0
    property int freeY: 0                         // on the home screen a banner of the unit covers what is above
    property int layoutState: 0                   // 3: a place on the home screen, 4: full view
    property int car: 0                           // the car's CarPlay program. -2: another one than we know, -1: out of reach, 0: not found yet, 1: there, 2: with an iPhone
    property int size: 0                          // 0: the car's own, 1: full once the iPhone is unplugged, 2: full, 3: the car's own once it is unplugged
    property int live: 0                          // 0: no, 1: the iPhone is asked, 2: its picture is there, below 0: why it ended
    property int pictureHeight: 0                 // of the iPhone's picture while it is on the screen
    signal fullScreenAsked()
    signal command(int what, int value)           // 1: picture size, value 1 full and 0 the car's own; 2: show CarPlay, 0 ends it; 3: a finger comes down on it; 7: the map behind the wheel, 0 off, 1 to 3 what it shows (kinds below); 8: everything in the car is shut now; 10 to 18: the browser (view/web.h); 20: the look, 21: the numbers behind the wheel, 1 on, 0 off; 22: the colour of the buttons; 45: what the owner chose, letter by letter; 44: 1 the video chip decodes the map behind the wheel, 0 the processor; 30: Android Auto on or off, 31: whether its picture's page is open, 32 to 36: Android.qml, 37: a button beside the knob, 60 to 63: a finger on its picture (auto/link.h)
    property int webState: 0                      // the browser's, see Browser.qml
    property int webProgress: 0
    property int webTyping: 0
    property string webUrl: ""
    property string webTitle: ""
    property int display: 0                       // behind the wheel: 2 the map, 3 the numbers, 4 CarPlay's own picture; -1 no other screen
    property int map: 0                           // the iPhone's map behind the wheel: 0 off, 1 waits for the iPhone, 2 it has to be connected again, 3 it is asked, 4 it sends none, 5 there; below 0: why not (MAP_ in view/unit.h)
    property int chip: 0                          // 1: the car's video chip decodes that map, as it does CarPlay's own picture; 0: the processor does
    property int kind: 0                          // what it shows, see kinds
    property var kinds: ["Map and next turn", "Map only", "Next turn only"]
    property int android: 0                       // Android Auto's program: 0 off, 1 on, 2 it ends, -1 it has ended by itself; the others: Android.qml
    property int androidStage: 0                  // 6: Android Auto runs on the phone
    property int androidPicture: 0                // 1: the phone sends its picture
    property bool androidShown: false             // it is on the screen
    property int androidBad: 0
    property int androidMap: 0
    property int androidFps: 30
    property int androidSize: 100
    property string androidHead: ""
    property string androidDetail: ""
    property string androidName: ""
    property string carSays: ""                   // see Car.qml
    property int look: 0                          // 0 as the car has it, 1 light, 2 dark
    property int picture: 0                       // 1: the owner's own picture of the car is in the app's data, from a USB stick (view/start.c)
    property int accent: 0                        // the colour of the buttons, see Theme.qml
    property int gauge: 0                         // 1: miles and mpg are wanted behind the wheel while there is no map (view/gauge.c)
    property int mirror: 0                        // CarPlay's own picture behind the wheel: 0 off, 1 whole, 2 its upper part, 3 its lower part, 4 close up (view/mirror.c)
    property int granted: 0                       // these three: see Online.qml
    property string at: ""
    property string kept: ""
    property string chosen: ""                    // the owner's choices, view/online.c keeps them: the apps in the bar in their order | weather | fuel | welcome, 0: not wanted
    property var choices: chosen.split("|")
    property var apps: chosen === "" ? Object.keys(all) : choices[0].split(",").filter(function (a) { return all[a] !== undefined })
    property var all: ({ wheel: ["Wheel map", "turn"], android: ["Android", "phone"], web: ["Browser", "web"], news: ["News", "news"], wiki: ["Wikipedia", "wiki"], game: ["Lights off", "game"] })
    function wants(which) { return choices[which] !== "0" }          // 1 weather, 2 fuel, 3 the welcome
    function choose(which, value) {
        var c = [apps.join(","), wants(1) ? 1 : 0, wants(2) ? 1 : 0, wants(3) ? 1 : 0]
        c[which] = value
        var s = c.join("|")
        command(45, 0); for (var i = 0; i < s.length; i++) command(45, s.charCodeAt(i)); command(45, -1)
        chosen = s
    }
    function flip(app) { choose(0, (apps.indexOf(app) < 0 ? apps.concat(app) : apps.filter(function (a) { return a !== app })).join(",")) }
    property int tab: 0                           // of the settings: 0 look, 1 home, 2 the phone, 3 behind the wheel (the page "wheel"), 4 the car
    property var tabs: ["Look", "Home", "Phones", "Wheel", "Car"]
    function openTab(which) { if (which === 3) page = "wheel"; else { tab = which; page = "setup" } }
    property int pace: 220                        // ms that a page takes to come
    Theme { id: theme; accent: plane.accent < accents.length ? plane.accent : 0; day: plane.look === 1 || plane.look === 0 && carPage.day }

    Online {
        id: online
        objectName: "online"
        granted: plane.granted; at: plane.at
        awake: plane.full && !plane.showing && !plane.androidShown && (plane.page === "home" || plane.page === "weather" || plane.page === "fuel" || plane.page === "town")
        page: plane.page
        onCommand: plane.command(what, value)
    }
    onKeptChanged: online.kept = kept
    property string townFor: "home"               // the page that asked for a town

    property bool large: size === 1 || size === 2 // what is wanted
    property bool full: layoutState === 4
    property bool showing: full && live === 2
    property date now: new Date()
    Timer { interval: 2000; repeat: true; triggeredOnStart: true; running: true; onTriggered: plane.now = new Date() }

    property string page: "home"                  // what full view shows: "home" the dashboard, "setup", "game", "web", "wheel", "car", "android" Android Auto's settings, "aa" its picture
    onPageChanged: {
        if (page !== "web") browser.close()
        if (!greeting.running) come.restart()
        if (mirrors !== (page === "aa")) { mirrors = !mirrors; if (mirrors) fresh = false; command(31, mirrors ? 1 : 0) }
    }
    property bool mirrors: false
    property bool fresh: false                    // an Android phone has connected, and its picture was not shown yet
    function offer() { if (fresh && full && !showing && (page === "home" || page === "android")) page = "aa" }
    onAndroidStageChanged: { fresh = androidStage === 6; offer(); if (androidStage !== 6 && page === "aa") page = "android" }
    onAndroidPictureChanged: if (!androidPicture && page === "aa") page = "android"      // left in the phone's own menu
    onShowingChanged: if (showing) page = "home"
    function go(site) { page = "web"; browser.open(site) }
    onFullChanged: if (!full) { page = "home"; command(2, 0) } else if (!greeted) { greeted = true; if (wants(3)) greeting.restart(); offer() } else offer()      // so the app always opens on its dashboard

    property bool greeted: false                  // once for each start: the headlamps come on, then the car, then the rest
    SequentialAnimation {
        id: greeting
        ScriptAction { script: { lamps.opacity = 0; vehicle.opacity = 0; wall.opacity = 0; pages.opacity = 0 } }
        NumberAnimation { target: lamps; property: "opacity"; to: 1; duration: plane.pace * 3; easing.type: Easing.InQuad }
        ParallelAnimation {
            NumberAnimation { targets: [vehicle, wall]; property: "opacity"; to: 1; duration: plane.pace * 4; easing.type: Easing.OutQuad }
            SequentialAnimation { PauseAnimation { duration: plane.pace * 2 } NumberAnimation { target: pages; property: "opacity"; to: 1; duration: plane.pace * 2 } }
        }
        NumberAnimation { target: lamps; property: "opacity"; to: 0; duration: plane.pace * 3 }
    }
    NumberAnimation { id: come; target: pages; property: "opacity"; from: 0; to: 1; duration: plane.pace }

    // a door, the boot, a tyre or the fuel: told on top of every page for some seconds, and whenever it changes
    property string alarm: carPage.alarm
    onAlarmChanged: if (alarm !== "") away.restart(); else away.stop()
    property int told: 9000                       // ms
    Timer { id: away; interval: plane.told }

    property string why: live === -1 ? "The car's CarPlay picture was not found." : live === -2 ? "The car's CarPlay program did not answer."
                       : live === -3 ? "The iPhone sent no picture." : live === -4 ? "The car has no second video decoder free." : ""
    property string note: {                       // what the CarPlay tile has no room for
        if (car === -2) return "This car has another CarPlay program. Nothing was changed."
        if (car === -1) return "The car's CarPlay program is out of reach. Nothing was changed."
        if (live === 1) return "Asking the iPhone for its picture."
        if (live < 0) return why
        if (car === 1 && waiting) return "Connect the iPhone. CarPlay opens here by itself."
        return car === 2 && size !== 2 && size !== 3 ? "Opens small for now. For full view, unplug the iPhone and connect it again." : ""
    }
    property string carplay: car < 0 ? "Not available" : live === 1 ? "Tap to stop" : live < 0 ? "Tap to try again" : car === 0 ? "One moment" : car === 2 ? "iPhone connected" : waiting ? "Waiting for iPhone" : "Connect iPhone"
    property bool waiting: false                  // CarPlay was tapped before the iPhone was there
    onCarChanged: if (car !== 1) waiting = false

    property string next: {
        if (car < 0) return "Nothing was changed. CarPlay goes on as the car has it."
        if (live < 0) return "If it stays like this, unplug the iPhone and connect it again."
        if (size === 1) return "Leave Lysview open, unplug the iPhone and connect it again. Then it has the full size."
        if (size === 3) return "Leave Lysview open, unplug the iPhone and connect it again. Then it has the car's own size."
        if (size === 2) return "Use CarPlay only in Lysview now. The car's own CarPlay view can stay black until you choose the car's size and connect the iPhone again."
        return "Full size is remembered and set each time Lysview starts, until you choose the car's size."
    }

    Rectangle {
        id: box
        objectName: "box"
        visible: plane.safeWidth > 0
        x: plane.safeX; y: plane.freeY
        width: plane.safeWidth; height: plane.safeY + plane.safeHeight - plane.freeY
        clip: true
        color: theme.surface

        Item {
            anchors.fill: parent
            visible: !plane.showing && !plane.androidShown
            Image { id: wall; x: vehicle.side ? 0 : -166; y: vehicle.side ? -76 : 0; visible: plane.full && vehicle.visible; source: "wall" + theme.end }
            Item {                                      // the car
                id: vehicle
                objectName: "vehicle"
                property bool side: plane.page === "car"
                visible: !plane.full || plane.page === "home" || side
                Behavior on x { enabled: plane.full; NumberAnimation { duration: plane.pace * 1.5; easing.type: Easing.OutCubic } }
                Behavior on y { enabled: plane.full; NumberAnimation { duration: plane.pace * 1.5; easing.type: Easing.OutCubic } }
                x: !plane.full ? 352 : side ? 242 : 54; y: !plane.full ? 0 : side ? 75 : 128
                width: !plane.full ? 396 : side ? 595 : 640; height: width * 450 / 640
                Image { anchors.fill: parent; visible: own.status !== Image.Ready; source: "car" + theme.end }
                Image { id: own; objectName: "own"; anchors.fill: parent; cache: false; source: plane.picture ? "../../data/car" + theme.end : "" }
            }

            Image { id: lamps; objectName: "lamps"; anchors.fill: vehicle; visible: vehicle.visible && opacity > 0; opacity: 0; source: "lamps.png" }

            Item {
            id: pages
            objectName: "pages"
            anchors.fill: parent
            Text { objectName: "clock"; x: 36; y: 26; visible: !plane.full || plane.page === "home"; text: Qt.formatTime(plane.now, "hh:mm"); color: theme.text; font.pixelSize: plane.full ? 40 : 64 }
            Row {                                       // how the car stands
                objectName: "status"
                anchors.horizontalCenter: parent.horizontalCenter; y: 36; spacing: 10
                visible: plane.full && plane.page === "home"
                Rectangle { width: 10; height: 10; radius: 5; visible: carPage.known; color: carPage.wrong ? theme.warn : theme.good; anchors.verticalCenter: parent.verticalCenter }
                Text { objectName: "date"; text: carPage.summary || Qt.formatDate(plane.now, "dddd d MMMM"); color: theme.text2; font.pixelSize: 24 }
            }
            Round { objectName: "setupKey"; x: parent.width - 21 - width; y: 15; bare: true; visible: plane.full && plane.page === "home"; name: "Settings"; picture: "setup"; onTapped: plane.openTab(plane.tab) }
            Round { objectName: "back"; x: 14; y: 14; bare: true; visible: plane.full && plane.page !== "home" && plane.page !== "web"; name: "Dashboard"; picture: "back"; onTapped: plane.page = plane.page === "town" ? plane.townFor : "home" }
            Text {
                objectName: "heading"
                x: 92; y: 32; visible: plane.full && text !== ""
                text: ({ "setup": "Settings", "wheel": "Settings", "android": "Android Auto", "aa": "Android Auto", "game": "Lights off", "weather": "Weather", "fuel": "Fuel prices", "town": "Your town" })[plane.page] || ""
                color: theme.text; font.pixelSize: 30
            }
            Text { objectName: "dateSmall"; x: parent.width - width - 36; y: 38; visible: plane.full && plane.page !== "home" && plane.page !== "web"; text: Qt.formatTime(plane.now, "hh:mm"); color: theme.text2; font.pixelSize: 24 }

            Item {
                id: board
                anchors.fill: parent
                visible: plane.full && plane.page === "home"
                Repeater {
                    model: [["weather", online.weather ? online.sky[0] : "partly", online.weather ? online.degrees + "  " + online.sky[1] : "Weather"],
                            ["fuel", "pump", online.near.length ? online.near[0][2].toFixed(1) + "p" : "Fuel"]]
                    Rectangle {
                        objectName: modelData[0] + "Tile"
                        visible: plane.wants(index + 1)
                        x: index ? parent.width - width - 24 : 24; y: 92; width: words.width + 88; height: 60; radius: 30
                        color: wordsPress.pressed ? theme.line : theme.card
                        Image { x: 16; anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40; source: modelData[1] + theme.end }
                        Text { id: words; x: 66; anchors.verticalCenter: parent.verticalCenter; text: modelData[2]; color: theme.text; font.pixelSize: 24 }
                        MouseArea { id: wordsPress; anchors.fill: parent; anchors.margins: -8; onClicked: plane.page = modelData[0] }
                    }
                }
                Text {
                    objectName: "note"
                    x: 54; width: parent.width - 108; y: 542 - height; visible: text !== ""
                    horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; text: plane.note; color: theme.text; font.pixelSize: 24
                }
                Rectangle {
                    objectName: "carplayTile"
                    property string detail: plane.carplay
                    x: 24; y: 556; width: 344; height: 140; radius: 34
                    opacity: enabled ? 1 : 0.5
                    enabled: plane.car > 0
                    color: theme.main
                    Rectangle { anchors.fill: parent; radius: 34; visible: carplayPress.pressed; color: theme.mainDown }
                    Text { x: 30; y: 28; text: "CarPlay"; color: theme.mainText; font.pixelSize: 38; font.weight: Font.DemiBold }
                    Text { x: 30; y: 80; text: parent.detail; color: theme.mainText2; font.pixelSize: 23 }
                    Rectangle { x: 262; y: 42; width: 56; height: 56; radius: 28; color: theme.mainText; Image { anchors.centerIn: parent; width: 28; height: 28; source: "forward" + theme.end } }
                    MouseArea {
                        id: carplayPress
                        anchors.fill: parent
                        onClicked: {
                            if (plane.live === 1) { plane.command(2, 0); return }
                            if (!plane.large) plane.command(1, 1)
                            plane.waiting = plane.car === 1
                            plane.command(2, 1)
                        }
                    }
                }
                Rectangle {
                    objectName: "carTile"
                    x: 380; y: 556; width: 344; height: 140; radius: 34
                    color: theme.card                            // plain: on the unit this tile was white with `carPress.pressed ? :` and a property of its own here
                    Rectangle { anchors.fill: parent; radius: 34; visible: carPress.pressed; color: theme.line }
                    Text { id: miles; objectName: "miles"; x: 30; anchors.verticalCenter: parent.verticalCenter; visible: carPage.reach > 0; text: carPage.reach; color: theme.text; font.pixelSize: carPage.reach > 999 ? 60 : 80; font.weight: Font.Light }
                    Text { x: miles.x + miles.width + 12; y: 36; visible: carPage.reach > 0; text: carPage.far; color: theme.text; font.pixelSize: 28 }
                    Text { x: miles.x + miles.width + 12; y: 72; visible: carPage.reach > 0; text: "to empty"; color: theme.text2; font.pixelSize: 23 }
                    Text { x: 30; y: 32; visible: carPage.reach <= 0; text: "The car"; color: theme.text; font.pixelSize: 34 }
                    Text { x: 30; y: 80; visible: carPage.reach <= 0; text: carPage.there ? "Doors and tyres" : "No word yet"; color: theme.text2; font.pixelSize: 23 }
                    Image { x: 296; y: 57; width: 26; height: 26; opacity: .6; source: "forward" + theme.end }
                    MouseArea { id: carPress; anchors.fill: parent; onClicked: plane.page = "car" }
                }
                Rectangle {
                    objectName: "bar_"
                    x: 24; y: 708; width: 700; height: 124; radius: 34; color: theme.card; visible: plane.apps.length > 0
                    Repeater {
                        model: plane.apps
                        Item {
                            objectName: modelData + "Tile"
                            property real room: 684 / plane.apps.length
                            x: 8 + index * room; y: 8; width: room; height: 108
                            Rectangle { anchors.fill: parent; radius: 26; visible: appPress.pressed; color: theme.line }
                            Image { anchors.horizontalCenter: parent.horizontalCenter; y: 18; width: 42; height: 42; source: plane.all[modelData][1] + theme.end }
                            Rectangle { x: parent.width / 2 + 23; y: 16; width: 10; height: 10; radius: 5; color: theme.good; visible: modelData === "wheel" && (plane.map > 0 || plane.mirror > 0) || modelData === "android" && plane.androidStage === 6 }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; y: 72; text: plane.all[modelData][0]; color: theme.text2; font.pixelSize: 19 }
                            MouseArea {
                                id: appPress
                                anchors.fill: parent
                                onClicked: if (modelData === "news") plane.go("https://www.bbc.co.uk/news"); else if (modelData === "wiki") plane.go("https://en.m.wikipedia.org/wiki/Main_Page"); else if (modelData === "android") { if (!plane.android || plane.android < 0) plane.command(30, 1); plane.page = plane.androidStage === 6 ? "aa" : "android" } else plane.page = modelData
                            }
                        }
                    }
                }
            }
            Row {                                       // the parts of the settings
                objectName: "tabs"
                x: 24; y: 104; spacing: 8; visible: plane.full && (plane.page === "setup" || plane.page === "wheel")
                property int now: plane.page === "wheel" ? 3 : plane.tab
                Repeater {
                    model: plane.tabs
                    Item {
                        objectName: "tab" + index
                        property string label: modelData
                        width: 133.6; height: 64
                        Rectangle { anchors.fill: parent; radius: 32; visible: parent.parent.now !== index; color: theme.card }
                        Rectangle { anchors.fill: parent; radius: 32; visible: parent.parent.now === index; color: theme.main }
                        Rectangle { anchors.fill: parent; radius: 32; visible: tabPress.pressed; color: theme.line }
                        Text { anchors.centerIn: parent; text: modelData; color: parent.parent.now === index ? theme.mainText : theme.text; font.pixelSize: 24 }
                        MouseArea { id: tabPress; anchors.fill: parent; anchors.margins: -4; onClicked: plane.openTab(index) }
                    }
                }
            }
            Panel {
                y: 190; visible: plane.full && plane.page === "setup" && plane.tab === 0
                Choice { objectName: "look"; name: "Appearance"; options: ["Like the car", "Light", "Dark"]; current: plane.look; onPicked: plane.command(20, which) }
                Item {
                    objectName: "accent"
                    width: parent.width; height: 152
                    Text { y: 11; text: "Button colour"; color: theme.text; font.pixelSize: 26 }
                    Row {
                        y: 52
                        Repeater {
                            model: theme.accents
                            Item {
                                objectName: "accent" + index
                                width: 128; height: 100
                                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 60; height: 60; radius: 30; color: "transparent"; border.width: 3; border.color: theme.accent === index ? theme.text : "transparent" }
                                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 7; width: 46; height: 46; radius: 23; color: modelData[theme.day ? 1 : 2] }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; y: 65; text: modelData[0]; color: theme.accent === index ? theme.text : theme.text2; font.pixelSize: 20 }
                                MouseArea { anchors.fill: parent; onClicked: plane.command(22, index) }
                            }
                        }
                    }
                    Rectangle { y: parent.height; width: parent.width; height: 1; color: theme.line; opacity: .6 }
                }
                Toggle { objectName: "welcome"; name: "Welcome"; last: true; detail: "The headlamps come on when the app opens"; on: plane.wants(3); onTapped: plane.choose(3, on ? 0 : 1) }
            }
            Panel {
                y: 190; visible: plane.full && plane.page === "setup" && plane.tab === 1
                Toggle { objectName: "wantWeather"; name: "Weather"; detail: "Above the car"; on: plane.wants(1); onTapped: plane.choose(1, on ? 0 : 1) }
                Toggle { objectName: "wantFuel"; name: "Fuel prices"; detail: "Above the car"; on: plane.wants(2); onTapped: plane.choose(2, on ? 0 : 1) }
                Item {
                    objectName: "shortcuts"
                    width: parent.width; height: 336
                    Text { y: 11; text: "Shortcuts"; color: theme.text; font.pixelSize: 26 }
                    Grid {
                        y: 56; columns: 3; spacing: 10
                        Repeater {
                            model: Object.keys(plane.all)
                            Item {
                                objectName: "pick" + modelData
                                property int at: plane.apps.indexOf(modelData)
                                width: (640 - 20) / 3; height: 128
                                Rectangle { anchors.fill: parent; radius: 26; color: theme.card }
                                Rectangle { anchors.fill: parent; radius: 26; color: "transparent"; border.width: 3; border.color: theme.text; visible: parent.at >= 0 }
                                Image { anchors.horizontalCenter: parent.horizontalCenter; y: 24; width: 42; height: 42; opacity: parent.at < 0 ? .45 : 1; source: plane.all[modelData][1] + theme.end }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; y: 80; text: plane.all[modelData][0]; color: parent.at < 0 ? theme.text2 : theme.text; font.pixelSize: 22 }
                                Text { x: parent.width - width - 18; y: 14; visible: parent.at >= 0; text: parent.at + 1; color: theme.text; font.pixelSize: 22 }
                                MouseArea { anchors.fill: parent; onClicked: plane.flip(modelData) }
                            }
                        }
                    }
                }
            }
            Text {
                objectName: "homeNote"
                x: 40; y: 742; width: parent.width - 80; visible: plane.full && plane.page === "setup" && plane.tab === 1
                color: theme.text2; font.pixelSize: 24; wrapMode: Text.WordWrap
                text: "The numbers are the order on the home page. To move one to the end, turn it off and on again."
            }
            Panel {
                y: 190; visible: plane.full && plane.page === "setup" && plane.tab === 2
                Choice {
                    objectName: "resize"
                    name: "Picture size"; options: ["Full view", "The car's size"]; current: plane.large ? 0 : 1
                    enabled: plane.car > 0 && plane.live !== 1; onPicked: if (which !== current) plane.command(1, which ? 0 : 1)
                }
                Stop {
                    id: sizeStop
                    objectName: "sizeStop"
                    name: "Now"; reached: plane.size === 2
                    detail: plane.car === -2 ? "This car has another CarPlay program."
                          : plane.car === -1 ? "The car's CarPlay program is out of reach."
                          : plane.size === 2 ? "Full view" : plane.size === 1 ? "Full view after the iPhone is unplugged"
                          : plane.size === 3 ? "Full view until the iPhone is unplugged" : "Small, as the car sets it"
                }
                Stop { objectName: "phoneStop"; name: "iPhone"; reached: plane.car === 2; detail: plane.car === 2 ? "Connected with CarPlay" : "Not connected" }
                Stop {
                    objectName: "liveStop"
                    name: "Live CarPlay"; last: false
                    detail: plane.live === 1 ? "Asking the iPhone for its picture" : plane.live < 0 ? plane.why : plane.car === 2 ? "Ready" : "Needs the iPhone"
                }
                Stop {
                    objectName: "androidStop"; last: true
                    name: "Android Auto"; reached: plane.androidStage === 6
                    detail: plane.androidStage === 6 ? "Connected" : plane.android > 0 ? "On" : "Off"
                    action: "Open"; onTapped: plane.page = "android"
                }
            }
            Panel {
                y: 190; visible: plane.full && plane.page === "setup" && plane.tab === 4
                Stop {
                    objectName: "learn"
                    name: "Doors, windows and tyres"; detail: !carPage.there ? "No word from the car yet" : carPage.known ? "Known. Wrong? Shut all, set again." : "Shut everything first, then set it."
                    action: carPage.there ? carPage.known ? "Set again" : "Set" : ""; onTapped: plane.command(8, 1)
                }
                Stop { objectName: "townStop"; name: "Your town"; detail: online.part[4] || "Not chosen. For weather and fuel."; action: online.part[4] ? "Change" : "Choose"; onTapped: { plane.townFor = "setup"; plane.page = "town" } }
                Stop { objectName: "pictureStop"; name: "Picture of the car"; last: true; reached: plane.picture > 0; detail: plane.picture ? "Your own" : "The app's. Your own comes from a USB stick." }
            }
            Panel {
                y: 190
                visible: plane.full && plane.page === "wheel"
                Toggle {
                    objectName: "map"
                    name: "iPhone's map"; on: plane.map > 0; onTapped: plane.command(7, on ? 0 : plane.kind + 1)
                    reached: plane.map === 5
                    detail: plane.map === 5 ? (plane.display === -1 ? "No other screen was found." : "On")
                          : ["Off", "On. Connect the iPhone.", "Unplug the iPhone and connect it again.", "Asking the iPhone for its map.", "The iPhone sends no map."][plane.map]
                          || ["The iPhone did not connect with it.", "The car's CarPlay program is out of reach.", "This car has another CarPlay program.", "The car has no second video decoder free."][-1 - plane.map]
                }
                Choice { objectName: "part"; visible: !plane.mirror; name: "It shows"; options: ["Map and turn", "Map", "Next turn"]; current: plane.kind; enabled: plane.map > 0; onPicked: if (which !== current) plane.command(7, which + 1) }
                Choice {
                    objectName: "chip"; visible: !plane.mirror
                    name: "Decoded by"; options: ["Processor", "Video chip"]; current: plane.chip
                    detail: "Used from the next connection on"
                    onPicked: if (which !== current) plane.command(44, which)
                }
                Toggle {
                    objectName: "mirror"
                    name: "Mirror CarPlay"; on: plane.mirror > 0; reached: plane.display === 4; onTapped: plane.command(23, on ? 0 : 1)
                    detail: !plane.mirror ? "For TomTom and other apps without a wheel map" : plane.display === 4 ? "On" : plane.display === -1 ? "No other screen was found." : "On, while CarPlay is open in full view"
                }
                Choice { objectName: "view"; visible: plane.mirror > 0; name: "It shows"; detail: "of the middle screen"; options: ["All", "Upper", "Lower", "Close-up"]; current: plane.mirror - 1; onPicked: if (which !== current) plane.command(23, which + 1) }
                Toggle {
                    objectName: "gauge"
                    name: "Miles and mpg"; last: true; on: plane.gauge > 0; reached: plane.display === 3; onTapped: plane.command(21, on ? 0 : 1)
                    detail: !plane.gauge ? "While there is no iPhone map" : plane.display === 3 ? "On, with warnings" : plane.androidMap && plane.androidPicture ? "On. Android Auto's map has the place now." : plane.display === -1 ? "No other screen was found." : plane.map === 5 ? "On. The map has the place now." : "On. Waiting for the car's numbers."
                }
            }
            Text {
                objectName: "wheelNote"
                x: 40; width: parent.width - 80; visible: plane.full && plane.page === "wheel"
                y: plane.mirror ? 622 : 746
                color: theme.text2; font.pixelSize: 24; wrapMode: Text.WordWrap
                text: "Work in progress. It may stutter, freeze or stop CarPlay. If it does, turn it off. Show the car's own map behind the wheel first: this takes its place."
            }
            Weather { objectName: "weatherPage"; anchors.fill: parent; visible: plane.full && plane.page === "weather"; onPlaceAsked: { plane.townFor = "weather"; plane.page = "town" } }
            Fuel { objectName: "fuelPage"; anchors.fill: parent; visible: plane.full && plane.page === "fuel"; onPlaceAsked: { plane.townFor = "fuel"; plane.page = "town" } }
            Town { objectName: "townPage"; anchors.fill: parent; visible: plane.full && plane.page === "town"; onDone: plane.page = plane.townFor }
            Car {
                id: carPage
                objectName: "carPage"
                anchors.fill: parent
                visible: plane.full && plane.page === "car"
                says: plane.carSays
                onLearn: plane.command(8, 1)
            }
            Android {
                id: androidPage
                objectName: "androidPage"
                anchors.fill: parent
                visible: plane.full && (plane.page === "android" || plane.page === "aa")
                state_: plane.android; stage: plane.androidStage; bad: plane.androidBad; map: plane.androidMap; fps: plane.androidFps; size: plane.androidSize
                head: plane.androidHead; detail: plane.androidDetail; phone: plane.androidName; asked: plane.page === "aa"
                onCommand: plane.command(what, value)
                onShowAsked: plane.page = "aa"
            }
            Text {
                objectName: "score"
                x: 36; y: 112; width: parent.width - 72; visible: plane.full && plane.page === "game"
                color: theme.text2; font.pixelSize: 24
                text: game.won ? "All off after " + game.moves + " taps." : "A tap also turns the lights next to it. Taps: " + game.moves
            }
            Lights {
                id: game
                objectName: "game"
                x: 24; y: 166; width: parent.width - 48; height: 550
                visible: plane.full && plane.page === "game"
            }
            Browser {
                id: browser
                objectName: "browser"
                anchors.fill: parent
                visible: plane.full && plane.page === "web"
                state_: plane.webState; progress: plane.webProgress; typing: plane.webTyping === 1; url: plane.webUrl; title: plane.webTitle
                onCommand: plane.command(what, value)
                onLeaveAsked: plane.page = "home"
            }
            Text {
                x: 40; y: 116; width: 330; visible: !plane.full
                color: theme.text2; font.pixelSize: 28; wrapMode: Text.WordWrap
                text: plane.car === 2 ? "The iPhone is connected." : plane.car < 0 ? "This car's CarPlay cannot be used." : plane.androidStage === 6 ? "Android Auto is connected." : "Connect the iPhone for CarPlay."
            }
            Text {
                objectName: "next"
                x: 40; width: parent.width - 80; visible: plane.full && plane.page === "setup" && plane.tab === 2
                anchors.bottom: parent.bottom; anchors.bottomMargin: 40
                color: theme.text2; font.pixelSize: 24; wrapMode: Text.WordWrap
                text: plane.next
            }
            Row {
                id: keys
                x: 24; spacing: 12
                anchors.bottom: parent.bottom; anchors.bottomMargin: 24
                Key { objectName: "newGame"; visible: plane.full && plane.page === "game"; width: box.width - 48; label: "New game"; strong: game.won; onTapped: game.begin() }
                Key { objectName: "open"; visible: !plane.full; width: box.width - 48; label: "Open full view"; strong: true; onTapped: plane.fullScreenAsked() }
            }
            }

            Rectangle {
                objectName: "alarm"
                property string text: plane.alarm
                x: 24; y: 14; width: parent.width - 48; height: 76; radius: 34
                visible: plane.full && away.running && plane.alarm !== "" && plane.page !== "car"
                color: theme.main
                Rectangle { x: 30; y: 30; width: 16; height: 16; radius: 8; color: plane.alarm === "" ? theme.good : theme.day ? "#ffb454" : "#b86200" }
                Text { x: 64; anchors.verticalCenter: parent.verticalCenter; text: plane.alarm; color: theme.mainText; font.pixelSize: 28 }
                Image { x: parent.width - 52; y: 25; width: 26; height: 26; source: "forward" + (theme.day ? ".png" : "-day.png") }
                MouseArea { anchors.fill: parent; onClicked: { away.stop(); plane.page = "car" } }
            }
        }

        Text {
            objectName: "again"
            x: 40; width: parent.width - 80
            anchors.bottom: parent.bottom; anchors.bottomMargin: 36
            visible: plane.showing && plane.large && plane.pictureHeight > 0 && plane.pictureHeight < 600
            color: theme.text2; font.pixelSize: 24; wrapMode: Text.WordWrap
            text: "Unplug the iPhone and connect it again for the full size."
        }
        MouseArea { objectName: "touch"; anchors.fill: parent; enabled: plane.showing; onPressed: plane.command(3, 1) }
        MultiPointTouchArea {                           // on Android Auto's picture. The unit's Qt gives fingers or a mouse; this takes both
            objectName: "fingers"
            property var ids: []                        // which finger is which: the phone wants small numbers
            anchors.fill: parent; enabled: plane.androidShown; visible: enabled
            function tell(kind, points) {
                for (var i = 0; i < points.length; i++) {
                    var p = points[i], n = ids.indexOf(p.pointId)
                    if (n < 0) { if (kind !== 0) continue; n = ids.indexOf(null); if (n < 0) n = ids.length; ids[n] = p.pointId }
                    if (kind === 1) ids[n] = null
                    if (n < 10) plane.command(60 + kind, n << 26 | at(p.x, width) << 13 | at(p.y, height))
                }
                if (kind === 2) plane.command(63, 0)
            }
            function at(v, most) { return Math.max(0, Math.min(8191, Math.round(v * 8191 / most))) }
            onEnabledChanged: ids = []
            onPressed: tell(0, touchPoints)
            onUpdated: tell(2, touchPoints)
            onReleased: tell(1, touchPoints)
            onCanceled: tell(1, touchPoints)
        }
        Item {                                          // the buttons beside the knob
            focus: plane.page !== "web" && plane.androidStage === 6
            Keys.onPressed: { var n = ({ 0x01000080: 1, 0x01000085: 1, 0x01000086: 1, 0x01000083: 2, 0x01000082: 3 })[event.key]; if (n && !event.isAutoRepeat) { plane.command(37, n); event.accepted = true } }
        }
    }
}
