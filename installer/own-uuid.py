"""Gives a Mac program its own LC_UUID, made from the name passed: own-uuid.py <program> <name>.

.NET copies one ready-made starter into every app, UUID included, and macOS tells apps apart by that
UUID for the Local Network permission (Apple TN3179). Sharing it with other apps, the installer could
be refused the network even when switched on in the settings. Run before signing."""
import struct, sys, uuid

path, name = sys.argv[1:]
with open(path, 'r+b') as f:
    magic, _, _, _, count = struct.unpack('<5I', f.read(20))
    assert magic == 0xFEEDFACF, 'not a 64-bit Mac program'
    at = 32
    for _ in range(count):
        f.seek(at)
        command, size = struct.unpack('<2I', f.read(8))
        if command == 0x1B:  # LC_UUID
            f.write(uuid.uuid5(uuid.NAMESPACE_DNS, name).bytes)
            break
        at += size
    else:
        sys.exit('no LC_UUID')
