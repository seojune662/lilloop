# dmgbuild settings for the LIL LOOP disk image. Scripts/release.sh passes
# the staged app and the background as defines.
import os

app = defines['app']
name = os.path.basename(app)

format = 'UDZO'
filesystem = 'HFS+'
# The Applications item is a Finder alias made by makealias.swift, next to the app.
files = [app, os.path.join(os.path.dirname(app), 'Applications')]
icon = os.path.join(app, 'Contents/Resources/Loop.icns')   # the volume's own icon
background = defines['background']

# The background is 660 x 420 points; under the title bar the window shows its top part.
window_rect = ((200, 140), (660, 428))
default_view = 'icon-view'
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_icon_preview = False
include_icon_view_settings = True
include_list_view_settings = False
arrange_by = None
label_pos = 'bottom'
text_size = 13
icon_size = 128
icon_locations = {name: (170, 180), 'Applications': (490, 180)}
