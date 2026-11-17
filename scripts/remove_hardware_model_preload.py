"""Remove only the known live PreLoadFcn without executing Simulink callbacks.

This is a narrow offline archive repair, not a general SLX editing API. Every
uncompressed member is SHA-256 checked before atomic replacement. No load,
build, connection, camera, or actuator API is used.
"""
import argparse
import hashlib
import os
from pathlib import Path
import tempfile
import xml.etree.ElementTree as ET
import zipfile

MEMBER = 'simulink/blockdiagram.xml'
CALLBACK = b'<P Name="PreLoadFcn">app(&apos;configs/app/config_main.json&apos;)</P>'


def repair_model(model):
    """Return whether the exact known callback was removed; refuse other code."""
    model = Path(model).resolve(strict=True)
    original_archive = model.read_bytes()
    with zipfile.ZipFile(model) as source:
        entries = source.infolist()
        names = [entry.filename for entry in entries]
        if len(set(names)) != len(names):
            raise ValueError('Duplicate ZIP member names are not supported')
        original = {name: source.read(name) for name in names}
        xml = original[MEMBER]
        callbacks = ET.fromstring(xml).findall('.//P[@Name="PreLoadFcn"]')
        if not callbacks:
            return False
        if len(callbacks) != 1 or xml.count(CALLBACK) != 1:
            raise ValueError('Expected exactly the known live app PreLoadFcn; archive unchanged')
        repaired = xml.replace(CALLBACK, b'', 1)
        if ET.fromstring(repaired).findall('.//P[@Name="PreLoadFcn"]'):
            raise ValueError('PreLoadFcn remains after repair')
        fd, temporary = tempfile.mkstemp(prefix=model.stem + '-', suffix='.slx', dir=model.parent)
        os.close(fd)
        try:
            with zipfile.ZipFile(temporary, 'w') as destination:
                destination.comment = source.comment
                for entry in entries:
                    destination.writestr(entry, repaired if entry.filename == MEMBER else original[entry.filename])
            with zipfile.ZipFile(temporary) as verified:
                if verified.namelist() != names or verified.testzip() is not None:
                    raise ValueError('Repaired ZIP membership or integrity differs')
                for name in names:
                    expected = repaired if name == MEMBER else original[name]
                    if hashlib.sha256(verified.read(name)).digest() != hashlib.sha256(expected).digest():
                        raise ValueError(f'Unexpected archive member change: {name}')
            if model.read_bytes() != original_archive:
                raise ValueError('Source model changed during repair')
            # Only the exact element bytes differ; all surrounding XML remains intact.
            # Close the source ZIP before replacing it on Windows.
        except BaseException:
            Path(temporary).unlink(missing_ok=True)
            raise
    try:
        os.replace(temporary, model)
    finally:
        Path(temporary).unlink(missing_ok=True)
    return True


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('model', type=Path)
    args = parser.parse_args()
    print('Removed live PreLoadFcn.' if repair_model(args.model) else 'No PreLoadFcn; unchanged.')
