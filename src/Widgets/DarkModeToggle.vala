/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2023 elementary, Inc. (https://elementary.io)
 */

public class QuickSettings.DarkModeToggle: SettingsToggle {
    public DarkModeToggle () {
        Object (
            label: _("Dark Mode")
        );
    }

    construct {
        icon_name = "dark-mode-symbolic";
        settings_uri = "settings://desktop/appearance";
        add_css_class ("color-scheme");

        var settings = new GLib.Settings ("org.orbylis.settings-daemon.prefers-color-scheme");

        active = settings.get_string ("color-scheme") == "prefer-dark";
        settings.changed["color-scheme"].connect (() => {
            active = settings.get_string ("color-scheme") == "prefer-dark";
        });

        notify["active"].connect (() => {
            if (active) {
                settings.set_string ("color-scheme", "prefer-dark");
            } else {
                settings.set_string ("color-scheme", "no-preference");
            }
        });
    }
}
