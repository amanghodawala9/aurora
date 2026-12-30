// Aurora's stock single bottom panel.
for (const old of panels()) {
    old.remove();
}

loadTemplate("org.kde.plasma.desktop.defaultPanel");
