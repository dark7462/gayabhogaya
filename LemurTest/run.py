"""Run only against our own illustrated stream fixture."""
from pathlib import Path
import subprocess
import sys

fixture, decoder = (str(Path(arg).resolve()) for arg in sys.argv[1:3])
duration=int(sys.argv[3])
if duration<10 or duration>3600:
    raise SystemExit("Expected 10 to 3600 seconds")
server=subprocess.Popen([fixture,str(duration+22)],stdout=subprocess.PIPE,text=True)
try:
    if "Ready" not in server.stdout.readline() or server.poll() is not None:
        raise SystemExit("The test could not start. Stop other streams before retrying.")
    subprocess.run([decoder,str(duration)],timeout=duration+18,check=True)
finally:
    if server.poll() is None: server.terminate()
    server.wait()
