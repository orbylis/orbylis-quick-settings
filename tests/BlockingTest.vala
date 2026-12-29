/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop Project
 */

/* Nothing the panel does may hold up its main loop, and closed pages do no work. The services are the fakes, frozen
 * to stand in for slow ones; a FIFO nothing has written to yet stands in for a slow file */

private const uint SLOW_MS = 300;

private Gtk.Window window;
private string tmp;

private void assert_no_stall (Stall stall) {
    assert_cmpint64 (stall.finish (SLOW_MS + 100), CompareOperator.LT, Stall.LIMIT_MS);
}

/* Shows `child`, with a popover above it as the panel has, and waits for GTK's first frames */
private Gtk.Popover show_in_popover (Gtk.Widget child) {
    var anchor = new Gtk.Button ();
    var entry = new Gtk.Entry ();
    var box = new Gtk.Box (HORIZONTAL, 0);
    box.append (anchor);
    box.append (entry);
    window = new Gtk.Window () { child = box };
    var popover = new Gtk.Popover () { child = child };
    popover.set_parent (anchor);
    window.present ();
    entry.grab_focus ();
    popover.popup ();
    wait_for (() => popover.get_mapped ());
    return popover;
}

private Gtk.Widget? find (Gtk.Widget root, Type type) {
    if (root.get_type () == type) {
        return root;
    }
    for (var child = root.get_first_child (); child != null; child = child.get_next_sibling ()) {
        var found = find (child, type);
        if (found != null) {
            return found;
        }
    }
    return null;
}

private bool has_text (Gtk.Widget root, string text) {
    if (root is Gtk.Label && ((Gtk.Label) root).label == text) {
        return true;
    }
    for (var child = root.get_first_child (); child != null; child = child.get_next_sibling ()) {
        if (has_text (child, text)) {
            return true;
        }
    }
    return false;
}

private Gtk.Button? button (Gtk.Widget root, string text) {
    if (root is Gtk.Button) {
        var candidate = (Gtk.Button) root;
        if (candidate.label == text || candidate.tooltip_text == text || candidate.icon_name == text) {
            return candidate;
        }
    }
    for (var child = root.get_first_child (); child != null; child = child.get_next_sibling ()) {
        var found = button (child, text);
        if (found != null) {
            return found;
        }
    }
    return null;
}

/* A file that takes SLOW_MS to arrive: a FIFO that answers every reader, but only after a while */
private class SlowFile {
    private int stopped;
    private Thread<void> writer;

    public SlowFile (string path, owned uint8[] contents) {
        FileUtils.unlink (path);
        assert_cmpint (Posix.mkfifo (path, 0600), CompareOperator.EQ, 0);
        writer = new Thread<void> ("writer", () => {
            Thread.usleep (SLOW_MS * 1000);
            while (AtomicInt.get (ref stopped) == 0) {
                // Only succeeds while someone is reading
                var fd = Posix.open (path, Posix.O_WRONLY | Posix.O_NONBLOCK);
                if (fd >= 0) {
                    Posix.write (fd, contents, contents.length);
                    Posix.close (fd);
                }
                Thread.usleep (20000);
            }
        });
    }

    public void stop () {
        AtomicInt.set (ref stopped, 1);
        writer.join ();
    }
}

private uint8[] picture () {
    var path = Path.build_filename (tmp, "picture.png");
    uint8[] contents;
    try {
        new Gdk.MemoryTexture (1, 1, R8G8B8A8, new Bytes ({ 1, 2, 3, 255 }), 4).save_to_png (path);
        FileUtils.get_data (path, out contents);
    } catch (Error e) {
        error (e.message);
    }
    return contents;
}

private void set_icon_file (string path) {
    Fakes.account.icon_file = path;
    try {
        Fakes.account_changed ("IconFile", new Variant.string (path));
    } catch (Error e) {
        error (e.message);
    }
}

private void set_real_name (string name) {
    Fakes.account.real_name = name;
    try {
        Fakes.account_changed ("RealName", new Variant.string (name));
    } catch (Error e) {
        error (e.message);
    }
}

private Act.User account () {
    wait_for (() => QuickSettings.UserManager.get_usermanager ().is_loaded
        && QuickSettings.UserManager.get_current_user () != null);
    return QuickSettings.UserManager.get_current_user ();
}

/* The first thing anything asks of logind, its proxy included */
private void test_first_login_query () {
    Fakes.freeze (SLOW_MS);
    var stall = new Stall ();
    var state = UserState.OFFLINE;
    QuickSettings.UserManager.get_user_state.begin (Posix.getuid (), (o, res) => {
        state = QuickSettings.UserManager.get_user_state.end (res);
    });
    assert_no_stall (stall);
    wait_for (() => state == UserState.ACTIVE);
}

/* The panel may build the popover before the accounts service has answered. Runs before anything else loads it */
private void test_list_before_accounts_loaded () {
    assert_false (QuickSettings.UserManager.get_usermanager ().is_loaded);
    var list = new QuickSettings.UserList ();
    show_in_popover (list);
    // Without the current account there is no saying who the row is for, and no account means a guest
    assert_null (find (list, typeof (QuickSettings.UserRow)));
    account ();
    wait_for (() => has_text (list, "Test Person"));
    assert_false (((QuickSettings.UserRow) find (list, typeof (QuickSettings.UserRow))).is_guest);
}

private void test_list_waits_to_be_shown () {
    account ();
    var list = new QuickSettings.UserList ();
    var stack = new Gtk.Stack ();
    var other = new Gtk.Label ("first page");
    stack.add_child (other);
    stack.add_child (list);
    show_in_popover (stack);
    var lists = Fakes.count ("ListUsers");
    Fakes.user_signed_in ();
    settle ();
    assert_null (find (list, typeof (QuickSettings.UserRow)));
    assert_cmpint (Fakes.count ("ListUsers"), CompareOperator.EQ, lists);

    stack.visible_child = list;
    wait_for (() => has_text (list, "Logged in"));

    // Hidden again, a change waits for the page to come back
    stack.visible_child = other;
    wait_for (() => !list.get_mapped ());
    set_real_name ("Hidden Change");
    settle ();
    assert_false (has_text (list, "Hidden Change"));
    stack.visible_child = list;
    wait_for (() => has_text (list, "Hidden Change"));
    set_real_name ("Test Person");
    wait_for (() => has_text (list, "Test Person"));
}

private int tooltip () {
    bool done = false;
    QuickSettings.UserManager.get_loggedin_tooltip_markup.begin ((o, res) => {
        assert_true ("1 other person logged in" in QuickSettings.UserManager.get_loggedin_tooltip_markup.end (res));
        done = true;
    });
    wait_for (() => done);
    return Fakes.count ("ListUsers");
}

/* One ListUsers serves everyone until logind says who is signed in has changed */
private void test_one_user_list () {
    account ();
    Fakes.user_signed_in ();
    settle ();
    var before = Fakes.count ("ListUsers");
    assert_cmpint (tooltip (), CompareOperator.EQ, before + 1);
    assert_cmpint (tooltip (), CompareOperator.EQ, before + 1);
    bool done = false;
    QuickSettings.UserManager.get_guest_state.begin ((o, res) => {
        QuickSettings.UserManager.get_guest_state.end (res);
        done = true;
    });
    wait_for (() => done);
    assert_cmpint (Fakes.count ("ListUsers"), CompareOperator.EQ, before + 1);

    Fakes.user_signed_in ();
    settle ();
    assert_cmpint (tooltip (), CompareOperator.EQ, before + 2);
}

private void test_tooltip_of_slow_logind () {
    account ();
    Fakes.user_signed_in ();
    settle ();
    Fakes.freeze (SLOW_MS);
    var stall = new Stall ();
    string? markup = null;
    QuickSettings.UserManager.get_loggedin_tooltip_markup.begin ((o, res) => {
        markup = QuickSettings.UserManager.get_loggedin_tooltip_markup.end (res);
    });
    assert_no_stall (stall);
    wait_for (() => markup != null);
}

private void test_slow_session_buttons () {
    var box = new QuickSettings.SessionBox (SESSION);
    var popover = show_in_popover (box);
    settle (); // the screen saver proxy

    foreach (var tooltip_text in new string[] { "Suspend", "Lock" }) {
        var call = tooltip_text == "Lock" ? "Lock" : "Suspend true";
        var calls = Fakes.count (call);
        popover.popup ();
        settle ();
        Fakes.freeze (SLOW_MS);
        var stall = new Stall ();
        var clicked = tooltip_text == "Lock" ? button (box, "system-lock-screen-symbolic") : button (box, tooltip_text);
        clicked.clicked ();
        assert_no_stall (stall);
        wait_for (() => Fakes.count (call) == calls + 1);
    }
}

private Gtk.Window? dialog (Type type) {
    foreach (var candidate in Gtk.Window.list_toplevels ()) {
        if (candidate.get_type () == type && candidate.visible) {
            return (Gtk.Window) candidate;
        }
    }
    return null;
}

/* Answers the dialog with `answer` while everything is slow, and waits for `call` */
private void confirm_slowly (string answer, string call) {
    var calls = Fakes.count (call);
    QuickSettings.EndSessionDialogServer.get_default ().show_dialog (QuickSettings.EndSessionDialogType.RESTART);
    wait_for (() => dialog (typeof (QuickSettings.EndSessionDialog)) != null);
    var shown = dialog (typeof (QuickSettings.EndSessionDialog));
    settle ();
    Fakes.freeze (SLOW_MS);
    var stall = new Stall ();
    button (shown, answer).clicked ();
    assert_no_stall (stall);
    wait_for (() => Fakes.count (call) == calls + 1);
    wait_for (() => dialog (typeof (QuickSettings.EndSessionDialog)) == null);
}

private void test_slow_shut_down () {
    var indicator = new QuickSettings.Indicator (SESSION);
    confirm_slowly ("Shut Down", "PowerOffWithFlags 1");
    confirm_slowly ("Restart", "RebootWithFlags 2");
    indicator = null;
}

private class SlowUpdates : QuickSettings.OfflineUpdates {
    public int triggered;
    public int cancelled;

    public override bool has_prepared () throws Error {
        Thread.usleep (SLOW_MS * 1000);
        return true;
    }

    public override void trigger (Pk.OfflineAction action) throws Error {
        Thread.usleep (SLOW_MS * 1000);
        AtomicInt.inc (ref triggered);
    }

    public override void cancel () throws Error {
        Thread.usleep (SLOW_MS * 1000);
        AtomicInt.inc (ref cancelled);
    }
}

private void test_slow_packagekit () {
    var updates = new SlowUpdates ();
    QuickSettings.OfflineUpdates.instance = updates;

    foreach (var install in new bool[] { true, false }) {
        var stall = new Stall ();
        var shown = new QuickSettings.EndSessionDialog (QuickSettings.EndSessionDialogType.RESTART);
        assert_no_stall (stall);

        int reboots = 0;
        int shutdowns = 0;
        shown.reboot.connect (() => reboots++);
        shown.shutdown.connect (() => shutdowns++);
        shown.present ();
        var confirm = button (shown, "Shut Down");
        wait_for (() => confirm.sensitive);
        var check = (Gtk.CheckButton) find (shown, typeof (Gtk.CheckButton));
        check.active = install;
        settle ();

        stall = new Stall ();
        confirm.clicked ();
        assert_no_stall (stall);
        // Installing restarts into the updates; otherwise what was asked for happens
        wait_for (() => reboots + shutdowns == 1);
        assert_cmpint (reboots, CompareOperator.EQ, install ? 1 : 0);
    }
    assert_cmpint (AtomicInt.get (ref updates.triggered), CompareOperator.EQ, 1);
    assert_cmpint (AtomicInt.get (ref updates.cancelled), CompareOperator.EQ, 1);
    QuickSettings.OfflineUpdates.instance = null;
}

private void test_slow_restart_into_graphics_mode () {
    var path = Path.build_filename (tmp, "gpu-mode.json");
    try {
        FileUtils.set_contents (path, """{"mode": "hybrid", "nvidia_gpu": true, "integrated_gpu": true}""");
        var pkexec = Path.build_filename (tmp, "pkexec");
        FileUtils.set_contents (pkexec, "#!/bin/sh\nexit 0\n");
        FileUtils.chmod (pkexec, 0700);
    } catch (Error e) {
        error (e.message);
    }
    QuickSettings.GraphicsMode.status_path = path;
    var graphics = new QuickSettings.GraphicsMode ();
    show_in_popover (graphics);
    wait_for (() => graphics.visible);

    var nvidia = (Gtk.ToggleButton) button (graphics, "NVIDIA");
    nvidia.active = true;
    wait_for (() => dialog (typeof (Granite.MessageDialog)) != null);
    var shown = (Gtk.Dialog) dialog (typeof (Granite.MessageDialog));
    settle ();
    var reboots = Fakes.count ("Reboot true");
    Fakes.freeze (SLOW_MS * 2); // still frozen when the helper has finished
    var stall = new Stall ();
    shown.response (2);
    assert_cmpint64 (stall.finish (SLOW_MS * 2 + 100), CompareOperator.LT, Stall.LIMIT_MS);
    wait_for (() => Fakes.count ("Reboot true") == reboots + 1);
}

private void test_slow_kernel_command_line () {
    var path = Path.build_filename (tmp, "cmdline");
    QuickSettings.PopoverWidget.cmdline_path = path;
    var widget = new QuickSettings.PopoverWidget (SESSION);
    show_in_popover (widget);
    account ();
    settle ();
    var slow = new SlowFile (path, "quiet rd.live.image\n".data);
    var stall = new Stall ();
    bool done = false;
    widget.update_user_tooltip.begin ((o, res) => {
        widget.update_user_tooltip.end (res);
        done = true;
    });
    assert_no_stall (stall);
    wait_for (() => done);
    slow.stop ();
    var avatar = find (widget, typeof (QuickSettings.AvatarButton));
    assert_cmpstr (avatar.parent.tooltip_text, CompareOperator.EQ, "Not logged in");
}

private uint changed_handlers (Act.User user) {
    var id = Signal.lookup ("changed", typeof (Act.User));
    var found = SignalHandler.block_matched (user, SignalMatchType.ID, id, 0, null, null, null);
    SignalHandler.unblock_matched (user, SignalMatchType.ID, id, 0, null, null, null);
    return found;
}

/* Sign-ins of others don't add handlers to the account */
private void test_one_avatar_handler () {
    var user = account ();
    var avatar = new QuickSettings.AvatarButton ();
    show_in_popover (avatar);
    settle ();
    var handlers = changed_handlers (user);
    for (var i = 0; i < 3; i++) {
        Signal.emit_by_name (QuickSettings.UserManager.get_usermanager (), "user-is-logged-in-changed", user);
    }
    assert_cmpuint (changed_handlers (user), CompareOperator.EQ, handlers);
}

/* The panel's picture and name wait until its page is showing */
private void test_avatar_waits_to_be_shown () {
    account ();
    var button_avatar = new QuickSettings.AvatarButton ();
    var stack = new Gtk.Stack ();
    var other = new Gtk.Label ("first page");
    stack.add_child (other);
    stack.add_child (button_avatar);
    show_in_popover (stack);
    var avatar = (Adw.Avatar) find (button_avatar, typeof (Adw.Avatar));

    set_real_name ("Hidden Change");
    settle ();
    assert_true (avatar.text != "Hidden Change");
    stack.visible_child = button_avatar;
    wait_for (() => avatar.text == "Hidden Change");
    set_real_name ("Test Person");
    wait_for (() => avatar.text == "Test Person");
}

private void test_slow_picture () {
    account ();
    set_icon_file ("");
    settle ();
    var button_avatar = new QuickSettings.AvatarButton ();
    var list = new QuickSettings.UserList ();
    var box = new Gtk.Box (VERTICAL, 0);
    box.append (button_avatar);
    box.append (list);
    show_in_popover (box);
    wait_for (() => has_text (list, "Test Person"));
    settle ();

    foreach (var owner in new Gtk.Widget[] { button_avatar, find (list, typeof (QuickSettings.UserRow)) }) {
        set_icon_file ("");
        settle ();
        var shown = (Adw.Avatar) find (owner, typeof (Adw.Avatar));
        assert_null (shown.custom_image);
        var path = Path.build_filename (tmp, "slow-" + owner.get_type ().name ());
        // One writer each: hide the other from this change
        var other = owner == button_avatar ? (Gtk.Widget) list : button_avatar;
        other.visible = false;
        settle ();
        var slow = new SlowFile (path, picture ());
        var stall = new Stall ();
        set_icon_file (path);
        assert_no_stall (stall);
        wait_for (() => shown.custom_image != null);
        set_icon_file ("");
        settle ();
        slow.stop ();
        other.visible = true;
        settle ();
    }
}

/* Widgets go once dropped: their handlers don't keep them */
private void test_widgets_are_freed () {
    var user = account ();
    var list = new Gtk.ListBox ();
    var row = new QuickSettings.UserRow (user);
    list.append (row);
    var avatar = new QuickSettings.AvatarButton ();
    var session = new QuickSettings.SessionBox (SESSION);
    list.append (new Gtk.ListBoxRow () { child = session });
    show_in_popover (list);
    settle ();

    var session_ref = WeakRef (session);
    var session_row = (Gtk.ListBoxRow) session.parent;
    list.remove (session_row);
    session = null;
    session_row = null;
    settle ();
    assert_null (session_ref.get ());

    var row_ref = WeakRef (row);
    var avatar_ref = WeakRef (avatar);
    list.remove (row);
    row = null;
    avatar = null;
    settle ();
    assert_null (row_ref.get ());
    assert_null (avatar_ref.get ());
}

private void tear_down (void* fixture) {
    if (window != null) {
        window.destroy ();
        window = null;
    }
    // Let what was still on its way arrive before the next case
    settle ();
}

int main (string[] args) {
    try {
        tmp = DirUtils.make_tmp ("quick-settings-blocking-XXXXXX");
    } catch (Error e) {
        error (e.message);
    }
    Environment.set_variable ("PATH", tmp + ":" + Environment.get_variable ("PATH"), true);

    if (!test_setup (ref args)) {
        return 77;
    }
    Fakes.start ();
    Granite.init ();

    var suite = new TestSuite ("blocking");
    // The first two need logind and the accounts not yet asked for anything
    suite.add (new TestCase ("first-login-query", () => {}, (fixture) => test_first_login_query (), tear_down));
    suite.add (new TestCase ("list-before-loaded", () => {}, (fixture) => test_list_before_accounts_loaded (), tear_down));
    suite.add (new TestCase ("list-when-shown", () => {}, (fixture) => test_list_waits_to_be_shown (), tear_down));
    suite.add (new TestCase ("one-user-list", () => {}, (fixture) => test_one_user_list (), tear_down));
    suite.add (new TestCase ("tooltip", () => {}, (fixture) => test_tooltip_of_slow_logind (), tear_down));
    suite.add (new TestCase ("session-buttons", () => {}, (fixture) => test_slow_session_buttons (), tear_down));
    suite.add (new TestCase ("shut-down", () => {}, (fixture) => test_slow_shut_down (), tear_down));
    suite.add (new TestCase ("packagekit", () => {}, (fixture) => test_slow_packagekit (), tear_down));
    suite.add (new TestCase ("graphics-restart", () => {}, (fixture) => test_slow_restart_into_graphics_mode (), tear_down));
    suite.add (new TestCase ("command-line", () => {}, (fixture) => test_slow_kernel_command_line (), tear_down));
    suite.add (new TestCase ("avatar-handlers", () => {}, (fixture) => test_one_avatar_handler (), tear_down));
    suite.add (new TestCase ("avatar-when-shown", () => {}, (fixture) => test_avatar_waits_to_be_shown (), tear_down));
    suite.add (new TestCase ("picture", () => {}, (fixture) => test_slow_picture (), tear_down));
    suite.add (new TestCase ("freed", () => {}, (fixture) => test_widgets_are_freed (), tear_down));
    TestSuite.get_root ().add_suite ((owned) suite);
    var status = Test.run ();
    stop_bus ();
    return status;
}
