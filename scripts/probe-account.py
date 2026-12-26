import subprocess,time,sys,collections,re
out=sys.argv[1]; best={}; t0=time.time(); marks=[]
def secs(t):
    p=t.replace('-',':').split(':'); s=0.0
    for x in p: s=s*60+float(x)
    return s
while True:
    r=subprocess.run(['ps','-Axo','pid=,time=,comm='],capture_output=True,text=True).stdout
    for l in r.splitlines():
        m=re.match(r'\s*(\d+)\s+(\S+)\s+(.*)',l)
        if not m: continue
        pid,t,c=m.groups(); sim='SIM ' if 'RuntimeRoot' in c or 'launchd_sim' in c or '/CoreSimulator/Devices/' in c else 'host '
        k=(pid,sim+c.split('/')[-1][:40]); best[k]=max(best.get(k,0),secs(t))
    vm=subprocess.run("vm_stat | egrep 'free|Pageins|Pageouts|Swapins|Swapouts|compressor' | awk '{print $NF}' | tr '\\n' ' '; sysctl -n vm.loadavg; top -l 1 -n 0 | egrep 'CPU usage|Processes|Disks'",shell=True,capture_output=True,text=True).stdout
    marks.append('%4d %s'%(time.time()-t0,vm.replace('\n',' | ')))
    agg=collections.Counter()
    for (p,c),v in best.items(): agg[c]+=v
    with open(out,'w') as f:
        f.write('TOTAL host %.0f sim %.0f\n'%(sum(v for c,v in agg.items() if c.startswith('host')),sum(v for c,v in agg.items() if c.startswith('SIM'))))
        for c,v in agg.most_common(70): f.write('%7.1f %s\n'%(v,c))
        f.write('\n'.join(marks)+'\n')
    time.sleep(6)
