#!/usr/bin/env python3
import argparse, json, os, shutil, subprocess, sys, time

def read_proc_stat():
    with open('/proc/stat','r') as f:
        line = f.readline()
    parts = line.split()
    if parts[0] != 'cpu':
        return None
    vals = list(map(int, parts[1:]))
    idle = vals[3] + vals[4] if len(vals) > 4 else vals[3]
    total = sum(vals)
    return idle, total

def cpu_usage(interval=0.5):
    if os.path.exists('/proc/stat'):
        a = read_proc_stat(); time.sleep(interval); b = read_proc_stat()
        if a and b:
            idle = b[0] - a[0]; total = b[1] - a[1]
            if total > 0:
                return 100.0 * (1.0 - idle/total)
    try:
        return os.getloadavg()[0] * 100.0 / max(1, os.cpu_count() or 1)
    except Exception:
        return 0.0

def mem_usage():
    if os.path.exists('/proc/meminfo'):
        info = {}
        with open('/proc/meminfo','r') as f:
            for line in f:
                k,v,*_ = line.split()
                info[k.rstrip(':')] = int(v)
        total = info.get('MemTotal',0) * 1024
        free = (info.get('MemFree',0)+info.get('Buffers',0)+info.get('Cached',0)) * 1024
        used = max(0, total - free)
        return used, total
    try:
        import psutil
        vm = psutil.virtual_memory()
        return vm.used, vm.total
    except Exception:
        return 0, 0

def nvidia_smi_query():
    if shutil.which('nvidia-smi') is None:
        return []
    try:
        cmd = ['nvidia-smi','--query-gpu=index,utilization.gpu,utilization.memory,memory.used,memory.total','--format=csv,noheader,nounits']
        out = subprocess.check_output(cmd, stderr=subprocess.STDOUT, text=True)
        gpus = []
        for line in out.strip().splitlines():
            idx, ugpu, umem, mused, mtotal = [x.strip() for x in line.split(',')]
            gpus.append({
                'index': int(idx),
                'util_gpu': float(ugpu),
                'util_mem': float(umem),
                'mem_used_mb': float(mused),
                'mem_total_mb': float(mtotal)
            })
        return gpus
    except Exception:
        return []

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--interval', type=float, default=5.0)
    ap.add_argument('--out', type=str, default='logs/monitor.jsonl')
    args = ap.parse_args()
    os.makedirs(os.path.dirname(args.out) or '.', exist_ok=True)
    while True:
        cpu = cpu_usage(max(0.1, min(args.interval/2.0, 1.0)))
        used, total = mem_usage()
        gpus = nvidia_smi_query()
        rec = {
            'ts': time.time(),
            'cpu_pct': cpu,
            'mem_used': used,
            'mem_total': total,
            'gpus': gpus
        }
        try:
            with open(args.out, 'a') as f:
                f.write(json.dumps(rec) + '\n')
        except Exception:
            pass
        time.sleep(max(0.1, args.interval))

if __name__ == '__main__':
    sys.exit(main())


