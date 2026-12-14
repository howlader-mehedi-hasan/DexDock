#!/usr/bin/env python3
import struct
import unittest

def translate_coordinates(x, y, view_w, view_h, gain_x=1.0, gain_y=1.0, offset_x=0.0, offset_y=0.0):
    if view_w <= 0 or view_h <= 0:
        return 0.0, 0.0
    u = x / view_w
    v = y / view_h
    cal_u = (u - offset_x) * gain_x
    cal_v = (v - offset_y) * gain_y
    clamped_u = max(0.0, min(1.0, cal_u))
    clamped_v = max(0.0, min(1.0, cal_v))
    return round(clamped_u, 4), round(clamped_v, 4)

def parse_dextdock_header(raw_bytes):
    # struct DexDockPacketHeader: magic(B), flags(B), reserved(H), frameId(I), chunkIndex(H), totalChunks(H), payloadSize(H)
    magic, flags, reserved, frame_id, chunk_index, total_chunks, payload_size = struct.unpack('<BBH I HHH', raw_bytes[:14])
    return {
        'magic': magic,
        'flags': flags,
        'frameId': frame_id,
        'chunkIndex': chunk_index,
        'totalChunks': total_chunks,
        'payloadSize': payload_size,
    }

def test_math():
    # 1. ThinkPad X390 1920x1080 touch coordinate translation
    u, v = translate_coordinates(960, 540, 1920, 1080)
    assert u == 0.5 and v == 0.5, f"Center point failed: {u}, {v}"

    # Corner clamp
    u_corner, v_corner = translate_coordinates(2000, 1100, 1920, 1080)
    assert u_corner == 1.0 and v_corner == 1.0, f"Clamping failed: {u_corner}, {v_corner}"

    # Calibration knob offset test
    u_cal, v_cal = translate_coordinates(960, 540, 1920, 1080, gain_x=1.0, gain_y=1.0, offset_x=0.05, offset_y=0.0)
    assert u_cal == 0.45, f"Calibration offset failed: {u_cal}"

    # 2. Binary DexDock Header packing test
    sample_header = struct.pack('<BBH I HHH', 0xDD, 0x01, 0, 1042, 0, 15, 1388)
    parsed = parse_dextdock_header(sample_header)
    assert parsed['magic'] == 0xDD, "Magic mismatch"
    assert parsed['flags'] == 0x01, "Flags mismatch"
    assert parsed['frameId'] == 1042, "Frame ID mismatch"
    assert parsed['totalChunks'] == 15, "Total chunks mismatch"

    # 3. macOS CGKeyCode mappings
    key_mappings = {
        'MetaLeft': 55,   # Command
        'ControlLeft': 59,# Control
        'AltLeft': 58,    # Option
        'ShiftLeft': 56,  # Shift
        'Enter': 36,
        'Escape': 53,
        'Space': 49,
    }
    assert key_mappings['MetaLeft'] == 55
    assert key_mappings['Enter'] == 36

    print("✓ All self-checks and coordinate mathematics passed successfully.")

if __name__ == '__main__':
    test_math()

