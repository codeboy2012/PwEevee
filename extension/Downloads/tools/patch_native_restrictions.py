"""Guard native restriction updates in a verified Spotify binary.

A small leaf trampoline in verified zero-filled __TEXT header padding clamps the
six-argument setter's two nonnegative music limits before the original setter.
No runtime code writes, extra imports, polling, key material or episode changes.
"""
import struct
from dataclasses import dataclass

PREFERRED = 0x100000000


@dataclass(frozen=True)
class Profile:
    """One Spotify build whose native download entry points were verified."""
    version: str
    uuid: bytes
    setter: int
    cave: int
    original: bytes
    key_call_site: int
    key_window: int
    key_original: bytes
    trace: bool
    state_base: int
    queue_flags_offset: int
    manager_vtable: int


PROFILE_190 = Profile(
    version='9.1.90', uuid=bytes.fromhex('fbce22c17e1b3e0d9be866ff9291943e'),
    setter=0x101d1debc, cave=0x100023f00,
    original=bytes.fromhex('e6031eaa8f3ef495fe0306aafd7b11a9'),
    key_call_site=0x103594f60, key_window=0x103594f54,
    key_original=bytes.fromhex('e4e30191e5c30091e00317aa2200805220013fd6a18301d1'),
    trace=True, state_base=0x2b0, queue_flags_offset=0x220, manager_vtable=0x10ca326c8)

PROFILE_924 = Profile(
    version='9.2.4', uuid=bytes.fromhex('d7a6a3ae1b3a3f7c9f9029d39340d28e'),
    setter=0x104dc5bec, cave=0x100023f00,
    original=bytes.fromhex('e6031eaaaf607095fe0306aafd7b11a9'),
    key_call_site=0x10643c460, key_window=0x10643c454,
    key_original=bytes.fromhex('e4e30191e5c30091e00317aa2200805220013fd6a18301d1'),
    trace=False, state_base=0x340, queue_flags_offset=0, manager_vtable=0)

PROFILES = {profile.uuid: profile for profile in (PROFILE_190, PROFILE_924)}

# Backwards-compatible constants for the original 9.1.90 profile.
SETTER = PROFILE_190.setter
CAVE = PROFILE_190.cave
ORIGINAL = PROFILE_190.original
UUID = PROFILE_190.uuid
MINIMUM_TRACKS = 1_000_000
# The setter accepts signed int32 seconds even though its stored field is int64.
MINIMUM_MUSIC_DURATION_SECONDS = (1 << 31) - 1


def branch(source, destination):
    delta = destination - source
    if delta % 4 or not -(1 << 27) <= delta < (1 << 27):
        raise ValueError('Branch out of range')
    return 0x14000000 | ((delta // 4) & 0x3ffffff)


def trampoline(cave=CAVE, setter=SETTER):
    # Negative/sentinel pairs remain unchanged. All six public arguments except
    # the two clamped nonnegative music arguments retain their original values.
    words = []
    original_index = 10
    for register in (1, 2):
        pc = cave + 4 * len(words)
        delta = (cave + 4 * original_index - pc) // 4
        words.append(0x37000000 | (31 << 19) | ((delta & 0x3fff) << 5) | register)  # tbnz wN,#31,original
    words += [
        0x52800000 | ((MINIMUM_MUSIC_DURATION_SECONDS & 0xffff) << 5) | 7,
        0x72a00000 | ((MINIMUM_MUSIC_DURATION_SECONDS >> 16) << 5) | 7,
        0x6b00001f | (7 << 16) | (1 << 5),
        0x1a800000 | (7 << 16) | (0xa << 12) | (1 << 5) | 1,
        0x52800000 | ((MINIMUM_TRACKS & 0xffff) << 5) | 7,
        0x72a00000 | ((MINIMUM_TRACKS >> 16) << 5) | 7,
        0x6b00001f | (7 << 16) | (2 << 5),
        0x1a800000 | (7 << 16) | (0xa << 12) | (2 << 5) | 2,
        0xaa1e03e6,                      # original mov x6,x30
    ]
    words.append(branch(cave + len(words) * 4, setter + 4))
    return struct.pack('<' + 'I' * len(words), *words)


def layout(data):
    magic, cpu, _, _, count, size = struct.unpack_from('<6I', data)
    if magic != 0xfeedfacf or cpu != 0x100000c:
        raise ValueError('Expected thin arm64 Mach-O')
    cursor = 32
    segments = []
    first_section = len(data)
    uuid = None
    for _ in range(count):
        command, length = struct.unpack_from('<II', data, cursor)
        if length < 8 or cursor + length > 32 + size:
            raise ValueError('Invalid load command')
        if command == 0x19:
            name = data[cursor+8:cursor+24].split(b'\0')[0]
            vm, vmsize, fileoff, filesize = struct.unpack_from('<QQQQ', data, cursor+24)
            maxprot, initprot, nsections = struct.unpack_from('<III', data, cursor+56)
            segments.append((name, vm, vmsize, fileoff, filesize, initprot))
            for i in range(nsections):
                section = cursor + 72 + i * 80
                offset = struct.unpack_from('<I', data, section + 48)[0]
                if offset:
                    first_section = min(first_section, offset)
        elif command == 0x1b:
            uuid = data[cursor+8:cursor+24]
        cursor += length
    if cursor != 32 + size:
        raise ValueError('Invalid load command size')
    return cursor, first_section, segments, uuid


def patch_at(data, setter, cave, expected):
    commands_end, first_section, segments, _ = layout(data)
    text = next(s for s in segments if s[0] == b'__TEXT')
    _, vm, _, fileoff, filesize, protection = text
    def offset(address, size):
        if not vm <= address or address + size > vm + filesize:
            raise ValueError('Patch outside file-backed __TEXT')
        return fileoff + address - vm
    stub = trampoline(cave, setter)
    start, target = offset(setter, len(expected)), offset(cave, len(stub))
    if protection & 5 != 5 or not commands_end <= target or target + len(stub) > first_section:
        raise ValueError('No executable header padding')
    if any(data[target:target+len(stub)]):
        raise ValueError('Header padding occupied')
    if data[start:start+len(expected)] != expected:
        raise ValueError('Native setter bytes differ')
    result = bytearray(data)
    result[target:target+len(stub)] = stub
    struct.pack_into('<I', result, start, branch(setter, cave))
    return bytes(result), {'setter': hex(setter), 'trampoline': hex(cave), 'trampoline_bytes': len(stub),
        'original_instruction': expected[:4].hex(), 'minimum_tracks': MINIMUM_TRACKS,
        'minimum_music_duration_seconds': MINIMUM_MUSIC_DURATION_SECONDS, 'negative_sentinels_unchanged': True}


def profile_for(data):
    """The profile whose UUID matches this thin arm64 executable, or None."""
    try:
        return PROFILES.get(layout(data)[3])
    except (ValueError, struct.error):
        return None


def patch(data, profile=None):
    profile = profile or profile_for(data)
    if not profile or layout(data)[3] != profile.uuid:
        raise ValueError('Unsupported Spotify UUID')
    if patched(data, profile):
        # Building from an IPA this pipeline already patched: the cave and the branch are its own work.
        stub = trampoline(profile.cave, profile.setter)
        return data, {'setter': hex(profile.setter), 'trampoline': hex(profile.cave), 'trampoline_bytes': len(stub),
            'original_instruction': profile.original[:4].hex(), 'minimum_tracks': MINIMUM_TRACKS,
            'minimum_music_duration_seconds': MINIMUM_MUSIC_DURATION_SECONDS, 'negative_sentinels_unchanged': True,
            'already_patched': True}
    return patch_at(data, profile.setter, profile.cave, profile.original)


def patched(data, profile=None):
    """True when the cave holds exactly this trampoline and the setter starts with its branch."""
    profile = profile or profile_for(data)
    if not profile:
        return False
    _, _, segments, _ = layout(data)
    text = next(s for s in segments if s[0] == b'__TEXT')
    _, vm, _, fileoff, filesize, _ = text
    def offset(address, size):
        if not vm <= address or address + size > vm + filesize:
            raise ValueError('Patch outside file-backed __TEXT')
        return fileoff + address - vm
    stub = trampoline(profile.cave, profile.setter)
    start = offset(profile.cave, len(stub))
    return (data[start:start + len(stub)] == stub
            and struct.unpack_from('<I', data, offset(profile.setter, 4))[0] == branch(profile.setter, profile.cave))


def guard_header(profile=None):
    profile = profile or PROFILE_190
    stub = trampoline(profile.cave, profile.setter)
    as_bytes = lambda b: ','.join(f'0x{x:02x}' for x in b)
    return ('// Generated by tools/patch_native_restrictions.py; checked by the build.\n'
        '#pragma once\n#include <stdint.h>\n'
        f'static const uintptr_t SAPRestrictionCaveOffset=0x{profile.cave-PREFERRED:x};\n'
        f'static const uint8_t SAPGuardedSetterHead[]={{{as_bytes(struct.pack("<I", branch(profile.setter,profile.cave)))}}};\n'
        f'static const uint8_t SAPRestrictionTrampoline[]={{{as_bytes(stub)}}};\n')


def profile_fingerprint(profile):
    """Stable ASCII identity for every native constant the companion compiles in."""
    return ':'.join((profile.version, profile.uuid.hex(), hex(profile.setter), hex(profile.cave),
                     hex(profile.key_call_site), hex(profile.state_base), hex(profile.queue_flags_offset),
                     hex(profile.manager_vtable), 'trace' if profile.trace else 'no-trace'))


def native_profile_header(profile):
    """Runtime constants used by NativeOffline.m for the target build."""
    def values(data):
        return ','.join(f'0x{x:02x}' for x in data)
    return ('// Generated by tools/patch_native_restrictions.py; checked by the build.\n'
            '#pragma once\n#include <stdint.h>\n'
            f'#define SAPDownloadsSpotifyVersion "{profile.version}"\n'
            f'#define SAPDownloadsProfileFingerprint "{profile_fingerprint(profile)}"\n'
            f'static const uint8_t SAPDownloadsUUID[]={{{values(profile.uuid)}}};\n'
            f'#define SAPNativeSetterOffset 0x{profile.setter-PREFERRED:x}\n'
            f'static const uint8_t SAPNativeSetterCode[]={{{values(profile.original)}}};\n'
            f'#define SAPNativeStateBase 0x{profile.state_base:x}\n'
            f'#define SAPNativeQueueFlagsOffset 0x{profile.queue_flags_offset:x}\n'
            f'#define SAPNativeManagerVtable 0x{profile.manager_vtable:x}\n'
            f'#define SAPNativeTraceAvailable {1 if profile.trace else 0}\n'
            f'#define SAPKeyRequestOffset 0x{profile.key_call_site-PREFERRED:x}\n')


def limits_header():
    return ('// Generated by tools/patch_native_restrictions.py; checked by the build.\n'
        '#pragma once\n'
        f'#define SAPMinimumTrackLimit {MINIMUM_TRACKS}\n'
        f'#define SAPMinimumMusicDurationSeconds {MINIMUM_MUSIC_DURATION_SECONDS}\n')
