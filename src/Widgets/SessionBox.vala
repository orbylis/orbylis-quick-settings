/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2024 elementary, Inc. (https://elementary.io)
 */

public class QuickSettings.SessionBox : Gtk.Box {
    public Wingpanel.ServerType server_type { get; construct; }

    private Gtk.Popover? popover;
    private Gtk.Button lock_button;
    private LockInterface? lock_interface;
    private Settings keybinding_settings;

    public SessionBox (Wingpanel.ServerType server_type) {
        Object (server_type: server_type);
    }

    construct {
        var settings_button = new Gtk.Button.from_icon_name ("preferences-system-symbolic") {
            tooltip_text = _("System Settings…")
        };
        settings_button.add_css_class (Granite.CssClass.CIRCULAR);

        var suspend_button = new Gtk.Button.from_icon_name ("system-suspend-symbolic") {
            tooltip_text = _("Suspend")
        };
        suspend_button.add_css_class (Granite.CssClass.CIRCULAR);

        lock_button = new Gtk.Button.from_icon_name ("system-lock-screen-symbolic") {
            tooltip_text = _("Lock")
        };
        lock_button.add_css_class (Granite.CssClass.CIRCULAR);

        var shutdown_button = new Gtk.Button.from_icon_name ("system-shutdown-symbolic") {
            tooltip_text = _("Shut Down…")
        };
        shutdown_button.add_css_class (Granite.CssClass.CIRCULAR);

        spacing = 6;
        append (settings_button);
        append (suspend_button);
        append (lock_button);
        append (shutdown_button);

        realize.connect (() => {
            popover = (Gtk.Popover) get_ancestor (typeof (Gtk.Popover));
        });

        if (server_type == SESSION) {
            setup_lock_interface.begin ((obj, res) => {
                lock_interface = setup_lock_interface.end (res);
            });
            lock_button.clicked.connect (on_lock_clicked);
        } else {
            remove (settings_button);
            remove (lock_button);
        }

        shutdown_button.clicked.connect (on_shutdown_clicked);
        suspend_button.clicked.connect (on_suspend_clicked);
        settings_button.clicked.connect (on_settings_clicked);

        keybinding_settings = new Settings ("org.gnome.settings-daemon.plugins.media-keys");
        keybinding_settings.changed["screensaver"].connect (update_lock_tooltip);
        update_lock_tooltip ();
    }

    private void update_lock_tooltip () {
        lock_button.tooltip_markup = Granite.markup_accel_tooltip (
            keybinding_settings.get_strv ("screensaver"), _("Lock")
        );
    }

    private void on_lock_clicked () {
        if (lock_interface == null) {
            return;
        }

        popover.popdown ();
        lock_screen.begin ();
    }

    private async void lock_screen () {
        try {
            yield lock_interface.lock ();
        } catch (GLib.Error e) {
            critical ("Unable to lock: %s", e.message);
        }
    }

    private void on_shutdown_clicked () {
        popover.popdown ();
        EndSessionDialogServer.get_default ().show_dialog (EndSessionDialogType.RESTART);
    }

    private void on_suspend_clicked () {
        popover.popdown ();
        suspend.begin ();
    }

    private async void suspend () {
        try {
            var manager = yield Login1Manager.get_default ().get_manager ();
            yield manager.suspend (true);
        } catch (GLib.Error e) {
            critical ("Unable to suspend: %s", e.message);
        }
    }

    private void on_settings_clicked () {
        popover.popdown ();

        try {
            AppInfo.launch_default_for_uri ("settings://", null);
        } catch (Error e) {
            critical ("Failed to open system settings: %s", e.message);
        }
    }

    private async LockInterface? setup_lock_interface () {
        try {
            return yield Bus.get_proxy (BusType.SESSION, "org.gnome.ScreenSaver", "/org/gnome/ScreenSaver");
        } catch (IOError e) {
            critical ("Unable to connect to lock interface: %s", e.message);
            return null;
        }
    }
}
