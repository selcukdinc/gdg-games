extends GutTest

const MenuScript := preload("res://scripts/ui/menu.gd")
## T-67: Hakkında ekranındaki geliştirici fotoğrafı ve araç logoları proje içinde bulunmalı (çalışma anında dış çekim yok).


func test_about_assets_exist_in_project() -> void:
	for p in ["res://assets/ui/about/dev_avatar.webp", "res://assets/ui/about/logo_antigravity.svg", "res://assets/ui/about/logo_claude.svg"]:
		assert_true(ResourceLoader.exists(p), "eksik: %s" % p)


func test_about_urls_are_https() -> void:
	for u in [MenuScript.DEV_URL, MenuScript.ANTIGRAVITY_URL, MenuScript.CLAUDE_URL]:
		assert_true(str(u).begins_with("https://"), u)
