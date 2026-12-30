
Name:           orbylis-quick-settings
Version:        27.0
Release:        %autorelease -b 18
Summary:        Quick Settings indicator for the panel
License:        GPL-3.0-or-later AND GPL-2.0-or-later AND LGPL-2.1-or-later
URL:            https://github.com/orbylis/orbylis-quick-settings
# This spec lives in the source repository; the archive is "git archive" of the released commit
Source0:        %{name}-%{version}.tar.gz

BuildRequires:  meson
BuildRequires:  xorg-x11-server-Xvfb
BuildRequires:  dbus-daemon
BuildRequires:  gcc
BuildRequires:  vala
BuildRequires:  gettext
BuildRequires:  desktop-file-utils
BuildRequires:  libappstream-glib
BuildRequires:  sassc
BuildRequires:  git
BuildRequires:  pkgconfig(accountsservice)
BuildRequires:  pkgconfig(glib-2.0)
BuildRequires:  pkgconfig(gobject-2.0)
BuildRequires:  pkgconfig(json-glib-1.0)
BuildRequires:  pkgconfig(granite-9)
BuildRequires:  pkgconfig(gtk4)
BuildRequires:  pkgconfig(gtk4-wayland)
BuildRequires:  pkgconfig(libadwaita-1)
BuildRequires:  pkgconfig(libportal)
BuildRequires:  pkgconfig(packagekit-glib2)
BuildRequires:  pkgconfig(wayland-client)
BuildRequires:  pkgconfig(wayland-scanner)
BuildRequires:  pkgconfig(orbylispanel)

%description
The panel menu with the settings people change often and the session buttons.

It originated at elementary OS (https://github.com/elementary/quick-settings)
and is now maintained by Orbylis Desktop.

%prep
%autosetup

%build
%meson 
%meson_build

%install
%meson_install
%find_lang org.orbylis.quick-settings

%check
# as the repositories' CI runs them: a virtual X display, no accessibility bus, software rendering
export LANG=C.UTF-8 NO_AT_BRIDGE=1 GTK_A11Y=none GSK_RENDERER=cairo GSETTINGS_BACKEND=memory GDK_BACKEND=x11
export XDG_RUNTIME_DIR="$(mktemp -d)"
xvfb-run -a -s '-screen 0 1280x800x24' dbus-run-session -- meson test -C %{_vpath_builddir} --print-errorlogs --timeout-multiplier 3

%files -f org.orbylis.quick-settings.lang
%license LICENSE
%{_libdir}/orbylispanel/
%{_datadir}/glib-2.0/schemas/quick-settings.gschema.xml
%{_metainfodir}/org.orbylis.quick-settings.metainfo.xml

%changelog
%autochangelog
