#!/usr/bin/env python3
"""build_games_json.py sürüm tek kaynak davranışı (T-63). Çalıştırma: python3 tools/test_build_games_json.py"""
import json
import os
import subprocess
import sys
import tempfile
import unittest

TOOL = os.path.join(os.path.dirname(os.path.abspath(__file__)), "build_games_json.py")
BASE = {"slug": "g", "title": "G", "tagline": "t", "thumbnail": "x", "path": "games/g/", "players": "1",
        "modes": ["bot"], "engine": "Godot 4", "authors": ["a"], "tags": ["t"]}


def make_root(game, project_godot=None):
    root = tempfile.mkdtemp()
    d = os.path.join(root, "games", "g")
    os.makedirs(d)
    json.dump(game, open(os.path.join(d, "game.json"), "w"))
    if project_godot is not None:
        open(os.path.join(d, "project.godot"), "w").write(project_godot)
    os.makedirs(os.path.join(root, "site"))
    return root


def run(root, *extra):
    return subprocess.run([sys.executable, TOOL, "--root", root, *extra], capture_output=True, text=True)


def godot(version):
    return f'config_version=5\n\n[application]\n\nconfig/name="G"\nconfig/version="{version}"\n\n[display]\n\nconfig/version="yanlis"\n'


def out_version(root):
    return json.load(open(os.path.join(root, "site", "games.json")))[0]["version"]


class VersionSource(unittest.TestCase):
    def test_version_comes_from_project_godot(self):
        root = make_root(dict(BASE), godot("2.3.4-dev"))
        self.assertEqual(run(root).returncode, 0)
        self.assertEqual(out_version(root), "2.3.4-dev")   # [display] altındaki aynı adlı anahtar yok sayılır

    def test_matching_game_json_version_is_accepted(self):
        root = make_root({**BASE, "version": "1.0.0"}, godot("1.0.0"))
        self.assertEqual(run(root).returncode, 0)

    def test_conflicting_game_json_version_fails(self):
        root = make_root({**BASE, "version": "1.0.0"}, godot("1.1.0-dev"))
        r = run(root)
        self.assertEqual(r.returncode, 1)
        self.assertIn("çelişiyor", r.stderr)

    def test_godot_project_without_version_fails(self):
        root = make_root(dict(BASE), 'config_version=5\n\n[application]\n\nconfig/name="G"\n')
        self.assertEqual(run(root).returncode, 1)

    def test_non_godot_game_keeps_game_json_version(self):
        root = make_root({**BASE, "version": "0.9.0"})
        self.assertEqual(run(root).returncode, 0)
        self.assertEqual(out_version(root), "0.9.0")
        root2 = make_root(dict(BASE))
        self.assertEqual(run(root2).returncode, 1)   # Godot yok ve version yok

    def test_check_detects_version_bump(self):
        root = make_root(dict(BASE), godot("1.0.0"))
        run(root)
        self.assertEqual(run(root, "--check").returncode, 0)
        open(os.path.join(root, "games", "g", "project.godot"), "w").write(godot("1.1.0"))
        self.assertEqual(run(root, "--check").returncode, 1)   # site/games.json eskide kaldı → tutarlılık hatası


if __name__ == "__main__":
    unittest.main()
