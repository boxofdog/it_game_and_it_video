extends "res://tools/capture/capture_base.gd"
## The debug menu open with a button focused (as a gamepad leaves it), the
## whole screen: <out>/menu.png. MENU_BUTTON picks the button by its text
## (default: the first in the first tab).


func run() -> void:
	var menu: DebugMenu = root.find_child("DebugMenu", true, false)
	menu.set_open(true)
	var want := OS.get_environment("MENU_BUTTON")
	var tabs := menu.find_child("Tabs", true, false) as TabContainer
	for t in menu.tab_count():
		for b: Button in tabs.get_child(t).find_children("*", "Button", true, false):
			if b.text == want:
				menu.show_tab(t)
				await process_frame
				b.grab_focus()
	await settle(10)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir + "/menu.png")
