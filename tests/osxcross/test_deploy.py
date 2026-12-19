import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "docker/osxcross"))
from deploy import Deployment


class DeploymentTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.qt = self.root / "qt"
        self.app = self.root / "Test.app"
        self.deployment = Deployment(self.app, self.qt, "arm64", "14.4", "install_name_tool")
        self.deployment.frameworks.mkdir(parents=True)

    def test_library_alias_resolves_to_staged_binary(self):
        real = self.deployment.frameworks / "libexample.1.0.dylib"
        real.touch()
        (real.parent / "libexample.1.dylib").symlink_to(real.name)
        self.assertEqual(self.deployment.resolve("@rpath/libexample.1.dylib"), real)

    def test_external_alias_rejected(self):
        outside = self.root / "libexample.dylib"
        outside.touch()
        (self.deployment.frameworks / outside.name).symlink_to(outside)
        with self.assertRaisesRegex(RuntimeError, "External framework alias"):
            self.deployment.resolve("@rpath/libexample.dylib")

    def test_qml_copies_target_module_and_omits_debug(self):
        module = self.qt / "qml/QtQuick/Controls"
        module.mkdir(parents=True)
        (module / "qmldir").write_text("module QtQuick.Controls")
        (module / "libplugin.dylib").touch()
        (module / "libplugin_debug.dylib").touch()
        self.deployment.qml_roots = [self.root / "src"]
        self.deployment.qt_host = self.root / "host"
        with patch("deploy.output", return_value='[{"type":"module","path":"' + str(module) + '"}]'):
            self.deployment.stage_qml(self.root / "bundle")
        self.assertTrue((self.root / "bundle/QtQuick/Controls/libplugin.dylib").is_file())
        self.assertFalse((self.root / "bundle/QtQuick/Controls/libplugin_debug.dylib").exists())

    def test_unknown_qt_import_fails_closed(self):
        (self.qt / "qml").mkdir(parents=True)
        self.deployment.qml_roots = [self.root / "src"]
        self.deployment.qt_host = self.root / "host"
        with patch("deploy.output", return_value='[{"type":"module","name":"QtQuick.Unknown"}]'):
            with self.assertRaisesRegex(RuntimeError, "Unresolved Qt QML import"):
                self.deployment.stage_qml(self.root / "bundle")


if __name__ == "__main__":
    unittest.main()
