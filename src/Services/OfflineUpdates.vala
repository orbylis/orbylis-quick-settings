/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop
 */

/* PackageKit's offline updates, whose library calls block: they read files and call the service synchronously.
 * The tests put their own in place. */
public class QuickSettings.OfflineUpdates : Object {
    public static OfflineUpdates? instance;

    public static unowned OfflineUpdates get_default () {
        if (instance == null) {
            instance = new OfflineUpdates ();
        }

        return instance;
    }

    public virtual bool has_prepared () throws Error {
        return Pk.offline_get_prepared_ids ().length > 0;
    }

    public virtual void trigger (Pk.OfflineAction action) throws Error {
        Pk.offline_trigger (action);
    }

    public virtual void cancel () throws Error {
        if (Pk.offline_get_action () != UNSET) {
            Pk.offline_cancel ();
        }
    }

    private delegate void Work () throws Error;

    public async bool check_prepared () throws Error {
        var prepared = false;
        yield run (() => { prepared = has_prepared (); });
        return prepared;
    }

    /* Sets the updates to install during `action`, or calls that off. True if they will install */
    public async bool set_install (bool install, Pk.OfflineAction action) {
        try {
            if (install) {
                yield run (() => { trigger (action); });
                return true;
            }

            yield run (() => { cancel (); });
        } catch (Error e) {
            critical ("Failed to set offline trigger for updates: %s", e.message);
        }

        return false;
    }

    private async void run (owned Work work) throws Error {
        Error? error = null;
        SourceFunc resume = run.callback;

        new Thread<void> ("offline-updates", () => {
            try {
                work ();
            } catch (Error e) {
                error = e;
            }
            Idle.add ((owned) resume);
        });
        yield;

        if (error != null) {
            throw error;
        }
    }
}
