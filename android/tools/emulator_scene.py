#!/usr/bin/env python3
# File: android/tools/emulator_scene.py
# Description: Points the Android emulator's virtual-scene camera at a picture, so emulator tests look like
#              photographing through a scope outdoors (operator request 2026-12-24). It loads the picture as the
#              scene's wall poster (console "virtualscene-image") and turns/moves the simulated phone through the
#              emulator's gRPC control (setPhysicalModel ROTATION / POSITION), which is what drives the virtual
#              camera's view (the console sensor commands do not).
#              FINDING 2026-12-24 (emulator 37.3.10, Android 16 image): turning the phone works (verified by a
#              360-degree sweep), but no wall poster is shown anywhere in the scene, neither the default grid nor a
#              custom picture, whether loaded at boot (-virtualscene-poster) or live. Posters therefore cannot
#              give an outdoor scene on this emulator; the pose control is kept for aiming tests.
#              Security: "-grpc <port>" listens on all interfaces without authentication; keep the emulator up
#              only while needed and restart it without -grpc afterwards.
#              Needs: the emulator started with "-grpc <port>" (a registry-unassigned test port), and a Python with
#              grpcio + stubs generated from <sdk>/emulator/lib/emulator_controller.proto (see --stubs).
#              Usage: emulator_scene.py --port 4011 --stubs /tmp/justscope-grpc-stubs --poster scene.png
#                         [--rot X Y Z] [--pos X Y Z]      (degrees, metres)
#                     emulator_scene.py --port 4011 --stubs ... --get      (print the current pose)
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
# Created: 2026-12-24

import argparse
import os
import subprocess
import sys

ADB = os.path.join(os.environ.get("ANDROID_HOME", os.path.expanduser("~/Library/Android/sdk")), "platform-tools", "adb")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--port", type=int, required=True)
    p.add_argument("--stubs", required=True, help="folder with emulator_controller_pb2*.py")
    p.add_argument("--poster", help="picture to show on the scene's wall")
    p.add_argument("--rot", type=float, nargs=3, metavar=("X", "Y", "Z"))
    p.add_argument("--pos", type=float, nargs=3, metavar=("X", "Y", "Z"))
    p.add_argument("--get", action="store_true")
    a = p.parse_args()

    sys.path.insert(0, a.stubs)
    import grpc  # noqa: E402
    import emulator_controller_pb2 as pb  # noqa: E402
    import emulator_controller_pb2_grpc as pbg  # noqa: E402

    if a.poster:
        out = subprocess.run([ADB, "emu", "virtualscene-image", "wall", os.path.abspath(a.poster)], capture_output=True, text=True)
        print("poster:", out.stdout.strip().replace("\n", " "))

    stub = pbg.EmulatorControllerStub(grpc.insecure_channel(f"localhost:{a.port}"))
    T = pb.PhysicalModelValue

    def setv(kind, vals):
        stub.setPhysicalModel(T(target=kind, value=pb.ParameterValue(data=vals)))

    if a.pos:
        setv(T.POSITION, a.pos)
    if a.rot:
        setv(T.ROTATION, a.rot)
    if a.get or a.pos or a.rot:
        for name, kind in (("position", T.POSITION), ("rotation", T.ROTATION)):
            v = stub.getPhysicalModel(T(target=kind))
            print(name, [round(x, 3) for x in v.value.data])


if __name__ == "__main__":
    main()
