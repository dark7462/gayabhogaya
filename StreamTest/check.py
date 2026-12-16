import av,subprocess,sys,time
from pathlib import Path
fixture=Path(sys.argv[1]).resolve()
test=subprocess.Popen([str(fixture),"26"])
try:
    # Confirm this fixture owns the loopback listener before reading video.
    end=time.monotonic()+7
    while time.monotonic()<end and test.poll() is None:
        listeners=subprocess.run(["/usr/sbin/lsof","-nP","-a","-p",str(test.pid),"-iTCP:18554","-sTCP:LISTEN"],capture_output=True,text=True)
        if "127.0.0.1:18554 (LISTEN)" in listeners.stdout:
            print("Verified local listener",test.pid,flush=True)
            break
        time.sleep(0.08)
    else:raise SystemExit("Fixture failed to bind. Stop any other Crowfall stream first.")
    for seconds in [11,2]:
        with av.open("rtsp://127.0.0.1:18554/crowfall",options={"rtsp_transport":"tcp","fflags":"nobuffer","analyzeduration":"150000","probesize":"65536"},timeout=(4,5)) as stream:
            print(stream.streams.video[0],flush=True)
            begin=None; timestamps=[]; values=[]
            for frame in stream.decode(video=0):
                assert (frame.width,frame.height)==(1280,720)
                if begin is None:begin=frame.time
                timestamps.append(frame.time)
                luma=frame.reformat(width=80,height=45,format='gray').planes[0]
                values.append(bytes(luma)[20*luma.line_size+40])
                if frame.time-begin>=seconds:break
            print(len(timestamps),'frames',round(timestamps[-1]-begin,2),'seconds, center brightness range',min(values),max(values),flush=True)
            assert len(timestamps)>seconds*15
            assert all(b>a for a,b in zip(timestamps,timestamps[1:]))
            if seconds>5:assert max(values)-min(values)>60
    print('Decode and reconnect passed')
finally:
    if test.poll() is None: test.terminate()
    test.wait()
