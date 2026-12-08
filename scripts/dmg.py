import os

app = os.path.abspath(".build/package/Ad Zero.app")
files = [app]
symlinks = {"Applications": "/Applications"}
icon_locations = {"Ad Zero.app": (165, 187), "Applications": (475, 187)}
window_rect = ((200, 150), (640, 380))
background = os.path.abspath("Resources/background.png")
icon_size = 108
text_size = 13
format = "ULFO"
filesystem = "HFS+"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
default_view = "icon-view"
include_icon_view_settings = True
include_list_view_settings = False
