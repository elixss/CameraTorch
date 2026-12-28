#!/usr/bin/env python3
"""Fail the release build if an untested device reaches the live operation."""

from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
bridge = (ROOT / "Sources/Access/camera_torch_bridge.m").read_text()
offsets = (ROOT / "Vendor/terminus/remote/offsets_24a94425.h").read_text()
remote = (ROOT / "Vendor/terminus/remote/duo_milestone.m").read_text()

admission = bridge.split("static bool CameraTorchAnimationSpeedSupported", 1)[1]
admission = admission.split("static NSURL *CameraFlashlightMarkerURL", 1)[0]
machines = set(re.findall(r'@"(iPhone\d+,\d+)"', admission))
builds = set(re.findall(r'@"(\d{2}[A-Z]\d+[A-Za-z0-9]*)"', admission))
assert machines == {"iPhone18,2", "iPhone19,4"}, machines
assert builds == {"24B156", "24B91034"}, builds

live_gate = offsets.split("static inline int KRWDuoLiveTweaksSupported", 1)[1]
live_gate = live_gate.split("static inline const KRWDuoRemoteCallOffsets", 1)[0]
admitted_targets = set(re.findall(r"target == (KRWDuoRemoteCallTarget\w+)", live_gate))
assert admitted_targets == {
    "KRWDuoRemoteCallTarget24B156H18",
    "KRWDuoRemoteCallTarget24B91034",
}, admitted_targets

start = bridge.index("static bool AnimationApplyWithGate")
assert start < bridge.index("!camera_torch_supported()") < bridge.index("krw_init(logger)")
assert "!KRWDuoLiveTweaksSupported()" in remote

print("PASS: only the two device-tested Camera Torch builds reach live activation")
