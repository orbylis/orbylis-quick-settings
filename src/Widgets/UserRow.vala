/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2024 elementary, Inc. (https://elementary.io)
 */

public class QuickSettings.UserRow : Gtk.ListBoxRow {
    public signal void logout ();

    public Act.User? user { get; construct; default = null; }
    public string fullname { get; construct set; }
    public UserState state { get; private set; }

    public bool is_guest {
        get {
            return user == null;
        }
    }

    private Adw.Avatar avatar;
    private Gtk.Label fullname_label;
    private Gtk.Label status_label;
    private Gtk.Button? logout_button;
    private Settings? keybinding_settings;
    private bool stale = false;
    private AvatarLoader picture;

    public UserRow (Act.User? user) {
        Object (user: user);
    }

    construct {
        fullname_label = new Gtk.Label (fullname) {
            valign = Gtk.Align.END,
            halign = Gtk.Align.START
        };
        fullname_label.add_css_class (Granite.STYLE_CLASS_H3_LABEL);

        status_label = new Gtk.Label (null) {
            valign = Gtk.Align.START,
            halign = Gtk.Align.START
        };
        status_label.add_css_class (Granite.CssClass.DIM);
        status_label.add_css_class (Granite.CssClass.SMALL);

        var pixel_size = user == UserManager.get_current_user () ? 48 : 32;

        if (user == null) {
            avatar = new Adw.Avatar (pixel_size, null, false);

            // We want to use the user's accent, not a random color
            avatar.remove_css_class ("color1");
            avatar.remove_css_class ("color2");
            avatar.remove_css_class ("color3");
            avatar.remove_css_class ("color4");
            avatar.remove_css_class ("color5");
            avatar.remove_css_class ("color6");
            avatar.remove_css_class ("color7");
            avatar.remove_css_class ("color8");
            avatar.remove_css_class ("color9");
            avatar.remove_css_class ("color10");
            avatar.remove_css_class ("color11");
            avatar.remove_css_class ("color12");
            avatar.remove_css_class ("color13");
            avatar.remove_css_class ("color14");
        } else {
            avatar = new Adw.Avatar (pixel_size, fullname, true);

            user.changed.connect (on_user_changed);
        }

        picture = new AvatarLoader (avatar);

        var grid = new Gtk.Grid () {
            column_spacing = 12
        };
        grid.attach (avatar, 0, 0, 1, 2);
        grid.attach (fullname_label, 1, 0);
        grid.attach (status_label, 1, 1);

        add_css_class ("menuitem");
        child = grid;

        if (user == UserManager.get_current_user ()) {
            logout_button = new Gtk.Button.from_icon_name ("system-log-out-symbolic") {
                tooltip_text = _("Log Out…"),
                hexpand = true,
                halign = END,
                valign = CENTER
            };
            logout_button.add_css_class (Granite.CssClass.CIRCULAR);

            grid.attach (logout_button, 2, 0, 2, 2);

            keybinding_settings = new Settings ("org.gnome.settings-daemon.plugins.media-keys");
            keybinding_settings.changed["logout"].connect (update_logout_tooltip);
            update_logout_tooltip ();

            logout_button.clicked.connect (on_logout_clicked);
        }

        map.connect (on_map);
        update_state.begin ();
    }

    private void update_logout_tooltip () {
        logout_button.tooltip_markup = Granite.markup_accel_tooltip (
            keybinding_settings.get_strv ("logout"), _("Log Out…")
        );
    }

    private void on_logout_clicked () {
        logout ();
    }

    // A row that isn't showing catches up when it next does
    private void on_user_changed () {
        if (get_mapped ()) {
            update_state.begin ();
        } else {
            stale = true;
        }
    }

    private void on_map () {
        if (stale) {
            update_state.begin ();
        }
    }

    public async UserState get_user_state () {
        if (is_guest) {
            return yield UserManager.get_guest_state ();
        } else {
            return yield UserManager.get_user_state (user.get_uid ());
        }
    }

    public async void update_state () {
        stale = false;
        // What the account says is at hand; logind has to be asked
        if (user != null) {
            fullname_label.label = user.real_name;
            avatar.text = user.real_name;
            picture.show (user.get_icon_file ());
            sensitive = !user.locked;
        } else {
            fullname_label.label = _("Guest");
        }

        state = yield get_user_state ();
        selectable = state != UserState.ACTIVE;
        activatable = state != UserState.ACTIVE;

        if (user != null && user.locked) {
            status_label.label = _("Locked");
        } else if (state == UserState.ACTIVE || state == UserState.ONLINE || UserManager.get_current_user () == null) {
            status_label.label = _("Logged in");
        } else {
            status_label.label = _("Logged out");
        }

        var list = parent as Gtk.ListBox;
        if (list != null) {
            list.invalidate_sort ();
        }
    }
}
