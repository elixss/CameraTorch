# Terminus RemoteCall provenance

`duo_milestone.m/.h`, `duo_worker_io.m/.h` and `offsets_24a94425.h` derive
from [Terminus](https://github.com/Revealer-team/Terminus) base
[commit `0d8a8480d589a60210fd8b4d599d2b688916bd49`](https://github.com/Revealer-team/Terminus/commit/0d8a8480d589a60210fd8b4d599d2b688916bd49),
with local exact-build ports for iPhone18,2/24B156 and
iPhone19,4/24B91034. Those port changes and the Camera Control observer
are contained in this repository; no external checkout is needed to build.
The exact-device tests are summarized in
[`docs/TESTING.md`](../../../docs/TESTING.md).

`camera_flashlight.inc` implements this project's Camera Control observer.
Its full source is bundled here. The method and notification are resolved and
checked in the target SpringBoard before registration.

`wake_fade.inc` and the drag-coefficient path are retained from the source
snapshot for transport compatibility; Camera Torch does not expose them.
The drag-slot search was adapted from
[DarkSword-Tweaks](https://github.com/kolbicz/DarkSword-Tweaks).
[Cyanide-terminus](https://github.com/kolbicz/Cyanide-terminus) was a
behavioral reference for optional wake/fade setter names; no source file
was copied from it.

Terminus is GPL-3.0; see [`../LICENSE.txt`](../LICENSE.txt). Its bundled
MIT libraries retain their own license files under `third_party`.
