"""Install the verified offline key-request argument for a supported Spotify build.

9.1.90 also gets a runtime-selectable fixed build-time trampoline: it saves its
live registers, reads a C atomic in SpotifyAudioProbe, then executes the
original virtual call. 9.2.4 installs the direct mode-0 instruction at its
verified call site. No executable page is changed later.
"""
import struct
import subprocess
import tempfile
from pathlib import Path

from patch_native_restrictions import PROFILE_190, branch, layout, profile_for

PREFERRED = 0x100000000
CALL_SITE = 0x103594F60
WINDOW = 0x103594F54
ORIGINAL = bytes.fromhex('e4e30191e5c30091e00317aa2200805220013fd6a18301d1')
PROVIDER = 0x1083DE7B0
PROVIDER_HEAD = bytes.fromhex('ff0306d1fc6f12a9fa6713a9f85f14a9f65715a9f44f16a9fd7b17a9fdc30591f50305aaf40300aaf70308aa08404239')
MAPPING = 0x1083DE894
MAPPING_BYTES = bytes.fromhex('f60301aa5f080071480080520815881a5f0000711c159f1a')
CAVE = 0x100023D00
TRACE_CAVE = 0x100023700   # where patch_native_trace keeps its request stub, once that patch runs
DLSYM_STUB = 0x109B65B68
DLSYM_STUB_HEAD = bytes.fromhex('70840190106a42f900021fd6')
SELECTOR_NAME = b'SAPCurrentKeyRequestMode\0'
ASSEMBLY = Path(__file__).with_name('key_mode_trampoline.S')


def _compiled_template():
    with tempfile.TemporaryDirectory(prefix='pixie-key-thunk-') as directory:
        obj = Path(directory) / 'thunk.o'
        sdk = subprocess.check_output(['xcrun', '--sdk', 'iphoneos', '--show-sdk-path'], text=True).strip()
        subprocess.run(['xcrun', 'clang', '-c', '-arch', 'arm64', '-target', 'arm64-apple-ios15.0',
                        '-isysroot', sdk, str(ASSEMBLY), '-o', str(obj)], check=True)
        data = obj.read_bytes()
    cursor = 32
    for _ in range(struct.unpack_from('<I', data, 16)[0]):
        command, length = struct.unpack_from('<II', data, cursor)
        if command == 0x19:
            section_count = struct.unpack_from('<I', data, cursor + 64)[0]
            for index in range(section_count):
                section = cursor + 72 + index * 80
                if data[section:section + 16].split(b'\0')[0] != b'__text':
                    continue
                size = struct.unpack_from('<Q', data, section + 40)[0]
                offset = struct.unpack_from('<I', data, section + 48)[0]
                relocations = struct.unpack_from('<I', data, section + 60)[0]
                if relocations:
                    raise ValueError('Key trampoline contains unresolved relocations')
                blob = data[offset:offset + size]
                if not blob.endswith(SELECTOR_NAME) or len(blob) > 0x200:
                    raise ValueError('Unexpected key trampoline template')
                return blob
        cursor += length
    raise ValueError('Key trampoline text section absent')


def trampoline():
    out = bytearray(_compiled_template())
    words = [struct.unpack_from('<I', out, i)[0] for i in range(0, len(out) & ~3, 4)]
    adrp = words.index(0x90000010) * 4
    if words[adrp // 4 + 1] != 0x91000210:
        raise ValueError('dlsym call template differs')
    page_delta = (DLSYM_STUB >> 12) - ((CAVE + adrp) >> 12)
    if not -(1 << 20) <= page_delta < (1 << 20):
        raise ValueError('dlsym page out of adrp range')
    struct.pack_into('<I', out, adrp,
                     0x90000010 | ((page_delta & 3) << 29) | (((page_delta >> 2) & 0x7FFFF) << 5))
    struct.pack_into('<I', out, adrp + 4, 0x91000210 | ((DLSYM_STUB & 0xFFF) << 10))
    # The final self-branch is unique; return to the unmodified blr x9.
    terminator = out.index(struct.pack('<I', 0x14000000), 0x70)
    if terminator + 4 != out.index(SELECTOR_NAME):
        raise ValueError('Key trampoline terminator differs')
    struct.pack_into('<I', out, terminator, branch(CAVE + terminator, CALL_SITE + 4))
    return bytes(out)


def _offset(segments, address, size):
    for name, vm, _, fileoff, filesize, protection in segments:
        if name == b'__TEXT' and vm <= address and address + size <= vm + filesize and protection & 5 == 5:
            return fileoff + address - vm
    raise ValueError('Expected executable file-backed text')


def _verify_dlsym_binding(data):
    cursor = 32
    symtab = dysym = stubs = None
    for _ in range(struct.unpack_from('<I', data, 16)[0]):
        command, length = struct.unpack_from('<II', data, cursor)
        if command == 2:
            symtab = struct.unpack_from('<IIII', data, cursor + 8)
        elif command == 0xB:
            dysym = struct.unpack_from('<IIIIIIIIIIIIIIIIII', data, cursor + 8)
        elif command == 0x19:
            for index in range(struct.unpack_from('<I', data, cursor + 64)[0]):
                section = cursor + 72 + index * 80
                if data[section:section + 16].split(b'\0')[0] == b'__stubs':
                    address, size = struct.unpack_from('<QQ', data, section + 32)
                    first, width = struct.unpack_from('<II', data, section + 68)
                    if address <= DLSYM_STUB < address + size:
                        stubs = (address, first, width)
        cursor += length
    if not symtab or not dysym or not stubs:
        raise ValueError('Cannot verify dlsym import binding')
    address, first, width = stubs
    if width != 12 or (DLSYM_STUB - address) % width:
        raise ValueError('dlsym stub layout changed')
    index = struct.unpack_from('<I', data, dysym[12] + 4 * (first + (DLSYM_STUB - address) // width))[0]
    if index >= symtab[1]:
        raise ValueError('dlsym indirect symbol index invalid')
    string = symtab[2] + struct.unpack_from('<I', data, symtab[0] + 16 * index)[0]
    if data[string:data.index(b'\0', string)] != b'_dlsym':
        raise ValueError('Expected dlsym stub is bound to another symbol')


def patch(data, runtime_selectable=True, profile=None):
    profile = profile or profile_for(data)
    commands_end, first_section, segments, uuid = layout(data)
    if not profile or uuid != profile.uuid:
        raise ValueError('Unsupported Spotify UUID')
    call = _offset(segments, profile.key_call_site, 4)
    if not runtime_selectable:
        # The direct form only needs the verified call site. It is the form the
        # 9.2.4 build uses; the older 9.1.90 profile can also use it.
        applied = struct.unpack_from('<I', data, call)[0] == 0x52800002
        window = profile.key_original[:12] if applied else profile.key_original
        at = _offset(segments, profile.key_window, len(window))
        if data[at:at + len(window)] != window:
            raise ValueError(f'Key requester code differs at {profile.key_window:#x}')
        expected_call = struct.pack('<I', 0x52800022)
        call_at = _offset(segments, profile.key_call_site, 4)
        if not applied and data[call_at:call_at + 4] != expected_call:
            raise ValueError('Key requester call is not the verified mode-1 instruction')
        setup = profile.key_call_site - profile.key_window
        tail = profile.key_original[setup + 4:]
        tail_at = _offset(segments, profile.key_call_site + 4, len(tail))
        if data[tail_at:tail_at + len(tail)] != tail:
            raise ValueError('Key requester call tail differs')
        if profile is PROFILE_190:
            # Keep the original provider and dlsym checks for the older build:
            # the shorter 9.2.4 profile must not weaken its verification.
            _verify_dlsym_binding(data)
            full_window = ORIGINAL[:12] if applied else ORIGINAL
            for address, expected in ((WINDOW, full_window), (PROVIDER, PROVIDER_HEAD),
                                      (MAPPING, MAPPING_BYTES), (DLSYM_STUB, DLSYM_STUB_HEAD)):
                at = _offset(segments, address, len(expected))
                if data[at:at + len(expected)] != expected:
                    raise ValueError(f'Key requester code differs at {address:#x}')
        if applied:
            return data, {'caller': hex(profile.key_call_site), 'original_mode': 1, 'initial_mode': 0,
                'runtime_selectable': False, 'implementation': 'direct mov w2, #0; recovery rollback',
                'native_callbacks_and_persistence_unchanged': True, 'already_patched': True}
        out = bytearray(data)
        struct.pack_into('<I', out, call, 0x52800002)
        return bytes(out), {'caller': hex(profile.key_call_site), 'original_mode': 1, 'initial_mode': 0,
            'runtime_selectable': False, 'implementation': 'direct mov w2, #0; recovery rollback',
            'native_callbacks_and_persistence_unchanged': True}
    if profile is not PROFILE_190:
        raise ValueError('The runtime-selectable key thunk is only verified for Spotify 9.1.90')
    _verify_dlsym_binding(data)
    # This patch writes mov w2, #0 at the call; the native trace patch, which runs after it, branches over it.
    applied = struct.unpack_from('<I', data, call)[0] in (0x52800002, branch(CALL_SITE, TRACE_CAVE))
    window = ORIGINAL[:12] if applied else ORIGINAL
    for address, expected in ((WINDOW, window), (PROVIDER, PROVIDER_HEAD),
                              (MAPPING, MAPPING_BYTES), (DLSYM_STUB, DLSYM_STUB_HEAD)):
        at = _offset(segments, address, len(expected))
        if data[at:at + len(expected)] != expected:
            raise ValueError(f'Key requester code differs at {address:#x}')
    if applied:
        return data, {'caller': hex(CALL_SITE), 'original_mode': 1, 'initial_mode': 0,
            'runtime_selectable': False, 'implementation': 'direct mov w2, #0; recovery rollback',
            'native_callbacks_and_persistence_unchanged': True, 'already_patched': True}
    stub = trampoline()
    target = _offset(segments, CAVE, len(stub))
    if target < commands_end or target + len(stub) > first_section or any(data[target:target + len(stub)]):
        raise ValueError('Verified executable header padding unavailable')
    out = bytearray(data)
    out[target:target + len(stub)] = stub
    struct.pack_into('<I', out, call, branch(CALL_SITE, CAVE))
    return bytes(out), {
        'caller': hex(CALL_SITE), 'trampoline': hex(CAVE), 'trampoline_bytes': len(stub),
        'provider': hex(PROVIDER), 'original_mode': 1, 'initial_mode': 0,
        'runtime_selectable': True, 'getter': SELECTOR_NAME[:-1].decode(),
        'native_callbacks_and_persistence_unchanged': True,
    }


def key_header(profile=None):
    profile = profile or PROFILE_190
    as_bytes = lambda value: ','.join(f'0x{b:02x}' for b in value)
    if profile is not PROFILE_190:
        # The 9.2.4 build installs the direct form, so no key thunk or dynamic
        # selector is present. NativeOffline only reads the call instruction.
        return ('// Generated by tools/patch_key_request_mode.py; checked by the build.\n'
                '#pragma once\n#include <stdint.h>\n'
                'static const uintptr_t SAPKeyModeCaveOffset=0;\n'
                'static const uint8_t SAPKeyModeCallerHead[]={0x02,0x00,0x80,0x52};\n'
                'static const uint8_t SAPKeyModeTrampoline[]={0x00,0x00,0x00,0x00};\n')
    stub = trampoline()
    return ('// Generated by tools/patch_key_request_mode.py; checked by the build.\n'
            '#pragma once\n#include <stdint.h>\n'
            f'static const uintptr_t SAPKeyModeCaveOffset=0x{CAVE - PREFERRED:x};\n'
            f'static const uint8_t SAPKeyModeCallerHead[]={{{as_bytes(struct.pack("<I", branch(CALL_SITE, CAVE)))}}};\n'
            f'static const uint8_t SAPKeyModeTrampoline[]={{{as_bytes(stub)}}};\n')
