import os,sys,signal,subprocess as sp,shutil,time,threading,fcntl
from pathlib import Path
os.chdir(Path(__file__).parent)
os.umask(0o077)
fifo=Path('commands.pipe')
ready=Path('ready')
def send(command):
    fd=os.open(fifo,os.O_NONBLOCK|os.O_WRONLY)
    try: os.write(fd,(command+'\n').encode())
    finally: os.close(fd)
def free():return shutil.disk_usage('.').free/2**30
def run(java):
    guard=open('service.lock','a')
    fcntl.flock(guard,fcntl.LOCK_EX|fcntl.LOCK_NB)
    ready.unlink(missing_ok=True)
    if free()<5:raise SystemExit('Low disk. Check storage.')
    if not fifo.exists():os.mkfifo(fifo,0o600)
    if not fifo.is_fifo():raise SystemExit('Expected FIFO')
    fd=os.open(fifo,os.O_RDWR)
    stopping=threading.Event()
    def stop(*args):
        if not stopping.is_set():
            stopping.set()
            os.write(fd,b'save-all flush\nstop\n')
    signal.signal(signal.SIGTERM,stop)
    signal.signal(signal.SIGINT,stop)
    proc=sp.Popen([java,'-Xms1G','-Xmx7G','-XX:ActiveProcessorCount=2','-cp','*','net.fabricmc.loader.impl.launch.server.FabricServerLauncher','nogui'],stdin=fd,stdout=sp.PIPE,stderr=sp.STDOUT,text=True,errors='replace')
    def capture():
        for line in proc.stdout:
            print(line,end='',flush=True)
            if 'Server thread/INFO]: Done (' in line:ready.touch()
    log=threading.Thread(target=capture,daemon=True)
    log.start()
    warned=False
    while proc.poll() is None:
        avail=free()
        if avail<5:stop()
        elif avail<7 and ready.exists() and not warned:
            os.write(fd,b'chunky pause\n')
            warned=True
        time.sleep(2)
    log.join(3)
    ready.unlink(missing_ok=True)
    sys.exit(proc.returncode)
if __name__=='__main__':
    action=sys.argv[1]
    if action=='run':run(sys.argv[2])
    if not ready.exists():raise SystemExit('Server not ready')
    if action=='pregen':
        r=int(sys.argv[2])
        if r not in (256,512,1000,3000,5000,10000):raise SystemExit('Unsupported radius')
        estimate=(2*r//16+1)**2*128/1024**2
        if free()<8+estimate:raise SystemExit(f'Need {8+estimate:.1f} GiB available (conservative estimate)')
        send(f'chunky world minecraft:overworld\nchunky shape square\nchunky center 0 0\nchunky radius {r}\nchunky start')
    else:send({'pause':'chunky pause','status':'list\ntick query\nchunky progress','save':'save-all flush'}[action])
