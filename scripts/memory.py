# Memory of the app and every process it answers for. Usage: python3 -I scripts/memory.py <app pid>
import ctypes, subprocess, sys, struct
lib = ctypes.CDLL('/usr/lib/libSystem.B.dylib')
resp = lib.responsibility_get_pid_responsible_for_pid
resp.restype = ctypes.c_int; resp.argtypes = [ctypes.c_int]
usage = lib.proc_pid_rusage
usage.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.c_void_p]
def footprint(pid):
    buf = ctypes.create_string_buffer(1024)
    if usage(pid, 4, buf) != 0: return 0
    return struct.unpack_from('<Q', buf.raw, 72)[0]
root = int(sys.argv[1])
procs = [l.split(None, 1) for l in subprocess.check_output(['ps', '-axo', 'pid=,comm=']).decode().splitlines()]
total = {}
for pid, comm in procs:
    pid = int(pid)
    if pid == root or resp(pid) == root:
        name = comm.rsplit('/', 1)[-1]
        n, b = total.get(name, (0, 0)); total[name] = (n + 1, b + footprint(pid))
for name, (n, b) in sorted(total.items(), key=lambda x: -x[1][1]): print(f'{b/1048576:8.0f} MB  {n} x {name}')
print(f'{sum(b for _, b in total.values())/1048576:8.0f} MB  total')
