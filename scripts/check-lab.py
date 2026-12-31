"""Open the lab on the disposable CI emulator using Flutter accessibility labels."""
import re
import subprocess
import time
from xml.etree import ElementTree


def adb(*args):
    return subprocess.check_output(["adb", *args], timeout=35, text=True)


def locate(label):
    for _ in range(10):
        time.sleep(2)
        try:
            adb("shell", "uiautomator", "dump", "/sdcard/lab.xml")
            root = ElementTree.fromstring(adb("exec-out", "cat", "/sdcard/lab.xml"))
        except (ElementTree.ParseError, subprocess.SubprocessError):
            continue
        for node in root.iter("node"):
            if label in node.get("content-desc", "") or label in node.get("text", ""):
                x, y, right, bottom = map(int, re.findall(r"\d+", node.get("bounds")))
                return str((x+right)//2), str((y+bottom)//2)
    raise RuntimeError(f"::error::Missing Android lab control {label}")


adb("install", "-r", "build/app/outputs/flutter-apk/app-debug.apk")
adb("shell", "am", "start", "-W", "-n", "app.turnsync.mobile/.MainActivity")
adb("shell", "input", "tap", *locate("Laboratorio local"))
locate("Crear administrador inicial")
adb("shell", "am", "force-stop", "app.turnsync.mobile")
