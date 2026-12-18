# OpenScreens for Linux

A preview: the Remote Desktop client of the Mac, iPhone and iPad apps, in a
GTK 4 window. It connects to a Windows PC over Remote Desktop, with nothing
installed on the PC, and does what the other apps do over Remote Desktop:

- signs in with Network Level Authentication, with the PC's account: its
  name, `DOMAIN\name`, or a Microsoft account's email and password;
- shows the PC's certificate the first time, as an SSH key is shown, and
  asks again if it ever changes;
- makes the Windows desktop the size of the window, in the screen's pixels,
  and again whenever the window changes size;
- types what the keyboard types, whatever the PC's keyboard layout, and
  sends shortcuts with Ctrl, Alt or the Windows key as keys;
- shares the clipboard both ways, when asked to.

It does not do VNC, or Macs, yet. Those come from the rest of the project's
engine, which is still tied to Apple's systems; see
[issue #3](https://github.com/burakgon/OpenScreens/issues/3).

## Running it

From a release, unpack `OpenScreens-<version>-linux-x86_64.tar.gz` and run
`./openscreens`, or `./install.sh` to add it to your applications. It needs
GTK 4.12 or newer: Ubuntu 24.04, Debian 13, Fedora 39, Arch and anything
newer.

Settings, the computers you connected to and the certificates they
presented, are in `~/.config/OpenScreens`. Passwords are never saved.

## Building it

With Swift 6 and GTK 4's development files (`libgtk-4-dev` on Debian and
Ubuntu, `gtk4` on Arch and Fedora):

```sh
swift build -c release --package-path Apps/Linux
Apps/Linux/.build/release/openscreens
```

`scripts/release-linux.sh` builds the release in a container of Ubuntu
24.04, with the Swift runtime linked in, so that it runs on that and
anything newer.
