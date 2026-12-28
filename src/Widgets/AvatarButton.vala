/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2024 elementary, Inc. (https://elementary.io)
 */

public class QuickSettings.AvatarButton : Granite.Bin {
    private Act.User? user = null;
    private Adw.Avatar avatar;
    private bool stale = false;
    private AvatarLoader picture;

    construct {
        avatar = new Adw.Avatar (32, null, true);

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

        child = avatar;
        picture = new AvatarLoader (avatar);

        unowned var manager = UserManager.get_usermanager ();
        if (manager.is_loaded) {
            update_current_user ();
        } else {
            manager.notify["is-loaded"].connect (update_current_user);
        }

        manager.user_is_logged_in_changed.connect (update_current_user);
        map.connect (refresh);
    }

    private void update_current_user () {
        var current_user = UserManager.get_current_user ();
        if (current_user == user) {
            return;
        }

        if (user != null) {
            user.changed.disconnect (on_user_changed);
        }

        user = current_user;

        if (user != null) {
            user.changed.connect (on_user_changed);
            on_user_changed ();
        }
    }

    private void on_user_changed () {
        stale = true;

        if (get_mapped ()) {
            refresh ();
        }
    }

    private void refresh () {
        if (!stale || user == null) {
            return;
        }

        stale = false;
        avatar.text = user.real_name;
        picture.show (user.get_icon_file ());
    }
}
