/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2024 elementary, Inc. (https://elementary.io)
 *
 * Orbylis Desktop: greetd runs a single session per seat, so there is no
 * user switching or guest session (no org.freedesktop.DisplayManager).
 * Only the current user row (with Log Out) and the settings link remain.
 */

public class QuickSettings.UserList : Gtk.Box {
    private Gtk.Popover? popover;
    private Gtk.ListBox current_user_list_box;
    // Made when the page is first shown and the accounts service has answered
    private UserRow? current_user_row;
    private SessionInterface? session_interface;
    private bool waiting_for_accounts = false;

    construct {
        current_user_list_box = new Gtk.ListBox ();

        var settings_button = new Wingpanel.PopoverMenuItem () {
            text = _("User Accounts Settings…")
        };

        orientation = VERTICAL;
        append (current_user_list_box);
        append (new Gtk.Separator (HORIZONTAL));
        append (settings_button);

        settings_button.clicked.connect (show_settings);
        map.connect (on_map);

        realize.connect (() => {
            popover = (Gtk.Popover) get_ancestor (typeof (Gtk.Popover));
        });

        UserManager.setup_session_interface.begin ((obj, res) => {
            session_interface = UserManager.setup_session_interface.end (res);
        });
    }

    private void on_map () {
        unowned var manager = UserManager.get_usermanager ();
        if (manager.is_loaded) {
            add_current_user ();
        } else if (!waiting_for_accounts) {
            // Until then there is no telling who this is, and no account would mean a guest
            waiting_for_accounts = true;
            manager.notify["is-loaded"].connect (add_current_user);
        }
    }

    private void add_current_user () {
        if (current_user_row != null) {
            return;
        }

        current_user_row = new UserRow (UserManager.get_current_user ());
        current_user_row.logout.connect (log_out);
        current_user_list_box.append (current_user_row);
    }

    private void log_out () {
        if (session_interface == null) {
            return;
        }

        popover.popdown ();

        session_interface.logout.begin (0, (obj, res) => {
            try {
                session_interface.logout.end (res);
            } catch (Error e) {
                if (!(e is GLib.IOError.CANCELLED)) {
                    warning ("Unable to open logout dialog: %s", e.message);
                }
            }
        });
    }

    public void update_all () {
        if (current_user_row != null) {
            current_user_row.update_state.begin ();
        }
    }

    private void show_settings () {
        try {
            AppInfo.launch_default_for_uri ("settings://accounts", null);
        } catch (Error e) {
            warning ("%s\n", e.message);
        }
    }
}
