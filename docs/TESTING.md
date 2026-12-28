# Device test notes

## Camera Torch 0.1.0, 2026-12-28

The standalone app built with Xcode 27.0 SDK and an SDK 27.1 load-command
stamp. Its final one-button UI installed and launched on iPhone18,2/24B156
and iPhone19,4/24B91034.

After a fresh reboot, XCUITest selected **None** in iOS Camera Control
settings, tapped **Activate Camera Torch**, and sent two Camera Control
events unlocked and two locked on iPhone18,2/24B156. The alert confirmed
activation. SpringBoard logged native flashlight ON, OFF, ON, OFF at
02:22:03, 02:22:09, 02:22:19 and 02:22:26. XCTest passed in 84.606 seconds.
Camera, Shortcuts and TorchTap remained not running. The light ended off.

On iPhone19,4/24B91034, the Duo's USB connection returned after the reboot
delay. The final Camera Torch build was installed. Two XCUITest runner starts
timed out while enabling automation, before reaching the app or Terminus.
After Camera Torch was brought to the foreground, the runner started and
the one-shot activation succeeded. The same test sent two unlocked and two
locked Camera Control events. SpringBoard logged native flashlight ON, OFF,
ON, OFF at 02:35:58, 02:36:04, 02:36:14 and 02:36:21. XCTest passed in
128.003 seconds. The light ended off and the device remained connected.
XCTest also reported Camera, Shortcuts and TorchTap not running after the
unlocked presses.

The iPhone17 Pro Max test used the XCUITest source in the local TorchTap test
harness, `DirectFlashlightUITests.testEActivateCameraTorch`. A candidate new
build should repeat that test only after a fresh reboot, keeping the one-shot
attempt marker and recovery rules intact.

After the source-name cleanup, the Release build passed and the rebuilt app
installed on both phones. It launched on the 17 Pro Max. On the Duo, iOS
accepted the install but refused a foreground launch because the screen was
locked. No new Terminus activation was attempted; the end-to-end results
above apply to the preceding build with the same RemoteCall sequence.

## Double click opens an app, 2026-12-28

iPhone19,4/24B91034, same boot as the activation above, no new RemoteCall.
iOS Camera Control set to **Camera** and **Double Click**.

In `-[SBCaptureHardwareButton _handleButtonDownAtTimestamp:isAccessibilityEvent:]`
the press notification is also posted while iOS waits for the second click.
Camera launch follows only after the required number of clicks.

| Check | Result |
| --- | --- |
| Two separate clicks, unlocked | flashlight ON, OFF; Camera not opened |
| Two separate clicks, locked | flashlight ON, OFF |
| iOS click window | 0.4 s, then "Timed out waiting for second click" |
| Press while Camera is open | no flashlight toggle |
| Real double click by hand, unlocked | flashlight ON, then OFF 0.13 s later; iOS launched Camera |
| Settings link from Camera Torch | opens the Settings start page; iOS refuses the direct `settings-navigation:` and `prefs:` links from an app |

A double click by hand on a locked phone is not tested. The behavior cannot be set
to the reverse (single click app, double click flashlight): iOS launches the
app on the first click and drops the notification while it waits for it.

## Delayed flashlight, 2026-12-28

The table above is from the undelayed link. The new link waits 0.45 s for a
second click when Double Click is selected, and switches at once with Single
Click. `tests/run-chain-probe.sh` passed on the Mac; the same source passed in
an XCTest process on iPhone19,4/24B91034: single delay 0.450-0.455 s, no toggle
on double clicks, nothing registered after a failure at any of 74 calls, and
an undelayed Samae link from the same boot replaced instead of doubled.

On 2026-12-28 the owner activated this build on the iPhone Duo and reported that
it works as intended. That run was by hand: no log or activation time was
captured, and the delayed link is untested on iPhone18,2/24B156.
