/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2024-2026 elementary, Inc. (https://elementary.io)
 */

public class QuickSettings.Login1Manager : Object {
    public struct UserInfo {
        uint32 uid;
        string user_name;
        ObjectPath? user_object;
    }

    [DBus (name = "org.freedesktop.login1.Manager")]
    public interface Login1ManagerInterface : DBusProxy {
        public abstract async void suspend (bool interactive) throws GLib.Error;
        public abstract async void reboot (bool interactive) throws GLib.Error;
        public abstract async void reboot_with_flags (uint64 flags) throws GLib.Error;
        public abstract async void power_off_with_flags (uint64 flags) throws GLib.Error;

        public abstract async UserInfo[] list_users () throws GLib.Error;

        public signal void user_new (uint32 uid, ObjectPath path);
        public signal void user_removed (uint32 uid, ObjectPath path);
    }

    // A ListUsers call on its way, which everyone who asks meanwhile shares
    private class Listing : Object {
        public signal void done ();
        public UserInfo[] users;
        public Error? error;
    }

    private Login1ManagerInterface? manager;
    // Kept until logind says someone signed in or out
    private UserInfo[]? users;
    private Listing? listing;

    private static GLib.Once<Login1Manager> instance;
    public static unowned Login1Manager get_default () {
        return instance.once (() => new Login1Manager ());
    }

    private Login1Manager () {}

    public async Login1ManagerInterface get_manager () throws Error {
        if (manager == null) {
            Login1ManagerInterface created = yield Bus.get_proxy (
                SYSTEM,
                "org.freedesktop.login1",
                "/org/freedesktop/login1",
                DO_NOT_LOAD_PROPERTIES
            );

            // Someone else may have made it meanwhile
            if (manager == null) {
                manager = created;
                manager.user_new.connect (forget_users);
                manager.user_removed.connect (forget_users);
                manager.notify["g-name-owner"].connect (forget_users);
            }
        }

        return manager;
    }

    public async UserInfo[] list_users () throws Error {
        if (users != null) {
            return users;
        }

        var request = listing;
        if (request != null) {
            var id = request.done.connect (() => list_users.callback ());
            yield;
            request.disconnect (id);
        } else {
            request = new Listing ();
            listing = request;

            try {
                var proxy = yield get_manager ();
                request.users = yield proxy.list_users ();
            } catch (Error e) {
                request.error = e;
            }

            // Not kept if it was already out of date when it arrived
            if (listing == request) {
                listing = null;
                users = request.error == null ? request.users : null;
            }

            request.done ();
        }

        if (request.error != null) {
            throw request.error.copy ();
        }

        return request.users;
    }

    private void forget_users () {
        users = null;
        listing = null;
    }
}
