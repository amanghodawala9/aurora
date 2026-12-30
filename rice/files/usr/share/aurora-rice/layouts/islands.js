// Widgets as separate pills on an invisible top bar, plus a floating dock.
for (const old of panels()) {
    old.remove();
}

const bar = new Panel();
bar.location = "top";
bar.height = 2 * Math.round((gridUnit * 2.2) / 2);
bar.floating = false;

const launcher = bar.addWidget("org.kde.plasma.kickoff");
launcher.currentConfigGroup = ["General"];
launcher.writeConfig("icon", "distributor-logo-symbolic");
bar.addWidget("org.kde.plasma.pager");
bar.addWidget("org.kde.plasma.appmenu");
bar.addWidget("org.kde.plasma.panelspacer");
const clock = bar.addWidget("org.kde.plasma.digitalclock");
clock.currentConfigGroup = ["Appearance"];
clock.writeConfig("dateDisplayFormat", 1); // date beside the time
bar.addWidget("org.kde.plasma.panelspacer");
// Left out of images where its Qt module was not available
if (knownWidgetTypes.indexOf("luisbocanegra.audio.visualizer") !== -1) {
    const visualizer = bar.addWidget("luisbocanegra.audio.visualizer");
    visualizer.currentConfigGroup = ["General"];
    visualizer.writeConfig("hideWhenIdle", true);
    visualizer.writeConfig("roundedBars", true);
    visualizer.writeConfig("centeredBars", true);
    visualizer.writeConfig("length", 120);
}
bar.addWidget("org.kde.plasma.systemtray");

const colorizer = bar.addWidget("luisbocanegra.panel.colorizer");
colorizer.currentConfigGroup = ["General"];
colorizer.writeConfig("hideWidget", true);
colorizer.writeConfig("globalSettings", JSON.stringify({
    panel: { normal: { enabled: true, backgroundColor: { enabled: false } } },
    nativePanel: { background: { enabled: false, opacity: 0, shadow: false } },
    widgets: {
        normal: {
            enabled: true,
            blurBehind: true,
            // Follows the active colour scheme
            backgroundColor: { enabled: true, sourceType: 1, systemColor: "backgroundColor", systemColorSet: "Button", alpha: 0.9 },
            radius: { enabled: true, corner: { topLeft: 14, topRight: 14, bottomRight: 14, bottomLeft: 14 } },
            margin: { enabled: true, side: { top: 4, bottom: 2, left: 6, right: 6 } },
            spacing: 6
        }
    }
}));

const dock = new Panel();
dock.location = "bottom";
dock.height = 2 * Math.round((gridUnit * 3) / 2);
dock.alignment = "center";
dock.lengthMode = "fit";
dock.floating = true;
dock.hiding = "dodgewindows";

const tasks = dock.addWidget("org.kde.plasma.icontasks");
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("launchers", [
    "preferred://browser",
    "preferred://filemanager",
    "applications:org.kde.konsole.desktop",
    "applications:io.github.kolunmi.Bazaar.desktop",
    "applications:systemsettings.desktop"
]);
tasks.reloadConfig();
