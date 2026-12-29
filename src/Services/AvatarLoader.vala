/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop
 */

/* Puts an account's picture on an avatar, reading and decoding it off the main loop */
public class QuickSettings.AvatarLoader : Object {
    public Adw.Avatar avatar { get; construct; }

    private string path;
    private bool loading = false;
    private bool outdated = false;

    public AvatarLoader (Adw.Avatar avatar) {
        Object (avatar: avatar);
    }

    /* One read at a time: whatever is asked for during it is read once, afterwards */
    public void show (string path) {
        this.path = path;

        if (loading) {
            outdated = true;
        } else {
            load.begin ();
        }
    }

    private async void load () {
        loading = true;

        do {
            outdated = false;
            var picture = yield decode (path);

            if (!outdated) {
                avatar.custom_image = picture;
            }
        } while (outdated);

        loading = false;
    }

    // Null if there is no picture to show
    private static async Gdk.Texture? decode (string path) {
        Gdk.Texture? texture = null;
        SourceFunc resume = decode.callback;

        new Thread<void> ("avatar", () => {
            try {
                texture = Gdk.Texture.from_filename (path);
            } catch (Error e) {
                debug ("No picture: %s", e.message);
            }
            Idle.add ((owned) resume);
        });
        yield;

        return texture;
    }
}
