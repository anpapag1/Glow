# The disk image's window, read by dmgbuild from release.sh. The picture is drawn by dmg.swift.
app = defines["app"]
format = "UDZO"
files = [app]
symlinks = {"Applications": "/Applications"}
icon = "assets/Glow.icns"
background = "assets/dmg.tiff"
window_rect = ((240, 160), (720, 492))        # 32 of it is the title bar
default_view = "icon-view"
show_status_bar = show_tab_view = show_toolbar = show_pathbar = show_sidebar = False
icon_size = 112
text_size = 13
icon_locations = {"Glow.app": (190, 270), "Applications": (530, 270)}
# No hide_extensions: it writes a Finder note onto the app, which breaks its signature.
