# Plug icons for the battery indicator

`ubuntu-mono-dark/status/{16,22,24}/unity-battery-NNN-plugged.svg`: the battery as Unity's panel shows it
(the ubuntu-mono-dark icon theme) with a plug over the level, for a battery on external power that is not
charging. `files/indicator-power-plugged.patch` makes the indicator ask for them; `deploy` installs them
under `/usr/local/share/icons/ubuntu-mono-dark/`, where GTK finds them as part of that theme.

They are ubuntu-mono-dark's own `unity-battery-NNN-charging.svg` (Ubuntu's ubuntu-mono 24.04) with the
lightning bolt replaced by a plug drawn on the same pixel grid; nothing else is changed.

Copyright 2004-2012 Canonical Ltd.; the plug 2026. Like the theme's artwork, these icons are under the
Creative Commons Attribution-ShareAlike 3.0 license or any later version
(<https://creativecommons.org/licenses/by-sa/3.0/>) - not the MIT license of the rest of this repository.
