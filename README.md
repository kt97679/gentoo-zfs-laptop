# Gentoo + Unity 7 on an encrypted ZFS laptop

These scripts install Gentoo Linux with OpenRC (no systemd) on a laptop: the whole disk is one
natively encrypted ZFS pool (AES-256-GCM), unlocked by a single passphrase in ZFSBootMenu at boot
(no key file on the disk: ZFSBootMenu hands the passphrase to the booted system in memory),
with the Unity 7 desktop from the gentoo-unity7 overlay on top (LightDM, PipeWire, Bluetooth,
network printing). Packages come prebuilt from Gentoo's binary host where possible; packages the
Unity overlay patches are always built from source.

Source: <https://github.com/kt97679/gentoo-zfs-laptop> (MIT license, see `LICENSE`).

They were written for, and so far tested only on, a ThinkPad P14s Gen 5 (AMD). Other x86-64 UEFI
laptops should work - CPU level, graphics drivers and what an Intel processor needs (its microcode,
the sound firmware) are detected - but have not been tried.

**Status (December 2026):** in daily use on that laptop since late November 2026. Five clean
installs so far, the last on 2026-11-04; the installers' changes since then were tested piece by
piece, not yet by a whole install from scratch. Not tried: other laptops, Intel or NVIDIA
graphics. The under-16-GB path (a swap partition with zswap) was tested in a virtual machine,
not on real hardware.

> **The install erases the disk you pick, completely.** Back up first.

## What is in this folder

| file | what it does |
|---|---|
| `install-gentoo.sh` | the base system, run from the Gentoo live USB: partitions, encrypted pool, stage3, kernel, ZFSBootMenu, your user, services |
| `check-install.sh` | read-only check from the live USB before the first reboot |
| `install-unity.sh` | the desktop, run on the installed system |
| `unity-apps.list` | the applications `install-unity.sh` adds - edit it to taste |
| `deploy`, `deploy.list` | install the system files from `files/` as root-owned copies; both installers use it, and you use it after changing a file |
| `files/` | those system files: update and snapshot tools, battery limits, ZFSBootMenu config, and so on |
| `local.conf.example` | every setting of this machine you can change - battery limits, compressed swap, atop, the desktop's memory cap - explained; copy it to `local.conf` to use it |
| `LICENSE` | the MIT license (the icons in `files/icons/` are CC BY-SA, like the theme they come from - see their README) |

## What it assumes

- **Firmware:** UEFI, with Secure Boot **off** (the ZFSBootMenu image is unsigned).
- **Live USB:** a current Gentoo *Minimal Installation CD* (amd64) from
  <https://www.gentoo.org/downloads/>. It must include ZFS - step 3 checks.
- **Disk:** the internal disk, picked from a menu. Mounted disks are not offered.
- **Network:** wired or Wi-Fi during the whole install. It downloads from Gentoo's mirrors and
  binary host, GitHub (the Unity overlay), the vendors of some listed apps (Chrome, Zoom) and,
  later, for Tribler's image (if you keep it): GitHub (Tribler's release), Docker Hub (the
  Ubuntu base) and Ubuntu's archive. When a download fails, the install asks whether to try
  again, or (at its start, before the chroot) stops - then run it again.
- **Memory:** 4 GB and up; the installer sizes things from the RAM. The ZFS read cache gets a
  quarter of it (1 to 8 GiB), builds one job per 2 GB. From 16 GB: compressed swap in RAM (zram),
  no swap partition. Under 16 GB: a swap partition of twice the RAM (at most 16 GiB) between the
  EFI partition and ZFS, encrypted with a new random key at each boot, with zswap (a compressed
  cache in RAM) in front of it - the install itself swaps there too. `SWAP_GIB` and `ARC_MAX_GIB`
  in the *Settings* block (or the environment) override this; `SWAP_GIB=0` means no partition. On
  4 GB it works but is slow: what is built from source (the desktop, webkit-gtk) takes hours, and a
  browser with many tabs swaps.
- **Time:** roughly 30-60 minutes for the base system and 1-2 hours for the desktop.
- **Unity on OpenRC:** the gentoo-unity7 overlay's OpenRC profile is marked experimental by its
  authors (Unity is mostly run with systemd). It has worked here in daily use, but an update of
  the overlay can break the desktop: `world-update` snapshots the system first, so ZFSBootMenu can
  boot the system as it was before (see *Living with it*).
- **Known issue - ThinkPad T14/P14s Gen 5 AMD:** on early BIOS versions sleep draws about 7 W
  (the embedded controller wakes the chip every second). BIOS 1.05 had it, 1.23 does not: update
  the firmware (see *Living with it*) if the battery empties overnight in sleep.

## What the encryption protects, and what not

- **Protected:** everything on the disk while the laptop is off - the system, the kernels (in the
  encrypted pool, not on the EFI partition), your home, its snapshots. No key is stored anywhere:
  the passphrase typed at boot is the only way in. Swap never holds plain data on the disk (in
  RAM with zram, or a partition encrypted with a new random key at each boot).
- **Not protected while it runs or sleeps:** the keys are in memory then; sleep is suspend to
  RAM (there is no hibernation), so a sleeping laptop is as open as its lock screen.
- **Not protected against tampering:** Secure Boot is off and ZFSBootMenu sits unsigned on the
  unencrypted EFI partition. Someone with a few minutes alone with the laptop could replace it
  with one that records your passphrase, and you would not notice ("evil maid"). Signing
  ZFSBootMenu with your own Secure Boot keys would close that; these scripts do not do it.
- **Readable without the passphrase:** ZFS native encryption encrypts file contents and file
  names, but not the pool's structure: dataset and snapshot names (`gentoo/home/NAME` shows your
  user name; snapshot names show when they were taken), their properties and how much data each
  holds. LUKS under ZFS would hide those too, at the cost of a second layer.
- **Backups** are as safe as the drive they go to: use an encrypted one (a LUKS drive that the
  desktop unlocks, as in *Living with it*).

## Before you start

1. **Back up** everything on the laptop you want to keep.
2. In the firmware setup, **turn Secure Boot off**.
3. Write the Gentoo minimal ISO to a USB stick (`dd`, Ventoy or similar).
4. Decide on: a **host name**, your **user name**, your **time zone**, a **pool passphrase**
   (8+ characters; you type it at every boot - lose it and the data is gone) and a **user
   password**.
5. Look through `unity-apps.list` and the *Settings* block at the top of `install-gentoo.sh`. You
   can also edit the app list later, right before the desktop install (step 15).
6. Optional but handy: a second computer, so you can run the install over SSH and copy and paste.

## Phase 1 - boot the live system

1. Boot the laptop from the USB stick (use the firmware's boot menu key).
2. Network: wired connects by itself; for Wi-Fi run `net-setup` and pick the wireless interface.
   Check with `ping -c 3 gentoo.org`.
3. Run `zfs version`. It must print a version; if it does not, this ISO has no ZFS - get a
   current one.
4. Get the scripts onto the live system, one of these ways:
   - **From GitHub**, straight onto the live system (it is online already):

         wget -O scripts.tar.gz https://github.com/kt97679/gentoo-zfs-laptop/archive/refs/heads/master.tar.gz

     Logging in from a second computer is still worth it (the next way, without the `scp`): you
     can copy and paste, and `ssh-copy-id` carries your key into the installed system.
   - **From a second computer:** on the laptop run `passwd` (a temporary root password, for SSH
     only), `rc-service sshd start` and `ip -4 addr` (note the address). On the other computer:

         ssh-copy-id root@<address>
         scp scripts.tar.gz root@<address>:          # the archive above, downloaded there
         ssh -t root@<address>

     `ssh-copy-id` matters (no key yet: `ssh-keygen` first): the installed system's SSH takes keys
     only, and the installer gives this key to your account. It also keeps the live system's host
     keys, so after the reboot SSH to the same address shows no "host key changed" warning.

   - **From a second USB stick:** find it with `lsblk`, then
     `mkdir /mnt/usb && mount /dev/<sdX1> /mnt/usb && cp /mnt/usb/scripts.tar.gz ~` (the archive above,
     downloaded onto the stick on another computer).
5. Unpack and enter the folder - the installers refuse to run from anywhere else:

       tar xzf scripts.tar.gz && cd gentoo-zfs-laptop-master

6. If the live system has `tmux` (or `screen`), start it now: a dropped SSH connection then does
   not stop the install (`tmux attach` gets you back).

## Phase 2 - the base system

7. Run the installer:

       bash install-gentoo.sh

   It shows a menu of disks, then asks for the host name, user name and time zone (a menu;
   *Other* lets you type any zone). Next it shows a summary - host, user, time zone, CPU level,
   graphics drivers, the memory plan (swap, ZFS cache, build jobs), disk - check it and type
   `YES`. Then the pool passphrase twice and your user
   password twice. After that it runs on its own and ends with **Done** and a list of next steps.

   You can give the answers up front instead, e.g.
   `HOSTNAME_NEW=mylaptop USERNAME=alice TIMEZONE=Europe/Berlin bash install-gentoo.sh`. Also
   recognised: `DISK=/dev/disk/by-id/...` (skips the menu), `BINHOST_ARCH=x86-64`,
   `VIDEO_CARDS=...` (override the detection), `SWAP_GIB=...` and `ARC_MAX_GIB=...` (override the
   memory plan).

   The log is `/root/install-gentoo.log` (also copied into the new system's `/root`). If something
   went wrong, the lines that matter are:

       grep -an '^FAILED\|^!!!\|ERROR' /root/install-gentoo.log \
           | grep -v 'binary packages have been ignored' | tail

   (Portage's notices that some "binary packages have been ignored" are normal - it built those
   packages itself instead - so the second grep leaves them out.)

8. Recommended - check before rebooting (it changes nothing):

       bash check-install.sh 2>&1 | tee /root/check.txt

   Look for: `runtime failures: 0`; a ZFSBootMenu entry first in the boot order; `initramfs ...
   contains zfs and no pool key`; `ZFSBootMenu hooks in the image: ...` (two); `no key file`;
   `keylocation prompt` and `local:key-injection on`; `SSH: keys only; 1 key(s) ...` and
   `SSH: sshd's settings checked`; `N files, all as deployed`; sanoid
   installed. If it prints
   **No ZFSBootMenu entry yet - do NOT reboot**, don't: something failed - see the log.
9. `reboot`, and remove the USB stick.

A download that fails once the install is in its chroot (a dropped connection, a mirror that
is away) does not end the install: it asks whether to try again (`r`), open a shell first (`s`;
`exit` comes back) or stop (`q`). To start the base install over, run `install-gentoo.sh` again: it
lets go of what the earlier run left mounted, and erases the disk once more.

## Phase 3 - first boot (text console)

10. ZFSBootMenu asks for the pool passphrase, once (`Enter passphrase for 'gentoo' (key
    injection):`), and boots. If the firmware shows its own setup
    screen or boot menu instead, pick the internal disk; once logged in, `sudo efibootmgr` lists
    the entries and `sudo efibootmgr -o <ZFSBootMenu's number>,<the others>` puts ZFSBootMenu
    first.
11. Log in as your user. Root has no password (locked); you administer with `sudo`.
12. Wi-Fi: `sudo nmtui`. Wired works by itself.
13. Thunderbolt dock, if you have one: `boltctl list`. If it shows as not stored, run
    `sudo boltctl enroll --policy auto <uuid>`.
    A keyboard on the dock also works in ZFSBootMenu, for the passphrase: its image has the
    Thunderbolt driver, and lets the dock in by itself where the IOMMU protects the memory from it
    (`cat /sys/bus/thunderbolt/devices/domain*/iommu_dma_protection` prints 1).
14. Take a snapshot to come back to: `sudo zfs snapshot -r gentoo@base-install`.

**Coming from another computer:** restore your home now, before the desktop (its per-user setup
then lands on top), with no graphical session running - a running desktop writes its settings
back over the restored ones. For example from a backup drive:
`sudo rsync -aHAX --numeric-ids /run/media/$USER/DRIVE/path/home/$USER/ /home/$USER/`, then
`sudo chmod 755 /home/$USER`. The pool refuses file names that are not valid UTF-8 (old Windows or
CD names): rsync reports them; rename them on the backup with `convmv`. Applications from other
packages keep their data, but some need a nudge: **Firefox** opens a new, empty profile when its
program sits in another place than before (Gentoo's `firefox-bin` is in `/opt/firefox`) - in
`about:profiles` pick your old one and *Set as default profile*, once. Dock icons of applications
whose launcher files are named differently here (`firefox-bin.desktop`, LibreOffice's carry its
version) need pinning again.

## Phase 4 - the desktop

15. The installer left a copy of this folder in your home, under its own name (without GitHub's
    `-master`): `cd ~/gentoo-zfs-laptop`. Edit `unity-apps.list` now if you want different
    applications: one or more package names (`category/name`, see <https://packages.gentoo.org>)
    per line, `#` starts a comment; misspelled or unavailable entries are skipped with a warning.
16. Install the desktop (1-2 hours; it is safe to run again if it gets interrupted):

        sudo bash install-unity.sh

    Log: `/root/install-unity.log`; failing lines as in step 7.
17. At the end it lists packages that are no longer needed. If the list is not empty and looks
    right: `sudo emerge --depclean`.
18. `sudo reboot` - you get the Unity login screen.

## Phase 5 - one-time setup in the desktop

19. **Printer** (network printer, no driver needed): Settings -> Printers may find it by itself.
    The way that is known to work:

        getent ahostsv4 <printer-name>.local        # must print an address
        sudo lpadmin -p MyPrinter -E -v ipps://<printer-name>.local:631/ipp/print -m everywhere

    then print a test page from Settings -> Printers.
20. **Flameshot** (if you kept it): Settings -> Keyboard -> Shortcuts - disable the three
    Screenshot entries, then add a custom shortcut `flameshot gui` on the Print key.
21. **GNOME Text Editor:** Preferences -> turn **Restore session** on. The editor is patched to
    quit without asking about unsaved documents; with this setting on, their text is kept as
    drafts and comes back next time.
22. **Tribler** (if `podman` is in your app list): the panel indicator -> Start (the first start
    builds Tribler's image from its latest release: a few minutes) -> Open. To update it: Stop ->
    Update Tribler image (it does nothing if you have the latest release) -> Start; your settings
    and downloads stay. Downloads go to `~/Downloads/Tribler`, and Tribler
    shows that folder by its real name. After each start the indicator checks that Tribler saves
    there (a `~/.Tribler` brought from another machine can name a folder the container cannot
    write) and resets it if not.
23. **Brave** (optional): in `~/gentoo-zfs-laptop` run `sudo ./deploy --group brave`, then
    `sudo world-update`. It asks you to confirm Brave's signing key: compare the fingerprints with
    <https://brave.com/signing-keys/> before you say yes.
24. **EiskaltDC++** (optional; the Qt 6 fork, as Gentoo has no EiskaltDC++ any more): in
    `~/gentoo-zfs-laptop` run `sudo ./deploy --group eiskaltdcpp`, then `sudo world-update` - it
    writes the package and builds it, and rebuilds it whenever a newer checkout changes how it is
    built (a new revision, e.g. 2.5.6-r1). Releases only by default; for previews put
    `EISKALTDCPP_CHANNEL=pre` in your `local.conf` and deploy. Your existing
    `~/.config/eiskaltdc++` is read (and may be converted) - copy it first. The package carries
    fixes for quitting: as released, File > Quit with a hub connected left the program running
    invisibly (every later start then quit at once), and without one it crashed on the way out;
    and a network connection it never released (seen when quitting from the tray icon) kept it
    waiting for ever. Now each wait of its shutdown gives up after 10 seconds, and a minute after
    quitting it ends itself whatever happens.
25. **Backups to a USB drive** (if you keep them; see Living with it): with the drive unlocked,
    register its backup directory - `sudo backupctl --add /run/media/YOU/LABEL/backups`, or the
    drive's top if your backups are there already - and look at it with `backupctl --list`.
    Other machines are backed up over SSH as you, with your agent at `~/.ssh/agent` (started in
    your session as `ssh-agent -a ~/.ssh/agent`, your key added). But ssh runs as root, so it
    checks root's own `known_hosts`, never asking - and on a new install that is empty: every
    other machine's backup then fails ("Host key verification failed", status 255) while this
    laptop's own go on. Give root the host keys you already trust, then test each machine the
    way the backups connect:

        sudo install -d -m 700 /root/.ssh
        sudo tee -a /root/.ssh/known_hosts < ~/.ssh/known_hosts > /dev/null
        sudo env SSH_AUTH_SOCK="$HOME/.ssh/agent" ssh -o BatchMode=yes "$USER@<machine>" true && echo ok

    For a machine missing from your `known_hosts`, the same `ssh` without `-o BatchMode=yes`
    asks once to accept its key - compare the fingerprint first. A machine with backups on the
    drive already is picked up at the next hour; a new one: `sudo backupctl --run <machine>`.
26. Bluetooth pairing, display settings, your accounts; `eselect news read`.
27. Snapshot the finished desktop: `sudo zfs snapshot -r gentoo@clean-desktop`.

## Living with it

- **Updates:** `sudo world-update`. It syncs the package tree (an hour at most; if a sync fails it
  asks whether to go on with the repositories as they are), snapshots the system (not the homes:
  rolling back an update from ZFSBootMenu leaves your files alone), updates everything, rebuilds
  ZFSBootMenu whenever the kernel or ZFS differs from what it was last built from (so a run that
  stopped early is made good by the next), removes old kernels and unneeded packages, and ends
  with what wants a look: configuration files to merge, news, security advisories, any log over 50
  MB in `/var/log` or the homes that nothing trims, how big atop's history grows, whether every
  machine on a backup drive plugged in now was backed up within a day ("backups:"), each ZFS pool
  (its health and errors, how full - a warning past 80 % - and how long ago it was scrubbed: a
  scrub starts once a month by itself, `/etc/cron.monthly/zfs-scrub`), whether ZFSBootMenu was
  built from the installed kernel and ZFS, and what needs a restart. A step that fails after the
  update itself (rebuilding packages that use old libraries, ZFSBootMenu, cleaning) is reported
  and the run goes on, so its later steps and the report still come. "reboot needed" names the reason: a newer kernel than the running one, the ZFS
  module older than its tools, or what is only read at boot - the C library, firmware and
  microcode, init, elogind, D-Bus, udev - updated since boot; it also creates
  `/run/reboot-required`, which byobu's status bar shows as Ubuntu's does. Services still running
  replaced libraries are named for `sudo rc-service NAME restart` (those it could not restart
  itself, see below); daemons D-Bus starts when needed (udisks, upower), and per user the helpers
  a desktop session's D-Bus starts the same way (gvfsd, dconf-service), for stopping, so that D-Bus
  starts the new copy; other programs by user, by their program's name (firefox-bin, not
  "Isolated Web Co"), for a restart - logging out and in restarts a desktop session's. No reboot needed for those. That part is `checkup`, which
  also runs on its own:
  `sudo checkup`. Last, whether the session's memory cap
  slowed the update (see "What else it sets up"). Plugins (Brave's and EiskaltDC++'s, steps 23 and
  24) live in `/usr/local/etc/world-update.d`. Before anything else it checks the network with
  `net-check` (see "On a network you do not control" below); when the network cannot be used it
  says why and asks before going on without it. At its end it restarts the services still running
  a library or program an update replaced, if they are safe to restart - by default sshd, cron, the
  clock, the system log, ZFS's event daemon, atop, boltd, printing, Avahi and Tor (`RESTART_SERVICES`
  in `local.conf`); so a fix in OpenSSL reaches sshd without a reboot (Gentoo's sshd script checks
  its configuration before it stops the running one, and open SSH sessions stay). Never D-Bus,
  elogind, udev or the display manager, whose restart would end your desktop session: those, and
  the rest, are named in the report (a reboot, or `sudo rc-service NAME restart`). The package tree
  also syncs once a day by itself (cron's daily and monthly jobs run only on the charger). The log
  of `world-update`, `/var/log/world-update.log`, starts afresh each month (or past 20 MB), the six
  before kept compressed; Portage's logs rotate too.
  After each daily sync (also one in which a repository failed) and each `world-update`, the
  number of updates waiting is counted again (`sudo updates-count` counts now). New versions of
  Brave and EiskaltDC++ are not in it: `world-update` finds them when it runs. byobu can show it as Ubuntu's byobu does - `12!`, or `12!!`
  when one fixes a security advisory affecting this system: run `byobu-updates --setup` once, as
  yourself. byobu redraws its status line every second, starting about 140 short programs a
  second with a few terminals open; every 10 seconds is plenty:
  `echo 'set -g status-interval 10' >> ~/.byobu/.tmux.conf` (`~/.config/byobu/` if that is where
  yours is).
- **Your shells after a reboot** (optional): add this as the last line of `~/.bashrc`, and every
  shell in MATE Terminal or byobu that you start from then on notes its folder, its history and the
  command it is running:
  `[ -r /usr/local/bin/shell-sessions ] && . /usr/local/bin/shell-sessions`
  After a reboot (or a freeze) the first terminal says how many shells were open;
  `shell-sessions restore` opens them again: the same windows and tabs, byobu's windows with their
  splits, each in its folder, its own commands first in the history. A command that was cut off is
  typed at the prompt but not started: Enter starts it, Ctrl+U clears it. Shells you left with
  `exit` or Ctrl+D do not come back. `shell-sessions list` shows what there is.
- **On a network you do not control** (a hotel, a café, managed apartment Wi-Fi): `net-check`
  (no sudo needed) says whether the network can be used for updates, and if not, why: not
  connected; names not resolving, with each DNS server asked directly - those this machine uses and
  those the network offers, so it can tell "this network answers only its own DNS server" (with how
  to switch back to it) from "no DNS at all" and "the first server is silent, so every lookup
  waits"; a sign-in page in the way (open any `http://` page in a browser and sign in); HTTPS
  intercepted (an untrusted certificate - nothing is downloaded through it); and rsync blocked, as
  some networks let web traffic through only - then `world-update` and the daily sync fetch the
  package tree over HTTPS instead (`emerge-webrsync`, a signed snapshot). Its sign-in check asks
  `nmcheck.gnome.org` for one line of text, as NetworkManager's own check does on other systems.
  curl and git find names with their own resolver (c-ares, Gentoo's default), not the system's;
  on one such network it took seconds a lookup where the system's took milliseconds, and
  `net-check` says so when it sees that - they still work there, only slower.
  The daily sync skips a network it cannot use and says why in `/var/log/portage-sync.log`; Brave's
  and EiskaltDC++'s plugins give up after a minute without an answer instead of holding up the update.
- **An update cut short** (a failed build, a freeze, an empty battery) leaves a laptop that starts:
  from its snapshot to its end, `world-update` has ZFSBootMenu boot the kernel that is running, and
  gives the boot to the new one in a single step once that kernel's startup image is complete. Run
  `sudo world-update` again to finish. If the half-updated system misbehaves, go back to the snapshot
  from before the update: press Esc during ZFSBootMenu's countdown, Ctrl+S, pick the newest
  `pre-update` one, Ctrl+X, give the copy a name, and boot it. Your home is not touched.
- **If ZFSBootMenu itself does not start** after an update (a black screen before the passphrase
  prompt): open the firmware's boot menu (F12 on a ThinkPad) and pick the internal disk instead of
  *ZFSBootMenu*. That starts the fallback, the last ZFSBootMenu that is known to have started this
  laptop - `update-zbm` never replaces it with the one just built. From there boot as usual (an
  older kernel, or a snapshot from before the update, if the new kernel is the trouble).
- **Never run `zpool upgrade`** until ZFSBootMenu has been rebuilt for the new ZFS
  (`sudo update-zbm`; `world-update` does it for you): an older ZFSBootMenu cannot open an
  upgraded pool, and the laptop would not boot.
- **The pool passphrase** is asked once, by ZFSBootMenu, and handed to the system's own startup
  (its initramfs) in memory for that boot only; no key file exists on the disk or in `/boot`.
  `sudo zfs set local:key-injection=off gentoo` turns that off: then the system asks a
  second time after ZFSBootMenu (`Encrypted ZFS password for gentoo`); `=on` turns it back on.
  (Installs before December 2026 set it as `gentoo-laptop:key-injection`; that old name still
  counts while `local:key-injection` is unset.)
  The same second prompt appears whenever the hand-over cannot be made - the boot goes on. On
  rescue media, `zpool import -N gentoo && zfs load-key gentoo` asks for the passphrase. To change
  it: `sudo zfs change-key gentoo`.
- **When something eats memory or CPU** (a browser tab, say): atop records every process once a
  minute and keeps 28 days in `/var/log/atop`. Replay a moment afterwards with
  `atop -r /var/log/atop/atop_20261118 -b 14:20`, then `m` for memory, `c` for command lines, `t`
  and `T` to step. Its history takes some 15 MB a day on a quiet desktop, up to 150 with many
  browser tabs (world-update's report says how much; `ATOP_DAYS` in `local.conf` keeps fewer days);
  far more means something starts programs all the time: `atopsar -r FILE -P` shows how many a
  second, and this which ones:
  `atop -r FILE -b HH:MM -e HH:MM -P PRG | awk '$9 == "E" {print $8}' | sort | uniq -c | sort -rn | head`.
  While it happens: Brave's own task manager (Shift+Esc) names the tab; if the desktop no longer
  responds, Ctrl+Alt+F2 gives a text console outside the desktop's memory cap - log in, run
  `htop`, kill only the top process.
- **When the display freezes** but the laptop runs on (no mouse, no text console, music still
  playing), hold **left Ctrl + left Alt + Delete for 3 seconds**: the kernel itself sees them and
  restarts the laptop cleanly, services and file systems closed in order. The picture stays frozen
  meanwhile; give it two minutes. If it is still on then, press the same keys again (it restarts at
  once) or hold the power button: ZFS survives both, a program may lose what it had not saved.
  After a boot that ended in any way but an ordinary shutdown or restart (these keys, the power
  button held down, a crash, an empty battery), the next one writes a report by itself, for you or a
  bug report: `/var/log/hang-report/DATE-TIME.txt`. Its first line says how the boot ended, as far
  as the laptop can tell (AMD processors keep the reason for a reset; the held keys are told by
  neither the desktop nor sudo having asked for the restart); then each error once with its first
  and last time, the last log lines and atop's samples up to there. `checkup` mentions it for a
  week; the last 10 are kept. `sudo hang-report 2` prints one for the boot before the previous one, and so on. The
  computer's name and names of programs and networks are in it: look through it before you make it
  public.
- **SSH** takes keys only (`/etc/ssh/sshd_config.d/10-keys-only.conf`); passwords are refused over
  the network. Another computer's key goes into `~/.ssh/authorized_keys` from a session that
  already works, or at the laptop itself.
- **Snapshots** of the system and your home are automatic (sanoid, checked every 15 minutes):
  hourly ones kept for a day, daily for a week, weekly for a month, monthly for three months.
  `zfs list -t snapshot` shows them. `/home/storage`, a dataset of its own for media and other
  large files, gets the same, so a deleted file's space there comes back only after about three
  months. (Every snapshot exists on all of `/`, `/home`, your home and `/home/storage`, which the
  USB backups need when they copy sanoid's snapshots: those from one moment.) `/var/tmp` and the
  container storage are not snapshotted.
  Snapshots you take yourself (steps 14 and 27) are never pruned: they keep the space of what has
  changed since, until you remove them with `sudo zfs destroy -r gentoo@<name>`.
- **Backups to USB drives**: `backupctl` keeps snapshot backups of `/home`, `/etc` and
  `/usr/local/etc` (where `local.conf` lives; skipped on a machine without it) - this
  laptop's, and other machines' over SSH - in a backup directory on each of your drives
  (`backup-host` makes them; it began as backup-script of github.com/kt97679/misc). Register a
  directory once, with the drive unlocked (udisks mounts it at `/run/media/YOU/LABEL`; btrfs,
  ext4 or xfs): `sudo backupctl --add /run/media/YOU/LABEL/backups` (the drive's top works too)
  makes and marks it, adds the drive's UUID to `BACKUP_DRIVES` in `local.conf` and runs deploy.
  `sudo backupctl --run $(hostname -s)` makes this laptop's first backup there; another machine's
  name instead backs it up over SSH as you, with the agent at `~/.ssh/agent` and its host key in
  root's `known_hosts` (Phase 5, step 25: empty on a new install). From then on, every hour at
  :03 while the drive is plugged in and unlocked, each machine with backups in the directory gets
  another (on btrfs a read-only snapshot each, on ext4 or xfs hard-linked copies; older ones
  thinned out). `backupctl --list` shows the directories, their machines and newest backups, and
  marks OLD a machine with no backup for over a day - its backups fail, or the drive was away;
  world-update's report says so too ("backups:"), and with no backup drive plugged in how long ago
  this laptop was last backed up: OLD past a week. `sudo backupctl --remove DIR` forgets one (its
  backups stay). Logs: `/var/log/backupctl.log` (the last run that found a drive), each
  machine's in `/var/log/backup-host`.
- **Battery** (laptops with charge thresholds, such as ThinkPads): on a dock - any Thunderbolt
  device connected - it charges between 75 and 80 %, which is kinder to a battery that lives
  plugged in; anywhere else to 100 % (other limits: `local.conf`). `battery-limits status` shows
  the state; before a trip `sudo battery-limits full` charges to 100 % on the dock too, until you
  undock or reboot. Between the limits the battery says "Not charging": expected - the panel's
  battery icon then shows a plug (a lightning bolt while it charges). That holds away from the
  dock too: a full battery left on the charger is topped up again only below 96 %.
  Laptops without charge thresholds are left alone.
- **Wi-Fi hotspot** for your own devices, say in a hotel that lets one device in per sign-in:
  connect the laptop (the hotel's Wi-Fi and its sign-in page, or a cable), then
  `sudo wifi-hotspot start`. The laptop stays connected and serves a WPA2 network of its own on
  the same Wi-Fi card; it shows the name, the passphrase and a QR code for phones (`sudo
  wifi-hotspot qr` again, `sudo wifi-hotspot status` for the devices connected, `sudo wifi-hotspot
  stop`). By default the name
  is `AndroidAP_` and four digits, like a stock Android phone's hotspot, and the passphrase is
  random - both made up once and kept; `HOTSPOT_SSID`, `HOTSPOT_PASSPHRASE`, the band and the
  channel are `local.conf` settings. From the hotspot, devices reach the internet and, of the
  laptop, only addresses, DNS and ping. It needs a card that runs a station and an access point
  at once (`iw list`, "valid interface combinations"; the ThinkPad P14s Gen 5 AMD's Qualcomm card
  does, connected on 5 GHz while serving on 2.4 GHz); 2.4 GHz works anywhere, 5 GHz once the
  country is known (`iw reg get`).
- **More users:** Settings -> User Accounts, or

      sudo useradd -m -s /bin/bash -G audio,video,usb,input,plugdev NAME    # add wheel for sudo
      sudo passwd NAME

  A hook that useradd runs itself (`/etc/shadow-maint/useradd-post.d/50-zfs-home`) makes the
  new home a ZFS dataset, snapshotted like yours, plus container storage if Podman is installed.
  `sudo userdel NAME` keeps the home; `sudo userdel -r NAME` deletes it with its snapshots.
- **Home folders** are readable by the other users (mode 755, Gentoo's default: `UMASK` in
  `/etc/login.defs`), so you can share files; `chmod 700 ~` makes yours private. Programs keep
  their own secrets (SSH and GnuPG keys, browser profiles) private either way.
- **Your own settings** go in `~/gentoo-zfs-laptop/local.conf`, which git ignores, so updates never
  touch it: `cp local.conf.example local.conf` once, remove the `#` in front of a setting and
  change its value, then `sudo ./deploy`. `local.conf.example` explains every setting - battery
  limits, the size and compression of the compressed swap, zswap, how often atop samples and how
  long it keeps them, the re-dock timings, the desktop's memory cap, the hotspot's name and
  passphrase, your backup drives - and when each takes effect.
  deploy checks every line before installing it as `/usr/local/etc/local.conf`: a misspelt
  name or a bad value stops it. Each laptop keeps its own; one in the folder you install from is
  installed with the system.
- **System files** all come from `files/` (listed in `deploy.list`). Whole configuration files
  (the snapshot schedule, SSH, ZFSBootMenu, the initramfs) are changed there: edit one in
  `~/gentoo-zfs-laptop/files/`, then `sudo ./deploy` in `~/gentoo-zfs-laptop`: it shows every
  difference and asks before installing. `sudo ./deploy --dry-run` only shows. deploy records
  the commit it installed (in `/var/lib/deploy`), and the logs of `world-update` and the daily
  sync start with it - `code 1a2b3c4 (deployed 2026-12-15 11:20)`, with "has changed since" when
  the script running is no longer the file deploy installed.
- **Configuration files after an update:** when a package brings a new version of a file in `/etc`
  that was changed here, `world-update` reports it and `sudo dispatch-conf` shows the difference
  (`z` keeps yours, `u` takes the new one). To keep these rare, this setup leaves the packages'
  files alone and puts its settings next to them, in the `.d` folders (`sshd_config.d`,
  `lightdm.conf.d`, `sudoers.d`, `sysctl.d`...); do the same with yours, for OpenRC in
  `/etc/rc.conf.d/NAME.conf`. The few files it replaces as a whole are left out of the packages
  (`/etc/portage/env/own-configs.conf`), and `/etc/lightdm/lightdm.conf` always follows the
  package. Two still have to be edited in place: `/etc/nsswitch.conf` (finding network printers;
  keep the `mdns_minimal [NOTFOUND=return]` on its `hosts:` line) and `/etc/conf.d/display-manager`
  (keep `DISPLAYMANAGER="lightdm"`).
- **A newer version of the scripts:** in a git clone of the repository, `git pull`, then
  `sudo ./deploy`. From GitHub's archive (step 4): unpack it next to the old folder, copy your
  `local.conf` over and carry over any changes of your own to `files/` (`diff -ru ~/gentoo-zfs-laptop
  <new folder>` shows them), then run `sudo ./deploy` from the new folder and use it from then on.
- **Firmware** (BIOS, and other devices that support it) updates through fwupd:
  `sudo fwupdmgr refresh && sudo fwupdmgr get-updates`, then `sudo fwupdmgr update` - on the
  charger; the reboot applies it. fwupd's daemon starts by itself when needed.
- **Tor** runs from boot as a SOCKS proxy for this machine only, `127.0.0.1:9050` (client only:
  no relay). Apps use it when pointed at it - Telegram's proxy setting, `torsocks` for
  command-line tools; for browsing, Tor Browser rather than a browser routed through it. Check:
  `curl --socks5-hostname 127.0.0.1:9050 https://check.torproject.org/api/ip` (`"IsTor":true`).
  Not wanted: `sudo rc-update del tor default; sudo rc-service tor stop`.

## What else it sets up

So that nothing surprises you: Unity's dash is kept for starting applications - no files, music,
photos or video lens and no extra scopes (and so neither Shotwell nor `locate`, which they pull in),
Zeitgeist without its full-text index (about 130 MiB less) - `unity-lens-meta`, `unity-settings`
and `zeitgeist` in `/etc/portage/package.use/unity` bring them back; the HUD (tapping Alt to search
an application's menus) stays, as its package also runs window-stack-bridge, which per-window
keyboard layouts need (`gsettings set org.compiz.integrated show-hud "['Disabled']"` turns off just
the Alt key); on battery, the firmware's `low-power` profile
and the CPU's power-saving energy preference (`balance_power`), back to balanced on AC: it took a
quiet desktop from about 11-12 W to 7.5 W (`power-saving status` shows it, `POWER_SAVING=0` in
`local.conf` turns it off); compressed swap in RAM (zram) and no swap partition - under 16 GB of
RAM instead an encrypted swap partition with zswap (its key is new at each boot, so there is no
hibernation); the ZFS read cache capped (`ARC_MAX_GIB`); a soft memory cap
on each desktop session, 5/8 of RAM (systemd's `MemoryHigh` without systemd; `SESSION_MEMORY_HIGH`
in `local.conf` changes it); network settings so that a dock's Ethernet and the Wi-Fi can be on the
same network at once without NetworkManager dropping both addresses; a small helper that puts
windows back where they were when you re-dock; container images (with Podman) in
/var/lib/containers/<user>, outside your home, so backups of /home skip them; local patches to GNOME
Text Editor (step 21) and to the battery indicator (a plug on external power when the battery is not
charging); the selected tab in GTK 3 programs such as MATE Terminal drawn orange with bold white
text, as the Ubuntu themes barely mark it (GTK 3 has no system-wide stylesheet, so the installer
adds one line to your `~/.config/gtk-3.0/gtk.css`, which imports `/usr/local/share/gtk3-tabs.css`;
new accounts get it from `/etc/skel`; delete the line to go without); Android phones in "File
transfer" mode (MTP) in the file manager, as on Ubuntu (gvfs built with `mtp`); sudo through the
`wheel` group with root locked; fwupd for firmware updates; a few admin tools (nmap, tcpdump,
byobu, vim, git, tmux, htop) and btrfs-progs (mkfs.btrfs, btrfs scrub) for drives formatted with
btrfs. The comments at the top of each script and of each file in `files/` explain the details.
