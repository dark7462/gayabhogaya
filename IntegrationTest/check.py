"""Exercise the app's real gesture transitions and capture only the illustrated fixture."""
from pathlib import Path
import av,subprocess,sys,time
fixture=Path(sys.argv[1]).resolve()
proc=subprocess.Popen([str(fixture)])
try:
    # Confirm this fixture owns the loopback listener before reading video.
    end=time.monotonic()+7
    while time.monotonic()<end and proc.poll() is None:
        listeners=subprocess.run(["/usr/sbin/lsof","-nP","-a","-p",str(proc.pid),"-iTCP:18554","-sTCP:LISTEN"],capture_output=True,text=True)
        if "127.0.0.1:18554 (LISTEN)" in listeners.stdout:
            print("Verified local listener",proc.pid,flush=True)
            break
        time.sleep(0.08)
    else:raise SystemExit("Fixture failed to bind. Stop any other Crowfall stream first.")
    with av.open("rtsp://127.0.0.1:18554/crowfall",options={"rtsp_transport":"tcp","analyzeduration":"120000","probesize":"65536"},timeout=(4,5)) as stream:
        video=stream.streams.video[0]
        print("Testing illustrated gesture stream",video,flush=True)
        result=av.open(sys.argv[2],"w",options={"movflags":"faststart"}) if len(sys.argv)>2 else None
        if result: record=result.add_stream_from_template(video)
        times=[];lumas=[];origin=None
        try:
            for packet in stream.demux(video):
                if packet.dts is None:continue
                frames=packet.decode()
                for frame in frames:
                    assert (frame.width,frame.height)==(1280,720)
                    times.append(frame.time)
                    luma=frame.reformat(width=80,height=45,format='gray').planes[0]
                    lumas.append(bytes(luma)[20*luma.line_size+40])
                if result and (origin is not None or packet.is_keyframe):
                    if origin is None:origin=packet.dts
                    packet.dts-=origin
                    packet.pts-=origin
                    packet.stream=record
                    result.mux(packet)
                if len(times)>1 and times[-1]-times[0]>=12.9:break
        finally:
            if result:result.close()
    assert proc.wait(timeout=15)==0
    times=[t-times[0] for t in times]
    print("Decoded",len(times),"frames in",round(times[-1],2),"seconds")
    assert all(b>a for a,b in zip(times,times[1:])) and len(times)>220
    values=[(t,v) for t,v in zip(times,lumas)]
    ranges=[(0.10,0.65),(6.35,6.85),(12.20,12.80)]
    averages=[]
    for a,b in ranges:
        group=[v for t,v in values if a<t<b]
        averages.append(round(sum(group)/len(group)))
    print("Central brightness • visible, hidden, returned",averages)
    assert abs(averages[0]-averages[1])>35 and abs(averages[0]-averages[2])<12
    assert min(lumas)<50
    print("PASS • gesture state and decoded video agree")
finally:
    if proc.poll() is None:proc.terminate()
    proc.wait()
