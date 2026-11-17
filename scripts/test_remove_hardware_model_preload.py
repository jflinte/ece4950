"""Offline regression checks for the one-time SLX preload repair."""
import hashlib
import importlib.util
from pathlib import Path
import tempfile
import unittest
import zipfile

SCRIPT = Path(__file__).with_name('remove_hardware_model_preload.py')
EXACT = b'<P Name="PreLoadFcn">app(&apos;configs/app/config_main.json&apos;)</P>'


class PreloadRepairTests(unittest.TestCase):
    def test_repair_preserves_members(self):
        spec = importlib.util.spec_from_file_location('preload_repair', SCRIPT)
        helper = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(helper)
        with tempfile.TemporaryDirectory() as folder:
            model = Path(folder) / 'model.slx'
            original = b'<Model>\n  ' + EXACT + b'\n<P Name="InitFcn">keep();</P></Model>'
            with zipfile.ZipFile(model, 'w') as archive:
                archive.comment = b'keep archive comment'
                archive.writestr('simulink/blockdiagram.xml', original)
                archive.writestr('simulink/systems/system_root.xml', b'unchanged startup and pins')
                archive.writestr('binary.bin', bytes(range(256)))
            with zipfile.ZipFile(model) as archive:
                before = {name: archive.read(name) for name in archive.namelist()}
            self.assertTrue(helper.repair_model(model))
            with zipfile.ZipFile(model) as archive:
                self.assertEqual(set(archive.namelist()), set(before))
                self.assertEqual(archive.comment, b'keep archive comment')
                for name, data in before.items():
                    expected = original.replace(EXACT, b'', 1) if name == 'simulink/blockdiagram.xml' else data
                    self.assertEqual(hashlib.sha256(archive.read(name)).digest(), hashlib.sha256(expected).digest())
            first = model.read_bytes()
            self.assertFalse(helper.repair_model(model))
            self.assertEqual(model.read_bytes(), first, 'Repeat repair must not rewrite the archive')
            with zipfile.ZipFile(model, 'w') as archive:
                archive.writestr('simulink/blockdiagram.xml', b'<Model><P Name="PreLoadFcn">unexpected()</P></Model>')
            unsafe = model.read_bytes()
            with self.assertRaises(ValueError):
                helper.repair_model(model)
            self.assertEqual(model.read_bytes(), unsafe)


if __name__ == '__main__':
    unittest.main()
